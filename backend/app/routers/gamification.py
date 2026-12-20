from __future__ import annotations

import hmac
from datetime import date
from typing import Any

from fastapi import APIRouter, Depends, Header, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field

from ..auth import AuthUser, get_current_user
from ..config import get_settings
from ..services.gamification_service import GamificationError
from ..services.pipeline_registry import (
    get_gamification_service,
    get_leaderboard_service,
    get_repository,
    get_settlement_service,
)

router = APIRouter(tags=["gamification"])


# ---------------------------------------------------------------------------
# Request Schemas (strictly ignore any spoofed `xp_delta` / `gems` fields)
# ---------------------------------------------------------------------------
class SyncEventItem(BaseModel):
    model_config = ConfigDict(extra="ignore")

    event_id: str = Field(..., min_length=1, max_length=128)
    activity_type: str = Field(..., min_length=1, max_length=64)
    source_id: str | None = None
    is_correct: bool = True
    occurred_at: str | None = None
    metadata: dict[str, Any] = Field(default_factory=dict)


class SyncEventsRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    events: list[SyncEventItem] = Field(default_factory=list, max_length=100)


class PrivacyUpdateRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    nickname: str | None = None
    cefr_group: str | None = None
    leaderboard_opt_in: bool | None = None


class PurchaseItemRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    item_id: str = Field(..., min_length=1, max_length=64)
    event_id: str = Field(..., min_length=1, max_length=128)


class EquipItemRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    item_id: str = Field(..., min_length=1, max_length=64)


class WeeklySettlementRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    week_start_date: date | None = None


class SeasonSettlementRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    season_id: str = Field(..., min_length=1, max_length=64)
    name: str | None = None
    start_date: date | None = None
    end_date: date | None = None


# ---------------------------------------------------------------------------
# Admin Guard (`X-Admin-Key` must match `ADMIN_API_KEY` env var)
# ---------------------------------------------------------------------------
def require_admin_key(x_admin_key: str = Header(default="")) -> None:
    expected = get_settings().ADMIN_API_KEY
    if not expected:
        raise HTTPException(
            status_code=403,
            detail={"code": "ADMIN_API_DISABLED", "message": "ADMIN_API_KEY is not configured"},
        )
    if not x_admin_key:
        raise HTTPException(
            status_code=401,
            detail={"code": "MISSING_ADMIN_KEY", "message": "X-Admin-Key header is required"},
        )
    if not hmac.compare_digest(x_admin_key.strip(), expected):
        raise HTTPException(
            status_code=403,
            detail={"code": "INVALID_ADMIN_KEY", "message": "Invalid X-Admin-Key"},
        )


def _handle_gamification_error(exc: GamificationError) -> HTTPException:
    return HTTPException(
        status_code=exc.status_code,
        detail={"code": exc.code, "message": exc.message},
    )


# ---------------------------------------------------------------------------
# Learner Gamification Endpoints
# ---------------------------------------------------------------------------
@router.get("/v1/gamification/profile")
def get_gamification_profile(
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """Return Level, XP, Gem balance, Achievements, and equipped items."""
    return get_gamification_service().get_profile(current_user.id)


@router.post("/v1/gamification/events/sync")
def sync_gamification_events(
    payload: SyncEventsRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """Idempotently sync a batch of offline learning events (server computes XP & caps)."""
    raw_events = [item.model_dump() for item in payload.events]
    return get_gamification_service().sync_events(current_user.id, raw_events)


@router.get("/v1/gamification/leaderboard")
def get_leaderboard(
    scope: str = Query(default="weekly", pattern="^(daily|weekly)$"),
    cefr_group: str | None = Query(default=None, pattern="^(A1|A2)$"),
    page: int = Query(default=1, ge=1),
    page_size: int = Query(default=20, ge=1, le=50),
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """Return paginated Daily/Weekly leaderboard (UTC+7, opt-in users only, zero PII)."""
    del current_user  # Auth required; response never leaks PII.
    try:
        return get_leaderboard_service().get_leaderboard(
            scope=scope,
            cefr_group=cefr_group,
            page=page,
            page_size=page_size,
        )
    except ValueError as exc:
        raise HTTPException(
            status_code=422,
            detail={"code": "INVALID_LEADERBOARD_QUERY", "message": str(exc)},
        ) from exc


@router.patch("/v1/gamification/privacy")
def update_gamification_privacy(
    payload: PrivacyUpdateRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """Update learner nickname, CEFR group, or `leaderboard_opt_in` toggle."""
    try:
        return get_gamification_service().update_privacy(
            current_user.id,
            nickname=payload.nickname,
            cefr_group=payload.cefr_group,
            leaderboard_opt_in=payload.leaderboard_opt_in,
        )
    except GamificationError as exc:
        raise _handle_gamification_error(exc) from exc


@router.get("/v1/gamification/shop")
def list_reward_shop(
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """List non-pay-to-win cosmetic rewards (Avatar Frames & Profile Themes only)."""
    del current_user
    return {"items": get_gamification_service().list_shop()}


@router.post("/v1/gamification/shop/purchase")
def purchase_reward_item(
    payload: PurchaseItemRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """Purchase a catalog item with Gems (atomic, idempotent by `event_id`)."""
    try:
        return get_gamification_service().purchase_item(
            current_user.id,
            item_id=payload.item_id,
            event_id=payload.event_id,
        )
    except GamificationError as exc:
        raise _handle_gamification_error(exc) from exc


@router.get("/v1/gamification/inventory")
def get_user_inventory(
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """Return items owned by the authenticated learner."""
    return {"items": get_gamification_service().list_inventory(current_user.id)}


@router.post("/v1/gamification/inventory/equip")
def equip_inventory_item(
    payload: EquipItemRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """Equip an owned Avatar Frame or Profile Theme."""
    try:
        return get_gamification_service().equip_item(
            current_user.id,
            item_id=payload.item_id,
        )
    except GamificationError as exc:
        raise _handle_gamification_error(exc) from exc


@router.get("/v1/gamification/seasons/history")
def get_season_history(
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """Return immutable past season results for the authenticated learner."""
    repo = get_repository()
    return {
        "seasons": repo.list_seasons(),
        "history": repo.list_season_history(current_user.id),
    }


# ---------------------------------------------------------------------------
# Admin Settlement Endpoints (protected by `X-Admin-Key`)
# ---------------------------------------------------------------------------
@router.post("/v1/admin/settlement/weekly", dependencies=[Depends(require_admin_key)])
def run_weekly_settlement(
    payload: WeeklySettlementRequest | None = None,
) -> dict[str, Any]:
    """Trigger idempotent Weekly Leaderboard reward settlement (admin only)."""
    week_start = payload.week_start_date if payload else None
    return get_settlement_service().settle_weekly(week_start_date=week_start)


@router.post("/v1/admin/settlement/season", dependencies=[Depends(require_admin_key)])
def run_season_settlement(
    payload: SeasonSettlementRequest,
) -> dict[str, Any]:
    """Trigger idempotent 4-week Season settlement (admin only)."""
    try:
        return get_settlement_service().settle_season(
            season_id=payload.season_id,
            name=payload.name,
            start_date=payload.start_date,
            end_date=payload.end_date,
        )
    except ValueError as exc:
        raise HTTPException(
            status_code=422,
            detail={"code": "INVALID_SEASON_REQUEST", "message": str(exc)},
        ) from exc
