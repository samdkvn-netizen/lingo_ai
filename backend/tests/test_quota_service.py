from __future__ import annotations

from datetime import datetime, timedelta, timezone

import pytest

from app.repositories.in_memory import InMemoryBackendRepository
from app.services.quota_service import QuotaExceeded, QuotaService


def make_service() -> tuple[QuotaService, InMemoryBackendRepository]:
    repo = InMemoryBackendRepository()
    return QuotaService(repo), repo


def test_free_quota_initial_status():
    service, _ = make_service()
    status = service.status("u1")
    assert status["plan"] == "free"
    assert status["daily_limit_seconds"] == 600
    assert status["daily_limit_calls"] == 3
    assert status["remaining_seconds"] == 600
    assert status["remaining_calls"] == 3
    assert status["used_seconds"] == 0
    assert status["used_calls"] == 0


def test_daily_reset_when_date_rolls():
    service, repo = make_service()
    service.commit_usage("u1", 120)
    service.commit_usage("u1", 60)
    service.commit_usage("u1", 60)
    assert service.status("u1")["remaining_calls"] == 0

    # Simulate a record created yesterday (exhausted quota).
    record = repo.get_quota("u1")
    record.update(
        {
            "last_reset_date": (
                datetime.now(timezone.utc).date() - timedelta(days=1)
            ).isoformat(),
            "daily_call_seconds_used": 240,
            "daily_call_count": 3,
        }
    )
    repo.upsert_quota("u1", record)

    status = service.status("u1")
    assert status["used_seconds"] == 0
    assert status["used_calls"] == 0
    assert status["remaining_seconds"] == 600
    assert status["remaining_calls"] == 3
    # Reset must be persisted back to the repository.
    persisted = repo.get_quota("u1")
    assert persisted["daily_call_count"] == 0
    assert persisted["daily_call_seconds_used"] == 0


def test_block_after_max_calls():
    service, _ = make_service()
    service.commit_usage("u1", 10)
    service.commit_usage("u1", 10)
    service.commit_usage("u1", 10)

    with pytest.raises(QuotaExceeded) as raised:
        service.check_can_start("u1")
    assert raised.value.code == "QUOTA_EXCEEDED"
    assert raised.value.reason == "DAILY_CALL_LIMIT"
    assert raised.value.as_detail()["code"] == "QUOTA_EXCEEDED"


def test_block_when_seconds_exhausted():
    service, repo = make_service()
    record = repo.get_quota("u1")
    record["daily_call_seconds_used"] = 599
    repo.upsert_quota("u1", record)

    with pytest.raises(QuotaExceeded) as raised:
        service.check_can_start("u1", requested_seconds=2)
    assert raised.value.code == "QUOTA_EXCEEDED"
    assert raised.value.reason == "DAILY_SECONDS_LIMIT"


def test_block_when_used_seconds_already_at_limit():
    service, repo = make_service()
    record = repo.get_quota("u1")
    record["daily_call_seconds_used"] = 600
    repo.upsert_quota("u1", record)

    with pytest.raises(QuotaExceeded):
        service.check_can_start("u1", requested_seconds=1)


def test_premium_is_unlimited():
    service, _ = make_service()
    service.set_plan("u1", "premium")
    service.commit_usage("u1", 600)
    service.commit_usage("u1", 600)
    service.check_can_start("u1", requested_seconds=600)  # must not raise

    status = service.status("u1")
    assert status["plan"] == "premium"
    assert status["remaining_seconds"] is None
    assert status["remaining_calls"] is None


def test_commit_usage_accumulates():
    service, _ = make_service()
    service.commit_usage("u1", 90)
    status = service.commit_usage("u1", 30)
    assert status["used_seconds"] == 120
    assert status["used_calls"] == 2
    assert status["remaining_seconds"] == 480
    assert status["remaining_calls"] == 1


def test_monthly_counter_resets_on_new_month():
    service, repo = make_service()
    service.commit_usage("u1", 30)
    record = repo.get_quota("u1")
    # Same day, but previous month -> only monthly counter resets.
    today = datetime.now(timezone.utc).date()
    previous_month = (today.replace(day=1) - timedelta(days=1)).isoformat()
    record["last_reset_date"] = previous_month
    repo.upsert_quota("u1", record)

    status = service.status("u1")
    assert status["used_seconds"] == 0
    assert repo.get_quota("u1")["monthly_call_seconds_used"] == 0


def test_unknown_plan_rejected():
    service, _ = make_service()
    with pytest.raises(ValueError):
        service.set_plan("u1", "gold")
