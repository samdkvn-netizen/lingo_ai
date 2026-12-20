from __future__ import annotations

import threading
from datetime import date, datetime, time, timedelta, timezone
from typing import Any

from ..repositories.base import BackendRepository
from .gamification_config import (
    VIETNAM_TZ,
    WEEKLY_MIN_STUDY_DAYS,
    WEEKLY_MIN_XP,
    season_reward_for_rank,
    weekly_gems_for_rank,
)
from .gamification_service import parse_event_timestamp, vn_day_key
from .leaderboard_service import vn_week_window


class SettlementService:
    """Idempotent Weekly & 4-Week Season reward settlement (Stage B).

    Note: There is NO hidden background cron daemon. Settlement is invoked
    explicitly via admin endpoints protected by `X-Admin-Key` (`ADMIN_API_KEY`).
    """

    def __init__(self, repository: BackendRepository) -> None:
        self.repository = repository
        self._lock = threading.RLock()

    def _recompute_gems(self, user_id: str) -> int:
        return sum(int(t.get("amount", 0)) for t in self.repository.list_gem_transactions(user_id))

    def settle_weekly(
        self,
        *,
        week_start_date: date | None = None,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        """Settle weekly leaderboard rewards (Monday–Sunday UTC+7).

        Eligibility: opted-in user with >= 3 distinct valid study days AND
        >= 100 valid XP during the target week. Idempotent via `reward_claims`.
        """
        server_now = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
        start_utc, end_utc, week_key = vn_week_window(server_now, week_start=week_start_date)

        with self._lock:
            opted_in = {
                p["user_id"]: p
                for p in self.repository.list_gamification_profiles()
                if bool(p.get("leaderboard_opt_in", True))
            }

            xp_by_user: dict[str, int] = {}
            days_by_user: dict[str, set[str]] = {}

            for tx in self.repository.list_xp_transactions():
                uid = tx.get("user_id")
                if uid not in opted_in:
                    continue
                delta = int(tx.get("xp_delta", 0))
                if delta <= 0:
                    continue
                ts = parse_event_timestamp(tx.get("created_at"), fallback=server_now)
                if start_utc <= ts < end_utc:
                    xp_by_user[uid] = xp_by_user.get(uid, 0) + delta
                    days_by_user.setdefault(uid, set()).add(vn_day_key(ts))

            eligible: list[tuple[int, int, str]] = []
            for uid, xp in xp_by_user.items():
                study_days = len(days_by_user.get(uid, set()))
                if study_days >= WEEKLY_MIN_STUDY_DAYS and xp >= WEEKLY_MIN_XP:
                    eligible.append((xp, study_days, uid))

            eligible.sort(key=lambda r: (-r[0], -r[1], r[2]))

            payouts: list[dict[str, Any]] = []
            already_settled_count = 0

            for rank, (xp, study_days, uid) in enumerate(eligible, start=1):
                gems = weekly_gems_for_rank(rank)
                if gems <= 0:
                    break

                if self.repository.reward_claim_exists(uid, "weekly", week_key):
                    already_settled_count += 1
                    continue

                event_id = f"weekly_reward:{week_key}:{uid}"
                if not self.repository.gem_event_exists(event_id):
                    self.repository.insert_gem_transaction(
                        {
                            "transaction_id": f"gem_{event_id}",
                            "user_id": uid,
                            "event_id": event_id,
                            "transaction_type": "WEEKLY_REWARD",
                            "amount": gems,
                            "reference_id": week_key,
                            "description": f"Thưởng BXH Tuần {week_key} (Hạng #{rank})",
                            "created_at": server_now.isoformat(),
                        }
                    )

                self.repository.insert_reward_claim(
                    {
                        "claim_id": f"claim_{event_id}",
                        "user_id": uid,
                        "claim_type": "weekly",
                        "period_key": week_key,
                        "event_id": event_id,
                        "gems_awarded": gems,
                        "item_id": None,
                        "created_at": server_now.isoformat(),
                    }
                )

                profile = self.repository.get_gamification_profile(uid)
                profile["total_gems"] = self._recompute_gems(uid)
                self.repository.upsert_gamification_profile(profile)

                payouts.append(
                    {
                        "user_id": uid,
                        "rank": rank,
                        "weekly_xp": xp,
                        "study_days": study_days,
                        "gems_awarded": gems,
                    }
                )

            return {
                "week_key": week_key,
                "eligible_count": len(eligible),
                "payouts_granted": len(payouts),
                "already_settled_skipped": already_settled_count,
                "payouts": payouts,
            }

    def settle_season(
        self,
        *,
        season_id: str,
        name: str | None = None,
        start_date: date | None = None,
        end_date: date | None = None,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        """Settle a 4-week season without resetting total XP, Level, Gems, or Achievements.

        Writes immutable `season_history` rows and idempotently grants Season Gems
        plus real catalog `avatar_frame` rewards to top ranks.
        """
        cleaned_id = season_id.strip()
        if not cleaned_id:
            raise ValueError("season_id is required")

        server_now = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
        vn_today = server_now.astimezone(VIETNAM_TZ).date()
        s_end = end_date or vn_today
        s_start = start_date or (s_end - timedelta(days=27))  # 4 weeks = 28 days

        start_utc = datetime.combine(s_start, time.min, tzinfo=VIETNAM_TZ).astimezone(timezone.utc)
        end_utc = datetime.combine(s_end + timedelta(days=1), time.min, tzinfo=VIETNAM_TZ).astimezone(timezone.utc)

        with self._lock:
            existing_season = self.repository.get_season(cleaned_id)
            season_row = existing_season or {
                "season_id": cleaned_id,
                "name": name or f"Mùa {cleaned_id}",
                "start_date": s_start.isoformat(),
                "end_date": s_end.isoformat(),
                "status": "active",
                "reward_config": {
                    "rank_1": {"gems": 500, "item_id": "frame_royal_gold"},
                    "rank_2": {"gems": 350, "item_id": "frame_aurora_teal"},
                    "rank_3": {"gems": 250, "item_id": "frame_emerald_ring"},
                },
            }

            opted_in = {
                p["user_id"]: p
                for p in self.repository.list_gamification_profiles()
                if bool(p.get("leaderboard_opt_in", True))
            }

            xp_by_user: dict[str, int] = {}
            for tx in self.repository.list_xp_transactions():
                uid = tx.get("user_id")
                if uid not in opted_in:
                    continue
                delta = int(tx.get("xp_delta", 0))
                if delta <= 0:
                    continue
                ts = parse_event_timestamp(tx.get("created_at"), fallback=server_now)
                if start_utc <= ts < end_utc:
                    xp_by_user[uid] = xp_by_user.get(uid, 0) + delta

            ranked = sorted(xp_by_user.items(), key=lambda kv: (-kv[1], kv[0]))

            payouts: list[dict[str, Any]] = []
            skipped = 0

            for rank, (uid, season_xp) in enumerate(ranked, start=1):
                gems, reward_item_id = season_reward_for_rank(rank)
                if reward_item_id and self.repository.get_reward_item(reward_item_id) is None:
                    reward_item_id = None

                # Record immutable season history (never overwrites existing season row).
                self.repository.insert_season_history(
                    {
                        "id": f"sh_{cleaned_id}_{uid}",
                        "season_id": cleaned_id,
                        "user_id": uid,
                        "final_rank": rank,
                        "final_xp": season_xp,
                        "gems_awarded": gems,
                        "reward_item_id": reward_item_id,
                        "settled_at": server_now.isoformat(),
                    }
                )

                if gems <= 0 and reward_item_id is None:
                    continue

                if self.repository.reward_claim_exists(uid, "season", cleaned_id):
                    skipped += 1
                    continue

                event_id = f"season_reward:{cleaned_id}:{uid}"
                if gems > 0 and not self.repository.gem_event_exists(event_id):
                    self.repository.insert_gem_transaction(
                        {
                            "transaction_id": f"gem_{event_id}",
                            "user_id": uid,
                            "event_id": event_id,
                            "transaction_type": "SEASON_REWARD",
                            "amount": gems,
                            "reference_id": cleaned_id,
                            "description": f"Thưởng Mùa {season_row['name']} (Hạng #{rank})",
                            "created_at": server_now.isoformat(),
                        }
                    )

                granted_item: str | None = None
                if reward_item_id is not None:
                    owned_ids = {inv["item_id"] for inv in self.repository.list_user_inventory(uid)}
                    if reward_item_id not in owned_ids:
                        self.repository.insert_user_inventory(
                            {
                                "user_id": uid,
                                "item_id": reward_item_id,
                                "acquired_at": server_now.isoformat(),
                                "source": f"season:{cleaned_id}",
                                "is_equipped": False,
                            }
                        )
                        granted_item = reward_item_id

                self.repository.insert_reward_claim(
                    {
                        "claim_id": f"claim_{event_id}",
                        "user_id": uid,
                        "claim_type": "season",
                        "period_key": cleaned_id,
                        "event_id": event_id,
                        "gems_awarded": gems,
                        "item_id": granted_item,
                        "created_at": server_now.isoformat(),
                    }
                )

                # Update gem balance ONLY — NEVER reset total_xp, level, or achievements!
                profile = self.repository.get_gamification_profile(uid)
                profile["total_gems"] = self._recompute_gems(uid)
                self.repository.upsert_gamification_profile(profile)

                payouts.append(
                    {
                        "user_id": uid,
                        "rank": rank,
                        "season_xp": season_xp,
                        "gems_awarded": gems,
                        "reward_item_id": granted_item,
                    }
                )

            season_row["status"] = "settled"
            self.repository.upsert_season(season_row)

            return {
                "season_id": cleaned_id,
                "name": season_row["name"],
                "start_date": season_row["start_date"],
                "end_date": season_row["end_date"],
                "participants": len(ranked),
                "payouts_granted": len(payouts),
                "already_settled_skipped": skipped,
                "payouts": payouts,
            }
