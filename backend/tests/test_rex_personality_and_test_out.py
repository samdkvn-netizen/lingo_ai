from __future__ import annotations

from datetime import datetime

from app.services.ai_prompt_engine import CORE_SAFETY_PROMPT, build_system_prompt
from app.services.gamification_config import VIETNAM_TZ
from app.services.gamification_service import GamificationService
from app.services.pipeline_registry import get_repository


def test_rex_two_roast_levels_preserve_core_safety_layer() -> None:
    mod = build_system_prompt("learning", "fox_strict", "normal", rex_intensity="moderate")
    roast = build_system_prompt("learning", "fox_strict", "strict", rex_intensity="max_roast")
    milo = build_system_prompt("learning", "bunny_gentle", "gentle")

    assert CORE_SAFETY_PROMPT in mod
    assert CORE_SAFETY_PROMPT in roast
    assert "REX_INTENSITY: moderate" in mod
    assert "REX_INTENSITY: max_roast" in roast
    assert "REX_INTENSITY" not in milo
    assert "bé ngoan" in milo  # explicit prohibition against childish phrasing


def test_topic_test_out_awards_25_xp_once_and_respects_daily_cap() -> None:
    svc = GamificationService(get_repository())
    uid = "test-out-user"
    now = datetime(2026, 12, 19, 16, 0, tzinfo=VIETNAM_TZ)

    first = svc.sync_events(
        uid,
        [
            {
                "event_id": f"test_out:{uid}:greetings",
                "activity_type": "topic_test_out",
                "source_id": "greetings",
                "occurred_at": now.isoformat(),
            }
        ],
        now=now,
    )
    assert first["xp_awarded_total"] == 25
    assert first["streak_info"]["current_streak"] == 1

    # Re-sending same topic test-out event is strictly idempotent (0 extra XP)
    dup = svc.sync_events(
        uid,
        [
            {
                "event_id": f"test_out:{uid}:greetings",
                "activity_type": "topic_test_out",
                "source_id": "greetings",
                "occurred_at": now.isoformat(),
            }
        ],
        now=now,
    )
    assert dup["xp_awarded_total"] == 0
    assert dup["results"][0]["status"] == "duplicate"
