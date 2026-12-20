from __future__ import annotations

import threading
from datetime import datetime, timedelta, timezone
from typing import Any

from .gamification_service import GamificationError

UTC_PLUS_7 = timezone(timedelta(hours=7))

MAX_SPRINT_ATTEMPTS_PER_WEEKEND = 3
VALID_TIERS = frozenset({"A1", "A2"})
VALID_MODES = frozenset({"sprint", "sudden_death"})


def compute_weekend_window(now_utc: datetime | None = None) -> dict[str, Any]:
    """Determines whether the Weekend Contest is open (Sat 00:00 .. Sun 23:59:59 UTC+7).

    Weekdays (Mon..Fri UTC+7) are strictly locked and return `seconds_until_open`.
    """
    ref_utc = now_utc or datetime.now(timezone.utc)
    if ref_utc.tzinfo is None:
        ref_utc = ref_utc.replace(tzinfo=timezone.utc)
    local = ref_utc.astimezone(UTC_PLUS_7)
    iso_year, iso_week, iso_weekday = local.isocalendar()
    weekend_id = f"{iso_year}-W{iso_week:02d}"

    # iso_weekday: Mon=1 .. Fri=5, Sat=6, Sun=7
    if iso_weekday in (6, 7):
        days_to_monday = 8 - iso_weekday
        next_monday = (local + timedelta(days=days_to_monday)).replace(
            hour=0, minute=0, second=0, microsecond=0
        )
        seconds_until_close = max(0, int((next_monday - local).total_seconds()))
        return {
            "is_open": True,
            "weekend_id": weekend_id,
            "seconds_until_open": 0,
            "seconds_until_close": seconds_until_close,
        }

    days_to_saturday = 6 - iso_weekday
    next_saturday = (local + timedelta(days=days_to_saturday)).replace(
        hour=0, minute=0, second=0, microsecond=0
    )
    seconds_until_open = max(0, int((next_saturday - local).total_seconds()))
    return {
        "is_open": False,
        "weekend_id": weekend_id,
        "seconds_until_open": seconds_until_open,
        "seconds_until_close": 0,
    }


class ContestService:
    """Weekend Contest engine (Weekend Sprint & Sudden Death, A1 / A2 tiers).

    - Strictly open Saturday–Sunday UTC+7; locked Mon–Fri with countdown.
    - Weekend Sprint: max 3 attempts per weekend, ranked by accuracy -> speed.
    - Sudden Death: unlimited survival streak (stop on 1st mistake), ranked by
      highest streak -> speed.
    """

    def __init__(self) -> None:
        self._lock = threading.RLock()
        self._attempts: list[dict[str, Any]] = []
        self._idempotency_results: dict[tuple[str, str], dict[str, Any]] = {}

    def _validate_tier(self, cefr_tier: str) -> str:
        t = (cefr_tier or "A1").strip().upper()
        if t not in VALID_TIERS:
            raise GamificationError("INVALID_CEFR_TIER", "Chỉ hỗ trợ bảng A1 hoặc A2.", 400)
        return t

    def _validate_mode(self, mode: str) -> str:
        m = (mode or "").strip().lower()
        if m not in VALID_MODES:
            raise GamificationError("INVALID_CONTEST_MODE", "Thể thức thi không hợp lệ.", 400)
        return m

    def _build_leaderboard(
        self,
        *,
        weekend_id: str,
        cefr_tier: str,
        mode: str,
        limit: int = 20,
    ) -> list[dict[str, Any]]:
        best_by_user: dict[str, dict[str, Any]] = {}
        for row in self._attempts:
            if (
                row["weekend_id"] != weekend_id
                or row["cefr_tier"] != cefr_tier
                or row["mode"] != mode
            ):
                continue
            uid = row["user_id"]
            cur = best_by_user.get(uid)
            if cur is None or self._is_better(row, cur, mode=mode):
                best_by_user[uid] = row

        ranked = sorted(
            best_by_user.values(),
            key=lambda r: (
                -float(r["accuracy_pct"]) if mode == "sprint" else -int(r["score"]),
                -int(r["score"]),
                int(r["duration_ms"]),
            ),
        )
        out: list[dict[str, Any]] = []
        for idx, r in enumerate(ranked[:limit], start=1):
            out.append(
                {
                    "rank": idx,
                    "user_id": r["user_id"],
                    "display_name": r["display_name"],
                    "score": r["score"],
                    "total_questions": r["total_questions"],
                    "accuracy_pct": r["accuracy_pct"],
                    "duration_ms": r["duration_ms"],
                }
            )
        return out

    @staticmethod
    def _is_better(candidate: dict[str, Any], current: dict[str, Any], *, mode: str) -> bool:
        if mode == "sprint":
            c_key = (float(candidate["accuracy_pct"]), int(candidate["score"]), -int(candidate["duration_ms"]))
            cur_key = (float(current["accuracy_pct"]), int(current["score"]), -int(current["duration_ms"]))
            return c_key > cur_key
        c_key = (int(candidate["score"]), -int(candidate["duration_ms"]))
        cur_key = (int(current["score"]), -int(current["duration_ms"]))
        return c_key > cur_key

    def get_status(
        self,
        user_id: str,
        *,
        cefr_tier: str = "A1",
        now_utc: datetime | None = None,
    ) -> dict[str, Any]:
        tier = self._validate_tier(cefr_tier)
        window = compute_weekend_window(now_utc)
        wid = window["weekend_id"]

        with self._lock:
            user_sprint = [
                r
                for r in self._attempts
                if r["user_id"] == user_id
                and r["weekend_id"] == wid
                and r["mode"] == "sprint"
            ]
            user_sd = [
                r
                for r in self._attempts
                if r["user_id"] == user_id
                and r["weekend_id"] == wid
                and r["mode"] == "sudden_death"
            ]
            sprint_lb = self._build_leaderboard(weekend_id=wid, cefr_tier=tier, mode="sprint")
            sd_lb = self._build_leaderboard(weekend_id=wid, cefr_tier=tier, mode="sudden_death")

            best_sprint = (
                max(
                    user_sprint,
                    key=lambda r: (float(r["accuracy_pct"]), int(r["score"]), -int(r["duration_ms"])),
                )
                if user_sprint
                else None
            )
            best_sd = (
                max(user_sd, key=lambda r: (int(r["score"]), -int(r["duration_ms"])))
                if user_sd
                else None
            )

            return {
                **window,
                "cefr_tier": tier,
                "sprint_attempts_used": len(user_sprint),
                "sprint_attempts_max": MAX_SPRINT_ATTEMPTS_PER_WEEKEND,
                "best_sprint": best_sprint,
                "best_sudden_death": best_sd,
                "sprint_leaderboard": sprint_lb,
                "sudden_death_leaderboard": sd_lb,
            }

    def submit_attempt(
        self,
        user_id: str,
        *,
        display_name: str,
        cefr_tier: str,
        mode: str,
        score: int,
        total_questions: int,
        duration_ms: int,
        attempt_id: str | None = None,
        now_utc: datetime | None = None,
    ) -> dict[str, Any]:
        tier = self._validate_tier(cefr_tier)
        norm_mode = self._validate_mode(mode)
        window = compute_weekend_window(now_utc)
        if not window["is_open"]:
            raise GamificationError(
                "CONTEST_CLOSED",
                "Cuộc thi Cuối tuần chỉ mở vào Thứ 7 và Chủ Nhật (UTC+7).",
                403,
            )

        wid = window["weekend_id"]
        safe_total = max(1, int(total_questions))
        safe_score = max(0, min(int(score), safe_total if norm_mode == "sprint" else 1000))
        safe_duration = max(0, int(duration_ms))
        accuracy_pct = round(min(100.0, (safe_score / safe_total) * 100.0), 2)

        with self._lock:
            if attempt_id:
                cached = self._idempotency_results.get((user_id, attempt_id))
                if cached is not None:
                    return cached

            if norm_mode == "sprint":
                used = sum(
                    1
                    for r in self._attempts
                    if r["user_id"] == user_id
                    and r["weekend_id"] == wid
                    and r["mode"] == "sprint"
                )
                if used >= MAX_SPRINT_ATTEMPTS_PER_WEEKEND:
                    raise GamificationError(
                        "MAX_ATTEMPTS_REACHED",
                        "Bạn đã dùng hết 3 lượt Đấu Trường Tốc Độ cuối tuần này.",
                        429,
                    )

            entry = {
                "user_id": user_id,
                "display_name": (display_name or "Học viên").strip()[:40],
                "weekend_id": wid,
                "cefr_tier": tier,
                "mode": norm_mode,
                "score": safe_score,
                "total_questions": safe_total,
                "accuracy_pct": accuracy_pct,
                "duration_ms": safe_duration,
            }
            self._attempts.append(entry)

            lb = self._build_leaderboard(weekend_id=wid, cefr_tier=tier, mode=norm_mode, limit=100)
            my_rank = next((item["rank"] for item in lb if item["user_id"] == user_id), len(lb))
            sprint_used = sum(
                1
                for r in self._attempts
                if r["user_id"] == user_id
                and r["weekend_id"] == wid
                and r["mode"] == "sprint"
            )
            result = {
                "weekend_id": wid,
                "cefr_tier": tier,
                "mode": norm_mode,
                "score": safe_score,
                "total_questions": safe_total,
                "accuracy_pct": accuracy_pct,
                "duration_ms": safe_duration,
                "rank": my_rank,
                "sprint_attempts_used": sprint_used,
                "sprint_attempts_max": MAX_SPRINT_ATTEMPTS_PER_WEEKEND,
            }
            if attempt_id:
                self._idempotency_results[(user_id, attempt_id)] = result
            return result
