from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class CallEndRequest(BaseModel):
    """Body for `POST /v1/call/end`.

    Only aggregate counters and academic error tags are accepted. Any extra
    field (for example a stray `transcript`) is ignored and never stored.
    """

    model_config = ConfigDict(extra="ignore")

    session_type: Literal["vocab", "call_learning", "call_companion"] = "call_learning"
    duration_seconds: int = Field(default=0, ge=0)
    words_used_count: int = Field(default=0, ge=0)
    error_tags: list[str] = Field(default_factory=list)
