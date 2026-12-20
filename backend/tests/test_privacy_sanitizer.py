from __future__ import annotations

import copy

import pytest

from app.services.privacy_sanitizer import (
    FORBIDDEN_FIELDS,
    assert_no_transcript_stored,
    find_forbidden_fields,
    sanitize_metrics,
)


def test_sanitize_strips_all_sensitive_fields():
    payload = {
        "user_id": "u1",
        "session_type": "call_learning",
        "duration_seconds": 240,
        "words_used_count": 18,
        "error_tags": ["missing_final_s"],
        # Everything below MUST be dropped:
        "transcript": "hello I am hungry",
        "raw_text": "hello I am hungry",
        "audio_url": "https://example.invalid/rec.wav",
        "audio_bytes": b"RIFF....",
        "user_message": "my private story",
        "reply_en": "Nice to meet you!",
        "reply_vi": "Rất vui được gặp bạn!",
        "conversation": [{"role": "user", "content": "..."}],
    }
    original = copy.deepcopy(payload)

    clean = sanitize_metrics(payload)

    assert set(clean) == {
        "user_id",
        "session_type",
        "duration_seconds",
        "words_used_count",
        "error_tags",
    }
    assert clean["error_tags"] == ["missing_final_s"]
    assert not (set(clean) & FORBIDDEN_FIELDS)
    assert find_forbidden_fields(payload) == {
        "transcript",
        "raw_text",
        "audio_url",
        "audio_bytes",
        "user_message",
        "reply_en",
        "reply_vi",
        "conversation",
    }
    # Input must not be mutated.
    assert payload == original


def test_companion_mode_forces_empty_error_tags():
    payload = {
        "user_id": "u1",
        "session_type": "call_companion",
        "duration_seconds": 120,
        "words_used_count": 40,
        "error_tags": ["wrong_past_tense", "missing_final_s"],
        "transcript": "a private conversation",
        "audio_bytes": b"abc",
    }
    clean = sanitize_metrics(payload)
    assert clean["error_tags"] == []
    assert "transcript" not in clean
    assert "audio_bytes" not in clean


def test_rejects_non_academic_error_tags():
    payload = {
        "user_id": "u1",
        "session_type": "call_learning",
        "error_tags": [
            "I said a personal secret",
            "",
            "wrong_past_tense",
            "UPPER_Case_OK",
            123,
        ],
    }
    clean = sanitize_metrics(payload)
    assert clean["error_tags"] == ["wrong_past_tense", "upper_case_ok"]


def test_unknown_session_type_rejected():
    with pytest.raises(ValueError):
        sanitize_metrics({"session_type": "mystery", "error_tags": []})
    with pytest.raises(ValueError):
        sanitize_metrics({"session_type": None})


def test_vocab_session_sanitized():
    clean = sanitize_metrics(
        {
            "user_id": "u1",
            "session_type": "vocab",
            "duration_seconds": "45",  # coerced
            "words_used_count": -3,  # clamped to 0
            "error_tags": ["missing_final_s"],
            "raw_text": "should disappear",
        }
    )
    assert clean["duration_seconds"] == 45
    assert clean["words_used_count"] == 0
    assert "raw_text" not in clean


def test_assert_no_transcript_stored_accepts_clean_records_only():
    clean_record = {
        "user_id": "u1",
        "session_type": "call_learning",
        "duration_seconds": 60,
        "words_used_count": 10,
        "error_tags": ["missing_final_s"],
    }
    assert assert_no_transcript_stored([clean_record]) is True
