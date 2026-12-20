from __future__ import annotations

import base64
import json
from dataclasses import dataclass, field
from typing import Any, Protocol

from .ai_prompt_engine import check_safety

"""Voice pipeline: STT -> LLM -> TTS (adapter pattern).

Privacy invariants:
- Audio lives in RAM only. `SecureAudioBuffer.clear()` zeroes it in a
  `finally` block immediately after STT (or after the turn when text is
  supplied directly for testing).
- If STT confidence is below the threshold, the LLM is NOT called and the
  learner gets a gentle "please repeat" reply with emotion `confused`.
"""

LOW_CONFIDENCE_EN = "Sorry, I didn't catch that. Could you say it again, slowly?"
LOW_CONFIDENCE_VI = "Mình nghe chưa rõ, bạn nói lại chậm hơn chút nhé!"


class STTAdapter(Protocol):
    def transcribe(self, audio: bytes) -> tuple[str, float]:
        """Return `(text, confidence)` with confidence in 0..1."""


class LLMAdapter(Protocol):
    def respond(self, system_prompt: str, user_text: str) -> dict[str, Any]:
        """Return the JSON contract: reply_en, reply_vi, emotion, ..."""


class TTSAdapter(Protocol):
    def synthesize(self, text: str, character: str, speed: float) -> bytes:
        """Return audio bytes (RAM-only, streamed to the client, never stored)."""


class SecureAudioBuffer:
    """A bytearray wrapper that can be zeroed and emptied deterministically."""

    def __init__(self, data: bytes | bytearray | None = None) -> None:
        self._buffer = bytearray(data or b"")

    def read(self) -> bytes:
        return bytes(self._buffer)

    def clear(self) -> None:
        for index in range(len(self._buffer)):
            self._buffer[index] = 0
        self._buffer.clear()

    @property
    def size(self) -> int:
        return len(self._buffer)

    @property
    def is_cleared(self) -> bool:
        return len(self._buffer) == 0


# ---------------------------------------------------------------------------
# Mock adapters - 0-cost end-to-end development stack
# ---------------------------------------------------------------------------
class MockSTTAdapter:
    """Deterministic STT: non-empty audio maps to a fixed phrase/confidence."""

    def __init__(
        self,
        fixed_text: str = "hello how are you",
        fixed_confidence: float = 0.95,
    ) -> None:
        self.fixed_text = fixed_text
        self.fixed_confidence = fixed_confidence

    def transcribe(self, audio: bytes) -> tuple[str, float]:
        if not audio:
            return "", 0.0
        return self.fixed_text, self.fixed_confidence


class MockLLMAdapter:
    """Rule-based LLM that respects safety, mode and character layers."""

    def respond(self, system_prompt: str, user_text: str) -> dict[str, Any]:
        text = (user_text or "").strip()
        if not text:
            return {
                "reply_en": LOW_CONFIDENCE_EN,
                "reply_vi": LOW_CONFIDENCE_VI,
                "emotion": "confused",
                "mispronounced_words": [],
                "suggested_vocab": [],
                "error_tags": [],
            }

        safety = check_safety(text)
        if safety:
            return {
                "reply_en": safety["reply_en"],
                "reply_vi": safety["reply_vi"],
                "emotion": "idle",
                "mispronounced_words": [],
                "suggested_vocab": [],
                "error_tags": [],
                "safety_category": safety["category"],
            }

        is_companion = "MODE: COMPANION" in system_prompt
        is_rex = "CHARACTER: Rex" in system_prompt

        if is_companion:
            if is_rex:
                reply_en = "Haha, that sounds fun! Tell me more, I'm listening."
                reply_vi = "Haha, nghe vui đấy! Kể mình nghe thêm đi."
                emotion = "playful_tease"
            else:
                reply_en = "That sounds lovely! I'm happy to chat with you."
                reply_vi = "Nghe dễ thương quá! Mình rất vui được trò chuyện với bạn."
                emotion = "happy"
            return {
                "reply_en": reply_en,
                "reply_vi": reply_vi,
                "emotion": emotion,
                "mispronounced_words": [],
                "suggested_vocab": [],
                "error_tags": [],
            }

        # Learning mode: short tutor-style reply.
        if is_rex:
            reply_en = "Not bad! Try that sentence once more, a little sharper."
            reply_vi = "Không tệ! Thử lại câu đó một lần nữa, rõ và dứt khoát hơn nhé."
            emotion = "playful_tease"
        else:
            reply_en = "Nice try! You said that clearly. Let's practice once more."
            reply_vi = "Bạn nói khá rõ rồi! Mình luyện thêm một lần nữa nhé."
            emotion = "happy"
        return {
            "reply_en": reply_en,
            "reply_vi": reply_vi,
            "emotion": emotion,
            "mispronounced_words": [],
            "suggested_vocab": [{"word": "practice", "meaning_vi": "luyện tập"}],
            "error_tags": [],
        }


class MockTTSAdapter:
    """Returns deterministic placeholder bytes; the app never persists them."""

    def synthesize(self, text: str, character: str, speed: float = 1.0) -> bytes:
        return f"[mock-tts|{character}|{speed}] {text}".encode("utf-8")


# Backwards-compatible aliases for earlier imports.
MockSTT = MockSTTAdapter
MockLLM = MockLLMAdapter
MockTTS = MockTTSAdapter


# ---------------------------------------------------------------------------
# Pipeline
# ---------------------------------------------------------------------------
@dataclass
class TurnResult:
    reply_en: str
    reply_vi: str
    emotion: str
    audio: bytes = b""
    character: str = "bunny_gentle"
    tts_speed: float = 1.0
    mispronounced_words: list[dict[str, Any]] = field(default_factory=list)
    suggested_vocab: list[dict[str, Any]] = field(default_factory=list)
    suggested_replies: list[str] = field(default_factory=list)
    error_tags: list[str] = field(default_factory=list)
    asked_repeat: bool = False
    safety_category: str | None = None

    def to_response(self) -> dict[str, Any]:
        audio_base64 = (
            base64.b64encode(self.audio).decode("ascii") if self.audio else None
        )
        return {
            "reply_en": self.reply_en,
            "reply_vi": self.reply_vi,
            "emotion": self.emotion,
            "audio_base64": audio_base64,
            "audio_mime": "audio/mpeg" if self.audio else None,
            "tts_hint": (
                {
                    "provider": "mock",
                    "character": self.character,
                    "speed": self.tts_speed,
                    "text": self.reply_en,
                    "mime": "audio/mpeg",
                }
                if self.audio
                else None
            ),
            "mispronounced_words": self.mispronounced_words,
            "suggested_vocab": self.suggested_vocab,
            "suggested_replies": self.suggested_replies,
            "error_tags": self.error_tags,
            "asked_repeat": self.asked_repeat,
            "safety_category": self.safety_category,
        }


class VoicePipeline:
    CONFIDENCE_THRESHOLD = 0.60

    def __init__(self, stt: STTAdapter, llm: LLMAdapter, tts: TTSAdapter) -> None:
        self.stt = stt
        self.llm = llm
        self.tts = tts
        self.last_audio_cleared = True
        self._last_buffer: SecureAudioBuffer | None = None

    @staticmethod
    def _repeat_result() -> TurnResult:
        return TurnResult(
            reply_en=LOW_CONFIDENCE_EN,
            reply_vi=LOW_CONFIDENCE_VI,
            emotion="confused",
            asked_repeat=True,
        )

    def process_turn(
        self,
        audio: bytes | None,
        system_prompt: str,
        character: str = "bunny_gentle",
        tts_speed: float = 1.0,
        text_override: str | None = None,
    ) -> TurnResult:
        buffer = SecureAudioBuffer(audio)
        self._last_buffer = buffer
        audio = None  # drop the caller's reference from this frame

        try:
            if text_override is not None:
                # Local/Postman testing path: no audio involved at all.
                text = text_override.strip()
                confidence = 1.0 if text else 0.0
            else:
                try:
                    raw = buffer.read()
                    try:
                        text, confidence = self.stt.transcribe(raw)
                    finally:
                        # Delete the temporary bytes copy immediately.
                        raw = b""
                        del raw
                finally:
                    # Hard-delete the audio buffer as soon as STT is done.
                    buffer.clear()
                    self.last_audio_cleared = buffer.is_cleared
        finally:
            buffer.clear()
            self.last_audio_cleared = buffer.is_cleared

        if confidence < self.CONFIDENCE_THRESHOLD or not text.strip():
            # Never guess: skip the LLM entirely.
            return self._repeat_result()

        reply = self.llm.respond(system_prompt, text)
        if isinstance(reply, str):
            reply = json.loads(reply)
        if not isinstance(reply, dict):
            raise ValueError("INVALID_LLM_RESPONSE")

        reply_en = str(reply.get("reply_en", "")).strip()
        reply_vi = str(reply.get("reply_vi", "")).strip()
        if not reply_en:
            raise ValueError("INVALID_LLM_RESPONSE:missing_reply_en")

        tts_audio = self.tts.synthesize(reply_en, character, tts_speed)
        return TurnResult(
            reply_en=reply_en,
            reply_vi=reply_vi,
            emotion=str(reply.get("emotion", "idle")),
            audio=tts_audio,
            character=character,
            tts_speed=tts_speed,
            mispronounced_words=list(reply.get("mispronounced_words") or []),
            suggested_vocab=list(reply.get("suggested_vocab") or []),
            suggested_replies=[str(s).strip() for s in (reply.get("suggested_replies") or []) if str(s).strip()][:3],
            error_tags=list(reply.get("error_tags") or []),
            asked_repeat=False,
            safety_category=reply.get("safety_category"),
        )
