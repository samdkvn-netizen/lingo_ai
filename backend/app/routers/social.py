from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, ConfigDict, Field

from ..auth import AuthUser, get_current_user
from ..services.gamification_service import GamificationError
from ..services.pipeline_registry import get_social_service

router = APIRouter(tags=["social"])


class AddFriendRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    code: str = Field(..., min_length=6, max_length=12)


class CheerRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    recipient_id: str = Field(..., min_length=1, max_length=128)
    preset_code: str = Field(..., min_length=1, max_length=64)


class BuddyRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    friend_id: str = Field(..., min_length=1, max_length=128)


def _err(exc: GamificationError) -> HTTPException:
    return HTTPException(
        status_code=exc.status_code,
        detail={"code": exc.code, "message": exc.message},
    )


@router.get("/v1/social/overview")
def get_social_overview(
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    return get_social_service().get_overview(current_user.id)


@router.post("/v1/social/friend-code/regenerate")
def regenerate_friend_code(
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    code = get_social_service().regenerate_friend_code(current_user.id)
    return {"friend_code": code}


@router.post("/v1/social/friends/add")
def add_friend(
    payload: AddFriendRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    try:
        return get_social_service().add_friend_by_code(current_user.id, payload.code)
    except GamificationError as exc:
        raise _err(exc) from exc


@router.post("/v1/social/cheer")
def send_cheer(
    payload: CheerRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    try:
        return get_social_service().send_cheer(
            current_user.id,
            payload.recipient_id,
            payload.preset_code,
        )
    except GamificationError as exc:
        raise _err(exc) from exc


@router.post("/v1/social/buddy-streak/start")
def start_buddy_streak(
    payload: BuddyRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    try:
        return get_social_service().start_buddy_streak(
            current_user.id,
            payload.friend_id,
        )
    except GamificationError as exc:
        raise _err(exc) from exc


@router.post("/v1/social/buddy-streak/claim-7d")
def claim_buddy_streak(
    payload: BuddyRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    try:
        return get_social_service().claim_buddy_streak_7d(
            current_user.id,
            payload.friend_id,
        )
    except GamificationError as exc:
        raise _err(exc) from exc
