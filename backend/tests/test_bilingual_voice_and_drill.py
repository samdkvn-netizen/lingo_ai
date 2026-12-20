from __future__ import annotations

import base64
import json

import httpx

from app.services.ai_prompt_engine import (
    CHARACTER_PERSONALITY_PROMPTS,
    CORE_SAFETY_PROMPT,
    LEARNING_MODE_PROMPT,
    build_system_prompt,
)
from app.services.real_ai_adapters import (
    GoogleCloudTTSAdapter,
    GroqWhisperSTTAdapter,
    OpenAITTSAdapter,
)


def test_bilingual_learning_prompt_and_character_voices() -> None:
    assert "75% tiếng Việt" in LEARNING_MODE_PROMPT
    assert "25% tiếng Anh" in LEARNING_MODE_PROMPT
    assert "RECENT_VOCAB" in LEARNING_MODE_PROMPT

    rex_prompt = build_system_prompt(
        mode="learning",
        character="rex",
        correction_level="strict",
        recent_vocab=["hello", "coffee"],
    )
    assert CORE_SAFETY_PROMPT in rex_prompt
    assert "cà khịa" in CHARACTER_PERSONALITY_PROMPTS["fox_strict"]
    assert "không bao giờ xúc phạm" in CHARACTER_PERSONALITY_PROMPTS["fox_strict"]
    assert "hello" in rex_prompt and "coffee" in rex_prompt

    milo_prompt = build_system_prompt(
        mode="learning",
        character="milo",
        correction_level="gentle",
        recent_vocab=["morning"],
    )
    assert "kiên nhẫn" in CHARACTER_PERSONALITY_PROMPTS["bunny_gentle"]
    assert "dịu dàng" in CHARACTER_PERSONALITY_PROMPTS["bunny_gentle"]
    assert "morning" in milo_prompt


def test_google_cloud_tts_rex_and_milo_voice_tuning() -> None:
    captured: list[dict] = []

    def handler(request: httpx.Request) -> httpx.Response:
        captured.append(json.loads(request.content.decode("utf-8")))
        fake_mp3 = base64.b64encode(b"ID3-fake-mp3").decode("ascii")
        return httpx.Response(200, json={"audioContent": fake_mp3})

    client = httpx.Client(transport=httpx.MockTransport(handler))
    tts = GoogleCloudTTSAdapter(api_key="test-key", client=client)

    rex_bytes = tts.synthesize(
        "Hôm trước học rồi, coffee tiếng Anh đọc sao?",
        character="fox_strict",
        speed=1.0,
        english_phrases=["coffee"],
    )
    milo_bytes = tts.synthesize(
        "Đúng rồi, morning bạn đọc rất rõ!",
        character="bunny_gentle",
        speed=1.0,
        english_phrases=["morning"],
    )

    assert rex_bytes == b"ID3-fake-mp3"
    assert milo_bytes == b"ID3-fake-mp3"
    assert len(captured) == 2

    rex_req, milo_req = captured[0], captured[1]
    assert rex_req["voice"]["name"] == "vi-VN-Neural2-D"
    assert rex_req["audioConfig"]["pitch"] == -2.5
    assert rex_req["audioConfig"]["speakingRate"] == 0.98
    assert '<lang xml:lang="en-US">coffee</lang>' in rex_req["input"]["ssml"]

    assert milo_req["voice"]["name"] == "vi-VN-Neural2-A"
    assert milo_req["audioConfig"]["pitch"] == 1.0
    assert milo_req["audioConfig"]["speakingRate"] == 0.94
    assert '<lang xml:lang="en-US">morning</lang>' in milo_req["input"]["ssml"]


def test_openai_tts_rex_onyx_and_milo_nova() -> None:
    voices: list[str] = []

    def handler(request: httpx.Request) -> httpx.Response:
        payload = json.loads(request.content.decode("utf-8"))
        voices.append(payload["voice"])
        return httpx.Response(200, content=b"mp3-bytes")

    client = httpx.Client(transport=httpx.MockTransport(handler))
    tts = OpenAITTSAdapter(api_key="test-key", client=client)

    assert tts.synthesize("Try again.", "fox_strict", 1.0) == b"mp3-bytes"
    assert tts.synthesize("Great job!", "bunny_gentle", 1.0) == b"mp3-bytes"
    assert voices == ["onyx", "nova"]


def test_groq_whisper_bilingual_without_forced_language() -> None:
    captured_body: list[bytes] = []

    def handler(request: httpx.Request) -> httpx.Response:
        captured_body.append(request.content)
        return httpx.Response(
            200,
            json={"text": "hello coffee", "segments": [{"avg_logprob": -0.1}]},
        )

    client = httpx.Client(transport=httpx.MockTransport(handler))
    stt = GroqWhisperSTTAdapter(api_key="test-key", client=client)
    wav_header = b"RIFF\x24\x00\x00\x00WAVEfmt " + (b"\x00" * 32)
    text, conf = stt.transcribe(wav_header, vocab_hints=["hello", "coffee"])

    assert text == "hello coffee"
    assert conf > 0.8
    raw = captured_body[0].decode("utf-8", errors="ignore")
    assert 'name="language"' not in raw
    assert "hello, coffee" in raw


def test_real_pipeline_allows_empty_tts_api_key_for_client_fallback(monkeypatch) -> None:
    from app.config import get_settings
    from app.services import pipeline_registry
    from app.services.real_ai_adapters import ClientFallbackTTSAdapter

    monkeypatch.setenv("AI_PROVIDER_MODE", "real")
    monkeypatch.setenv("STT_API_KEY", "test-stt-key")
    monkeypatch.setenv("LLM_API_KEY", "test-llm-key")
    monkeypatch.setenv("TTS_PROVIDER", "google")
    monkeypatch.setenv("TTS_API_KEY", "")
    get_settings.cache_clear()
    pipeline_registry.reset_registry()

    pipe = pipeline_registry.get_pipeline()
    assert isinstance(pipe.tts, ClientFallbackTTSAdapter)
    assert pipe.tts.synthesize("Hello", "fox_strict", 1.0) == b""
