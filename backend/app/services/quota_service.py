from __future__ import annotations

import threading
from datetime import date, datetime, timezone
from typing import Any

from ..config import get_settings
from ..repositories.base import BackendRepository


def _today() -> date:
    return datetime.now(timezone.utc).date()


def _parse_date(value: Any) -> date | None:
    if isinstance(value, date):
        return value
    if isinstance(value, str):
        try:
            return date.fromisoformat(value[:10])
        except ValueError:
            return None
    return None


class QuotaExceeded(Exception):
    """Raised before an AI call when the plan has no quota left."""

    code = "QUOTA_EXCEEDED"

    def __init__(self, reason: str, message: str = "") -> None:
        super().__init__(reason)
        self.reason = reason
        self.message = message or reason

    def as_detail(self) -> dict[str, str]:
        return {"code": self.code, "reason": self.reason, "message": self.message}


class QuotaService:
    """Daily/monthly quota with automatic day reset.

    Free plan (MVP Closed Beta):
      - at most `FREE_DAILY_CALL_MAX_COUNT` calls per day
      - at most `FREE_DAILY_CALL_SECONDS` seconds per day

    The repository decides where counters live (memory for dev/tests,
    `subscriptions_and_quota` for Supabase production).
    """

    def __init__(self, repository: BackendRepository) -> None:
        self.repository = repository
        # Re-entrant: commit_usage() calls status() while holding the lock.
        self._lock = threading.RLock()

    # -- internal --------------------------------------------------------
    def _ensure(self, user_id: str) -> dict[str, Any]:
        record = self.repository.get_quota(user_id)
        today = _today()
        last_reset = _parse_date(record.get("last_reset_date"))
        changed = False

        if last_reset is None:
            last_reset = today
            record["last_reset_date"] = today.isoformat()
            changed = True

        if last_reset < today:
            record["daily_call_seconds_used"] = 0
            record["daily_call_count"] = 0
            changed = True

        if last_reset.year != today.year or last_reset.month != today.month:
            record["monthly_call_seconds_used"] = 0
            changed = True

        if changed:
            record["last_reset_date"] = today.isoformat()
            self.repository.upsert_quota(user_id, record)
        return record

    @staticmethod
    def _int(value: Any) -> int:
        try:
            return max(0, int(value or 0))
        except (TypeError, ValueError):
            return 0

    # -- public API ------------------------------------------------------
    def status(self, user_id: str) -> dict[str, Any]:
        with self._lock:
            record = self._ensure(user_id)
            settings = get_settings()
            plan = str(record.get("plan_tier", "free"))
            used_seconds = self._int(record.get("daily_call_seconds_used"))
            used_calls = self._int(record.get("daily_call_count"))

            if plan == "premium":
                return {
                    "plan": "premium",
                    "daily_limit_seconds": None,
                    "daily_limit_calls": None,
                    "used_seconds": used_seconds,
                    "used_calls": used_calls,
                    "remaining_seconds": None,
                    "remaining_calls": None,
                    "last_reset_date": record.get("last_reset_date"),
                }

            return {
                "plan": "free",
                "daily_limit_seconds": settings.FREE_DAILY_CALL_SECONDS,
                "daily_limit_calls": settings.FREE_DAILY_CALL_MAX_COUNT,
                "used_seconds": used_seconds,
                "used_calls": used_calls,
                "remaining_seconds": max(0, settings.FREE_DAILY_CALL_SECONDS - used_seconds),
                "remaining_calls": max(0, settings.FREE_DAILY_CALL_MAX_COUNT - used_calls),
                "last_reset_date": record.get("last_reset_date"),
            }

    def check_can_start(self, user_id: str, requested_seconds: int = 1) -> None:
        """Raise `QuotaExceeded` when the free plan has no quota left."""
        with self._lock:
            record = self._ensure(user_id)
            if str(record.get("plan_tier", "free")) == "premium":
                return

            settings = get_settings()
            used_seconds = self._int(record.get("daily_call_seconds_used"))
            used_calls = self._int(record.get("daily_call_count"))
            requested = max(0, int(requested_seconds or 0))

            if used_calls >= settings.FREE_DAILY_CALL_MAX_COUNT:
                raise QuotaExceeded(
                    "DAILY_CALL_LIMIT",
                    "Bạn đã dùng hết số lượt gọi miễn phí hôm nay.",
                )
            if used_seconds >= settings.FREE_DAILY_CALL_SECONDS:
                raise QuotaExceeded(
                    "DAILY_SECONDS_LIMIT",
                    "Bạn đã dùng hết số giây gọi miễn phí hôm nay.",
                )
            if used_seconds + requested > settings.FREE_DAILY_CALL_SECONDS:
                raise QuotaExceeded(
                    "DAILY_SECONDS_LIMIT",
                    "Không đủ số giây miễn phí còn lại cho lượt gọi này.",
                )

    def commit_usage(
        self,
        user_id: str,
        seconds_used: int,
        *,
        count_call: bool = True,
    ) -> dict[str, Any]:
        """Record the final duration (and one call) when a call ends."""
        with self._lock:
            record = self._ensure(user_id)
            seconds = max(0, int(seconds_used or 0))
            record["daily_call_seconds_used"] = (
                self._int(record.get("daily_call_seconds_used")) + seconds
            )
            if count_call:
                record["daily_call_count"] = self._int(record.get("daily_call_count")) + 1
            record["monthly_call_seconds_used"] = (
                self._int(record.get("monthly_call_seconds_used")) + seconds
            )
            self.repository.upsert_quota(user_id, record)
            return self.status(user_id)

    def set_plan(self, user_id: str, plan_tier: str) -> None:
        if plan_tier not in {"free", "premium"}:
            raise ValueError(f"UNKNOWN_PLAN_TIER:{plan_tier}")
        with self._lock:
            record = self._ensure(user_id)
            record["plan_tier"] = plan_tier
            self.repository.upsert_quota(user_id, record)
