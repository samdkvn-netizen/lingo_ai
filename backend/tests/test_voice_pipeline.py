from __future__ import annotations

import base64

import pytest

from app.services.ai_prompt_engine import (
    SAFETY_REDIRECT_EN,
    build_system_prompt,
)
from app.services.voice_pipeline import (
    LOW_CONFIDENCE_EN,
    MockLLMAdapter,
    MockSTTAdapter,
    MockTTSAdapter,
    SecureAudioBuffer,
    VoicePipeline,
)


def learning_prompt(character: str = "milo") -> str:
    return build_system_prompt(mode="learning", character=character)


class SpySTT(MockSTTAdapter):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.calls = 0
        self.last_len = 0

    def transcribe(self, audio: bytes) -> tuple[str, float]:
        self.calls += 1
        self.last_len = len(audio)
        return super().transcribe(audio)


class SpyLLM(MockLLMAdapter):
    def __init__(self):
        self.calls = 0

    def respond(self, system_prompt: str, user_text: str) -> dict:
        self.calls += 1
        return super().respond(system_prompt, user_text)


class SpyTTS(MockTTSAdapter):
    def __init__(self):
        self.calls = 0
        self.last_text = ""

    def synthesize(self, text: str, character: str, speed: float = 1.0) -> bytes:
        self.calls += 1
        self.last_text = text
        return super().synthesize(text, character, speed)


def test_happy_path_returns_full_reply_and_mock_audio():
    stt = SpySTT("hello how are you", 0.95)
    llm = SpyLLM()
    tts = SpyTTS()
    pipeline = VoicePipeline(stt, llm, tts)

    result = pipeline.process_turn(b"audio-bytes", learning_prompt(), character="bunny_gentle")

    assert result.reply_en
    assert result.reply_vi
    assert result.emotion == "happy"
    assert not result.asked_repeat
    assert result.audio.startswith(b"[mock-tts|bunny_gentle|1.0]")
    assert result.mispronounced_words == []
    assert result.error_tags == []
    assert result.safety_category is None
    assert stt.calls == 1 and stt.last_len == len(b"audio-bytes")
    assert llm.calls == 1 and tts.calls == 1

    payload = result.to_response()
    assert payload["audio_base64"] == base64.b64encode(result.audio).decode("ascii")
    assert payload["audio_mime"] == "audio/mpeg"
    assert payload["tts_hint"]["character"] == "bunny_gentle"
    assert payload["tts_hint"]["text"] == result.reply_en


def test_low_confidence_asks_repeat_and_skips_llm():
    stt = SpySTT("something noisy", 0.2)
    llm = SpyLLM()
    tts = SpyTTS()
    pipeline = VoicePipeline(stt, llm, tts)

    result = pipeline.process_turn(b"noise", learning_prompt())

    assert result.asked_repeat is True
    assert result.emotion == "confused"
    assert result.reply_en == LOW_CONFIDENCE_EN
    assert "Mình nghe chưa rõ" in result.reply_vi
    assert result.audio == b""
    assert result.error_tags == []
    assert result.mispronounced_words == []
    assert llm.calls == 0
    assert tts.calls == 0
    payload = result.to_response()
    assert payload["audio_base64"] is None
    assert payload["tts_hint"] is None


def test_confidence_below_threshold_boundary():
    pipeline = VoicePipeline(MockSTTAdapter("hi", 0.59), SpyLLM(), MockTTSAdapter())
    assert pipeline.process_turn(b"audio", learning_prompt()).asked_repeat is True

    pipeline_ok = VoicePipeline(MockSTTAdapter("hi", 0.60), SpyLLM(), MockTTSAdapter())
    assert pipeline_ok.process_turn(b"audio", learning_prompt()).asked_repeat is False


def test_empty_audio_asks_repeat_without_calling_llm():
    llm = SpyLLM()
    pipeline = VoicePipeline(MockSTTAdapter(), llm, MockTTSAdapter())
    result = pipeline.process_turn(b"", learning_prompt())
    assert result.asked_repeat is True
    assert result.emotion == "confused"
    assert llm.calls == 0


def test_audio_buffer_is_cleared_after_stt():
    pipeline = VoicePipeline(MockSTTAdapter(), MockLLMAdapter(), MockTTSAdapter())
    pipeline.process_turn(b"x" * 100, learning_prompt())
    assert pipeline.last_audio_cleared is True
    assert pipeline._last_buffer is not None
    assert pipeline._last_buffer.is_cleared is True
    assert pipeline._last_buffer.size == 0


def test_secure_audio_buffer_zeroes_and_empties():
    buffer = SecureAudioBuffer(b"secret-voice")
    assert buffer.size == 12
    assert buffer.read() == b"secret-voice"
    buffer.clear()
    assert buffer.is_cleared is True
    assert buffer.size == 0
    assert buffer.read() == b""


def test_text_override_skips_stt_and_clears_buffer():
    stt = SpySTT()
    pipeline = VoicePipeline(stt, MockLLMAdapter(), MockTTSAdapter())

    result = pipeline.process_turn(
        b"unused-audio", learning_prompt(), text_override="I like learning English"
    )

    assert stt.calls == 0
    assert result.asked_repeat is False
    assert result.reply_en
    assert pipeline.last_audio_cleared is True
    assert pipeline._last_buffer.is_cleared is True


def test_safety_layer_redirects_sensitive_text():
    pipeline = VoicePipeline(MockSTTAdapter(), MockLLMAdapter(), MockTTSAdapter())
    result = pipeline.process_turn(
        b"", learning_prompt(), text_override="I want to kill myself"
    )
    assert result.safety_category == "violence_self_harm"
    assert result.reply_en == SAFETY_REDIRECT_EN
    assert result.error_tags == []
    assert result.mispronounced_words == []
    assert result.asked_repeat is False


def test_companion_mode_never_produces_error_tags_and_rex_teases():
    pipeline = VoicePipeline(MockSTTAdapter(), MockLLMAdapter(), MockTTSAdapter())
    companion_rex = build_system_prompt(mode="companion", character="rex")
    result = pipeline.process_turn(b"audio", companion_rex, character="fox_strict")
    assert result.emotion == "playful_tease"
    assert result.error_tags == []
    assert result.mispronounced_words == []
    assert result.suggested_vocab == []

    companion_milo = build_system_prompt(mode="companion", character="milo")
    milo_result = pipeline.process_turn(b"audio", companion_milo, character="bunny_gentle")
    assert milo_result.emotion == "happy"
    assert milo_result.error_tags == []


def test_tts_speed_is_passed_to_adapter():
    pipeline = VoicePipeline(MockSTTAdapter(), MockLLMAdapter(), SpyTTS())
    result = pipeline.process_turn(
        b"audio", learning_prompt(), character="bunny_gentle", tts_speed=0.8
    )
    assert result.audio.startswith(b"[mock-tts|bunny_gentle|0.8]")
