from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException

from ..auth import AuthUser, get_current_user
from ..services.pipeline_registry import get_repository

router = APIRouter(prefix="/v1/account", tags=["account"])


@router.delete("")
def delete_account(current_user: AuthUser = Depends(get_current_user)) -> dict:
    """Delete all server-side data for the authenticated user.

    `delete_user_data` removes quota + metrics rows (and cascaded profile data
    in Supabase). `delete_auth_user` is the hook that calls Supabase Admin
    `auth.admin.delete_user` when `DB_MODE=supabase`.
    """
    repository = get_repository()
    try:
        repository.delete_user_data(current_user.id)
        repository.delete_auth_user(current_user.id)
    except RuntimeError as exc:
        raise HTTPException(
            status_code=502,
            detail={"code": "ACCOUNT_DELETE_FAILED", "message": str(exc)},
        ) from exc
    return {"deleted": True, "user_id": current_user.id}
