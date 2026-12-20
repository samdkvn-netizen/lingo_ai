from __future__ import annotations

from .ai_prompt_engine import build_system_prompt, normalize_character
from .pipeline_registry import get_pipeline, get_quota_service
from .voice_pipeline import TurnResult


def run_turn(
    *,
    user_id: str,
    mode: str,
    character: str = "bunny_gentle",
    correction_level: str = "normal",
    recent_vocab: list[str] | None = None,
    tts_speed: float = 1.0,
    audio: bytes = b"",
    text: str | None = None,
    expected_seconds: int = 1,
) -> TurnResult:
    """Check quota -> build layered prompt -> run RAM-only pipeline.

    Usage is committed once in `POST /v1/call/end`, not here.
    """
    quota = get_quota_service()
    quota.check_can_start(user_id, requested_seconds=expected_seconds)

    character_code = normalize_character(character)
    system_prompt = build_system_prompt(
        mode=mode,
        character=character_code,
        correction_level=correction_level,
        recent_vocab=recent_vocab or [],
    )
    return get_pipeline().process_turn(
        audio=audio or b"",
        system_prompt=system_prompt,
        character=character_code,
        tts_speed=tts_speed,
        text_override=text,
    )
