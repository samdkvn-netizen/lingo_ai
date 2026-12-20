from __future__ import annotations

"""Privacy Sanitizer - enforce `Vocabulary-Only Memory`.

Hard invariants:
- No transcript, raw text, audio URL or audio bytes are ever persisted.
- `learning_metrics_logs` only receives aggregate counters plus non-personal
  academic `error_tags`.
- Companion Mode always stores `error_tags = []` (DB check constraint).
"""

import re
from typing import Any

ALLOWED_SESSION_TYPES = {"vocab", "call_learning", "call_companion"}
ALLOWED_FIELDS = {"user_id", "session_type", "duration_seconds", "words_used_count"}

# Explicit list used by tests / self-checks. They are stripped because the
# sanitizer is allow-list based, never because we "remember to delete" them.
FORBIDDEN_FIELDS = {
    "transcript",
    "raw_text",
    "audio_url",
    "audio_bytes",
    "user_message",
    "reply_en",
    "reply_vi",
    "conversation",
    "message",
}

_ACADEMIC_TAG = re.compile(r"^[a-z][a-z0-9_]{0,63}$")


def _safe_int(value: Any) -> int:
    try:
        return max(0, int(value or 0))
    except (TypeError, ValueError):
        return 0


def _clean_error_tags(tags: Any) -> list[str]:
    if not isinstance(tags, (list, tuple)):
        return []
    cleaned: list[str] = []
    for tag in tags:
        if isinstance(tag, str):
            normalized = tag.strip().lower()
            if _ACADEMIC_TAG.fullmatch(normalized):
                cleaned.append(normalized)
    return cleaned[:10]


def sanitize_metrics(payload: dict[str, Any]) -> dict[str, Any]:
    """Return a dict safe for insertion into `learning_metrics_logs`.

    Unknown/sensitive keys are dropped silently: a caller sending an extra
    `transcript` must never be able to leak it into storage.
    """
    if not isinstance(payload, dict):
        raise ValueError("INVALID_METRICS_PAYLOAD")

    session_type = payload.get("session_type")
    if session_type not in ALLOWED_SESSION_TYPES:
        raise ValueError(f"UNKNOWN_SESSION_TYPE:{session_type}")

    safe: dict[str, Any] = {
        key: payload[key] for key in ALLOWED_FIELDS if key in payload
    }
    safe["session_type"] = session_type
    safe["duration_seconds"] = _safe_int(payload.get("duration_seconds"))
    safe["words_used_count"] = _safe_int(payload.get("words_used_count"))

    if session_type == "call_companion":
        # DB constraint chk_companion_no_error_tags.
        safe["error_tags"] = []
    else:
        safe["error_tags"] = _clean_error_tags(payload.get("error_tags"))

    # Final guard: allow-list output can never contain a forbidden key.
    for key in safe:
        if key in FORBIDDEN_FIELDS:
            raise ValueError(f"PRIVACY_VIOLATION_FIELD:{key}")
    return safe


def find_forbidden_fields(payload: dict[str, Any]) -> set[str]:
    """Return forbidden keys present in a raw payload (debug/test helper)."""
    return {key for key in payload if key in FORBIDDEN_FIELDS}


def assert_no_transcript_stored(records: list[dict[str, Any]]) -> bool:
    """Raise if any record would leak content; otherwise return True."""
    for record in records:
        sanitized = sanitize_metrics(record)
        if find_forbidden_fields(sanitized):
            raise ValueError("PRIVACY_VIOLATION")
    return True
