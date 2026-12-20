from __future__ import annotations

from ..config import Settings
from .base import BackendRepository, default_quota
from .in_memory import InMemoryBackendRepository
from .supabase import SupabaseBackendRepository


def build_repository(settings: Settings) -> BackendRepository:
    """Select the storage adapter from `DB_MODE`."""
    if settings.DB_MODE == "memory":
        return InMemoryBackendRepository()
    if settings.DB_MODE == "supabase":
        return SupabaseBackendRepository(
            settings.SUPABASE_URL,
            settings.SUPABASE_SERVICE_ROLE_KEY,
        )
    raise RuntimeError(f"UNKNOWN_DB_MODE:{settings.DB_MODE}")


__all__ = [
    "BackendRepository",
    "InMemoryBackendRepository",
    "SupabaseBackendRepository",
    "build_repository",
    "default_quota",
]
