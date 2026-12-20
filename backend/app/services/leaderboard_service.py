from __future__ import annotations

from datetime import date, datetime, time, timedelta, timezone
from typing import Any

from ..repositories.base import BackendRepository
from .gamification_config import VIETNAM_TZ, compute_level_info
from .gamification_service import parse_event_timestamp


def vn_day_window(now: datetime) -> tuple[datetime, datetime, str]:
    vn_now = now.astimezone(VIETNAM_TZ)
    start_vn = datetime.combine(vn_now.date(), time.min, tzinfo=VIETNAM_TZ)
    end_vn = start_vn + timedelta(days=1)
    return start_vn.astimezone(timezone.utc), end_vn.astimezone(timezone.utc), vn_now.date().isoformat()


def vn_week_window(now: datetime, *, week_start: date | None = None) -> tuple[datetime, datetime, str]:
    """Monday 00:00:00 UTC+7 -> next Monday 00:00:00 UTC+7 (exclusive)."""
    vn_date = week_start or now.astimezone(VIETNAM_TZ).date()
    monday = vn_date - timedelta(days=vn_date.weekday())
    start_vn = datetime.combine(monday, time.min, tzinfo=VIETNAM_TZ)
    end_vn = start_vn + timedelta(days=7)
    week_key = f"{monday.isoformat()}_{(monday + timedelta(days=6)).isoformat()}"
    return start_vn.astimezone(timezone.utc), end_vn.astimezone(timezone.utc), week_key


class LeaderboardService:
    """Privacy-safe Daily & Weekly Leaderboard (UTC+7, zero PII, zero fake users)."""

    def __init__(self, repository: BackendRepository) -> None:
        self.repository = repository

    def _equipped_frame(self, user_id: str, catalog: dict[str, dict[str, Any]]) -> str | None:
        for inv in self.repository.list_user_inventory(user_id):
            if not inv.get("is_equipped"):
                continue
            item = catalog.get(inv["item_id"])
            if item and item.get("category") == "avatar_frame":
                return inv["item_id"]
        return None

    def get_leaderboard(
        self,
        *,
        scope: str = "weekly",
        cefr_group: str | None = None,
        page: int = 1,
        page_size: int = 20,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        norm_scope = scope.strip().lower()
        if norm_scope not in {"daily", "weekly"}:
            raise ValueError("scope must be 'daily' or 'weekly'")

        server_now = (now or datetime.now(timezone.utc)).astimezone(timezone.utc)
        if norm_scope == "daily":
            start_utc, end_utc, period_key = vn_day_window(server_now)
        else:
            start_utc, end_utc, period_key = vn_week_window(server_now)

        safe_page = max(1, int(page))
        safe_size = max(1, min(50, int(page_size)))
        norm_cefr = cefr_group.strip().upper() if cefr_group else None
        if norm_cefr is not None and norm_cefr not in {"A1", "A2"}:
            raise ValueError("cefr_group must be 'A1' or 'A2'")

        profiles = {
            p["user_id"]: p
            for p in self.repository.list_gamification_profiles()
            if bool(p.get("leaderboard_opt_in", True))
        }
        catalog = {c["item_id"]: c for c in self.repository.list_reward_catalog()}

        # Aggregate valid XP inside the UTC+7 window from `xp_transactions`.
        xp_by_user: dict[str, int] = {}
        for tx in self.repository.list_xp_transactions():
            uid = tx.get("user_id")
            if uid not in profiles:
                continue
            delta = int(tx.get("xp_delta", 0))
            if delta <= 0:
                continue
            ts = parse_event_timestamp(tx.get("created_at"), fallback=server_now)
            if start_utc <= ts < end_utc:
                xp_by_user[uid] = xp_by_user.get(uid, 0) + delta

        def build_rows(filter_cefr: str | None) -> list[dict[str, Any]]:
            rows: list[tuple[int, int, str, dict[str, Any]]] = []
            for uid, xp in xp_by_user.items():
                prof = profiles[uid]
                if filter_cefr and prof.get("cefr_group") != filter_cefr:
                    continue
                total_xp = int(prof.get("total_xp", 0))
                level = compute_level_info(total_xp)["level"]
                rows.append((xp, level, str(prof.get("nickname", "")), prof))
            # Deterministic ranking: XP desc, level desc, nickname asc.
            rows.sort(key=lambda r: (-r[0], -r[1], r[2].lower()))
            ranked: list[dict[str, Any]] = []
            for idx, (xp, level, nickname, prof) in enumerate(rows, start=1):
                # Privacy invariant: ONLY rank, nickname, avatar_frame, level, xp.
                # NEVER expose email, phone, or internal user_id.
                ranked.append(
                    {
                        "rank": idx,
                        "nickname": nickname,
                        "avatar_frame": self._equipped_frame(prof["user_id"], catalog),
                        "level": level,
                        "xp": xp,
                    }
                )
            return ranked

        fallback_to_global = False
        ranked = build_rows(norm_cefr)
        effective_group = norm_cefr or "ALL"
        if norm_cefr is not None and not ranked:
            ranked = build_rows(None)
            fallback_to_global = True
            effective_group = "ALL"

        total = len(ranked)
        offset = (safe_page - 1) * safe_size
        page_entries = ranked[offset : offset + safe_size]

        return {
            "scope": norm_scope,
            "period_key": period_key,
            "timezone": "UTC+7",
            "requested_cefr_group": norm_cefr,
            "effective_cefr_group": effective_group,
            "fallback_to_global": fallback_to_global,
            "page": safe_page,
            "page_size": safe_size,
            "total": total,
            "entries": page_entries,
        }
