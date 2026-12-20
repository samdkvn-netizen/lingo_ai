from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, ConfigDict, Field

from ..auth import AuthUser, get_current_user
from ..services.gamification_service import GamificationError
from ..services.pipeline_registry import get_contest_service

router = APIRouter(tags=["contests"])


class SubmitContestRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    cefr_tier: str = Field("A1", min_length=2, max_length=2)
    mode: str = Field(..., min_length=4, max_length=20)
    score: int = Field(..., ge=0, le=1000)
    total_questions: int = Field(20, ge=1, le=1000)
    duration_ms: int = Field(..., ge=0, le=3_600_000)
    display_name: str = Field("Học viên", max_length=40)
    attempt_id: str | None = Field(None, max_length=64)


def _err(exc: GamificationError) -> HTTPException:
    return HTTPException(
        status_code=exc.status_code,
        detail={"code": exc.code, "message": exc.message},
    )


@router.get("/v1/contests/status")
def get_contest_status(
    cefr_tier: str = Query("A1"),
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    try:
        return get_contest_service().get_status(
            current_user.id,
            cefr_tier=cefr_tier,
        )
    except GamificationError as exc:
        raise _err(exc) from exc


@router.post("/v1/contests/submit")
def submit_contest_attempt(
    payload: SubmitContestRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    try:
        return get_contest_service().submit_attempt(
            current_user.id,
            display_name=payload.display_name,
            cefr_tier=payload.cefr_tier,
            mode=payload.mode,
            score=payload.score,
            total_questions=payload.total_questions,
            duration_ms=payload.duration_ms,
            attempt_id=payload.attempt_id,
        )
    except GamificationError as exc:
        raise _err(exc) from exc
