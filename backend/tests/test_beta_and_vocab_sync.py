from __future__ import annotations

from pathlib import Path

from fastapi.testclient import TestClient

from app.main import app
from app.services.pipeline_registry import get_repository

client = TestClient(app)


def _auth_headers(user_id: str = "beta-tester-1") -> dict[str, str]:
    return {"Authorization": f"Bearer mock:{user_id}"}


def test_verify_invite_valid_default_code() -> None:
    resp = client.post(
        "/v1/beta/verify-invite",
        json={"code": "beta-lingo-2026", "email": "tester@example.com"},
    )
    assert resp.status_code == 200
    body = resp.json()
    assert body["valid"] is True
    assert body["code"] == "BETA-LINGO-2026"
    assert body["remaining_uses"] == 50


def test_verify_invite_rejects_unknown_expired_and_email_mismatch() -> None:
    repo = get_repository()
    repo.seed_beta_invite(
        {
            "code": "VIP-ONLY",
            "allowed_email": "vip@example.com",
            "max_uses": 1,
            "used_count": 0,
            "is_active": True,
            "expires_at": None,
        }
    )
    repo.seed_beta_invite(
        {
            "code": "OLD-CODE",
            "allowed_email": None,
            "max_uses": 5,
            "used_count": 0,
            "is_active": True,
            "expires_at": "2020-01-01T00:00:00Z",
        }
    )

    missing = client.post("/v1/beta/verify-invite", json={"code": "DOES-NOT-EXIST"})
    assert missing.status_code == 404
    assert missing.json()["detail"]["code"] == "INVALID_INVITE_CODE"

    wrong_email = client.post(
        "/v1/beta/verify-invite",
        json={"code": "VIP-ONLY", "email": "stranger@example.com"},
    )
    assert wrong_email.status_code == 403
    assert wrong_email.json()["detail"]["code"] == "INVITE_EMAIL_MISMATCH"

    expired = client.post("/v1/beta/verify-invite", json={"code": "OLD-CODE"})
    assert expired.status_code == 403
    assert expired.json()["detail"]["code"] == "INVITE_EXPIRED"


def test_redeem_invite_is_idempotent_and_enforces_max_uses() -> None:
    repo = get_repository()
    repo.seed_beta_invite(
        {
            "code": "ONE-SEAT",
            "allowed_email": None,
            "max_uses": 1,
            "used_count": 0,
            "is_active": True,
            "expires_at": None,
        }
    )

    first = client.post(
        "/v1/beta/redeem-invite",
        headers=_auth_headers("user-a"),
        json={"code": "one-seat"},
    )
    assert first.status_code == 200
    assert first.json()["redeemed"] is True
    assert first.json()["already_redeemed"] is False

    # Same user redeeming again is idempotent
    repeat = client.post(
        "/v1/beta/redeem-invite",
        headers=_auth_headers("user-a"),
        json={"code": "one-seat"},
    )
    assert repeat.status_code == 200
    assert repeat.json()["already_redeemed"] is True

    # Second user is blocked because max_uses == 1
    second_user = client.post(
        "/v1/beta/redeem-invite",
        headers=_auth_headers("user-b"),
        json={"code": "one-seat"},
    )
    assert second_user.status_code == 403
    assert second_user.json()["detail"]["code"] == "INVITE_EXHAUSTED"


def test_vocab_sync_returns_only_newer_versions_and_respects_only_verified() -> None:
    repo = get_repository()
    repo.seed_vocab_items(
        [
            {
                "id": "w001",
                "language_code": "en",
                "cefr_level": "A1",
                "topic": "greetings",
                "day_index": 1,
                "word": "hello",
                "phonetic_ipa": "/həˈloʊ/",
                "part_of_speech": "interjection",
                "meaning_vi": "xin chào",
                "example_sentence": "Hello, my name is Lan.",
                "example_translation_vi": "Xin chào, tên mình là Lan.",
                "audio_url": "",
                "content_version": 1,
                "is_verified": True,
            },
            {
                "id": "w002",
                "language_code": "en",
                "cefr_level": "A1",
                "topic": "greetings",
                "day_index": 1,
                "word": "goodbye",
                "phonetic_ipa": "/ˌɡʊdˈbaɪ/",
                "part_of_speech": "interjection",
                "meaning_vi": "tạm biệt (đã kiểm duyệt)",
                "example_sentence": "Goodbye, see you tomorrow.",
                "example_translation_vi": "Tạm biệt, hẹn gặp lại ngày mai.",
                "audio_url": "",
                "content_version": 2,
                "is_verified": True,
            },
            {
                "id": "w003",
                "language_code": "en",
                "cefr_level": "A1",
                "topic": "greetings",
                "day_index": 1,
                "word": "morning",
                "phonetic_ipa": "/ˈmɔːr.nɪŋ/",
                "part_of_speech": "noun",
                "meaning_vi": "buổi sáng",
                "example_sentence": "Good morning!",
                "example_translation_vi": "Chào buổi sáng!",
                "audio_url": "",
                "content_version": 2,
                "is_verified": False,
            },
        ]
    )

    # Unauthenticated is rejected
    unauth = client.get("/v1/vocab/sync?since_version=1")
    assert unauth.status_code == 401

    # Sync from version 1 (all words) returns both v2 words
    res_all = client.get("/v1/vocab/sync?since_version=1", headers=_auth_headers())
    assert res_all.status_code == 200
    body = res_all.json()
    assert body["latest_content_version"] == 2
    assert body["has_updates"] is True
    assert body["total_returned"] == 2
    assert {w["id"] for w in body["words"]} == {"w002", "w003"}

    # Sync with only_verified=true excludes unverified w003
    res_verified = client.get(
        "/v1/vocab/sync?since_version=1&only_verified=true",
        headers=_auth_headers(),
    )
    assert res_verified.status_code == 200
    v_body = res_verified.json()
    assert v_body["total_returned"] == 1
    assert v_body["words"][0]["id"] == "w002"

    # Already up-to-date
    res_noop = client.get("/v1/vocab/sync?since_version=2", headers=_auth_headers())
    assert res_noop.status_code == 200
    assert res_noop.json()["has_updates"] is False
    assert res_noop.json()["words"] == []


def test_milestone_1_migration_sql_has_rls_and_streak_schema() -> None:
    migration_path = (
        Path(__file__).resolve().parents[2]
        / "supabase"
        / "migrations"
        / "20261219_beta_gate_and_streak.sql"
    )
    sql = migration_path.read_text(encoding="utf-8")
    assert "CREATE TABLE IF NOT EXISTS public.beta_invites" in sql
    assert "CREATE TABLE IF NOT EXISTS public.beta_invite_redemptions" in sql
    assert "CREATE TABLE IF NOT EXISTS public.streak_daily_logs" in sql
    assert "streak_freeze_count" in sql
    assert "'streak_freeze'" in sql
    assert "'journey_streak_14'" in sql
    assert "'journey_streak_60'" in sql
    assert "'journey_streak_100'" in sql
    assert "ENABLE ROW LEVEL SECURITY" in sql
    assert "REVOKE ALL ON public.beta_invites FROM anon, authenticated" in sql
