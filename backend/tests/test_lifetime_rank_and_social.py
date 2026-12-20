from __future__ import annotations

from datetime import datetime, timedelta

from fastapi.testclient import TestClient

from app.main import app
from app.services.gamification_config import VIETNAM_TZ, compute_lifetime_rank
from app.services.pipeline_registry import get_gamification_service, get_social_service

client = TestClient(app)


def _auth(uid: str) -> dict[str, str]:
    return {"Authorization": f"Bearer mock:{uid}"}


def test_lifetime_rank_all_8_tiers_and_ignores_frozen_days() -> None:
    expected = [
        (0, "khoi_hanh", "Khởi Hành"),
        (6, "khoi_hanh", "Khởi Hành"),
        (7, "dong", "Đồng"),
        (30, "bac", "Bạc"),
        (90, "vang", "Vàng"),
        (180, "bach_kim", "Bạch Kim"),
        (365, "kim_cuong", "Kim Cương"),
        (730, "cao_thu", "Cao Thủ"),
        (1000, "huyen_thoai", "Huyền Thoại"),
    ]
    for days, code, name_vi in expected:
        info = compute_lifetime_rank(days)
        assert info["code"] == code
        assert info["name_vi"] == name_vi

    # Verify real completed days count (frozen days do NOT count)
    svc = get_gamification_service()
    uid = "rank-user-1"
    mon = datetime(2026, 12, 14, 10, 0, tzinfo=VIETNAM_TZ)
    svc.sync_events(
        uid,
        [{"event_id": "r_mon", "activity_type": "lesson_complete", "occurred_at": mon.isoformat()}],
        now=mon,
    )
    prof = svc.get_profile(uid, now=mon)
    assert prof["streak_info"]["total_completed_days"] == 1
    assert prof["streak_info"]["lifetime_rank"]["code"] == "khoi_hanh"


def test_social_friend_code_cheer_rate_limit_and_buddy_streak() -> None:
    # Alice & Bob get 6-char friend codes
    ov_a = client.get("/v1/social/overview", headers=_auth("alice")).json()
    ov_b = client.get("/v1/social/overview", headers=_auth("bob")).json()
    assert len(ov_a["friend_code"]) == 6
    assert len(ov_b["friend_code"]) == 6

    # Cannot add self
    self_add = client.post(
        "/v1/social/friends/add",
        headers=_auth("alice"),
        json={"code": ov_a["friend_code"]},
    )
    assert self_add.status_code == 400
    assert self_add.json()["detail"]["code"] == "SELF_FRIEND_NOT_ALLOWED"

    # Alice adds Bob -> real friendship established
    add_ok = client.post(
        "/v1/social/friends/add",
        headers=_auth("alice"),
        json={"code": ov_b["friend_code"]},
    )
    assert add_ok.status_code == 200
    assert add_ok.json()["added"] is True

    # Alice sends 1-tap cheer -> allowed once/day, 2nd blocked with 429
    c1 = client.post(
        "/v1/social/cheer",
        headers=_auth("alice"),
        json={"recipient_id": "bob", "preset_code": "cheer_awesome"},
    )
    assert c1.status_code == 200
    c2 = client.post(
        "/v1/social/cheer",
        headers=_auth("alice"),
        json={"recipient_id": "bob", "preset_code": "nudge_rex"},
    )
    assert c2.status_code == 429
    assert c2.json()["detail"]["code"] == "CHEER_DAILY_LIMIT"

    # Start Buddy Streak between Alice & Bob
    b_start = client.post(
        "/v1/social/buddy-streak/start",
        headers=_auth("alice"),
        json={"friend_id": "bob"},
    )
    assert b_start.status_code == 200

    # Both study 7 consecutive days -> claim +50 Gem idempotently
    gam = get_gamification_service()
    base_day = datetime(2026, 12, 13, 10, 0, tzinfo=VIETNAM_TZ)
    for d in range(7):
        day_dt = base_day + timedelta(days=d)
        for u in ("alice", "bob"):
            gam.sync_events(
                u,
                [
                    {
                        "event_id": f"bs_{u}_{d}",
                        "activity_type": "lesson_complete",
                        "occurred_at": day_dt.isoformat(),
                    }
                ],
                now=day_dt,
            )

    social = get_social_service()
    day7 = base_day + timedelta(days=6)
    claim1 = social.claim_buddy_streak_7d("alice", "bob", now=day7)
    assert claim1["gems_awarded"] == 50
    assert claim1["already_claimed"] is False

    claim2 = social.claim_buddy_streak_7d("alice", "bob", now=day7)
    assert claim2["gems_awarded"] == 0
    assert claim2["already_claimed"] is True
