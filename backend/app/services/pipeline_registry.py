from __future__ import annotations

import threading

from ..config import get_settings
from ..repositories import BackendRepository, build_repository
from .gamification_service import GamificationService
from .leaderboard_service import LeaderboardService
from .quota_service import QuotaService
from .settlement_service import SettlementService
from .contest_service import ContestService
from .feedback_service import FeedbackService
from .social_service import SocialService
from .real_ai_adapters import (
    ClientFallbackTTSAdapter,
    GeminiFlashLLMAdapter,
    GoogleCloudTTSAdapter,
    GroqWhisperSTTAdapter,
    OpenAITTSAdapter,
)
from .voice_pipeline import (
    MockLLMAdapter,
    MockSTTAdapter,
    MockTTSAdapter,
    VoicePipeline,
)

_lock = threading.RLock()
_repository: BackendRepository | None = None
_quota_service: QuotaService | None = None
_pipeline: VoicePipeline | None = None
_gamification_service: GamificationService | None = None
_leaderboard_service: LeaderboardService | None = None
_settlement_service: SettlementService | None = None
_social_service: SocialService | None = None
_contest_service: ContestService | None = None
_feedback_service: FeedbackService | None = None


def get_repository() -> BackendRepository:
    global _repository
    if _repository is None:
        with _lock:
            if _repository is None:
                _repository = build_repository(get_settings())
    return _repository


def get_quota_service() -> QuotaService:
    global _quota_service
    if _quota_service is None:
        with _lock:
            if _quota_service is None:
                _quota_service = QuotaService(get_repository())
    return _quota_service


def get_pipeline() -> VoicePipeline:
    global _pipeline
    if _pipeline is None:
        with _lock:
            if _pipeline is None:
                settings = get_settings()
                if settings.AI_PROVIDER_MODE == "mock":
                    _pipeline = VoicePipeline(
                        MockSTTAdapter(),
                        MockLLMAdapter(),
                        MockTTSAdapter(),
                    )
                elif settings.AI_PROVIDER_MODE == "real":
                    stt = GroqWhisperSTTAdapter(settings.STT_API_KEY)
                    llm = GeminiFlashLLMAdapter(settings.LLM_API_KEY)
                    tts_provider = settings.TTS_PROVIDER.strip().lower()
                    if not settings.TTS_API_KEY.strip():
                        # Allow free on-device Android TTS without crashing with 500.
                        tts = ClientFallbackTTSAdapter()
                    elif tts_provider == "google":
                        tts = GoogleCloudTTSAdapter(settings.TTS_API_KEY)
                    else:
                        tts = OpenAITTSAdapter(settings.TTS_API_KEY)
                    _pipeline = VoicePipeline(stt, llm, tts)
                else:
                    raise RuntimeError(
                        f"UNKNOWN_AI_PROVIDER_MODE:{settings.AI_PROVIDER_MODE}"
                    )
    return _pipeline


def get_gamification_service() -> GamificationService:
    global _gamification_service
    if _gamification_service is None:
        with _lock:
            if _gamification_service is None:
                _gamification_service = GamificationService(get_repository())
    return _gamification_service


def get_leaderboard_service() -> LeaderboardService:
    global _leaderboard_service
    if _leaderboard_service is None:
        with _lock:
            if _leaderboard_service is None:
                _leaderboard_service = LeaderboardService(get_repository())
    return _leaderboard_service


def get_settlement_service() -> SettlementService:
    global _settlement_service
    if _settlement_service is None:
        with _lock:
            if _settlement_service is None:
                _settlement_service = SettlementService(get_repository())
    return _settlement_service


def get_social_service() -> SocialService:
    global _social_service
    if _social_service is None:
        with _lock:
            if _social_service is None:
                _social_service = SocialService(
                    get_repository(),
                    get_gamification_service(),
                )
    return _social_service


def get_contest_service() -> ContestService:
    global _contest_service
    if _contest_service is None:
        with _lock:
            if _contest_service is None:
                _contest_service = ContestService()
    return _contest_service


def get_feedback_service() -> FeedbackService:
    global _feedback_service
    if _feedback_service is None:
        with _lock:
            if _feedback_service is None:
                _feedback_service = FeedbackService()
    return _feedback_service


def reset_registry() -> None:
    """Dispose singletons (used by tests and after config changes)."""
    global _repository, _quota_service, _pipeline
    global _gamification_service, _leaderboard_service, _settlement_service
    global _social_service, _contest_service, _feedback_service
    with _lock:
        if _repository is not None:
            close = getattr(_repository, "close", None)
            if callable(close):
                close()
        _repository = None
        _quota_service = None
        _pipeline = None
        _gamification_service = None
        _leaderboard_service = None
        _settlement_service = None
        _social_service = None
        _contest_service = None
        _feedback_service = None
