from __future__ import annotations

from abc import ABC, abstractmethod
from datetime import datetime, timezone
from typing import Any


def today_iso() -> str:
    return datetime.now(timezone.utc).date().isoformat()


def default_quota() -> dict[str, Any]:
    """Shape matches `public.subscriptions_and_quota` in lingo_ai_schema.sql."""
    return {
        "plan_tier": "free",
        "status": "active",
        "daily_call_seconds_used": 0,
        "daily_call_count": 0,
        "monthly_call_seconds_used": 0,
        "last_reset_date": today_iso(),
    }


def default_gamification_profile(user_id: str) -> dict[str, Any]:
    """Shape matches `public.gamification_profiles`."""
    return {
        "user_id": user_id,
        "nickname": f"Học viên {user_id[-4:]}" if len(user_id) >= 4 else "Người học LINGO",
        "cefr_group": "A1",
        "leaderboard_opt_in": True,
        "total_xp": 0,
        "level": 1,
        "total_gems": 0,
        "last_celebrated_level": 1,
        "current_streak": 0,
        "longest_streak": 0,
        "last_active_date": None,
        "streak_freeze_count": 0,
        "last_freeze_used_date": None,
        "frozen_dates": [],
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }


class BackendRepository(ABC):
    """Storage boundary for the stateless API.

    The application only ever needs quota rows, *sanitized* aggregate
    metrics, and server-authoritative gamification ledger rows. There is
    deliberately no transcript/audio table or method.
    """

    # -- quota -----------------------------------------------------------
    @abstractmethod
    def get_quota(self, user_id: str) -> dict[str, Any]:
        """Return the quota row for `user_id`, or a default free row."""

    @abstractmethod
    def upsert_quota(self, user_id: str, quota: dict[str, Any]) -> None:
        """Persist the quota row for `user_id`."""

    # -- learning metrics (sanitized aggregates only) --------------------
    @abstractmethod
    def insert_learning_metrics(self, record: dict[str, Any]) -> dict[str, Any]:
        """Insert one sanitized `learning_metrics_logs` row."""

    # -- account deletion -------------------------------------------------
    @abstractmethod
    def delete_user_data(self, user_id: str) -> None:
        """Delete all application data owned by `user_id`."""

    def delete_auth_user(self, user_id: str) -> None:
        """Hook for Supabase Admin `delete_user`. No-op for in-memory."""
        return None

    # -- gamification (Stage B) ------------------------------------------
    @abstractmethod
    def get_gamification_profile(self, user_id: str) -> dict[str, Any]:
        ...

    @abstractmethod
    def upsert_gamification_profile(self, profile: dict[str, Any]) -> dict[str, Any]:
        ...

    @abstractmethod
    def list_gamification_profiles(self) -> list[dict[str, Any]]:
        ...

    @abstractmethod
    def xp_event_exists(self, event_id: str) -> bool:
        ...

    @abstractmethod
    def insert_xp_transaction(self, tx: dict[str, Any]) -> dict[str, Any]:
        ...

    @abstractmethod
    def list_xp_transactions(self, user_id: str | None = None) -> list[dict[str, Any]]:
        ...

    @abstractmethod
    def gem_event_exists(self, event_id: str) -> bool:
        ...

    @abstractmethod
    def insert_gem_transaction(self, tx: dict[str, Any]) -> dict[str, Any]:
        ...

    @abstractmethod
    def list_gem_transactions(self, user_id: str) -> list[dict[str, Any]]:
        ...

    @abstractmethod
    def list_user_achievements(self, user_id: str) -> list[dict[str, Any]]:
        ...

    @abstractmethod
    def upsert_user_achievement(self, record: dict[str, Any]) -> dict[str, Any]:
        ...

    @abstractmethod
    def list_reward_catalog(self) -> list[dict[str, Any]]:
        ...

    @abstractmethod
    def get_reward_item(self, item_id: str) -> dict[str, Any] | None:
        ...

    @abstractmethod
    def list_user_inventory(self, user_id: str) -> list[dict[str, Any]]:
        ...

    @abstractmethod
    def insert_user_inventory(self, record: dict[str, Any]) -> dict[str, Any]:
        ...

    @abstractmethod
    def set_equipped_item(self, user_id: str, item_id: str, category: str) -> bool:
        ...

    @abstractmethod
    def upsert_season(self, season: dict[str, Any]) -> dict[str, Any]:
        ...

    @abstractmethod
    def get_season(self, season_id: str) -> dict[str, Any] | None:
        ...

    @abstractmethod
    def list_seasons(self) -> list[dict[str, Any]]:
        ...

    @abstractmethod
    def insert_season_history(self, record: dict[str, Any]) -> dict[str, Any]:
        ...

    @abstractmethod
    def list_season_history(self, user_id: str | None = None) -> list[dict[str, Any]]:
        ...

    @abstractmethod
    def reward_claim_exists(self, user_id: str, claim_type: str, period_key: str) -> bool:
        ...

    @abstractmethod
    def insert_reward_claim(self, claim: dict[str, Any]) -> dict[str, Any]:
        ...

    # ------------------------------------------------------------------
    # Closed Beta Invite Gate & Vocabulary Hot-Sync (Milestone 1)
    # ------------------------------------------------------------------
    @abstractmethod
    def get_beta_invite(self, code: str) -> dict[str, Any] | None:
        ...

    @abstractmethod
    def get_beta_redemption(self, user_id: str) -> dict[str, Any] | None:
        ...

    @abstractmethod
    def redeem_beta_invite(self, user_id: str, code: str, email: str) -> dict[str, Any]:
        ...

    @abstractmethod
    def list_vocab_updates(
        self,
        since_version: int,
        only_verified: bool = False,
    ) -> tuple[int, list[dict[str, Any]]]:
        """Return `(latest_content_version, updated_words)` where each word has
        `content_version > since_version`."""
        ...

    @abstractmethod
    def record_premium_interest(
        self,
        user_id: str,
        email: str,
        source: str = "profile_preview",
    ) -> tuple[dict[str, Any], bool]:
        """Idempotently record Closed Beta Premium interest.
        Returns `(record, already_recorded)`."""
        ...
