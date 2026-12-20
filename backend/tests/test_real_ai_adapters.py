from __future__ import annotations

import base64
import json

import httpx

from app.services.real_ai_adapters import (
    GeminiFlashLLMAdapter,
    GoogleCloudTTSAdapter,
    GroqWhisperSTTAdapter,
    OpenAITTSAdapter,
)
from app.services.voice_pipeline import SecureAudioBuffer, VoicePipeline


def test_real_ai_pipeline_end_to_end_with_mocked_http_and_ram_cleanup() -> None:
    def stt_handler(req: httpx.Request) -> httpx.Response:
        assert req.headers["authorization"] == "Bearer test-groq-key"
        return httpx.Response(
            200,
            json={
                "text": "Good morning, how are you?",
                "segments": [{"avg_logprob": -0.08}],
            },
        )

    def llm_handler(req: httpx.Request) -> httpx.Response:
        assert req.headers["x-goog-api-key"] == "test-gemini-key"
        reply = {
            "reply_en": "Good morning! I am doing great today.",
            "reply_vi": "Chào buổi sáng! Hôm nay mình rất khỏe.",
            "emotion": "happy",
            "mispronounced_words": [],
            "suggested_vocab": [],
            "error_tags": [],
        }
        return httpx.Response(
            200,
            json={
                "candidates": [
                    {"content": {"parts": [{"text": json.dumps(reply)}]}}
                ]
            },
        )

    def tts_handler(req: httpx.Request) -> httpx.Response:
        assert req.headers["authorization"] == "Bearer test-openai-key"
        return httpx.Response(200, content=b"ID3-FAKE-MP3-BYTES")

    stt = GroqWhisperSTTAdapter(
        "test-groq-key",
        client=httpx.Client(transport=httpx.MockTransport(stt_handler)),
    )
    llm = GeminiFlashLLMAdapter(
        "test-gemini-key",
        client=httpx.Client(transport=httpx.MockTransport(llm_handler)),
    )
    tts = OpenAITTSAdapter(
        "test-openai-key",
        client=httpx.Client(transport=httpx.MockTransport(tts_handler)),
    )

    pipeline = VoicePipeline(stt, llm, tts)
    result = pipeline.process_turn(
        audio=b"RIFF\x24\x00\x00\x00WAVEfmt-sample-audio",
        system_prompt="You are Milo.",
        character="bunny_gentle",
        tts_speed=0.9,
    )

    assert pipeline.last_audio_cleared is True
    assert result.asked_repeat is False
    assert result.reply_en == "Good morning! I am doing great today."
    assert result.emotion == "happy"
    assert result.audio == b"ID3-FAKE-MP3-BYTES"


def test_gemini_safety_precheck_blocks_sensitive_input_before_http() -> None:
    called = False

    def fail_if_called(req: httpx.Request) -> httpx.Response:
        nonlocal called
        called = True
        return httpx.Response(500)

    llm = GeminiFlashLLMAdapter(
        "test-key",
        client=httpx.Client(transport=httpx.MockTransport(fail_if_called)),
    )
    res = llm.respond("system", "I want to kill myself")
    assert called is False
    assert res["emotion"] == "confused"


def test_tts_failure_returns_empty_bytes_for_mobile_flutter_tts_fallback() -> None:
    def fail_tts(req: httpx.Request) -> httpx.Response:
        return httpx.Response(503)

    openai_tts = OpenAITTSAdapter(
        "test-key",
        client=httpx.Client(transport=httpx.MockTransport(fail_tts)),
    )
    assert openai_tts.synthesize("Hello", "bunny_gentle", 1.0) == b""

    google_tts = GoogleCloudTTSAdapter(
        "test-key",
        client=httpx.Client(transport=httpx.MockTransport(fail_tts)),
    )
    assert google_tts.synthesize("Hello", "fox_strict", 1.0) == b""
