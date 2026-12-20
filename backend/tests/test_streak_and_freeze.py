from __future__ import annotations

from datetime import datetime, timedelta, timezone

from app.services.gamification_config import ACHIEVEMENT_DEFINITIONS, VIETNAM_TZ
from app.services.gamification_service import GamificationError, GamificationService
from app.services.pipeline_registry import get_repository


def _grant_gems(user_id: str, amount: int, event_id: str) -> None:
    repo = get_repository()
    repo.insert_gem_transaction(
        {
            "transaction_id": f"gem_{event_id}",
            "user_id": user_id,
            "event_id": event_id,
            "transaction_type": "EARN",
            "amount": amount,
            "reference_id": "test_seed",
            "description": "Test seed gems",
            "created_at": datetime.now(timezone.utc).isoformat(),
        }
    )


def test_22_achievements_include_14_60_100_streak_milestones() -> None:
    assert len(ACHIEVEMENT_DEFINITIONS) == 22
    ids = {a.achievement_id for a in ACHIEVEMENT_DEFINITIONS}
    assert {"journey_streak_3", "journey_streak_7", "journey_streak_14", "journey_streak_30", "journey_streak_60", "journey_streak_100"} <= ids


def test_streak_requires_10_xp_and_enforces_48h_offline_window() -> None:
    svc = GamificationService(get_repository())
    uid = "streak-user-1"
    day1 = datetime(2026, 12, 14, 10, 0, tzinfo=VIETNAM_TZ)  # Monday
    day2 = datetime(2026, 12, 15, 10, 0, tzinfo=VIETNAM_TZ)  # Tuesday

    # 8 XP (< 10 XP) on Day 1 does NOT count as a streak day
    r1 = svc.sync_events(
        uid,
        [{"event_id": "e1", "activity_type": "word_scramble", "occurred_at": day1.isoformat()}],
        now=day1,
    )
    assert r1["streak_info"]["current_streak"] == 0
    assert r1["streak_info"]["today_xp"] == 8
    assert r1["streak_info"]["completed_today"] is False

    # Adding 2 more XP reaches 10 XP -> streak becomes 1
    r2 = svc.sync_events(
        uid,
        [{"event_id": "e2", "activity_type": "first_try_correct", "occurred_at": day1.isoformat()}],
        now=day1,
    )
    assert r2["streak_info"]["current_streak"] == 1
    assert r2["streak_info"]["completed_today"] is True

    # Offline event from yesterday (24h ago <= 48h) synced on Day 2 is accepted on Day 2
    r3 = svc.sync_events(
        uid,
        [{"event_id": "e3", "activity_type": "lesson_complete", "occurred_at": day2.isoformat()}],
        now=day2 + timedelta(hours=6),
    )
    assert r3["streak_info"]["current_streak"] == 2

    # Backdated event from 5 days ago (> 48h) is clamped to server_now (cannot fake earlier days)
    five_days_ago = day2 - timedelta(days=5)
    r4 = svc.sync_events(
        uid,
        [{"event_id": "e4", "activity_type": "lesson_complete", "occurred_at": five_days_ago.isoformat()}],
        now=day2 + timedelta(hours=7),
    )
    assert r4["streak_info"]["current_streak"] == 2  # Still 2, NOT 3!
    assert len(r4["streak_info"]["week_days"]) == 7
    assert [d["label_vi"] for d in r4["streak_info"]["week_days"]] == [
        "T2", "T3", "T4", "T5", "T6", "T7", "CN"
    ]


def test_streak_freeze_purchase_cap_and_auto_consume_two_missed_days() -> None:
    svc = GamificationService(get_repository())
    uid = "freeze-user-1"
    _grant_gems(uid, 350, "seed_350")

    # Buy 2 Streak Freeze cards (100 Gem each)
    b1 = svc.purchase_item(uid, item_id="streak_freeze", event_id="buy_frz_1")
    assert b1["streak_freeze_count"] == 1
    assert b1["remaining_gems"] == 250

    b2 = svc.purchase_item(uid, item_id="streak_freeze", event_id="buy_frz_2")
    assert b2["streak_freeze_count"] == 2
    assert b2["remaining_gems"] == 150

    # 3rd card is blocked by max stack = 2
    try:
        svc.purchase_item(uid, item_id="streak_freeze", event_id="buy_frz_3")
        assert False, "Expected FREEZE_MAX_STACK_REACHED"
    except GamificationError as exc:
        assert exc.code == "FREEZE_MAX_STACK_REACHED"

    # Consumable cannot be equipped
    try:
        svc.equip_item(uid, item_id="streak_freeze")
        assert False, "Expected ITEM_NOT_EQUIPPABLE"
    except GamificationError as exc:
        assert exc.code == "ITEM_NOT_EQUIPPABLE"

    # Study on Monday (Day 1) -> streak = 1
    mon = datetime(2026, 12, 14, 18, 0, tzinfo=VIETNAM_TZ)
    svc.sync_events(
        uid,
        [{"event_id": "mon_1", "activity_type": "lesson_complete", "occurred_at": mon.isoformat()}],
        now=mon,
    )

    # Miss Tuesday & Wednesday (2 consecutive days), return Thursday -> auto-uses 2 freezes!
    thu = datetime(2026, 12, 17, 9, 0, tzinfo=VIETNAM_TZ)
    prof_thu = svc.get_profile(uid, now=thu)
    assert prof_thu["streak_info"]["current_streak"] == 1  # Preserved (frozen days do NOT +1)
    assert prof_thu["streak_info"]["streak_freeze_count"] == 0
    assert prof_thu["streak_info"]["freezes_auto_used"] == 2
    week = {d["label_vi"]: d["status"] for d in prof_thu["streak_info"]["week_days"]}
    assert week["T2"] == "completed"
    assert week["T3"] == "frozen"
    assert week["T4"] == "frozen"
    assert week["T5"] == "pending"

    # Study on Thursday -> streak increments to 2
    r_thu = svc.sync_events(
        uid,
        [{"event_id": "thu_1", "activity_type": "lesson_complete", "occurred_at": thu.isoformat()}],
        now=thu,
    )
    assert r_thu["streak_info"]["current_streak"] == 2
