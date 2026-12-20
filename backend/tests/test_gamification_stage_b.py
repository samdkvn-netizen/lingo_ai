from __future__ import annotations

from datetime import date, datetime, timedelta, timezone

from fastapi.testclient import TestClient

from app.config import get_settings
from app.main import create_app
from app.services.gamification_config import VIETNAM_TZ
from app.services.pipeline_registry import (
    get_gamification_service,
    get_leaderboard_service,
    get_repository,
    get_settlement_service,
    reset_registry,
)


def _auth(user_id: str) -> dict[str, str]:
    return {"Authorization": f"Bearer mock:{user_id}"}


def test_sync_anti_cheat_ignores_client_xp_blocks_duplicates_caps_and_future_ts(monkeypatch):
    monkeypatch.setenv("ENV", "dev")
    monkeypatch.setenv("AUTH_MODE", "mock")
    get_settings.cache_clear()
    reset_registry()

    client = TestClient(create_app())
    now = datetime.now(timezone.utc)
    future_ts = (now + timedelta(hours=2)).isoformat()

    # 1. Spoofed xp_delta=99999 must be ignored; future timestamp must be rejected.
    resp = client.post(
        "/v1/gamification/events/sync",
        headers=_auth("u_anticheat"),
        json={
            "events": [
                {
                    "event_id": "ev_1",
                    "activity_type": "matching_pairs",
                    "xp_delta": 99999,
                    "gems": 99999,
                    "occurred_at": now.isoformat(),
                },
                {
                    "event_id": "ev_1",  # duplicate in same batch
                    "activity_type": "matching_pairs",
                    "occurred_at": now.isoformat(),
                },
                {
                    "event_id": "ev_future",
                    "activity_type": "lesson_complete",
                    "occurred_at": future_ts,
                },
            ]
        },
    )
    assert resp.status_code == 200
    body = resp.json()
    assert body["results"][0]["status"] == "accepted"
    assert body["results"][0]["xp_awarded"] == 10  # server authoritative, NOT 99999
    assert body["results"][1]["status"] == "duplicate"
    assert body["results"][1]["xp_awarded"] == 0
    assert body["results"][2]["status"] == "rejected"
    assert body["results"][2]["reason"] == "FUTURE_TIMESTAMP"
    assert body["profile"]["total_xp"] == 10

    # 2. Enforce Matching Pairs cap (3 rounds/day) and 120 XP/day total cap.
    more_events = [
        {"event_id": f"mp_{i}", "activity_type": "matching_pairs", "occurred_at": now.isoformat()}
        for i in range(2, 6)  # 2, 3 accepted; 4, 5 capped
    ]
    more_events += [
        {"event_id": f"sb_{i}", "activity_type": "sentence_builder", "occurred_at": now.isoformat()}
        for i in range(1, 7)  # 5 rounds * 12 = 60 XP
    ]
    more_events += [
        {"event_id": f"tb_{i}", "activity_type": "to_be_practice", "occurred_at": now.isoformat()}
        for i in range(1, 4)  # 2 lessons * 15 = 30 XP -> reaches 120 XP/day total cap
    ]
    more_events.append(
        {"event_id": "ws_over_cap", "activity_type": "word_scramble", "occurred_at": now.isoformat()}
    )

    resp2 = client.post(
        "/v1/gamification/events/sync",
        headers=_auth("u_anticheat"),
        json={"events": more_events},
    )
    assert resp2.status_code == 200
    assert resp2.json()["profile"]["total_xp"] == 120


def test_leaderboard_utc7_boundaries_privacy_pagination_and_no_fake_users(monkeypatch):
    monkeypatch.setenv("ENV", "dev")
    monkeypatch.setenv("AUTH_MODE", "mock")
    get_settings.cache_clear()
    reset_registry()

    client = TestClient(create_app())
    g_svc = get_gamification_service()
    lb_svc = get_leaderboard_service()

    # Empty leaderboard must return 0 entries (ZERO fake/bot users).
    empty = client.get("/v1/gamification/leaderboard?scope=weekly", headers=_auth("u_viewer"))
    assert empty.status_code == 200
    assert empty.json()["total"] == 0
    assert empty.json()["entries"] == []

    # Set up 3 real users: u1 (A1, opt-in), u2 (A1, opt-in), u3 (A1, opt-out).
    g_svc.update_privacy("u1", nickname="Lan", cefr_group="A1", leaderboard_opt_in=True)
    g_svc.update_privacy("u2", nickname="Minh", cefr_group="A1", leaderboard_opt_in=True)
    g_svc.update_privacy("u3", nickname="HiddenUser", cefr_group="A1", leaderboard_opt_in=False)

    # Monday 2026-12-14 08:00 UTC+7 vs Sunday 2026-12-13 23:55 UTC+7 (previous week!)
    prev_sunday_vn = datetime(2026, 12, 13, 23, 55, tzinfo=VIETNAM_TZ)
    this_monday_vn = datetime(2026, 12, 14, 8, 0, tzinfo=VIETNAM_TZ)

    # u1: 15 XP in previous week (excluded from this week) + 15 XP this Monday
    g_svc.sync_events(
        "u1",
        [
            {"event_id": "u1_prev", "activity_type": "to_be_practice", "occurred_at": prev_sunday_vn.isoformat()},
            {"event_id": "u1_mon", "activity_type": "to_be_practice", "occurred_at": this_monday_vn.isoformat()},
        ],
        now=this_monday_vn,
    )
    # u2: 27 XP this Monday -> should rank #1 ahead of u1 (15 XP)
    g_svc.sync_events(
        "u2",
        [
            {"event_id": "u2_mon_1", "activity_type": "to_be_practice", "occurred_at": this_monday_vn.isoformat()},
            {"event_id": "u2_mon_2", "activity_type": "sentence_builder", "occurred_at": this_monday_vn.isoformat()},
        ],
        now=this_monday_vn,
    )
    # u3 (opted out): 30 XP this Monday -> MUST NOT appear on leaderboard
    g_svc.sync_events(
        "u3",
        [
            {"event_id": "u3_mon_1", "activity_type": "to_be_practice", "occurred_at": this_monday_vn.isoformat()},
            {"event_id": "u3_mon_2", "activity_type": "to_be_practice", "occurred_at": this_monday_vn.isoformat()},
        ],
        now=this_monday_vn,
    )

    board = lb_svc.get_leaderboard(scope="weekly", cefr_group="A1", page=1, page_size=1, now=this_monday_vn)
    assert board["total"] == 2  # u3 excluded
    assert board["fallback_to_global"] is False
    assert len(board["entries"]) == 1  # page_size=1
    top = board["entries"][0]
    assert set(top.keys()) == {"rank", "nickname", "avatar_frame", "level", "xp"}
    assert top["rank"] == 1
    assert top["nickname"] == "Minh"
    assert top["xp"] == 27
    assert "email" not in top
    assert "user_id" not in top

    # Page 2 returns Lan with 15 XP (previous Sunday's 15 XP was NOT counted in this week).
    page2 = lb_svc.get_leaderboard(scope="weekly", cefr_group="A1", page=2, page_size=1, now=this_monday_vn)
    assert page2["entries"][0]["rank"] == 2
    assert page2["entries"][0]["nickname"] == "Lan"
    assert page2["entries"][0]["xp"] == 15

    # Requesting A2 (empty) falls back cleanly to global board and marks `fallback_to_global=True`.
    a2_board = lb_svc.get_leaderboard(scope="weekly", cefr_group="A2", now=this_monday_vn)
    assert a2_board["fallback_to_global"] is True
    assert a2_board["effective_cefr_group"] == "ALL"
    assert a2_board["total"] == 2


def test_weekly_and_season_settlement_idempotent_and_admin_protected(monkeypatch):
    monkeypatch.setenv("ENV", "dev")
    monkeypatch.setenv("AUTH_MODE", "mock")
    monkeypatch.setenv("ADMIN_API_KEY", "super-secret-admin-key")
    get_settings.cache_clear()
    reset_registry()

    client = TestClient(create_app())
    g_svc = get_gamification_service()
    s_svc = get_settlement_service()

    # Regular user WITHOUT admin key -> 401; wrong key -> 403.
    r_no_key = client.post("/v1/admin/settlement/weekly", headers=_auth("regular_user"))
    assert r_no_key.status_code == 401
    r_bad_key = client.post(
        "/v1/admin/settlement/weekly",
        headers={**_auth("regular_user"), "X-Admin-Key": "wrong-key"},
    )
    assert r_bad_key.status_code == 403

    # Seed eligible user `u_elig`: 3 distinct days in week 2026-12-14..2026-12-20, >= 100 XP.
    d1 = datetime(2026, 12, 14, 9, 0, tzinfo=VIETNAM_TZ)
    d2 = datetime(2026, 12, 15, 9, 0, tzinfo=VIETNAM_TZ)
    d3 = datetime(2026, 12, 16, 9, 0, tzinfo=VIETNAM_TZ)
    g_svc.sync_events(
        "u_elig",
        [
            {"event_id": "e_d1_1", "activity_type": "to_be_practice", "occurred_at": d1.isoformat()},
            {"event_id": "e_d1_2", "activity_type": "to_be_practice", "occurred_at": d1.isoformat()},
            {"event_id": "e_d1_3", "activity_type": "sentence_builder", "occurred_at": d1.isoformat()},
            {"event_id": "e_d2_1", "activity_type": "to_be_practice", "occurred_at": d2.isoformat()},
            {"event_id": "e_d2_2", "activity_type": "to_be_practice", "occurred_at": d2.isoformat()},
            {"event_id": "e_d3_1", "activity_type": "to_be_practice", "occurred_at": d3.isoformat()},
            {"event_id": "e_d3_2", "activity_type": "to_be_practice", "occurred_at": d3.isoformat()},
        ],
        now=d3,
    )
    # Seed ineligible user `u_short`: only 2 days (even with >= 100 XP) -> must NOT get weekly reward.
    g_svc.sync_events(
        "u_short",
        [
            {"event_id": "s_d1_1", "activity_type": "to_be_practice", "occurred_at": d1.isoformat()},
            {"event_id": "s_d1_2", "activity_type": "to_be_practice", "occurred_at": d1.isoformat()},
            {"event_id": "s_d1_3", "activity_type": "sentence_builder", "occurred_at": d1.isoformat()},
            {"event_id": "s_d1_4", "activity_type": "sentence_builder", "occurred_at": d1.isoformat()},
            {"event_id": "s_d2_1", "activity_type": "to_be_practice", "occurred_at": d2.isoformat()},
            {"event_id": "s_d2_2", "activity_type": "to_be_practice", "occurred_at": d2.isoformat()},
            {"event_id": "s_d2_3", "activity_type": "sentence_builder", "occurred_at": d2.isoformat()},
            {"event_id": "s_d2_4", "activity_type": "sentence_builder", "occurred_at": d2.isoformat()},
        ],
        now=d3,
    )

    gems_before_weekly = g_svc.get_profile("u_elig")["total_gems"]
    xp_before_season = g_svc.get_profile("u_elig")["total_xp"]
    level_before_season = g_svc.get_profile("u_elig")["level_info"]["level"]

    # Admin runs Weekly Settlement (1st time -> grants 300 Gem to rank #1 `u_elig`).
    w1 = client.post(
        "/v1/admin/settlement/weekly",
        headers={"X-Admin-Key": "super-secret-admin-key"},
        json={"week_start_date": "2026-12-14"},
    )
    assert w1.status_code == 200
    assert w1.json()["eligible_count"] == 1
    assert w1.json()["payouts_granted"] == 1
    assert g_svc.get_profile("u_elig")["total_gems"] == gems_before_weekly + 300

    # Admin runs Weekly Settlement (2nd time -> idempotent, 0 duplicate payouts!).
    w2 = s_svc.settle_weekly(week_start_date=date(2026, 12, 14), now=d3)
    assert w2["payouts_granted"] == 0
    assert w2["already_settled_skipped"] == 1
    assert g_svc.get_profile("u_elig")["total_gems"] == gems_before_weekly + 300

    # Admin runs 4-week Season Settlement -> writes history, grants Gems + real avatar_frame,
    # NEVER resets total_xp, level, gems, or achievements!
    s1 = client.post(
        "/v1/admin/settlement/season",
        headers={"X-Admin-Key": "super-secret-admin-key"},
        json={
            "season_id": "2026_S01",
            "name": "Mùa Đông 2026",
            "start_date": "2026-11-23",
            "end_date": "2026-12-20",
        },
    )
    assert s1.status_code == 200
    assert s1.json()["payouts_granted"] == 2

    prof_after = g_svc.get_profile("u_elig")
    assert prof_after["total_xp"] == xp_before_season
    assert prof_after["level_info"]["level"] == level_before_season
    assert prof_after["total_gems"] > gems_before_weekly + 300

    # Running Season Settlement a 2nd time does NOT double-pay!
    gems_after_s1 = prof_after["total_gems"]
    s2 = client.post(
        "/v1/admin/settlement/season",
        headers={"X-Admin-Key": "super-secret-admin-key"},
        json={
            "season_id": "2026_S01",
            "start_date": "2026-11-23",
            "end_date": "2026-12-20",
        },
    )
    assert s2.status_code == 200
    assert s2.json()["payouts_granted"] == 0
    assert g_svc.get_profile("u_elig")["total_gems"] == gems_after_s1

    # Season history endpoint returns the settled season for the learner.
    hist = client.get("/v1/gamification/seasons/history", headers=_auth("u_elig"))
    assert hist.status_code == 200
    assert len(hist.json()["history"]) == 1
    assert hist.json()["history"][0]["season_id"] == "2026_S01"


def test_shop_and_inventory_atomic_non_negative_and_no_outfits(monkeypatch):
    monkeypatch.setenv("ENV", "dev")
    monkeypatch.setenv("AUTH_MODE", "mock")
    get_settings.cache_clear()
    reset_registry()

    client = TestClient(create_app())
    repo = get_repository()

    # Shop only sells `avatar_frame`, `profile_theme`, and `consumable` (Streak Freeze) — NO outfits!
    shop = client.get("/v1/gamification/shop", headers=_auth("u_shop"))
    assert shop.status_code == 200
    items = shop.json()["items"]
    assert len(items) >= 4
    for item in items:
        assert item["category"] in {"avatar_frame", "profile_theme", "consumable"}
        assert "outfit" not in item["item_id"]

    # Buying with 0 Gems -> 409 INSUFFICIENT_GEMS.
    poor = client.post(
        "/v1/gamification/shop/purchase",
        headers=_auth("u_shop"),
        json={"item_id": "frame_emerald_ring", "event_id": "buy_poor"},
    )
    assert poor.status_code == 409
    assert poor.json()["detail"]["code"] == "INSUFFICIENT_GEMS"

    # Credit 200 Gems via ledger, purchase 150-Gem frame -> 50 Gems remaining.
    repo.insert_gem_transaction(
        {
            "transaction_id": "gem_seed_200",
            "user_id": "u_shop",
            "event_id": "seed_200",
            "transaction_type": "EARN",
            "amount": 200,
            "reference_id": "test",
            "description": "Test seed",
            "created_at": datetime.now(timezone.utc).isoformat(),
        }
    )
    bought = client.post(
        "/v1/gamification/shop/purchase",
        headers=_auth("u_shop"),
        json={"item_id": "frame_emerald_ring", "event_id": "buy_ok_1"},
    )
    assert bought.status_code == 200
    assert bought.json()["remaining_gems"] == 50

    # Duplicate purchase of unique item -> 409 ALREADY_OWNED.
    dup = client.post(
        "/v1/gamification/shop/purchase",
        headers=_auth("u_shop"),
        json={"item_id": "frame_emerald_ring", "event_id": "buy_ok_2"},
    )
    assert dup.status_code == 409
    assert dup.json()["detail"]["code"] == "ALREADY_OWNED"

    # Equip owned item -> reflected in inventory & profile.
    eq = client.post(
        "/v1/gamification/inventory/equip",
        headers=_auth("u_shop"),
        json={"item_id": "frame_emerald_ring"},
    )
    assert eq.status_code == 200
    assert eq.json()["equipped"]["avatar_frame"] == "frame_emerald_ring"
