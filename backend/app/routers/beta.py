from __future__ import annotations

from datetime import datetime, timezone
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field

from ..auth import AuthUser, get_current_user
from ..services.pipeline_registry import get_repository

router = APIRouter(tags=["beta"])


class VerifyInviteRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    code: str = Field(..., min_length=3, max_length=64)
    email: str | None = Field(default=None, max_length=254)


class RedeemInviteRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    code: str = Field(..., min_length=3, max_length=64)


def _validate_invite_row(invite: dict[str, Any] | None, email: str | None) -> dict[str, Any]:
    if invite is None:
        raise HTTPException(
            status_code=404,
            detail={
                "code": "INVALID_INVITE_CODE",
                "message": "Mã mời Closed Beta không tồn tại.",
            },
        )
    if not bool(invite.get("is_active", True)):
        raise HTTPException(
            status_code=403,
            detail={
                "code": "INVITE_INACTIVE",
                "message": "Mã mời Closed Beta này đã bị tạm khóa.",
            },
        )

    expires_raw = invite.get("expires_at")
    if expires_raw:
        try:
            expires_at = datetime.fromisoformat(str(expires_raw).replace("Z", "+00:00"))
            if expires_at.tzinfo is None:
                expires_at = expires_at.replace(tzinfo=timezone.utc)
            if datetime.now(timezone.utc) > expires_at:
                raise HTTPException(
                    status_code=403,
                    detail={
                        "code": "INVITE_EXPIRED",
                        "message": "Mã mời Closed Beta này đã hết hạn.",
                    },
                )
        except ValueError:
            pass

    max_uses = int(invite.get("max_uses", 1))
    used_count = int(invite.get("used_count", 0))
    if used_count >= max_uses:
        raise HTTPException(
            status_code=403,
            detail={
                "code": "INVITE_EXHAUSTED",
                "message": "Mã mời Closed Beta này đã hết lượt sử dụng.",
            },
        )

    allowed_email = (invite.get("allowed_email") or "").strip().lower()
    if allowed_email:
        supplied = (email or "").strip().lower()
        if not supplied or supplied != allowed_email:
            raise HTTPException(
                status_code=403,
                detail={
                    "code": "INVITE_EMAIL_MISMATCH",
                    "message": "Email này không nằm trong danh sách được cấp mã mời.",
                },
            )
    return invite


@router.post("/v1/beta/verify-invite")
def verify_beta_invite(payload: VerifyInviteRequest) -> dict[str, Any]:
    """Validate a Closed Beta invite code before creating a Supabase account."""
    repo = get_repository()
    normalized_code = payload.code.strip().upper()
    invite = _validate_invite_row(repo.get_beta_invite(normalized_code), payload.email)
    return {
        "valid": True,
        "code": invite["code"],
        "remaining_uses": max(0, int(invite.get("max_uses", 1)) - int(invite.get("used_count", 0))),
    }


@router.post("/v1/beta/redeem-invite")
def redeem_beta_invite(
    payload: RedeemInviteRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """Idempotently bind a Closed Beta invite code to the authenticated user."""
    repo = get_repository()
    existing = repo.get_beta_redemption(current_user.id)
    if existing is not None:
        return {
            "redeemed": True,
            "already_redeemed": True,
            "invite_code": existing.get("invite_code"),
        }

    normalized_code = payload.code.strip().upper()
    _validate_invite_row(repo.get_beta_invite(normalized_code), current_user.email)
    record = repo.redeem_beta_invite(current_user.id, normalized_code, current_user.email)
    return {
        "redeemed": True,
        "already_redeemed": False,
        "invite_code": record.get("invite_code"),
    }


@router.get("/v1/vocab/sync")
def sync_vocab_pack(
    since_version: int = Query(default=0, ge=0),
    only_verified: bool = Query(default=False),
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """Return vocabulary updates newer than `since_version` for SQLite hot-sync."""
    _ = current_user
    repo = get_repository()
    latest_version, words = repo.list_vocab_updates(
        since_version=since_version,
        only_verified=only_verified,
    )
    return {
        "latest_content_version": latest_version,
        "has_updates": len(words) > 0,
        "total_returned": len(words),
        "words": words,
    }


class PremiumInterestRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    source: str = Field(default="profile_preview", max_length=64)


@router.post("/v1/beta/premium-interest")
def record_premium_interest(
    payload: PremiumInterestRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    """Idempotently record a Closed Beta learner's interest in Premium."""
    repo = get_repository()
    record, already_recorded = repo.record_premium_interest(
        user_id=current_user.id,
        email=current_user.email,
        source=payload.source,
    )
    return {
        "recorded": True,
        "already_recorded": already_recorded,
        "created_at": record.get("created_at"),
    }
