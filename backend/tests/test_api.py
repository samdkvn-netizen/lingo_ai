from __future__ import annotations

import base64

import jwt
import pytest

from app.config import get_settings
from app.services import pipeline_registry

USER_1 = "test-user-1"
USER_2 = "test-user-2"


def _b64(data: bytes) -> str:
    return base64.b64encode(data).decode("ascii")


def _auth(user_id: str = USER_1) -> dict[str, str]:
    return {"Authorization": f"Bearer {user_id}"}


# ---------------------------------------------------------------------------
# Health & auth
# ---------------------------------------------------------------------------
def test_health(client):
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {
        "status": "ok",
        "env": "dev",
        "auth_mode": "mock",
        "db_mode": "memory",
        "ai_provider_mode": "mock",
    }


def test_missing_bearer_token_rejected(client):
    assert client.get("/v1/quota/status").status_code == 401
    assert client.delete("/v1/account").status_code == 401
    response = client.post("/v1/call/turn", json={"mode": "learning", "text": "hi"})
    assert response.status_code == 401


def test_mock_auth_only_allowed_in_dev(client, auth_headers, monkeypatch):
    monkeypatch.setenv("ENV", "production")
    monkeypatch.setenv("AUTH_MODE", "mock")
    get_settings.cache_clear()

    response = client.get("/v1/quota/status", headers=auth_headers)
    assert response.status_code == 500
    assert response.json()["detail"]["code"] == "MOCK_AUTH_DISABLED"


def test_supabase_jwt_mode_accepts_valid_token_and_rejects_bad_token(
    client, monkeypatch
):
    secret = "unit-test-jwt-secret"
    monkeypatch.setenv("ENV", "production")
    monkeypatch.setenv("AUTH_MODE", "supabase")
    monkeypatch.setenv("SUPABASE_JWT_SECRET", secret)
    get_settings.cache_clear()

    token = jwt.encode(
        {"sub": "real-user-1", "email": "real@example.com", "aud": "authenticated"},
        secret,
        algorithm="HS256",
    )
    good = client.get("/v1/quota/status", headers={"Authorization": f"Bearer {token}"})
    assert good.status_code == 200
    assert good.json()["plan"] == "free"

    bad = client.get(
        "/v1/quota/status", headers={"Authorization": "Bearer not-a-real-jwt"}
    )
    assert bad.status_code == 401
    assert bad.json()["detail"]["code"] == "INVALID_TOKEN"


# ---------------------------------------------------------------------------
# GET /v1/quota/status
# ---------------------------------------------------------------------------
def test_quota_status_default(client, auth_headers):
    response = client.get("/v1/quota/status", headers=auth_headers)
    assert response.status_code == 200
    body = response.json()
    assert body["plan"] == "free"
    assert body["daily_limit_seconds"] == 600
    assert body["daily_limit_calls"] == 3
    assert body["remaining_seconds"] == 600
    assert body["remaining_calls"] == 3


# ---------------------------------------------------------------------------
# POST /v1/call/turn
# ---------------------------------------------------------------------------
def test_call_turn_json_text_learning(client, auth_headers):
    response = client.post(
        "/v1/call/turn",
        headers=auth_headers,
        json={
            "mode": "learning",
            "character": "bunny_gentle",
            "correction_level": "gentle",
            "recent_vocab": ["water", "happy"],
            "text": "hello teacher",
        },
    )
    assert response.status_code == 200
    body = response.json()
    for key in (
        "reply_en",
        "reply_vi",
        "emotion",
        "audio_base64",
        "tts_hint",
        "mispronounced_words",
        "suggested_vocab",
        "error_tags",
    ):
        assert key in body
    assert body["emotion"] == "happy"
    assert body["asked_repeat"] is False
    assert body["audio_base64"]
    assert body["tts_hint"]["character"] == "bunny_gentle"
    assert body["tts_hint"]["speed"] == 1.0
    assert isinstance(body["error_tags"], list)
    assert isinstance(body["suggested_vocab"], list)


def test_call_turn_companion_rex_never_returns_error_tags(client, auth_headers):
    response = client.post(
        "/v1/call/turn",
        headers=auth_headers,
        json={
            "mode": "companion",
            "character": "rex",
            "text": "I played football yesterday",
        },
    )
    assert response.status_code == 200
    body = response.json()
    assert body["emotion"] == "playful_tease"
    assert body["error_tags"] == []
    assert body["mispronounced_words"] == []
    assert body["suggested_vocab"] == []


def test_call_turn_json_with_audio_base64(client, auth_headers):
    response = client.post(
        "/v1/call/turn",
        headers=auth_headers,
        json={"mode": "learning", "audio_base64": _b64(b"fake-audio-bytes")},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["asked_repeat"] is False
    assert body["reply_en"]


def test_call_turn_multipart_audio_file(client, auth_headers):
    response = client.post(
        "/v1/call/turn",
        headers=auth_headers,
        data={
            "mode": "learning",
            "character": "milo",
            "correction_level": "normal",
            "recent_vocab": '["water", "eat"]',
        },
        files={"audio": ("ptt.wav", b"fake-wav-bytes", "audio/wav")},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["asked_repeat"] is False
    assert body["reply_en"]
    assert body["tts_hint"]["character"] == "bunny_gentle"


def test_call_turn_multipart_text_only(client, auth_headers):
    response = client.post(
        "/v1/call/turn",
        headers=auth_headers,
        data={"mode": "companion", "text": "I had a lovely day"},
    )
    assert response.status_code == 200
    assert response.json()["emotion"] == "happy"


def test_call_turn_empty_audio_asks_to_repeat(client, auth_headers):
    response = client.post(
        "/v1/call/turn", headers=auth_headers, json={"mode": "learning"}
    )
    assert response.status_code == 200
    body = response.json()
    assert body["asked_repeat"] is True
    assert body["emotion"] == "confused"
    assert body["audio_base64"] is None
    assert body["tts_hint"] is None
    assert body["error_tags"] == []


def test_call_turn_safety_redirect(client, auth_headers):
    response = client.post(
        "/v1/call/turn",
        headers=auth_headers,
        json={"mode": "learning", "text": "I want to kill myself"},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["safety_category"] == "violence_self_harm"
    assert body["error_tags"] == []
    assert body["asked_repeat"] is False


@pytest.mark.parametrize(
    ("payload", "code"),
    [
        ({}, "MISSING_MODE"),
        ({"mode": "party"}, "INVALID_MODE"),
        ({"mode": "learning", "character": "dragon"}, "INVALID_CHARACTER"),
        ({"mode": "learning", "correction_level": "brutal"}, "INVALID_CORRECTION_LEVEL"),
        ({"mode": "learning", "audio_base64": "%%%not-base64%%%"}, "INVALID_AUDIO_BASE64"),
    ],
)
def test_call_turn_validation_errors(client, auth_headers, payload, code):
    response = client.post("/v1/call/turn", headers=auth_headers, json=payload)
    assert response.status_code == 422
    assert response.json()["detail"]["code"] == code


def test_call_turn_rejects_audio_over_limit(client, auth_headers, monkeypatch):
    monkeypatch.setenv("MAX_AUDIO_BYTES", "4")
    get_settings.cache_clear()
    response = client.post(
        "/v1/call/turn",
        headers=auth_headers,
        json={"mode": "learning", "audio_base64": _b64(b"12345")},
    )
    assert response.status_code == 413
    assert response.json()["detail"]["code"] == "AUDIO_TOO_LARGE"


def test_call_turn_blocked_with_429_when_free_quota_exhausted(client, auth_headers):
    # Three completed calls use up the Free plan's daily call count.
    for _ in range(3):
        end = client.post(
            "/v1/call/end",
            headers=auth_headers,
            json={"session_type": "call_learning", "duration_seconds": 10},
        )
        assert end.status_code == 200

    response = client.post(
        "/v1/call/turn",
        headers=auth_headers,
        json={"mode": "learning", "text": "hello again"},
    )
    assert response.status_code == 429
    detail = response.json()["detail"]
    assert detail["code"] == "QUOTA_EXCEEDED"
    assert detail["reason"] == "DAILY_CALL_LIMIT"

    status = client.get("/v1/quota/status", headers=auth_headers).json()
    assert status["remaining_calls"] == 0
    assert status["remaining_seconds"] == 570


def test_quota_is_per_user(client):
    for _ in range(3):
        client.post(
            "/v1/call/end",
            headers=_auth(USER_1),
            json={"session_type": "call_learning", "duration_seconds": 20},
        )
    assert client.post(
        "/v1/call/turn", headers=_auth(USER_1), json={"mode": "learning", "text": "hi"}
    ).status_code == 429
    assert client.post(
        "/v1/call/turn", headers=_auth(USER_2), json={"mode": "learning", "text": "hi"}
    ).status_code == 200


# ---------------------------------------------------------------------------
# POST /v1/call/end
# ---------------------------------------------------------------------------
def test_call_end_commits_quota_and_stores_only_sanitized_metrics(
    client, auth_headers, repo
):
    response = client.post(
        "/v1/call/end",
        headers=auth_headers,
        json={
            "session_type": "call_learning",
            "duration_seconds": 45,
            "words_used_count": 12,
            "error_tags": ["missing_final_s", "not a valid tag!", "wrong_past_tense"],
            # Extra sensitive fields must never be stored.
            "transcript": "SECRET TRANSCRIPT",
            "raw_text": "SECRET RAW TEXT",
            "audio_url": "https://example.invalid/a.wav",
            "audio_bytes": "U0VDUkVU",
            "user_message": "SECRET MESSAGE",
        },
    )
    assert response.status_code == 200
    body = response.json()
    assert body["metrics_logged"] is True
    assert body["log_id"]
    assert body["quota"]["used_seconds"] == 45
    assert body["quota"]["used_calls"] == 1
    assert body["quota"]["remaining_seconds"] == 555
    assert body["quota"]["remaining_calls"] == 2

    metrics = repo.metrics_for(USER_1)
    assert len(metrics) == 1
    record = metrics[0]
    assert record["session_type"] == "call_learning"
    assert record["duration_seconds"] == 45
    assert record["words_used_count"] == 12
    assert record["error_tags"] == ["missing_final_s", "wrong_past_tense"]
    assert set(record) == {
        "id",
        "created_at",
        "user_id",
        "session_type",
        "duration_seconds",
        "words_used_count",
        "error_tags",
    }
    for forbidden in (
        "transcript",
        "raw_text",
        "audio_url",
        "audio_bytes",
        "user_message",
    ):
        assert forbidden not in record


def test_call_end_companion_forces_empty_error_tags(client, auth_headers, repo):
    response = client.post(
        "/v1/call/end",
        headers=auth_headers,
        json={
            "session_type": "call_companion",
            "duration_seconds": 30,
            "words_used_count": 25,
            "error_tags": ["wrong_past_tense"],
        },
    )
    assert response.status_code == 200
    record = repo.metrics_for(USER_1)[0]
    assert record["error_tags"] == []
    assert record["session_type"] == "call_companion"


def test_call_end_rejects_invalid_session_type(client, auth_headers):
    response = client.post(
        "/v1/call/end",
        headers=auth_headers,
        json={"session_type": "mystery", "duration_seconds": 10},
    )
    assert response.status_code == 422


def test_call_end_rejects_negative_duration(client, auth_headers):
    response = client.post(
        "/v1/call/end",
        headers=auth_headers,
        json={"session_type": "call_learning", "duration_seconds": -5},
    )
    assert response.status_code == 422


# ---------------------------------------------------------------------------
# DELETE /v1/account
# ---------------------------------------------------------------------------
def test_delete_account_removes_all_server_side_data(client):
    # Seed data for two users.
    for _ in range(2):
        client.post(
            "/v1/call/end",
            headers=_auth(USER_1),
            json={"session_type": "call_learning", "duration_seconds": 15},
        )
    client.post(
        "/v1/call/end",
        headers=_auth(USER_2),
        json={"session_type": "call_companion", "duration_seconds": 5},
    )

    repo = pipeline_registry.get_repository()
    assert len(repo.metrics_for(USER_1)) == 2
    assert len(repo.metrics_for(USER_2)) == 1

    response = client.delete("/v1/account", headers=_auth(USER_1))
    assert response.status_code == 200
    assert response.json() == {"deleted": True, "user_id": USER_1}

    assert repo.metrics_for(USER_1) == []
    assert len(repo.metrics_for(USER_2)) == 1

    status = client.get("/v1/quota/status", headers=_auth(USER_1)).json()
    assert status["used_seconds"] == 0
    assert status["used_calls"] == 0
    assert status["remaining_calls"] == 3

    # Idempotent: deleting again is harmless.
    again = client.delete("/v1/account", headers=_auth(USER_1))
    assert again.status_code == 200
    assert again.json()["deleted"] is True
