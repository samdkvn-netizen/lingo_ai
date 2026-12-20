from __future__ import annotations

from typing import Any

import httpx

from .base import BackendRepository, default_gamification_profile, default_quota

_QUOTA_TABLE = "subscriptions_and_quota"
_METRICS_TABLE = "learning_metrics_logs"
_G_PROFILES_TABLE = "gamification_profiles"
_XP_TX_TABLE = "xp_transactions"
_GEM_TX_TABLE = "gem_transactions"
_USER_ACH_TABLE = "user_achievements"
_CATALOG_TABLE = "reward_catalog"
_INVENTORY_TABLE = "user_inventory"
_SEASONS_TABLE = "leaderboard_seasons"
_SEASON_HISTORY_TABLE = "season_history"
_REWARD_CLAIMS_TABLE = "reward_claims"


class SupabaseBackendRepository(BackendRepository):
    """Supabase REST adapter (service-role, server-side only).

    It uses exactly the tables from `lingo_ai_schema.sql`:
    - `subscriptions_and_quota` for quota counters
    - `learning_metrics_logs` for sanitized aggregate metrics

    There is intentionally no transcript/audio table.
    """

    def __init__(self, url: str, service_role_key: str, timeout: float = 10.0) -> None:
        if not url or not service_role_key:
            raise RuntimeError("SUPABASE_CONFIG_MISSING")
        self.base_url = url.rstrip("/")
        self._client = httpx.Client(
            timeout=timeout,
            headers={
                "apikey": service_role_key,
                "Authorization": f"Bearer {service_role_key}",
                "Content-Type": "application/json",
            },
        )

    # -- helpers ---------------------------------------------------------
    def _request(self, method: str, path: str, **kwargs: Any) -> httpx.Response:
        response = self._client.request(method, f"{self.base_url}{path}", **kwargs)
        if not response.is_success:
            raise RuntimeError(
                f"SUPABASE_{method}_FAILED:{response.status_code}:{response.text[:300]}"
            )
        return response

    @staticmethod
    def _normalize_quota(row: dict[str, Any]) -> dict[str, Any]:
        quota = default_quota()
        for key in quota:
            if key in row and row[key] is not None:
                quota[key] = row[key]
        return quota

    # -- quota -----------------------------------------------------------
    def get_quota(self, user_id: str) -> dict[str, Any]:
        response = self._request(
            "GET",
            f"/rest/v1/{_QUOTA_TABLE}",
            params={"user_id": f"eq.{user_id}", "select": "*", "limit": "1"},
        )
        rows = response.json() or []
        if not rows:
            return default_quota()
        return self._normalize_quota(rows[0])

    def upsert_quota(self, user_id: str, quota: dict[str, Any]) -> None:
        payload = {**quota, "user_id": user_id}
        self._request(
            "POST",
            f"/rest/v1/{_QUOTA_TABLE}",
            params={"on_conflict": "user_id"},
            headers={"Prefer": "resolution=merge-duplicates,return=minimal"},
            json=payload,
        )

    # -- metrics ---------------------------------------------------------
    def insert_learning_metrics(self, record: dict[str, Any]) -> dict[str, Any]:
        response = self._request(
            "POST",
            f"/rest/v1/{_METRICS_TABLE}",
            headers={"Prefer": "return=representation"},
            json=record,
        )
        rows = response.json() or []
        return rows[0] if rows else dict(record)

    # -- deletion --------------------------------------------------------
    def delete_user_data(self, user_id: str) -> None:
        # Child rows first; schema also has ON DELETE CASCADE as a safety net.
        for table in (
            _REWARD_CLAIMS_TABLE,
            _SEASON_HISTORY_TABLE,
            _INVENTORY_TABLE,
            _USER_ACH_TABLE,
            _GEM_TX_TABLE,
            _XP_TX_TABLE,
            _G_PROFILES_TABLE,
            _METRICS_TABLE,
            "user_vocab_progress",
            "learning_goals",
            _QUOTA_TABLE,
        ):
            self._request(
                "DELETE",
                f"/rest/v1/{table}",
                params={"user_id": f"eq.{user_id}"},
                headers={"Prefer": "return=minimal"},
            )
        self._request(
            "DELETE",
            "/rest/v1/users",
            params={"id": f"eq.{user_id}"},
            headers={"Prefer": "return=minimal"},
        )

    # -- gamification (Stage B) ------------------------------------------
    def get_gamification_profile(self, user_id: str) -> dict[str, Any]:
        resp = self._request(
            "GET",
            f"/rest/v1/{_G_PROFILES_TABLE}",
            params={"user_id": f"eq.{user_id}", "select": "*", "limit": "1"},
        )
        rows = resp.json() or []
        return rows[0] if rows else default_gamification_profile(user_id)

    def upsert_gamification_profile(self, profile: dict[str, Any]) -> dict[str, Any]:
        resp = self._request(
            "POST",
            f"/rest/v1/{_G_PROFILES_TABLE}",
            params={"on_conflict": "user_id"},
            headers={"Prefer": "resolution=merge-duplicates,return=representation"},
            json=profile,
        )
        rows = resp.json() or []
        return rows[0] if rows else dict(profile)

    def list_gamification_profiles(self) -> list[dict[str, Any]]:
        resp = self._request("GET", f"/rest/v1/{_G_PROFILES_TABLE}", params={"select": "*"})
        return resp.json() or []

    def xp_event_exists(self, event_id: str) -> bool:
        resp = self._request(
            "GET",
            f"/rest/v1/{_XP_TX_TABLE}",
            params={"event_id": f"eq.{event_id}", "select": "transaction_id", "limit": "1"},
        )
        return bool(resp.json())

    def insert_xp_transaction(self, tx: dict[str, Any]) -> dict[str, Any]:
        resp = self._request(
            "POST",
            f"/rest/v1/{_XP_TX_TABLE}",
            headers={"Prefer": "return=representation"},
            json=tx,
        )
        rows = resp.json() or []
        return rows[0] if rows else dict(tx)

    def list_xp_transactions(self, user_id: str | None = None) -> list[dict[str, Any]]:
        params: dict[str, str] = {"select": "*"}
        if user_id is not None:
            params["user_id"] = f"eq.{user_id}"
        resp = self._request("GET", f"/rest/v1/{_XP_TX_TABLE}", params=params)
        return resp.json() or []

    def gem_event_exists(self, event_id: str) -> bool:
        resp = self._request(
            "GET",
            f"/rest/v1/{_GEM_TX_TABLE}",
            params={"event_id": f"eq.{event_id}", "select": "transaction_id", "limit": "1"},
        )
        return bool(resp.json())

    def insert_gem_transaction(self, tx: dict[str, Any]) -> dict[str, Any]:
        resp = self._request(
            "POST",
            f"/rest/v1/{_GEM_TX_TABLE}",
            headers={"Prefer": "return=representation"},
            json=tx,
        )
        rows = resp.json() or []
        return rows[0] if rows else dict(tx)

    def list_gem_transactions(self, user_id: str) -> list[dict[str, Any]]:
        resp = self._request(
            "GET",
            f"/rest/v1/{_GEM_TX_TABLE}",
            params={"user_id": f"eq.{user_id}", "select": "*"},
        )
        return resp.json() or []

    def list_user_achievements(self, user_id: str) -> list[dict[str, Any]]:
        resp = self._request(
            "GET",
            f"/rest/v1/{_USER_ACH_TABLE}",
            params={"user_id": f"eq.{user_id}", "select": "*"},
        )
        return resp.json() or []

    def upsert_user_achievement(self, record: dict[str, Any]) -> dict[str, Any]:
        resp = self._request(
            "POST",
            f"/rest/v1/{_USER_ACH_TABLE}",
            params={"on_conflict": "user_id,achievement_id"},
            headers={"Prefer": "resolution=merge-duplicates,return=representation"},
            json=record,
        )
        rows = resp.json() or []
        return rows[0] if rows else dict(record)

    def list_reward_catalog(self) -> list[dict[str, Any]]:
        resp = self._request(
            "GET",
            f"/rest/v1/{_CATALOG_TABLE}",
            params={"select": "*", "order": "category.asc,price_gems.asc,item_id.asc"},
        )
        return resp.json() or []

    def get_reward_item(self, item_id: str) -> dict[str, Any] | None:
        resp = self._request(
            "GET",
            f"/rest/v1/{_CATALOG_TABLE}",
            params={"item_id": f"eq.{item_id}", "select": "*", "limit": "1"},
        )
        rows = resp.json() or []
        return rows[0] if rows else None

    def list_user_inventory(self, user_id: str) -> list[dict[str, Any]]:
        resp = self._request(
            "GET",
            f"/rest/v1/{_INVENTORY_TABLE}",
            params={"user_id": f"eq.{user_id}", "select": "*"},
        )
        return resp.json() or []

    def insert_user_inventory(self, record: dict[str, Any]) -> dict[str, Any]:
        resp = self._request(
            "POST",
            f"/rest/v1/{_INVENTORY_TABLE}",
            headers={"Prefer": "return=representation"},
            json=record,
        )
        rows = resp.json() or []
        return rows[0] if rows else dict(record)

    def set_equipped_item(self, user_id: str, item_id: str, category: str) -> bool:
        owned = self.list_user_inventory(user_id)
        if not any(row["item_id"] == item_id for row in owned):
            return False
        catalog = {c["item_id"]: c for c in self.list_reward_catalog()}
        for row in owned:
            cat_item = catalog.get(row["item_id"])
            if cat_item and cat_item.get("category") == category:
                self._request(
                    "PATCH",
                    f"/rest/v1/{_INVENTORY_TABLE}",
                    params={"user_id": f"eq.{user_id}", "item_id": f"eq.{row['item_id']}"},
                    headers={"Prefer": "return=minimal"},
                    json={"is_equipped": row["item_id"] == item_id},
                )
        return True

    def upsert_season(self, season: dict[str, Any]) -> dict[str, Any]:
        resp = self._request(
            "POST",
            f"/rest/v1/{_SEASONS_TABLE}",
            params={"on_conflict": "season_id"},
            headers={"Prefer": "resolution=merge-duplicates,return=representation"},
            json=season,
        )
        rows = resp.json() or []
        return rows[0] if rows else dict(season)

    def get_season(self, season_id: str) -> dict[str, Any] | None:
        resp = self._request(
            "GET",
            f"/rest/v1/{_SEASONS_TABLE}",
            params={"season_id": f"eq.{season_id}", "select": "*", "limit": "1"},
        )
        rows = resp.json() or []
        return rows[0] if rows else None

    def list_seasons(self) -> list[dict[str, Any]]:
        resp = self._request("GET", f"/rest/v1/{_SEASONS_TABLE}", params={"select": "*"})
        return resp.json() or []

    def insert_season_history(self, record: dict[str, Any]) -> dict[str, Any]:
        resp = self._request(
            "POST",
            f"/rest/v1/{_SEASON_HISTORY_TABLE}",
            params={"on_conflict": "season_id,user_id"},
            headers={"Prefer": "resolution=ignore-duplicates,return=representation"},
            json=record,
        )
        rows = resp.json() or []
        return rows[0] if rows else dict(record)

    def list_season_history(self, user_id: str | None = None) -> list[dict[str, Any]]:
        params: dict[str, str] = {"select": "*"}
        if user_id is not None:
            params["user_id"] = f"eq.{user_id}"
        resp = self._request("GET", f"/rest/v1/{_SEASON_HISTORY_TABLE}", params=params)
        return resp.json() or []

    def reward_claim_exists(self, user_id: str, claim_type: str, period_key: str) -> bool:
        resp = self._request(
            "GET",
            f"/rest/v1/{_REWARD_CLAIMS_TABLE}",
            params={
                "user_id": f"eq.{user_id}",
                "claim_type": f"eq.{claim_type}",
                "period_key": f"eq.{period_key}",
                "select": "claim_id",
                "limit": "1",
            },
        )
        return bool(resp.json())

    def insert_reward_claim(self, claim: dict[str, Any]) -> dict[str, Any]:
        resp = self._request(
            "POST",
            f"/rest/v1/{_REWARD_CLAIMS_TABLE}",
            headers={"Prefer": "return=representation"},
            json=claim,
        )
        rows = resp.json() or []
        return rows[0] if rows else dict(claim)

    # -- Closed Beta Invite Gate & Vocabulary Hot-Sync --------------------
    def get_beta_invite(self, code: str) -> dict[str, Any] | None:
        normalized = code.strip().upper()
        resp = self._request(
            "GET",
            "/rest/v1/beta_invites",
            params={"code": f"eq.{normalized}", "limit": "1"},
        )
        rows = resp.json() or []
        return rows[0] if rows else None

    def get_beta_redemption(self, user_id: str) -> dict[str, Any] | None:
        resp = self._request(
            "GET",
            "/rest/v1/beta_invite_redemptions",
            params={"user_id": f"eq.{user_id}", "limit": "1"},
        )
        rows = resp.json() or []
        return rows[0] if rows else None

    def redeem_beta_invite(self, user_id: str, code: str, email: str) -> dict[str, Any]:
        existing = self.get_beta_redemption(user_id)
        if existing is not None:
            return existing
        normalized = code.strip().upper()
        invite = self.get_beta_invite(normalized)
        if invite is not None:
            next_used = int(invite.get("used_count", 0)) + 1
            self._request(
                "PATCH",
                "/rest/v1/beta_invites",
                params={"code": f"eq.{normalized}"},
                json={"used_count": next_used},
            )
        payload = {
            "user_id": user_id,
            "invite_code": normalized,
            "email": email.strip().lower(),
        }
        resp = self._request(
            "POST",
            "/rest/v1/beta_invite_redemptions",
            headers={"Prefer": "return=representation,resolution=merge-duplicates"},
            json=payload,
        )
        rows = resp.json() or []
        return rows[0] if rows else payload

    def list_vocab_updates(
        self,
        since_version: int,
        only_verified: bool = False,
    ) -> tuple[int, list[dict[str, Any]]]:
        max_params: dict[str, str] = {
            "select": "content_version",
            "order": "content_version.desc",
            "limit": "1",
        }
        if only_verified:
            max_params["is_verified"] = "eq.true"
        max_resp = self._request("GET", "/rest/v1/vocab_master", params=max_params)
        max_rows = max_resp.json() or []
        latest_version = int(max_rows[0]["content_version"]) if max_rows else 0
        if latest_version <= since_version:
            return latest_version, []

        params: dict[str, str] = {
            "select": (
                "id,language_code,cefr_level,topic,day_index,word,phonetic_ipa,"
                "part_of_speech,meaning_vi,example_sentence,example_translation_vi,"
                "audio_url,content_version,is_verified"
            ),
            "content_version": f"gt.{since_version}",
            "order": "day_index.asc,word.asc",
        }
        if only_verified:
            params["is_verified"] = "eq.true"
        resp = self._request("GET", "/rest/v1/vocab_master", params=params)
        rows = resp.json() or []
        return latest_version, rows

    def record_premium_interest(
        self,
        user_id: str,
        email: str,
        source: str = "profile_preview",
    ) -> tuple[dict[str, Any], bool]:
        check = self._request(
            "GET",
            "/rest/v1/beta_premium_interest",
            params={"user_id": f"eq.{user_id}", "limit": "1"},
        )
        existing_rows = check.json() or []
        if existing_rows:
            return existing_rows[0], True
        payload = {
            "user_id": user_id,
            "email": email.strip().lower(),
            "source": source.strip() or "profile_preview",
        }
        resp = self._request(
            "POST",
            "/rest/v1/beta_premium_interest",
            headers={"Prefer": "return=representation,resolution=merge-duplicates"},
            json=payload,
        )
        rows = resp.json() or []
        return (rows[0] if rows else payload), False

    def delete_auth_user(self, user_id: str) -> None:
        response = self._client.delete(f"{self.base_url}/auth/v1/admin/users/{user_id}")
        if response.status_code not in (200, 204, 404):
            raise RuntimeError(
                f"SUPABASE_DELETE_AUTH_USER_FAILED:{response.status_code}:{response.text[:300]}"
            )

    def close(self) -> None:
        self._client.close()
