from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends
from pydantic import BaseModel, ConfigDict, Field

from ..auth import AuthUser, get_current_user
from ..config import get_settings
from ..services.journal_service import correct_journal_sentence

router = APIRouter(tags=["journal"])


class CorrectJournalRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    sentence: str = Field(..., min_length=1, max_length=280)
    character: str = Field("bunny_gentle", max_length=32)


@router.post("/v1/journal/correct")
def post_correct_journal(
    payload: CorrectJournalRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict[str, Any]:
    # Stateless: journal sentence is NEVER stored on server.
    _ = current_user
    settings = get_settings()
    return correct_journal_sentence(
        payload.sentence,
        character=payload.character,
        ai_provider_mode=settings.AI_PROVIDER_MODE,
        llm_api_key=settings.LLM_API_KEY,
    )
