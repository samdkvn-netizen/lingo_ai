from __future__ import annotations

from datetime import datetime, timezone

import pytest

from app.services.contest_service import ContestService, compute_weekend_window
from app.services.gamification_service import GamificationError


def test_weekend_window_strictly_locked_mon_to_fri_utc7() -> None:
    # Wednesday 2026-12-16 10:00 UTC+7 = 03:00 UTC -> LOCKED
    wed_utc = datetime(2026, 12, 16, 3, 0, tzinfo=timezone.utc)
    win = compute_weekend_window(wed_utc)
    assert win["is_open"] is False
    assert win["seconds_until_open"] > 0
    assert win["seconds_until_close"] == 0

    # Saturday 2026-12-19 00:05 UTC+7 = Friday 17:05 UTC -> OPEN
    sat_utc = datetime(2026, 12, 18, 17, 5, tzinfo=timezone.utc)
    win_sat = compute_weekend_window(sat_utc)
    assert win_sat["is_open"] is True
    assert win_sat["seconds_until_open"] == 0
    assert win_sat["seconds_until_close"] > 0


def test_contest_submit_blocked_on_weekday() -> None:
    svc = ContestService()
    tue_utc = datetime(2026, 12, 15, 5, 0, tzinfo=timezone.utc)
    with pytest.raises(GamificationError) as exc:
        svc.submit_attempt(
            "u1",
            display_name="An",
            cefr_tier="A1",
            mode="sprint",
            score=18,
            total_questions=20,
            duration_ms=65000,
            now_utc=tue_utc,
        )
    assert exc.value.code == "CONTEST_CLOSED"
    assert exc.value.status_code == 403


def test_sprint_max_3_attempts_and_accuracy_speed_ranking() -> None:
    svc = ContestService()
    sat_utc = datetime(2026, 12, 19, 3, 0, tzinfo=timezone.utc)

    # User A: 18/20 in 80s; User B: 18/20 in 55s (faster -> Rank 1)
    r1 = svc.submit_attempt(
        "user-a",
        display_name="Minh",
        cefr_tier="A1",
        mode="sprint",
        score=18,
        total_questions=20,
        duration_ms=80000,
        attempt_id="att-1",
        now_utc=sat_utc,
    )
    assert r1["rank"] == 1

    # Idempotent replay does NOT consume extra attempt
    r1_dup = svc.submit_attempt(
        "user-a",
        display_name="Minh",
        cefr_tier="A1",
        mode="sprint",
        score=18,
        total_questions=20,
        duration_ms=80000,
        attempt_id="att-1",
        now_utc=sat_utc,
    )
    assert r1_dup["sprint_attempts_used"] == 1

    r2 = svc.submit_attempt(
        "user-b",
        display_name="Lan",
        cefr_tier="A1",
        mode="sprint",
        score=18,
        total_questions=20,
        duration_ms=55000,
        attempt_id="att-b1",
        now_utc=sat_utc,
    )
    assert r2["rank"] == 1

    # A2 tier is isolated from A1 leaderboard
    svc.submit_attempt(
        "user-c",
        display_name="Huy A2",
        cefr_tier="A2",
        mode="sprint",
        score=20,
        total_questions=20,
        duration_ms=40000,
        now_utc=sat_utc,
    )
    status_a1 = svc.get_status("user-a", cefr_tier="A1", now_utc=sat_utc)
    assert len(status_a1["sprint_leaderboard"]) == 2
    assert status_a1["sprint_leaderboard"][0]["user_id"] == "user-b"

    # Exhaust 3 sprint attempts for user-a
    svc.submit_attempt(
        "user-a",
        display_name="Minh",
        cefr_tier="A1",
        mode="sprint",
        score=19,
        total_questions=20,
        duration_ms=70000,
        attempt_id="att-2",
        now_utc=sat_utc,
    )
    svc.submit_attempt(
        "user-a",
        display_name="Minh",
        cefr_tier="A1",
        mode="sprint",
        score=20,
        total_questions=20,
        duration_ms=60000,
        attempt_id="att-3",
        now_utc=sat_utc,
    )
    with pytest.raises(GamificationError) as exc:
        svc.submit_attempt(
            "user-a",
            display_name="Minh",
            cefr_tier="A1",
            mode="sprint",
            score=20,
            total_questions=20,
            duration_ms=50000,
            attempt_id="att-4",
            now_utc=sat_utc,
        )
    assert exc.value.code == "MAX_ATTEMPTS_REACHED"
    assert exc.value.status_code == 429
