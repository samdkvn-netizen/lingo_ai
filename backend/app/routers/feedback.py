from __future__ import annotations

from typing import Any

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from pydantic import BaseModel, ConfigDict, Field

from ..auth import AuthUser, get_current_user
from ..config import get_settings
from ..services.feedback_service import send_telegram_feedback_alert
from ..services.gamification_service import GamificationError
from ..services.pipeline_registry import get_feedback_service

router = APIRouter(tags=["feedback"])


class SubmitFeedbackRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    category: str = Field(..., min_length=2, max_length=24)
    message: str = Field(..., min_length=1, max_length=500)
    screen_name: str = Field("unknown", max_length=48)
    app_version: str = Field("0.1.0", max_length=24)
    theme_mode: str = Field("system", max_length=16)


@router.post("/v1/feedback")
def post_feedback(
    payload: SubmitFeedbackRequest,
    background_tasks: BackgroundTasks,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    try:
        result = get_feedback_service().submit_feedback(
            current_user.id,
            category=payload.category,
            message=payload.message,
            screen_name=payload.screen_name,
            app_version=payload.app_version,
            theme_mode=payload.theme_mode,
        )
    except GamificationError as exc:
        raise HTTPException(
            status_code=exc.status_code,
            detail={"code": exc.code, "message": exc.message},
        ) from exc

    record = result.pop("_record", None)
    settings = get_settings()
    if (
        record is not None
        and settings.TELEGRAM_BOT_TOKEN
        and settings.TELEGRAM_FEEDBACK_CHAT_ID
    ):
        background_tasks.add_task(
            send_telegram_feedback_alert,
            record,
            bot_token=settings.TELEGRAM_BOT_TOKEN,
            chat_id=settings.TELEGRAM_FEEDBACK_CHAT_ID,
        )
    return result
