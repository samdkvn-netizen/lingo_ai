from __future__ import annotations

from fastapi import APIRouter, Depends

from ..auth import AuthUser, get_current_user
from ..services.pipeline_registry import get_quota_service

router = APIRouter(prefix="/v1/quota", tags=["quota"])


@router.get("/status")
def quota_status(current_user: AuthUser = Depends(get_current_user)) -> dict:
    """Return the current plan and remaining seconds/calls for today."""
    return get_quota_service().status(current_user.id)
