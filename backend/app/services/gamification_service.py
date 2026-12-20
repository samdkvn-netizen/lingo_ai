from __future__ import annotations

import threading
from datetime import date, datetime, timedelta, timezone
from typing import Any

from ..repositories.base import BackendRepository
from .gamification_config import (
    ACHIEVEMENT_DEFINITIONS,
    AI_CALL_MIN_DURATION_SECONDS,
    AI_CALL_MIN_USER_TURNS,
    ALLOWED_ACTIVITIES,
    ALLOWED_REWARD_CATEGORIES,
    DAILY_AI_CALL_MAX_SESSIONS,
    DAILY_FIRST_TRY_XP_CAP,
    DAILY_MATCHING_PAIRS_MAX_ROUNDS,
    DAILY_SENTENCE_BUILDER_MAX_ROUNDS,
    DAILY_SRS_XP_CAP,
    DAILY_TO_BE_MAX_LESSONS,
    DAILY_TOTAL_XP_CAP,
    DAILY_WORD_SCRAMBLE_MAX_ROUNDS,
    MAX_FUTURE_SKEW_SECONDS,
    MAX_OFFLINE_SYNC_WINDOW_SECONDS,
    SESSION_ACTIVITIES,
    STREAK_DAILY_MIN_XP,
    STREAK_FREEZE_ITEM_ID,
    STREAK_FREEZE_MAX_STACK,
    VIETNAM_TZ,
    XP_BY_ACTIVITY,
    compute_level_info,
    compute_lifetime_rank,
)


def parse_event_timestamp(raw: str | None, *, fallback: datetime) -> datetime:
    if not raw or not str(raw).strip():
        return fallback
    text = str(raw).strip()
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    dt = datetime.fromisoformat(text)
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def vn_day_key(dt: datetime) -> str:
    return dt.astimezone(VIETNAM_TZ).date().isoformat()


class GamificationError(Exception):
    def __init__(self, code: str, message: str, status_code: int = 400) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.status_code = status_code


class GamificationService:
    """Server-authoritative Gamification & Reward Shop service (Stage B).

    Anti-cheat invariants:
    - Client-supplied `xp_delta` / `amount` / `gems` fields are ALWAYS ignored.
    - Every event is validated for `activity_type`, `event_id` idempotency,
      non-future timestamp (<= 5 min skew), and UTC+7 Daily Caps.
    - Gem balance is always derived from `SUM(amount)` in `gem_transactions`.
    """

    def __init__(self, repository: BackendRepository) -> None:
        self.repository = repository
        self._lock = threading.RLock()

    # -- helpers ---------------------------------------------------------
    def _recompute_xp(self, user_id: str) -> int:
        txs = self.repository.list_xp_transactions(user_id)
        return sum(max(0, int(t.get("xp_delta", 0))) for t in txs)

    def _recompute_gems(self, user_id: str) -> int:
        txs = self.repository.list_gem_transactions(user_id)
        return sum(int(t.get("amount", 0)) for t in txs)

    def _equipped_items_map(self, user_id: str) -> dict[str, str | None]:
        catalog = {c["item_id"]: c for c in self.repository.list_reward_catalog()}
        equipped: dict[str, str | None] = {"avatar_frame": None, "profile_theme": None}
        for inv in self.repository.list_user_inventory(user_id):
            if not inv.get("is_equipped"):
                continue
            item = catalog.get(inv["item_id"])
            if item and item.get("category") in equipped:
                equipped[item["category"]] = inv["item_id"]
        return equipped

    @staticmethod
    def _apply_activity_cap(
        activity: str,
        base_xp: int,
        today_count: int,
        today_xp: int,
    ) -> int:
        if activity == "first_try_correct":
            return min(base_xp, max(0, DAILY_FIRST_TRY_XP_CAP - today_xp))
        if activity == "matching_pairs":
            return 0 if today_count >= DAILY_MATCHING_PAIRS_MAX_ROUNDS else base_xp
        if activity == "word_scramble":
            return 0 if today_count >= DAILY_WORD_SCRAMBLE_MAX_ROUNDS else base_xp
        if activity == "sentence_builder":
            return 0 if today_count >= DAILY_SENTENCE_BUILDER_MAX_ROUNDS else base_xp
        if activity == "to_be_practice":
            return 0 if today_count >= DAILY_TO_BE_MAX_LESSONS else base_xp
        if activity == "ai_call_complete":
            return 0 if today_count >= DAILY_AI_CALL_MAX_SESSIONS else base_xp
        if activity == "srs_review":
            return min(base_xp, max(0, DAILY_SRS_XP_CAP - today_xp))
        return base_xp

    def _evaluate_achievements(
        self,
        user_id: str,
        now_iso: str,
    ) -> tuple[list[dict[str, Any]], int]:
        txs = self.repository.list_xp_transactions(user_id)
        sessions = sum(1 for t in txs if t.get("activity_type") in SESSION_ACTIVITIES)
        grammar = sum(
            1 for t in txs if t.get("activity_type") in {"to_be_practice", "grammar_practice"}
        )
        to_be = sum(1 for t in txs if t.get("activity_type") == "to_be_practice")
        sentences = sum(1 for t in txs if t.get("activity_type") == "sentence_builder")
        pron = sum(1 for t in txs if t.get("activity_type") == "pronunciation_listen")
        srs = sum(1 for t in txs if t.get("activity_type") == "srs_review")

        # Compute authoritative UTC+7 streak (days with >= 10 valid XP + frozen days).
        streak_info = self._compute_streak_state(
            user_id,
            now=parse_event_timestamp(now_iso, fallback=datetime.now(timezone.utc)),
        )
        best_streak = max(
            int(streak_info["current_streak"]),
            int(streak_info["longest_streak"]),
        )

        existing = {
            row["achievement_id"]: row
            for row in self.repository.list_user_achievements(user_id)
        }
        newly_unlocked: list[dict[str, Any]] = []
        gems_granted = 0

        for ach in ACHIEVEMENT_DEFINITIONS:
            metric = self._metric_for(
                ach.achievement_id,
                sessions=sessions,
                streak=best_streak,
                grammar=grammar,
                to_be=to_be,
                sentences=sentences,
                pron=pron,
                srs=srs,
            )
            prev = existing.get(ach.achievement_id)
            if prev and prev.get("status") == "unlocked":
                # Never lose an unlocked achievement; never double-grant Gems.
                continue

            if metric >= ach.target:
                reward_event_id = f"ach_reward:{user_id}:{ach.achievement_id}"
                reward_claimed = bool(prev and prev.get("reward_claimed"))
                if ach.gem_reward > 0 and not reward_claimed and not self.repository.gem_event_exists(reward_event_id):
                    self.repository.insert_gem_transaction(
                        {
                            "transaction_id": f"gem_{reward_event_id}",
                            "user_id": user_id,
                            "event_id": reward_event_id,
                            "transaction_type": "ACHIEVEMENT_REWARD",
                            "amount": ach.gem_reward,
                            "reference_id": ach.achievement_id,
                            "description": f"Thưởng danh hiệu: {ach.title_vi}",
                            "created_at": now_iso,
                        }
                    )
                    gems_granted += ach.gem_reward
                    reward_claimed = True
                elif ach.gem_reward == 0:
                    reward_claimed = True

                rec = {
                    "user_id": user_id,
                    "achievement_id": ach.achievement_id,
                    "progress": ach.target,
                    "status": "unlocked",
                    "reward_claimed": reward_claimed,
                    "unlocked_at": now_iso,
                }
                self.repository.upsert_user_achievement(rec)
                newly_unlocked.append(
                    {
                        "achievement_id": ach.achievement_id,
                        "title_vi": ach.title_vi,
                        "gem_reward": ach.gem_reward,
                    }
                )
            elif metric > 0:
                best = max(metric, int((prev or {}).get("progress", 0)))
                self.repository.upsert_user_achievement(
                    {
                        "user_id": user_id,
                        "achievement_id": ach.achievement_id,
                        "progress": min(best, ach.target),
                        "status": "in_progress",
                        "reward_claimed": False,
                        "unlocked_at": None,
                    }
                )

        return newly_unlocked, gems_granted

    def _compute_streak_state(
        self,
        user_id: str,
        *,
        now: datetime | None = None,
        persist_auto_freeze: bool = False,
    ) -> dict[str, Any]:
        """Authoritative UTC+7 Streak & auto-Streak-Freeze calculator.

        Rules:
        - A day is `completed` iff valid XP earned on that UTC+7 day >= 10 XP.
        - Auto-freeze consumes up to `min(streak_freeze_count, 2)` cards across
          1-2 consecutive missed days ONLY when `current_streak > 0`.
        - Frozen days preserve `current_streak` without incrementing (+0).
        - If missed gap exceeds available freeze cards, streak resets to 0
          without burning freeze cards.
        """
        server_now = (now or datetime.now(timezone.utc)).astimezone(VIETNAM_TZ)
        today_vn = server_now.date()
        profile = self.repository.get_gamification_profile(user_id)
        txs = self.repository.list_xp_transactions(user_id)

        xp_by_day: dict[date, int] = {}
        for tx in txs:
            delta = max(0, int(tx.get("xp_delta", 0)))
            if delta <= 0:
                continue
            d = parse_event_timestamp(tx.get("created_at"), fallback=server_now).astimezone(VIETNAM_TZ).date()
            xp_by_day[d] = xp_by_day.get(d, 0) + delta

        completed_days = sorted(d for d, xp in xp_by_day.items() if xp >= STREAK_DAILY_MIN_XP)
        frozen_dates: set[date] = set()
        for raw_d in profile.get("frozen_dates") or []:
            try:
                frozen_dates.add(date.fromisoformat(str(raw_d)))
            except ValueError:
                pass
        freeze_count = max(0, min(STREAK_FREEZE_MAX_STACK, int(profile.get("streak_freeze_count", 0))))
        freezes_used_now = 0
        last_freeze_used = profile.get("last_freeze_used_date")

        current_streak = 0
        longest_streak = int(profile.get("longest_streak", 0))
        prev_day: date | None = None

        for day in completed_days:
            if prev_day is None:
                current_streak = 1
            else:
                gap = (day - prev_day).days - 1
                if gap == 0:
                    current_streak += 1
                elif gap > 0:
                    missing = [prev_day + timedelta(days=offset) for offset in range(1, gap + 1)]
                    uncovered = [d for d in missing if d not in frozen_dates]
                    if not uncovered:
                        current_streak += 1
                    elif current_streak > 0 and len(uncovered) <= freeze_count and len(uncovered) <= STREAK_FREEZE_MAX_STACK:
                        for fd in uncovered:
                            frozen_dates.add(fd)
                            freeze_count -= 1
                            freezes_used_now += 1
                            last_freeze_used = fd.isoformat()
                        current_streak += 1
                    else:
                        current_streak = 1
            longest_streak = max(longest_streak, current_streak)
            prev_day = day

        # Check gap between last completed day and today_vn (up to yesterday).
        if prev_day is not None and prev_day < today_vn:
            gap_to_today = (today_vn - prev_day).days - 1
            if gap_to_today > 0:
                missing = [prev_day + timedelta(days=offset) for offset in range(1, gap_to_today + 1)]
                uncovered = [d for d in missing if d not in frozen_dates]
                if not uncovered:
                    pass  # Already frozen
                elif current_streak > 0 and len(uncovered) <= freeze_count and len(uncovered) <= STREAK_FREEZE_MAX_STACK:
                    for fd in uncovered:
                        frozen_dates.add(fd)
                        freeze_count -= 1
                        freezes_used_now += 1
                        last_freeze_used = fd.isoformat()
                else:
                    current_streak = 0

        if persist_auto_freeze and (
            freezes_used_now > 0
            or profile.get("current_streak") != current_streak
            or profile.get("longest_streak") != longest_streak
        ):
            profile["current_streak"] = current_streak
            profile["longest_streak"] = longest_streak
            profile["last_active_date"] = completed_days[-1].isoformat() if completed_days else None
            profile["streak_freeze_count"] = freeze_count
            profile["last_freeze_used_date"] = last_freeze_used
            profile["frozen_dates"] = sorted(d.isoformat() for d in frozen_dates)
            self.repository.upsert_gamification_profile(profile)

        # Build fixed Mon..Sun (T2..CN) calendar strip for the current UTC+7 week.
        monday = today_vn - timedelta(days=today_vn.weekday())
        day_labels = ("T2", "T3", "T4", "T5", "T6", "T7", "CN")
        week_days: list[dict[str, Any]] = []
        completed_set = set(completed_days)
        for idx in range(7):
            d = monday + timedelta(days=idx)
            xp_d = xp_by_day.get(d, 0)
            if d in completed_set:
                status = "completed"
            elif d in frozen_dates:
                status = "frozen"
            elif d == today_vn:
                status = "pending"
            elif d < today_vn:
                status = "missed"
            else:
                status = "future"
            week_days.append(
                {
                    "date": d.isoformat(),
                    "label_vi": day_labels[idx],
                    "status": status,
                    "xp_earned": xp_d,
                }
            )

        today_xp = xp_by_day.get(today_vn, 0)
        total_completed_days = len(completed_days)
        return {
            "current_streak": current_streak,
            "longest_streak": longest_streak,
            "total_completed_days": total_completed_days,
            "lifetime_rank": compute_lifetime_rank(total_completed_days),
            "last_active_date": completed_days[-1].isoformat() if completed_days else None,
            "streak_freeze_count": freeze_count,
            "streak_freeze_max": STREAK_FREEZE_MAX_STACK,
            "freezes_auto_used": freezes_used_now,
            "last_freeze_used_date": last_freeze_used,
            "today_xp": today_xp,
            "daily_min_xp": STREAK_DAILY_MIN_XP,
            "completed_today": today_xp >= STREAK_DAILY_MIN_XP,
            "week_days": week_days,
        }

    @staticmethod
    def _metric_for(
        achievement_id: str,
        *,
        sessions: int,
        streak: int,
        grammar: int,
        to_be: int,
        sentences: int,
        pron: int,
        srs: int,
    ) -> int:
        if achievement_id in {"journey_first_lesson", "journey_sessions_100"}:
            return sessions
        if achievement_id in {
            "journey_streak_3",
            "journey_streak_7",
            "journey_streak_14",
            "journey_streak_30",
            "journey_streak_60",
            "journey_streak_100",
        }:
            return streak
        if achievement_id == "grammar_10_lessons":
            return grammar
        if achievement_id == "grammar_to_be_done":
            return to_be
        if achievement_id in {"grammar_sentence_50", "grammar_sentence_100"}:
            return sentences
        if achievement_id in {"pron_explore_50", "pron_explore_100", "pron_explore_300"}:
            return pron
        if achievement_id in {"srs_master_50", "srs_master_200", "srs_master_500"}:
            return srs
        return 0

    # -- public API ------------------------------------------------------
    def sync_events(
        self,
        user_id: str,
        events: list[dict[str, Any]],
        *,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        """Server-authoritative idempotent batch sync of offline learning events."""
        server_now = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)

        with self._lock:
            profile = self.repository.get_gamification_profile(user_id)
            results: list[dict[str, Any]] = []
            total_xp_awarded = 0
            total_gems_awarded = 0
            all_newly_unlocked: list[dict[str, Any]] = []

            for raw in events:
                event_id = str(raw.get("event_id") or "").strip()
                activity = str(raw.get("activity_type") or "").strip().lower()
                is_correct = raw.get("is_correct", True)
                if not event_id:
                    results.append(
                        {"event_id": "", "status": "rejected", "reason": "MISSING_EVENT_ID", "xp_awarded": 0}
                    )
                    continue
                if activity not in ALLOWED_ACTIVITIES:
                    results.append(
                        {
                            "event_id": event_id,
                            "status": "rejected",
                            "reason": "UNKNOWN_ACTIVITY_TYPE",
                            "xp_awarded": 0,
                        }
                    )
                    continue

                try:
                    occurred_at = parse_event_timestamp(raw.get("occurred_at"), fallback=server_now)
                except ValueError:
                    results.append(
                        {
                            "event_id": event_id,
                            "status": "rejected",
                            "reason": "INVALID_TIMESTAMP",
                            "xp_awarded": 0,
                        }
                    )
                    continue

                # Anti-cheat: reject timestamps too far in the future.
                if (occurred_at - server_now).total_seconds() > MAX_FUTURE_SKEW_SECONDS:
                    results.append(
                        {
                            "event_id": event_id,
                            "status": "rejected",
                            "reason": "FUTURE_TIMESTAMP",
                            "xp_awarded": 0,
                        }
                    )
                    continue

                # Anti-cheat offline grace window (48h): clamp backdated events older
                # than 48 hours to `server_now` to block clock-backdating streak exploits.
                if (server_now - occurred_at).total_seconds() > MAX_OFFLINE_SYNC_WINDOW_SECONDS:
                    occurred_at = server_now

                if self.repository.xp_event_exists(event_id):
                    results.append(
                        {"event_id": event_id, "status": "duplicate", "xp_awarded": 0}
                    )
                    continue

                # Server computes XP exclusively from XP_BY_ACTIVITY (client xp_delta ignored!).
                xp_awarded = 0
                cap_reason: str | None = None
                day_key = vn_day_key(occurred_at)

                if is_correct is False:
                    xp_awarded = 0
                    cap_reason = "incorrect_answer"
                elif activity == "ai_call_complete" and (
                    int((raw.get("metadata") or {}).get("duration_seconds", 0))
                    < AI_CALL_MIN_DURATION_SECONDS
                    or int((raw.get("metadata") or {}).get("user_turns", 0))
                    < AI_CALL_MIN_USER_TURNS
                ):
                    xp_awarded = 0
                    cap_reason = "ai_call_too_short"
                else:
                    base_xp = XP_BY_ACTIVITY[activity]
                    if base_xp > 0:
                        user_txs = self.repository.list_xp_transactions(user_id)
                        today_txs = [
                            t
                            for t in user_txs
                            if vn_day_key(parse_event_timestamp(t.get("created_at"), fallback=server_now)) == day_key
                        ]
                        today_total_xp = sum(int(t.get("xp_delta", 0)) for t in today_txs)
                        remaining_total = max(0, DAILY_TOTAL_XP_CAP - today_total_xp)
                        if remaining_total <= 0:
                            xp_awarded = 0
                            cap_reason = "daily_total_cap"
                        else:
                            act_today = [
                                t
                                for t in today_txs
                                if t.get("activity_type") == activity and int(t.get("xp_delta", 0)) > 0
                            ]
                            allowed_by_act = self._apply_activity_cap(
                                activity,
                                base_xp,
                                len(act_today),
                                sum(int(t.get("xp_delta", 0)) for t in act_today),
                            )
                            if allowed_by_act <= 0:
                                xp_awarded = 0
                                cap_reason = "activity_daily_cap"
                            else:
                                xp_awarded = min(allowed_by_act, remaining_total)
                                if xp_awarded < allowed_by_act:
                                    cap_reason = "daily_total_cap"

                # Strip any client-supplied xp/gem spoofing keys from stored metadata.
                raw_meta = raw.get("metadata") if isinstance(raw.get("metadata"), dict) else {}
                safe_meta = {
                    k: v
                    for k, v in raw_meta.items()
                    if k not in {"xp_delta", "xp", "gems", "amount", "transcript"}
                }

                self.repository.insert_xp_transaction(
                    {
                        "transaction_id": f"xp_{event_id}",
                        "user_id": user_id,
                        "event_id": event_id,
                        "activity_type": activity,
                        "xp_delta": xp_awarded,
                        "source_id": str(raw.get("source_id") or "") or None,
                        "metadata": safe_meta,
                        "created_at": occurred_at.isoformat(),
                    }
                )
                total_xp_awarded += xp_awarded
                results.append(
                    {
                        "event_id": event_id,
                        "status": "accepted",
                        "xp_awarded": xp_awarded,
                        "cap_reason": cap_reason,
                    }
                )

            streak_info = self._compute_streak_state(
                user_id,
                now=server_now,
                persist_auto_freeze=True,
            )
            newly_unlocked, ach_gems = self._evaluate_achievements(
                user_id, server_now.isoformat()
            )
            all_newly_unlocked.extend(newly_unlocked)
            total_gems_awarded += ach_gems

            total_xp = self._recompute_xp(user_id)
            total_gems = self._recompute_gems(user_id)
            level_info = compute_level_info(total_xp)

            profile = self.repository.get_gamification_profile(user_id)
            profile["total_xp"] = total_xp
            profile["level"] = level_info["level"]
            profile["total_gems"] = total_gems
            profile["current_streak"] = streak_info["current_streak"]
            profile["longest_streak"] = streak_info["longest_streak"]
            profile["last_active_date"] = streak_info["last_active_date"]
            self.repository.upsert_gamification_profile(profile)

            return {
                "results": results,
                "xp_awarded_total": total_xp_awarded,
                "gems_awarded_total": total_gems_awarded,
                "newly_unlocked_achievements": all_newly_unlocked,
                "streak_info": streak_info,
                "profile": self.get_profile(user_id, now=server_now),
            }

    def get_profile(self, user_id: str, *, now: datetime | None = None) -> dict[str, Any]:
        with self._lock:
            streak_info = self._compute_streak_state(
                user_id,
                now=now,
                persist_auto_freeze=True,
            )
            profile = self.repository.get_gamification_profile(user_id)
            total_xp = self._recompute_xp(user_id)
            total_gems = self._recompute_gems(user_id)
            level_info = compute_level_info(total_xp)

            if (
                profile.get("total_xp") != total_xp
                or profile.get("total_gems") != total_gems
                or profile.get("level") != level_info["level"]
            ):
                profile["total_xp"] = total_xp
                profile["total_gems"] = total_gems
                profile["level"] = level_info["level"]
                self.repository.upsert_gamification_profile(profile)

            return {
                "user_id": user_id,
                "nickname": profile["nickname"],
                "cefr_group": profile["cefr_group"],
                "leaderboard_opt_in": bool(profile["leaderboard_opt_in"]),
                "total_xp": total_xp,
                "total_gems": total_gems,
                "level_info": level_info,
                "streak_info": streak_info,
                "last_celebrated_level": int(profile.get("last_celebrated_level", 1)),
                "equipped": self._equipped_items_map(user_id),
                "achievements": self.repository.list_user_achievements(user_id),
            }

    def update_privacy(
        self,
        user_id: str,
        *,
        nickname: str | None = None,
        cefr_group: str | None = None,
        leaderboard_opt_in: bool | None = None,
    ) -> dict[str, Any]:
        with self._lock:
            profile = self.repository.get_gamification_profile(user_id)
            if nickname is not None:
                cleaned = nickname.strip()
                if not cleaned or len(cleaned) > 32:
                    raise GamificationError("INVALID_NICKNAME", "Nickname must be 1–32 characters", 422)
                profile["nickname"] = cleaned
            if cefr_group is not None:
                norm = cefr_group.strip().upper()
                if norm not in {"A1", "A2"}:
                    raise GamificationError("INVALID_CEFR_GROUP", "cefr_group must be A1 or A2", 422)
                profile["cefr_group"] = norm
            if leaderboard_opt_in is not None:
                profile["leaderboard_opt_in"] = bool(leaderboard_opt_in)
            self.repository.upsert_gamification_profile(profile)
            return self.get_profile(user_id)

    def list_shop(self) -> list[dict[str, Any]]:
        items = self.repository.list_reward_catalog()
        return [i for i in items if i.get("category") in ALLOWED_REWARD_CATEGORIES]

    def list_inventory(self, user_id: str) -> list[dict[str, Any]]:
        return self.repository.list_user_inventory(user_id)

    def purchase_item(
        self,
        user_id: str,
        *,
        item_id: str,
        event_id: str,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        cleaned_event = event_id.strip()
        if not cleaned_event:
            raise GamificationError("MISSING_EVENT_ID", "event_id is required", 422)

        ts_iso = (now or datetime.now(timezone.utc)).astimezone(timezone.utc).isoformat()
        with self._lock:
            item = self.repository.get_reward_item(item_id)
            if item is None or item.get("category") not in ALLOWED_REWARD_CATEGORIES:
                raise GamificationError("ITEM_NOT_FOUND", f"Unknown reward item: {item_id}", 404)

            if self.repository.gem_event_exists(cleaned_event):
                return {
                    "purchased": True,
                    "was_duplicate": True,
                    "item": item,
                    "remaining_gems": self._recompute_gems(user_id),
                }

            is_freeze = item_id == STREAK_FREEZE_ITEM_ID or item.get("category") == "consumable"
            profile = self.repository.get_gamification_profile(user_id)
            if is_freeze:
                current_freezes = int(profile.get("streak_freeze_count", 0))
                if current_freezes >= STREAK_FREEZE_MAX_STACK:
                    raise GamificationError(
                        "FREEZE_MAX_STACK_REACHED",
                        f"Bạn đã giữ tối đa {STREAK_FREEZE_MAX_STACK} thẻ Đóng băng chuỗi.",
                        409,
                    )
            else:
                owned_ids = {inv["item_id"] for inv in self.repository.list_user_inventory(user_id)}
                if item.get("is_unique", True) and item_id in owned_ids:
                    raise GamificationError("ALREADY_OWNED", "Bạn đã sở hữu vật phẩm này rồi.", 409)

            balance = self._recompute_gems(user_id)
            price = int(item["price_gems"])
            if balance < price:
                raise GamificationError("INSUFFICIENT_GEMS", "Không đủ Gem để mua vật phẩm này.", 409)

            self.repository.insert_gem_transaction(
                {
                    "transaction_id": f"gem_{cleaned_event}",
                    "user_id": user_id,
                    "event_id": cleaned_event,
                    "transaction_type": "SPEND",
                    "amount": -price,
                    "reference_id": item_id,
                    "description": f"Mua {item['name_vi']}",
                    "created_at": ts_iso,
                }
            )
            if is_freeze:
                profile["streak_freeze_count"] = min(
                    STREAK_FREEZE_MAX_STACK,
                    int(profile.get("streak_freeze_count", 0)) + 1,
                )
            else:
                self.repository.insert_user_inventory(
                    {
                        "user_id": user_id,
                        "item_id": item_id,
                        "acquired_at": ts_iso,
                        "source": "shop",
                        "is_equipped": False,
                    }
                )
            remaining = self._recompute_gems(user_id)
            profile["total_gems"] = remaining
            self.repository.upsert_gamification_profile(profile)

            return {
                "purchased": True,
                "was_duplicate": False,
                "item": item,
                "remaining_gems": remaining,
                "streak_freeze_count": int(profile.get("streak_freeze_count", 0)),
            }

    def equip_item(self, user_id: str, *, item_id: str) -> dict[str, Any]:
        with self._lock:
            item = self.repository.get_reward_item(item_id)
            if item is None:
                raise GamificationError("ITEM_NOT_FOUND", f"Unknown reward item: {item_id}", 404)
            if item.get("category") == "consumable":
                raise GamificationError(
                    "ITEM_NOT_EQUIPPABLE",
                    "Thẻ Đóng băng chuỗi sẽ tự động kích hoạt khi bạn bỏ lỡ ngày học.",
                    400,
                )
            ok = self.repository.set_equipped_item(user_id, item_id, item["category"])
            if not ok:
                raise GamificationError("ITEM_NOT_OWNED", "Bạn chưa sở hữu vật phẩm này.", 403)
            return {
                "equipped": self._equipped_items_map(user_id),
                "inventory": self.repository.list_user_inventory(user_id),
            }
