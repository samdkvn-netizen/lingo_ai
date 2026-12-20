from __future__ import annotations

import base64
import binascii
import json
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Request
from starlette.concurrency import run_in_threadpool

from ..auth import AuthUser, get_current_user
from ..config import get_settings
from ..schemas import CallEndRequest
from ..services.ai_prompt_engine import (
    CORRECTION_INTENSITY_PROMPTS,
    normalize_character,
)
from ..services.pipeline_registry import get_quota_service, get_repository
from ..services.privacy_sanitizer import sanitize_metrics
from ..services.quota_service import QuotaExceeded
from ..services.turn_runner import run_turn

router = APIRouter(prefix="/v1/call", tags=["call"])

_ALLOWED_MODES = {"learning", "companion"}

# Manual Request parsing supports both JSON and multipart, so we document the
# request body explicitly for Swagger UI.
_CALL_TURN_OPENAPI = {
    "requestBody": {
        "required": True,
        "content": {
            "application/json": {
                "schema": {
                    "type": "object",
                    "required": ["mode"],
                    "properties": {
                        "mode": {"type": "string", "enum": ["learning", "companion"]},
                        "character": {
                            "type": "string",
                            "enum": ["bunny_gentle", "fox_strict", "milo", "rex"],
                            "default": "bunny_gentle",
                        },
                        "correction_level": {
                            "type": "string",
                            "enum": ["gentle", "normal", "strict"],
                            "default": "normal",
                        },
                        "recent_vocab": {
                            "type": "array",
                            "items": {"type": "string"},
                        },
                        "tts_speed": {"type": "number", "default": 1.0},
                        "text": {
                            "type": "string",
                            "description": "Simulated transcript for manual tests (skips STT).",
                        },
                        "audio_base64": {
                            "type": "string",
                            "description": "Base64 audio (alternative to multipart file).",
                        },
                        "expected_seconds": {"type": "integer", "default": 1},
                    },
                }
            },
            "multipart/form-data": {
                "schema": {
                    "type": "object",
                    "required": ["mode"],
                    "properties": {
                        "mode": {"type": "string", "enum": ["learning", "companion"]},
                        "character": {"type": "string", "default": "bunny_gentle"},
                        "correction_level": {"type": "string", "default": "normal"},
                        "recent_vocab": {
                            "type": "string",
                            "description": "JSON array or comma-separated list",
                        },
                        "tts_speed": {"type": "number", "default": 1.0},
                        "text": {"type": "string"},
                        "audio": {"type": "string", "format": "binary"},
                    },
                }
            },
        },
    }
}


def _unprocessable(code: str, message: str) -> HTTPException:
    return HTTPException(status_code=422, detail={"code": code, "message": message})


def _parse_recent_vocab(value: Any) -> list[str]:
    if value is None:
        return []
    if isinstance(value, list):
        return [str(item).strip() for item in value if str(item).strip()][:10]
    if isinstance(value, str):
        text = value.strip()
        if not text:
            return []
        if text.startswith("["):
            try:
                parsed = json.loads(text)
                if isinstance(parsed, list):
                    return [str(item).strip() for item in parsed if str(item).strip()][:10]
            except json.JSONDecodeError:
                pass
        return [part.strip() for part in text.split(",") if part.strip()][:10]
    return []


def _parse_int(value: Any, default: int) -> int:
    if value is None or value == "":
        return default
    try:
        return int(value)
    except (TypeError, ValueError) as exc:
        raise _unprocessable("INVALID_INT", f"Expected an integer, got {value!r}") from exc


def _parse_speed(value: Any) -> float:
    if value is None or value == "":
        return 1.0
    try:
        speed = float(value)
    except (TypeError, ValueError) as exc:
        raise _unprocessable("INVALID_TTS_SPEED", "tts_speed must be a number") from exc
    return min(2.0, max(0.5, speed))


def _decode_audio_base64(value: Any, max_bytes: int) -> bytes:
    if value is None or value == "":
        return b""
    if not isinstance(value, str):
        raise _unprocessable("INVALID_AUDIO_BASE64", "audio_base64 must be a string")
    encoded = value.strip()
    if encoded.startswith("data:") and "," in encoded:
        encoded = encoded.split(",", 1)[1]
    if not encoded:
        return b""
    try:
        raw = base64.b64decode(encoded, validate=True)
    except (binascii.Error, ValueError) as exc:
        raise _unprocessable("INVALID_AUDIO_BASE64", "audio_base64 is not valid base64") from exc
    if len(raw) > max_bytes:
        raise HTTPException(
            status_code=413,
            detail={"code": "AUDIO_TOO_LARGE", "max_bytes": max_bytes},
        )
    return raw


async def _read_turn_request(request: Request) -> tuple[dict[str, Any], bytes, str | None]:
    """Accept JSON *or* multipart/form-data on the same endpoint.

    JSON body fields:
      mode, character, correction_level, recent_vocab, tts_speed,
      text (simulated transcript for manual tests), audio_base64,
      expected_seconds

    Multipart fields: the same scalar fields plus an optional `audio` file.
    """
    settings = get_settings()
    content_type = request.headers.get("content-type", "").lower()
    data: dict[str, Any] = {}
    audio_bytes = b""
    text: str | None = None

    if content_type.startswith("multipart/form-data") or content_type.startswith(
        "application/x-www-form-urlencoded"
    ):
        form = await request.form()
        try:
            upload = form.get("audio") or form.get("file")
            if upload is not None and hasattr(upload, "read"):
                audio_bytes = await upload.read(settings.MAX_AUDIO_BYTES + 1)
                if len(audio_bytes) > settings.MAX_AUDIO_BYTES:
                    raise HTTPException(
                        status_code=413,
                        detail={
                            "code": "AUDIO_TOO_LARGE",
                            "max_bytes": settings.MAX_AUDIO_BYTES,
                        },
                    )

            for key in ("mode", "character", "correction_level", "recent_vocab", "tts_speed", "expected_seconds"):
                value = form.get(key)
                if value is not None and not hasattr(value, "read"):
                    data[key] = value

            text_value = form.get("text")
            if text_value is not None and not hasattr(text_value, "read"):
                text = str(text_value)

            if not audio_bytes:
                audio_b64 = form.get("audio_base64")
                if audio_b64 is not None and not hasattr(audio_b64, "read"):
                    audio_bytes = _decode_audio_base64(str(audio_b64), settings.MAX_AUDIO_BYTES)
        finally:
            await form.close()
    else:
        try:
            body = await request.json()
        except Exception as exc:
            raise _unprocessable("INVALID_JSON", "Request body must be valid JSON") from exc
        if not isinstance(body, dict):
            raise _unprocessable("INVALID_JSON", "JSON body must be an object")
        data = body

        raw_text = body.get("text")
        text = str(raw_text) if raw_text is not None else None
        audio_bytes = _decode_audio_base64(body.get("audio_base64"), settings.MAX_AUDIO_BYTES)

    return data, audio_bytes, text


@router.post("/turn", openapi_extra=_CALL_TURN_OPENAPI)
async def call_turn(
    request: Request,
    current_user: AuthUser = Depends(get_current_user),
) -> dict:
    """One Push-to-Talk turn.

    1. Validate the request and check quota before doing any AI work.
    2. Run the ephemeral voice pipeline (STT -> LLM -> TTS in RAM).
    3. Return reply + mock audio as base64 or a `tts_hint` for real TTS.

    Nothing from the turn is persisted here. Raw audio exists in RAM only
    and is zeroed right after STT.
    """
    audio_bytes = b""
    try:
        data, audio_bytes, text = await _read_turn_request(request)

        mode = data.get("mode")
        if mode is None or str(mode).strip() == "":
            raise _unprocessable("MISSING_MODE", "`mode` is required (learning|companion)")
        mode = str(mode).strip().lower()
        if mode not in _ALLOWED_MODES:
            raise _unprocessable("INVALID_MODE", "mode must be 'learning' or 'companion'")

        try:
            character = normalize_character(
                str(data.get("character") or "bunny_gentle")
            )
        except ValueError as exc:
            raise _unprocessable(
                "INVALID_CHARACTER",
                "character must be bunny_gentle (Milo) or fox_strict (Rex)",
            ) from exc

        correction_level = str(data.get("correction_level") or "normal").strip().lower()
        if correction_level not in CORRECTION_INTENSITY_PROMPTS:
            raise _unprocessable(
                "INVALID_CORRECTION_LEVEL",
                "correction_level must be gentle, normal or strict",
            )

        recent_vocab = _parse_recent_vocab(data.get("recent_vocab"))
        tts_speed = _parse_speed(data.get("tts_speed"))
        expected_seconds = max(0, _parse_int(data.get("expected_seconds"), 1))

        try:
            result = await run_in_threadpool(
                run_turn,
                user_id=current_user.id,
                mode=mode,
                character=character,
                correction_level=correction_level,
                recent_vocab=recent_vocab,
                tts_speed=tts_speed,
                audio=audio_bytes,
                text=text,
                expected_seconds=expected_seconds,
            )
        except QuotaExceeded as exc:
            raise HTTPException(status_code=429, detail=exc.as_detail()) from exc
        except ValueError as exc:
            raise _unprocessable("INVALID_REQUEST", str(exc)) from exc
        except RuntimeError as exc:
            raise HTTPException(
                status_code=503,
                detail={"code": "SERVICE_UNAVAILABLE", "message": str(exc)},
            ) from exc

        return result.to_response()
    finally:
        # Drop the router's reference; the pipeline already zeroed its buffer.
        audio_bytes = b""


@router.post("/end")
def call_end(
    payload: CallEndRequest,
    current_user: AuthUser = Depends(get_current_user),
) -> dict:
    """Finish a call: commit quota usage and store sanitized metrics only.

    No transcript, raw text, audio URL or audio bytes ever reach the
    repository: `sanitize_metrics` is allow-list based.
    """
    sanitized = sanitize_metrics(
        {
            "user_id": current_user.id,
            "session_type": payload.session_type,
            "duration_seconds": payload.duration_seconds,
            "words_used_count": payload.words_used_count,
            "error_tags": payload.error_tags,
        }
    )

    quota = get_quota_service().commit_usage(
        current_user.id,
        int(sanitized["duration_seconds"]),
    )
    stored = get_repository().insert_learning_metrics(sanitized)
    return {
        "metrics_logged": True,
        "log_id": stored.get("id"),
        "quota": quota,
    }
