from __future__ import annotations

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .config import get_settings
from .routers import account, beta, call, contests, feedback, gamification, journal, quota, social


def create_app() -> FastAPI:
    settings = get_settings()
    application = FastAPI(
        title=settings.APP_NAME,
        version="1.0.0",
        description=(
            "Stateless backend API for LINGO AI. Default stack is 0-cost mock "
            "(in-memory DB, mock STT/LLM/TTS); switch env vars to plug Supabase "
            "and real AI providers."
        ),
    )

    application.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_credentials=False,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    application.include_router(quota.router)
    application.include_router(call.router)
    application.include_router(account.router)
    application.include_router(gamification.router)
    application.include_router(beta.router)
    application.include_router(social.router)
    application.include_router(contests.router)
    application.include_router(journal.router)
    application.include_router(feedback.router)

    @application.get("/health", tags=["system"])
    def health() -> dict[str, str]:
        current = get_settings()
        return {
            "status": "ok",
            "env": current.ENV,
            "auth_mode": current.AUTH_MODE,
            "db_mode": current.DB_MODE,
            "ai_provider_mode": current.AI_PROVIDER_MODE,
        }

    return application


app = create_app()
