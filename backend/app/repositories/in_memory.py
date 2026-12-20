from __future__ import annotations

import copy
import threading
from datetime import datetime, timezone
from typing import Any
from uuid import uuid4

from ..services.gamification_config import DEFAULT_REWARD_CATALOG
from .base import BackendRepository, default_gamification_profile, default_quota


class InMemoryBackendRepository(BackendRepository):
    """0-cost in-memory repository for local development and tests."""

    def __init__(self) -> None:
        self._lock = threading.RLock()
        self._quotas: dict[str, dict[str, Any]] = {}
        self._metrics: list[dict[str, Any]] = []
        self._gamification_profiles: dict[str, dict[str, Any]] = {}
        self._xp_transactions: list[dict[str, Any]] = []
        self._xp_event_ids: set[str] = set()
        self._gem_transactions: list[dict[str, Any]] = []
        self._gem_event_ids: set[str] = set()
        self._user_achievements: dict[tuple[str, str], dict[str, Any]] = {}
        self._reward_catalog: dict[str, dict[str, Any]] = {
            item["item_id"]: copy.deepcopy(item) for item in DEFAULT_REWARD_CATALOG
        }
        self._user_inventory: dict[tuple[str, str], dict[str, Any]] = {}
        self._seasons: dict[str, dict[str, Any]] = {}
        self._season_history: list[dict[str, Any]] = []
        self._reward_claims: dict[tuple[str, str, str], dict[str, Any]] = {}
        self._beta_invites: dict[str, dict[str, Any]] = {
            "BETA-LINGO-2026": {
                "code": "BETA-LINGO-2026",
                "allowed_email": None,
                "max_uses": 50,
                "used_count": 0,
                "is_active": True,
                "expires_at": None,
                "note": "Default dev/beta invite code",
            }
        }
        self._beta_redemptions: dict[str, dict[str, Any]] = {}
        self._premium_interest: dict[str, dict[str, Any]] = {}
        self._vocab_items: list[dict[str, Any]] = []

    def get_quota(self, user_id: str) -> dict[str, Any]:
        with self._lock:
            row = self._quotas.get(user_id)
            return copy.deepcopy(row) if row is not None else default_quota()

    def upsert_quota(self, user_id: str, quota: dict[str, Any]) -> None:
        with self._lock:
            self._quotas[user_id] = copy.deepcopy(quota)

    def insert_learning_metrics(self, record: dict[str, Any]) -> dict[str, Any]:
        stored = copy.deepcopy(record)
        stored["id"] = str(uuid4())
        stored["created_at"] = datetime.now(timezone.utc).isoformat()
        with self._lock:
            self._metrics.append(stored)
        return copy.deepcopy(stored)

    def delete_user_data(self, user_id: str) -> None:
        with self._lock:
            self._quotas.pop(user_id, None)
            self._metrics = [m for m in self._metrics if m.get("user_id") != user_id]
            self._gamification_profiles.pop(user_id, None)
            removed_xp = {t["event_id"] for t in self._xp_transactions if t.get("user_id") == user_id}
            self._xp_event_ids -= removed_xp
            self._xp_transactions = [t for t in self._xp_transactions if t.get("user_id") != user_id]
            removed_gem = {t["event_id"] for t in self._gem_transactions if t.get("user_id") == user_id}
            self._gem_event_ids -= removed_gem
            self._gem_transactions = [t for t in self._gem_transactions if t.get("user_id") != user_id]
            self._user_achievements = {
                k: v for k, v in self._user_achievements.items() if k[0] != user_id
            }
            self._user_inventory = {
                k: v for k, v in self._user_inventory.items() if k[0] != user_id
            }
            self._season_history = [h for h in self._season_history if h.get("user_id") != user_id]
            self._reward_claims = {
                k: v for k, v in self._reward_claims.items() if k[0] != user_id
            }

    # -- gamification (Stage B) ------------------------------------------
    def get_gamification_profile(self, user_id: str) -> dict[str, Any]:
        with self._lock:
            row = self._gamification_profiles.get(user_id)
            if row is None:
                row = default_gamification_profile(user_id)
                self._gamification_profiles[user_id] = copy.deepcopy(row)
            return copy.deepcopy(row)

    def upsert_gamification_profile(self, profile: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            stored = copy.deepcopy(profile)
            stored["updated_at"] = datetime.now(timezone.utc).isoformat()
            self._gamification_profiles[stored["user_id"]] = stored
            return copy.deepcopy(stored)

    def list_gamification_profiles(self) -> list[dict[str, Any]]:
        with self._lock:
            return [copy.deepcopy(p) for p in self._gamification_profiles.values()]

    def xp_event_exists(self, event_id: str) -> bool:
        with self._lock:
            return event_id in self._xp_event_ids

    def insert_xp_transaction(self, tx: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            if tx["event_id"] in self._xp_event_ids:
                raise ValueError(f"DUPLICATE_XP_EVENT:{tx['event_id']}")
            stored = copy.deepcopy(tx)
            self._xp_transactions.append(stored)
            self._xp_event_ids.add(stored["event_id"])
            return copy.deepcopy(stored)

    def list_xp_transactions(self, user_id: str | None = None) -> list[dict[str, Any]]:
        with self._lock:
            if user_id is None:
                return [copy.deepcopy(t) for t in self._xp_transactions]
            return [copy.deepcopy(t) for t in self._xp_transactions if t.get("user_id") == user_id]

    def gem_event_exists(self, event_id: str) -> bool:
        with self._lock:
            return event_id in self._gem_event_ids

    def insert_gem_transaction(self, tx: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            if tx["event_id"] in self._gem_event_ids:
                raise ValueError(f"DUPLICATE_GEM_EVENT:{tx['event_id']}")
            stored = copy.deepcopy(tx)
            self._gem_transactions.append(stored)
            self._gem_event_ids.add(stored["event_id"])
            return copy.deepcopy(stored)

    def list_gem_transactions(self, user_id: str) -> list[dict[str, Any]]:
        with self._lock:
            return [copy.deepcopy(t) for t in self._gem_transactions if t.get("user_id") == user_id]

    def list_user_achievements(self, user_id: str) -> list[dict[str, Any]]:
        with self._lock:
            return [
                copy.deepcopy(v)
                for (uid, _), v in self._user_achievements.items()
                if uid == user_id
            ]

    def upsert_user_achievement(self, record: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            stored = copy.deepcopy(record)
            self._user_achievements[(stored["user_id"], stored["achievement_id"])] = stored
            return copy.deepcopy(stored)

    def list_reward_catalog(self) -> list[dict[str, Any]]:
        with self._lock:
            items = list(self._reward_catalog.values())
            items.sort(key=lambda x: (x["category"], x["price_gems"], x["item_id"]))
            return [copy.deepcopy(i) for i in items]

    def get_reward_item(self, item_id: str) -> dict[str, Any] | None:
        with self._lock:
            item = self._reward_catalog.get(item_id)
            return copy.deepcopy(item) if item is not None else None

    def list_user_inventory(self, user_id: str) -> list[dict[str, Any]]:
        with self._lock:
            return [
                copy.deepcopy(v)
                for (uid, _), v in self._user_inventory.items()
                if uid == user_id
            ]

    def insert_user_inventory(self, record: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            key = (record["user_id"], record["item_id"])
            if key in self._user_inventory:
                raise ValueError(f"ALREADY_OWNED:{record['item_id']}")
            stored = copy.deepcopy(record)
            self._user_inventory[key] = stored
            return copy.deepcopy(stored)

    def set_equipped_item(self, user_id: str, item_id: str, category: str) -> bool:
        with self._lock:
            key = (user_id, item_id)
            if key not in self._user_inventory:
                return False
            for (uid, iid), inv in self._user_inventory.items():
                if uid != user_id:
                    continue
                cat_item = self._reward_catalog.get(iid)
                if cat_item and cat_item.get("category") == category:
                    inv["is_equipped"] = iid == item_id
            return True

    def upsert_season(self, season: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            stored = copy.deepcopy(season)
            self._seasons[stored["season_id"]] = stored
            return copy.deepcopy(stored)

    def get_season(self, season_id: str) -> dict[str, Any] | None:
        with self._lock:
            row = self._seasons.get(season_id)
            return copy.deepcopy(row) if row is not None else None

    def list_seasons(self) -> list[dict[str, Any]]:
        with self._lock:
            return [copy.deepcopy(s) for s in self._seasons.values()]

    def insert_season_history(self, record: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            for existing in self._season_history:
                if (
                    existing["season_id"] == record["season_id"]
                    and existing["user_id"] == record["user_id"]
                ):
                    return copy.deepcopy(existing)
            stored = copy.deepcopy(record)
            self._season_history.append(stored)
            return copy.deepcopy(stored)

    def list_season_history(self, user_id: str | None = None) -> list[dict[str, Any]]:
        with self._lock:
            if user_id is None:
                return [copy.deepcopy(h) for h in self._season_history]
            return [
                copy.deepcopy(h)
                for h in self._season_history
                if h.get("user_id") == user_id
            ]

    def reward_claim_exists(self, user_id: str, claim_type: str, period_key: str) -> bool:
        with self._lock:
            return (user_id, claim_type, period_key) in self._reward_claims

    def insert_reward_claim(self, claim: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            key = (claim["user_id"], claim["claim_type"], claim["period_key"])
            if key in self._reward_claims:
                raise ValueError(f"DUPLICATE_REWARD_CLAIM:{key}")
            stored = copy.deepcopy(claim)
            self._reward_claims[key] = stored
            return copy.deepcopy(stored)

    # -- Closed Beta Invite Gate & Vocabulary Hot-Sync --------------------
    def get_beta_invite(self, code: str) -> dict[str, Any] | None:
        with self._lock:
            row = self._beta_invites.get(code.strip().upper())
            return copy.deepcopy(row) if row is not None else None

    def get_beta_redemption(self, user_id: str) -> dict[str, Any] | None:
        with self._lock:
            row = self._beta_redemptions.get(user_id)
            return copy.deepcopy(row) if row is not None else None

    def redeem_beta_invite(self, user_id: str, code: str, email: str) -> dict[str, Any]:
        normalized_code = code.strip().upper()
        with self._lock:
            existing = self._beta_redemptions.get(user_id)
            if existing is not None:
                return copy.deepcopy(existing)
            invite = self._beta_invites.get(normalized_code)
            if invite is not None:
                invite["used_count"] = int(invite.get("used_count", 0)) + 1
            record = {
                "user_id": user_id,
                "invite_code": normalized_code,
                "email": email.strip().lower(),
                "redeemed_at": datetime.now(timezone.utc).isoformat(),
            }
            self._beta_redemptions[user_id] = record
            return copy.deepcopy(record)

    def list_vocab_updates(
        self,
        since_version: int,
        only_verified: bool = False,
    ) -> tuple[int, list[dict[str, Any]]]:
        with self._lock:
            candidates = [
                item
                for item in self._vocab_items
                if not only_verified or bool(item.get("is_verified", False))
            ]
            latest_version = max(
                (int(item.get("content_version", 1)) for item in candidates),
                default=0,
            )
            updates = [
                copy.deepcopy(item)
                for item in candidates
                if int(item.get("content_version", 1)) > since_version
            ]
            return latest_version, updates

    def record_premium_interest(
        self,
        user_id: str,
        email: str,
        source: str = "profile_preview",
    ) -> tuple[dict[str, Any], bool]:
        with self._lock:
            existing = self._premium_interest.get(user_id)
            if existing is not None:
                return copy.deepcopy(existing), True
            record = {
                "user_id": user_id,
                "email": email.strip().lower(),
                "source": source.strip() or "profile_preview",
                "created_at": datetime.now(timezone.utc).isoformat(),
            }
            self._premium_interest[user_id] = record
            return copy.deepcopy(record), False

    # -- test helpers ----------------------------------------------------
    def seed_beta_invite(self, invite: dict[str, Any]) -> None:
        with self._lock:
            normalized = copy.deepcopy(invite)
            normalized["code"] = str(normalized["code"]).strip().upper()
            self._beta_invites[normalized["code"]] = normalized

    def seed_vocab_items(self, items: list[dict[str, Any]]) -> None:
        with self._lock:
            self._vocab_items = [copy.deepcopy(item) for item in items]

    def metrics_for(self, user_id: str) -> list[dict[str, Any]]:
        with self._lock:
            return [copy.deepcopy(m) for m in self._metrics if m.get("user_id") == user_id]

    def all_metrics(self) -> list[dict[str, Any]]:
        with self._lock:
            return copy.deepcopy(self._metrics)

    def reset(self) -> None:
        with self._lock:
            self._quotas.clear()
            self._metrics.clear()
            self._gamification_profiles.clear()
            self._xp_transactions.clear()
            self._xp_event_ids.clear()
            self._gem_transactions.clear()
            self._gem_event_ids.clear()
            self._user_achievements.clear()
            self._user_inventory.clear()
            self._seasons.clear()
            self._season_history.clear()
            self._reward_claims.clear()
            self._beta_invites = {
                "BETA-LINGO-2026": {
                    "code": "BETA-LINGO-2026",
                    "allowed_email": None,
                    "max_uses": 50,
                    "used_count": 0,
                    "is_active": True,
                    "expires_at": None,
                    "note": "Default dev/beta invite code",
                }
            }
            self._beta_redemptions.clear()
            self._premium_interest.clear()
            self._vocab_items.clear()
