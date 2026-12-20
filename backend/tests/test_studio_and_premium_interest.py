from __future__ import annotations

from datetime import datetime

from fastapi.testclient import TestClient

from app.main import app
from app.services.gamification_config import VIETNAM_TZ
from app.services.gamification_service import GamificationService
from app.services.pipeline_registry import get_repository

client = TestClient(app)


def _auth(user_id: str) -> dict[str, str]:
    return {"Authorization": f"Bearer mock:{user_id}"}


def test_ai_call_complete_xp_enforces_duration_turns_and_daily_cap() -> None:
    svc = GamificationService(get_repository())
    uid = "ai-xp-user"
    now = datetime(2026, 12, 19, 15, 0, tzinfo=VIETNAM_TZ)

    # Too short (<30s or <2 turns) -> 0 XP
    short = svc.sync_events(
        uid,
        [
            {
                "event_id": "call_short_1",
                "activity_type": "ai_call_complete",
                "occurred_at": now.isoformat(),
                "metadata": {"duration_seconds": 12, "user_turns": 2},
            },
            {
                "event_id": "call_short_2",
                "activity_type": "ai_call_complete",
                "occurred_at": now.isoformat(),
                "metadata": {"duration_seconds": 45, "user_turns": 1},
            },
        ],
        now=now,
    )
    assert short["xp_awarded_total"] == 0
    assert all(r["cap_reason"] == "ai_call_too_short" for r in short["results"])

    # 3 valid calls in one day -> first 2 award +15 XP each (30 XP total), 3rd capped at 0 XP
    valid = svc.sync_events(
        uid,
        [
            {
                "event_id": "call_ok_1",
                "activity_type": "ai_call_complete",
                "occurred_at": now.isoformat(),
                "metadata": {"duration_seconds": 45, "user_turns": 3},
            },
            {
                "event_id": "call_ok_2",
                "activity_type": "ai_call_complete",
                "occurred_at": now.isoformat(),
                "metadata": {"duration_seconds": 60, "user_turns": 4},
            },
            {
                "event_id": "call_ok_3",
                "activity_type": "ai_call_complete",
                "occurred_at": now.isoformat(),
                "metadata": {"duration_seconds": 50, "user_turns": 3},
            },
        ],
        now=now,
    )
    assert valid["xp_awarded_total"] == 30
    assert valid["results"][0]["xp_awarded"] == 15
    assert valid["results"][1]["xp_awarded"] == 15
    assert valid["results"][2]["xp_awarded"] == 0
    assert valid["results"][2]["cap_reason"] == "activity_daily_cap"
    # Counts toward Streak (>= 10 XP)
    assert valid["streak_info"]["current_streak"] == 1


def test_premium_interest_endpoint_is_idempotent() -> None:
    unauth = client.post("/v1/beta/premium-interest", json={"source": "profile_preview"})
    assert unauth.status_code == 401

    first = client.post(
        "/v1/beta/premium-interest",
        headers=_auth("beta-p1"),
        json={"source": "profile_preview"},
    )
    assert first.status_code == 200
    assert first.json()["recorded"] is True
    assert first.json()["already_recorded"] is False

    second = client.post(
        "/v1/beta/premium-interest",
        headers=_auth("beta-p1"),
        json={"source": "profile_preview"},
    )
    assert second.status_code == 200
    assert second.json()["recorded"] is True
    assert second.json()["already_recorded"] is True
