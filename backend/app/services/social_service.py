from __future__ import annotations

import secrets
import threading
from datetime import datetime, timezone
from typing import Any

from ..repositories.base import BackendRepository
from .gamification_config import VIETNAM_TZ
from .gamification_service import GamificationError, GamificationService

"""Social Phase 1 Service (Zero UGC risk, zero fake friends):
- Real friendships via 6-char uppercase alphanumeric friend codes.
- Preset-only 1-tap High-Five / Cheer & Milo/Rex reminder nudges (1/friend/day).
- Buddy Streaks (max 3 active pairs per user, +50 Gem each at 7 joint days,
  strictly idempotent via reward_claims).
"""

FRIEND_CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
MAX_ACTIVE_BUDDIES = 3
BUDDY_STREAK_7D_GEMS = 50

CHEER_PRESETS: dict[str, str] = {
    "cheer_awesome": "Đỉnh quá! Tiếp tục giữ phong độ nhé 🎉",
    "cheer_keep_streak": "Giữ chuỗi thật chắc nhé, mình đang học cùng bạn 🔥",
    "nudge_milo": "Milo nhắn hộ: Hôm nay dành 3 phút ôn nhẹ để giữ chuỗi nhé!",
    "nudge_rex": "Rex nhắn hộ: Chuỗi sắp bay màu rồi, vào học 10 XP ngay đi!",
}


class SocialService:
    def __init__(
        self,
        repository: BackendRepository,
        gamification_service: GamificationService,
    ) -> None:
        self.repository = repository
        self.gamification = gamification_service
        self._lock = threading.RLock()
        # In-process storage backing Phase 1 dev/tests cleanly alongside repo.
        self._codes_by_user: dict[str, str] = {}
        self._user_by_code: dict[str, str] = {}
        self._friendships: set[tuple[str, str]] = set()
        self._cheers: list[dict[str, Any]] = []
        self._cheer_daily_guard: set[tuple[str, str, str]] = set()
        self._buddies: dict[str, dict[str, Any]] = {}

    @staticmethod
    def _pair(a: str, b: str) -> tuple[str, str]:
        return (a, b) if a < b else (b, a)

    @staticmethod
    def _pair_key(a: str, b: str) -> str:
        u1, u2 = SocialService._pair(a, b)
        return f"{u1}__{u2}"

    def _generate_unique_code(self) -> str:
        for _ in range(32):
            code = "".join(secrets.choice(FRIEND_CODE_ALPHABET) for _ in range(6))
            if code not in self._user_by_code:
                return code
        raise GamificationError("CODE_GEN_FAILED", "Không thể tạo mã bạn bè lúc này.", 500)

    def get_or_create_friend_code(self, user_id: str) -> str:
        with self._lock:
            existing = self._codes_by_user.get(user_id)
            if existing:
                return existing
            code = self._generate_unique_code()
            self._codes_by_user[user_id] = code
            self._user_by_code[code] = user_id
            return code

    def regenerate_friend_code(self, user_id: str) -> str:
        with self._lock:
            old = self._codes_by_user.get(user_id)
            if old and self._user_by_code.get(old) == user_id:
                del self._user_by_code[old]
            code = self._generate_unique_code()
            self._codes_by_user[user_id] = code
            self._user_by_code[code] = user_id
            return code

    def add_friend_by_code(self, user_id: str, code: str) -> dict[str, Any]:
        normalized = code.strip().upper()
        with self._lock:
            target_id = self._user_by_code.get(normalized)
            if not target_id:
                raise GamificationError(
                    "FRIEND_CODE_NOT_FOUND",
                    "Mã bạn bè 6 ký tự không tồn tại.",
                    404,
                )
            if target_id == user_id:
                raise GamificationError(
                    "SELF_FRIEND_NOT_ALLOWED",
                    "Bạn không thể tự kết bạn với chính mình.",
                    400,
                )
            pair = self._pair(user_id, target_id)
            already = pair in self._friendships
            self._friendships.add(pair)
            target_prof = self.gamification.get_profile(target_id)
            return {
                "added": True,
                "already_friends": already,
                "friend": {
                    "user_id": target_id,
                    "nickname": target_prof["nickname"],
                    "level": target_prof["level_info"]["level"],
                    "lifetime_rank": target_prof["streak_info"]["lifetime_rank"],
                },
            }

    def list_friend_ids(self, user_id: str) -> list[str]:
        with self._lock:
            out: list[str] = []
            for a, b in self._friendships:
                if a == user_id:
                    out.append(b)
                elif b == user_id:
                    out.append(a)
            return sorted(out)

    def send_cheer(
        self,
        sender_id: str,
        recipient_id: str,
        preset_code: str,
        *,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        if preset_code not in CHEER_PRESETS:
            raise GamificationError("INVALID_CHEER_PRESET", "Mẫu chúc mừng không hợp lệ.", 422)
        with self._lock:
            if self._pair(sender_id, recipient_id) not in self._friendships:
                raise GamificationError("NOT_FRIENDS", "Chỉ có thể chúc mừng người đã kết bạn.", 403)
            today_vn = (now or datetime.now(timezone.utc)).astimezone(VIETNAM_TZ).date().isoformat()
            guard_key = (sender_id, recipient_id, today_vn)
            if guard_key in self._cheer_daily_guard:
                raise GamificationError(
                    "CHEER_DAILY_LIMIT",
                    "Bạn đã gửi lời chúc/nhắc hộ cho người bạn này hôm nay rồi.",
                    429,
                )
            self._cheer_daily_guard.add(guard_key)
            sender_prof = self.gamification.get_profile(sender_id)
            record = {
                "cheer_id": f"cheer_{sender_id}_{recipient_id}_{today_vn}",
                "sender_id": sender_id,
                "sender_nickname": sender_prof["nickname"],
                "recipient_id": recipient_id,
                "preset_code": preset_code,
                "message_vi": CHEER_PRESETS[preset_code],
                "activity_date": today_vn,
                "created_at": (now or datetime.now(timezone.utc)).isoformat(),
            }
            self._cheers.append(record)
            return record

    def start_buddy_streak(self, user_id: str, friend_id: str) -> dict[str, Any]:
        with self._lock:
            if self._pair(user_id, friend_id) not in self._friendships:
                raise GamificationError("NOT_FRIENDS", "Hãy kết bạn trước khi ghép Chuỗi đôi.", 403)
            pk = self._pair_key(user_id, friend_id)
            if pk in self._buddies:
                return dict(self._buddies[pk])
            active_for_user = sum(
                1
                for b in self._buddies.values()
                if b["is_active"] and user_id in (b["user_a"], b["user_b"])
            )
            if active_for_user >= MAX_ACTIVE_BUDDIES:
                raise GamificationError(
                    "MAX_BUDDIES_REACHED",
                    f"Bạn chỉ có thể giữ tối đa {MAX_ACTIVE_BUDDIES} Chuỗi đôi cùng lúc.",
                    409,
                )
            u1, u2 = self._pair(user_id, friend_id)
            entry = {
                "pair_key": pk,
                "user_a": u1,
                "user_b": u2,
                "is_active": True,
                "created_at": datetime.now(timezone.utc).isoformat(),
            }
            self._buddies[pk] = entry
            return dict(entry)

    def claim_buddy_streak_7d(
        self,
        user_id: str,
        friend_id: str,
        *,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        with self._lock:
            pk = self._pair_key(user_id, friend_id)
            if pk not in self._buddies:
                raise GamificationError("BUDDY_NOT_FOUND", "Chưa ghép Chuỗi đôi với người bạn này.", 404)
            p_me = self.gamification.get_profile(user_id, now=now)
            p_fr = self.gamification.get_profile(friend_id, now=now)
            joint_days = min(
                int(p_me["streak_info"]["current_streak"]),
                int(p_fr["streak_info"]["current_streak"]),
            )
            if joint_days < 7:
                raise GamificationError(
                    "BUDDY_STREAK_NOT_READY",
                    f"Cả hai cần cùng giữ chuỗi 7 ngày (hiện đạt {joint_days}/7 ngày).",
                    409,
                )
            vn_now = (now or datetime.now(timezone.utc)).astimezone(VIETNAM_TZ)
            week_key = f"{pk}:{vn_now.isocalendar().year}-W{vn_now.isocalendar().week:02d}"
            if self.repository.reward_claim_exists(user_id, "buddy_streak_7d", week_key):
                return {"claimed": True, "already_claimed": True, "gems_awarded": 0}
            ts_iso = (now or datetime.now(timezone.utc)).isoformat()
            self.repository.insert_reward_claim(
                {
                    "claim_id": f"claim_buddy_{user_id}_{week_key}",
                    "user_id": user_id,
                    "claim_type": "buddy_streak_7d",
                    "period_key": week_key,
                    "gems_awarded": BUDDY_STREAK_7D_GEMS,
                    "created_at": ts_iso,
                }
            )
            self.repository.insert_gem_transaction(
                {
                    "transaction_id": f"gem_buddy_{user_id}_{week_key}",
                    "user_id": user_id,
                    "event_id": f"buddy_7d:{user_id}:{week_key}",
                    "transaction_type": "EARN",
                    "amount": BUDDY_STREAK_7D_GEMS,
                    "reference_id": pk,
                    "description": "Thưởng Chuỗi đôi 7 ngày",
                    "created_at": ts_iso,
                }
            )
            return {
                "claimed": True,
                "already_claimed": False,
                "gems_awarded": BUDDY_STREAK_7D_GEMS,
                "joint_days": joint_days,
            }

    def get_overview(self, user_id: str, *, now: datetime | None = None) -> dict[str, Any]:
        my_code = self.get_or_create_friend_code(user_id)
        friend_ids = self.list_friend_ids(user_id)
        my_prof = self.gamification.get_profile(user_id, now=now)

        leaderboard: list[dict[str, Any]] = [
            {
                "user_id": user_id,
                "nickname": my_prof["nickname"],
                "cefr_group": my_prof["cefr_group"],
                "xp": my_prof["total_xp"],
                "level": my_prof["level_info"]["level"],
                "current_streak": my_prof["streak_info"]["current_streak"],
                "lifetime_rank": my_prof["streak_info"]["lifetime_rank"],
                "is_me": True,
            }
        ]
        for fid in friend_ids:
            fp = self.gamification.get_profile(fid, now=now)
            leaderboard.append(
                {
                    "user_id": fid,
                    "nickname": fp["nickname"],
                    "cefr_group": fp["cefr_group"],
                    "xp": fp["total_xp"],
                    "level": fp["level_info"]["level"],
                    "current_streak": fp["streak_info"]["current_streak"],
                    "lifetime_rank": fp["streak_info"]["lifetime_rank"],
                    "is_me": False,
                }
            )
        leaderboard.sort(key=lambda r: (-int(r["xp"]), r["nickname"]))
        for idx, row in enumerate(leaderboard, start=1):
            row["rank"] = idx

        buddies: list[dict[str, Any]] = []
        with self._lock:
            for b in self._buddies.values():
                if not b["is_active"] or user_id not in (b["user_a"], b["user_b"]):
                    continue
                other_id = b["user_b"] if b["user_a"] == user_id else b["user_a"]
                other_prof = self.gamification.get_profile(other_id, now=now)
                joint = min(
                    int(my_prof["streak_info"]["current_streak"]),
                    int(other_prof["streak_info"]["current_streak"]),
                )
                buddies.append(
                    {
                        "pair_key": b["pair_key"],
                        "friend_id": other_id,
                        "friend_nickname": other_prof["nickname"],
                        "joint_streak_days": joint,
                        "friend_completed_today": bool(
                            other_prof["streak_info"]["completed_today"]
                        ),
                    }
                )
            inbox = [
                dict(c) for c in reversed(self._cheers) if c["recipient_id"] == user_id
            ][:10]

        return {
            "friend_code": my_code,
            "friends_count": len(friend_ids),
            "friends_leaderboard": leaderboard,
            "buddy_streaks": buddies,
            "received_cheers": inbox,
            "cheer_presets": CHEER_PRESETS,
        }
