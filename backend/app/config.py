from __future__ import annotations

import os
from functools import lru_cache

from dotenv import load_dotenv

load_dotenv()


def _int_env(name: str, default: int) -> int:
    raw = os.getenv(name)
    if raw is None or not raw.strip():
        return default
    try:
        return int(raw)
    except ValueError as exc:
        raise RuntimeError(f"INVALID_ENV_INT:{name}={raw!r}") from exc


class Settings:
    """Runtime configuration.

    Every value comes from the environment (or `.env`). No API key, JWT
    secret or Supabase credential is ever hardcoded here.
    """

    def __init__(self) -> None:
        # Runtime mode: `dev` is the only environment where mock auth is allowed.
        self.APP_NAME: str = os.getenv("APP_NAME", "LINGO AI API")
        self.ENV: str = os.getenv("ENV", "dev").strip().lower()

        # Adapter switches. Defaults are the 0-cost mock stack.
        self.AUTH_MODE: str = os.getenv("AUTH_MODE", "mock").strip().lower()  # mock | supabase
        self.DB_MODE: str = os.getenv("DB_MODE", "memory").strip().lower()  # memory | supabase
        self.AI_PROVIDER_MODE: str = os.getenv("AI_PROVIDER_MODE", "mock").strip().lower()  # mock | real

        # Supabase (server-side only; never ship these to mobile/).
        self.SUPABASE_URL: str = os.getenv("SUPABASE_URL", "").strip().rstrip("/")
        self.SUPABASE_SERVICE_ROLE_KEY: str = os.getenv("SUPABASE_SERVICE_ROLE_KEY", "").strip()
        self.SUPABASE_JWT_SECRET: str = os.getenv("SUPABASE_JWT_SECRET", "").strip()
        self.SUPABASE_JWT_ALGORITHM: str = os.getenv("SUPABASE_JWT_ALGORITHM", "HS256").strip()
        self.SUPABASE_JWT_AUDIENCE: str = os.getenv("SUPABASE_JWT_AUDIENCE", "authenticated").strip()

        # AI provider names (used when AI_PROVIDER_MODE=real).
        self.STT_PROVIDER: str = os.getenv("STT_PROVIDER", "mock").strip()
        self.LLM_PROVIDER: str = os.getenv("LLM_PROVIDER", "mock").strip()
        self.TTS_PROVIDER: str = os.getenv("TTS_PROVIDER", "mock").strip()
        self.STT_API_KEY: str = os.getenv("STT_API_KEY", "").strip()
        self.LLM_API_KEY: str = os.getenv("LLM_API_KEY", "").strip()
        self.TTS_API_KEY: str = os.getenv("TTS_API_KEY", "").strip()

        # Free tier guardrails (MVP Closed Beta: 10 minutes / 3 calls per day).
        self.FREE_DAILY_CALL_SECONDS: int = _int_env("FREE_DAILY_CALL_SECONDS", 600)
        raw_call_count = os.getenv("FREE_DAILY_CALL_COUNT")
        if raw_call_count is not None and raw_call_count.strip():
            self.FREE_DAILY_CALL_MAX_COUNT: int = _int_env("FREE_DAILY_CALL_COUNT", 3)
        else:
            self.FREE_DAILY_CALL_MAX_COUNT: int = _int_env("FREE_DAILY_CALL_MAX_COUNT", 3)

        # Privacy / transport limits.
        self.MAX_AUDIO_BYTES: int = _int_env("MAX_AUDIO_BYTES", 10 * 1024 * 1024)
        self.LOCAL_REPORT_RETENTION_DAYS_MIN: int = _int_env("LOCAL_REPORT_RETENTION_DAYS_MIN", 7)
        self.LOCAL_REPORT_RETENTION_DAYS_MAX: int = _int_env("LOCAL_REPORT_RETENTION_DAYS_MAX", 30)

        # CORS: comma-separated origins, or `*` for local development.
        self.CORS_ALLOW_ORIGINS: str = os.getenv("CORS_ALLOW_ORIGINS", "*").strip()

        # Admin settlement endpoint key (read from env; never hardcoded).
        self.ADMIN_API_KEY: str = os.getenv("ADMIN_API_KEY", "").strip()

        # Optional Telegram Bot alert for Mini Boss feedback (fail-open, 0-cost).
        self.TELEGRAM_BOT_TOKEN: str = os.getenv("TELEGRAM_BOT_TOKEN", "").strip()
        self.TELEGRAM_FEEDBACK_CHAT_ID: str = os.getenv("TELEGRAM_FEEDBACK_CHAT_ID", "").strip()

    @property
    def is_dev(self) -> bool:
        return self.ENV == "dev"

    @property
    def cors_origins(self) -> list[str]:
        if self.CORS_ALLOW_ORIGINS == "*":
            return ["*"]
        return [origin.strip() for origin in self.CORS_ALLOW_ORIGINS.split(",") if origin.strip()]


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    return Settings()
