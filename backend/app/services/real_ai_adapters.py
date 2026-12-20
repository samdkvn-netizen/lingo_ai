from __future__ import annotations

import base64
import json
import math
import time
from typing import Any

import httpx

from .ai_prompt_engine import check_safety
from .voice_pipeline import LOW_CONFIDENCE_EN, LOW_CONFIDENCE_VI

"""Production real AI adapters for Milestone 3A:
- STT: Groq Whisper (`whisper-large-v3-turbo`)
- LLM: Google Gemini 2.5 Flash (Structured JSON output)
- TTS: OpenAI TTS (`tts-1`) or Google Cloud TTS (`Neural2`)

Security & Privacy invariants:
- API keys are read exclusively from backend environment variables; never logged.
- Audio bytes live in RAM only and are never written to disk.
- Safety check runs locally BEFORE calling any external LLM.
"""

_ALLOWED_EMOTIONS = frozenset({"idle", "happy", "confused", "tease"})


def _retry_request(
    client: httpx.Client,
    method: str,
    url: str,
    *,
    max_attempts: int = 2,
    **kwargs: Any,
) -> httpx.Response:
    last_exc: Exception | None = None
    for attempt in range(max_attempts):
        try:
            resp = client.request(method, url, **kwargs)
            if resp.status_code in (429, 502, 503, 504) and attempt + 1 < max_attempts:
                time.sleep(0.35 * (attempt + 1))
                continue
            return resp
        except (httpx.TimeoutException, httpx.TransportError) as exc:
            last_exc = exc
            if attempt + 1 < max_attempts:
                time.sleep(0.35 * (attempt + 1))
                continue
            raise
    if last_exc is not None:
        raise last_exc
    raise RuntimeError("UNEXPECTED_RETRY_EXIT")


class GroqWhisperSTTAdapter:
    """STT adapter backed by Groq OpenAI-compatible Whisper API."""

    DEFAULT_ENDPOINT = "https://api.groq.com/openai/v1/audio/transcriptions"

    def __init__(
        self,
        api_key: str,
        *,
        model: str = "whisper-large-v3-turbo",
        endpoint: str = DEFAULT_ENDPOINT,
        timeout: float = 15.0,
        client: httpx.Client | None = None,
    ) -> None:
        if not api_key or not api_key.strip():
            raise RuntimeError("MISSING_STT_API_KEY")
        self._api_key = api_key.strip()
        self.model = model
        self.endpoint = endpoint
        self._client = client or httpx.Client(timeout=timeout)
        self._owns_client = client is None

    @staticmethod
    def _detect_audio_filename(audio: bytes) -> tuple[str, str]:
        if audio.startswith(b"RIFF") and b"WAVE" in audio[:16]:
            return "turn.wav", "audio/wav"
        if audio.startswith(b"OggS"):
            return "turn.ogg", "audio/ogg"
        if audio.startswith(b"\x1a\x45\xdf\xa3"):
            return "turn.webm", "audio/webm"
        if audio[4:8] == b"ftyp":
            return "turn.m4a", "audio/mp4"
        return "turn.wav", "audio/wav"

    def transcribe(
        self,
        audio: bytes,
        *,
        vocab_hints: list[str] | None = None,
    ) -> tuple[str, float]:
        if not audio or len(audio) < 16:
            return "", 0.0

        filename, mime = self._detect_audio_filename(audio)
        # Do NOT force `language="en"` so Whisper detects both English answers
        # and Vietnamese learner phrases ("Quên rồi", "Nhắc lại đi").
        form_data: dict[str, str] = {
            "model": self.model,
            "response_format": "verbose_json",
        }
        hints = [str(w).strip() for w in (vocab_hints or []) if str(w).strip()]
        if hints:
            form_data["prompt"] = (
                "Bilingual Vietnamese-English drill. Expected English words/phrases: "
                + ", ".join(hints[:12])
            )

        resp = _retry_request(
            self._client,
            "POST",
            self.endpoint,
            headers={"Authorization": f"Bearer {self._api_key}"},
            data=form_data,
            files={"file": (filename, audio, mime)},
        )
        if resp.status_code >= 400:
            raise RuntimeError(f"STT_PROVIDER_ERROR:{resp.status_code}")

        body = resp.json()
        text = str(body.get("text") or "").strip()
        if not text:
            return "", 0.0

        segments = body.get("segments")
        if isinstance(segments, list) and segments:
            avg_logprobs = [
                float(seg["avg_logprob"])
                for seg in segments
                if isinstance(seg, dict) and isinstance(seg.get("avg_logprob"), (int, float))
            ]
            if avg_logprobs:
                mean_lp = sum(avg_logprobs) / len(avg_logprobs)
                confidence = max(0.0, min(1.0, math.exp(mean_lp)))
                return text, round(confidence, 3)

        return text, 0.9


class GeminiFlashLLMAdapter:
    """LLM adapter backed by Google Gemini 2.5 Flash with JSON contract."""

    DEFAULT_MODEL = "gemini-2.5-flash"

    def __init__(
        self,
        api_key: str,
        *,
        model: str = DEFAULT_MODEL,
        timeout: float = 15.0,
        client: httpx.Client | None = None,
    ) -> None:
        if not api_key or not api_key.strip():
            raise RuntimeError("MISSING_LLM_API_KEY")
        self._api_key = api_key.strip()
        self.model = model
        self._client = client or httpx.Client(timeout=timeout)
        self._owns_client = client is None

    def respond(self, system_prompt: str, user_text: str) -> dict[str, Any]:
        cleaned = (user_text or "").strip()
        if not cleaned:
            return {
                "reply_en": LOW_CONFIDENCE_EN,
                "reply_vi": LOW_CONFIDENCE_VI,
                "emotion": "confused",
                "mispronounced_words": [],
                "suggested_vocab": [],
                "error_tags": [],
            }

        # Run local safety layer BEFORE sending anything to an external LLM.
        safety = check_safety(cleaned)
        if safety:
            return {
                "reply_en": safety["reply_en"],
                "reply_vi": safety["reply_vi"],
                "emotion": "confused",
                "mispronounced_words": [],
                "suggested_vocab": [],
                "error_tags": [],
            }

        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{self.model}:generateContent"
        )
        payload = {
            "system_instruction": {"parts": [{"text": system_prompt}]},
            "contents": [{"role": "user", "parts": [{"text": cleaned}]}],
            "generationConfig": {
                "responseMimeType": "application/json",
                "temperature": 0.6,
                "maxOutputTokens": 400,
            },
        }
        resp = _retry_request(
            self._client,
            "POST",
            url,
            headers={
                "x-goog-api-key": self._api_key,
                "Content-Type": "application/json",
            },
            json=payload,
        )
        if resp.status_code >= 400:
            raise RuntimeError(f"LLM_PROVIDER_ERROR:{resp.status_code}")

        body = resp.json()
        candidates = body.get("candidates") or []
        raw_text = ""
        if candidates and isinstance(candidates[0], dict):
            parts = (candidates[0].get("content") or {}).get("parts") or []
            if parts and isinstance(parts[0], dict):
                raw_text = str(parts[0].get("text") or "").strip()

        parsed: dict[str, Any] = {}
        if raw_text:
            try:
                loaded = json.loads(raw_text)
                if isinstance(loaded, dict):
                    parsed = loaded
            except json.JSONDecodeError:
                parsed = {"reply_en": raw_text, "reply_vi": raw_text}

        emotion = str(parsed.get("emotion") or "happy").strip().lower()
        if emotion not in _ALLOWED_EMOTIONS:
            emotion = "happy"

        return {
            "reply_en": str(parsed.get("reply_en") or "Great job! Tell me more."),
            "reply_vi": str(parsed.get("reply_vi") or "Tốt lắm! Bạn nói thêm chút nữa nhé."),
            "emotion": emotion,
            "mispronounced_words": list(parsed.get("mispronounced_words") or []),
            "suggested_vocab": list(parsed.get("suggested_vocab") or []),
            "suggested_replies": [
                str(item).strip()
                for item in (parsed.get("suggested_replies") or [])
                if str(item).strip()
            ][:3],
            "error_tags": list(parsed.get("error_tags") or []),
        }


class ClientFallbackTTSAdapter:
    """Zero-cost TTS adapter when `TTS_API_KEY` is intentionally empty.

    Returns empty bytes (`b""`) so `VoicePipeline` omits `audio_base64` and
    the Android app plays the reply cleanly via free on-device Google TTS.
    """

    def synthesize(
        self,
        text: str,
        character: str,
        speed: float,
        *,
        english_phrases: list[str] | None = None,
    ) -> bytes:
        _ = (text, character, speed, english_phrases)
        return b""


class OpenAITTSAdapter:
    """TTS adapter backed by OpenAI `/v1/audio/speech` (RAM-only MP3 bytes)."""

    DEFAULT_ENDPOINT = "https://api.openai.com/v1/audio/speech"

    def __init__(
        self,
        api_key: str,
        *,
        model: str = "tts-1",
        endpoint: str = DEFAULT_ENDPOINT,
        timeout: float = 15.0,
        client: httpx.Client | None = None,
    ) -> None:
        if not api_key or not api_key.strip():
            raise RuntimeError("MISSING_TTS_API_KEY")
        self._api_key = api_key.strip()
        self.model = model
        self.endpoint = endpoint
        self._client = client or httpx.Client(timeout=timeout)
        self._owns_client = client is None

    def synthesize(self, text: str, character: str, speed: float) -> bytes:
        cleaned = (text or "").strip()
        if not cleaned:
            return b""
        voice = "onyx" if character == "fox_strict" else "nova"
        clamped_speed = max(0.5, min(1.5, float(speed or 1.0)))
        try:
            resp = _retry_request(
                self._client,
                "POST",
                self.endpoint,
                headers={
                    "Authorization": f"Bearer {self._api_key}",
                    "Content-Type": "application/json",
                },
                json={
                    "model": self.model,
                    "voice": voice,
                    "input": cleaned,
                    "speed": clamped_speed,
                    "response_format": "mp3",
                },
            )
            if resp.status_code >= 400:
                # Return empty bytes so Mobile gracefully falls back to `flutter_tts`.
                return b""
            return resp.content
        except httpx.HTTPError:
            return b""


class GoogleCloudTTSAdapter:
    """TTS adapter backed by Google Cloud Text-to-Speech REST API (RAM-only MP3).

    Uses Vietnamese Neural2 voices (`vi-VN-Neural2-A` Female for Milo,
    `vi-VN-Neural2-D` Male for Rex) with SSML `<lang xml:lang="en-US">`
    wrapping English phrases so bilingual turns sound natural in both languages.
    """

    DEFAULT_ENDPOINT = "https://texttospeech.googleapis.com/v1/text:synthesize"

    def __init__(
        self,
        api_key: str,
        *,
        endpoint: str = DEFAULT_ENDPOINT,
        timeout: float = 15.0,
        client: httpx.Client | None = None,
    ) -> None:
        if not api_key or not api_key.strip():
            raise RuntimeError("MISSING_TTS_API_KEY")
        self._api_key = api_key.strip()
        self.endpoint = endpoint
        self._client = client or httpx.Client(timeout=timeout)
        self._owns_client = client is None

    @staticmethod
    def _escape_xml(text: str) -> str:
        return (
            text.replace("&", "&amp;")
            .replace("<", "&lt;")
            .replace(">", "&gt;")
        )

    @classmethod
    def build_bilingual_ssml(
        cls,
        text: str,
        english_phrases: list[str] | None = None,
    ) -> str:
        escaped = cls._escape_xml(text.strip())
        for phrase in sorted(
            {p.strip() for p in (english_phrases or []) if p and p.strip()},
            key=len,
            reverse=True,
        ):
            esc_phrase = cls._escape_xml(phrase)
            escaped = escaped.replace(
                esc_phrase,
                f'<lang xml:lang="en-US">{esc_phrase}</lang>',
            )
        return f"<speak>{escaped}</speak>"

    def synthesize(
        self,
        text: str,
        character: str,
        speed: float,
        *,
        english_phrases: list[str] | None = None,
    ) -> bytes:
        cleaned = (text or "").strip()
        if not cleaned:
            return b""
        # Female Neural2-A (pitch +1.0, rate 0.94) for Milo;
        # Male Neural2-D (pitch -2.5, rate 0.98) for Rex.
        is_rex = character == "fox_strict"
        voice_name = "vi-VN-Neural2-D" if is_rex else "vi-VN-Neural2-A"
        voice_pitch = -2.5 if is_rex else 1.0
        base_rate = 0.98 if is_rex else 0.94
        clamped_speed = round(
            max(0.5, min(1.5, base_rate * float(speed or 1.0))),
            3,
        )
        ssml = self.build_bilingual_ssml(cleaned, english_phrases=english_phrases)
        try:
            resp = _retry_request(
                self._client,
                "POST",
                self.endpoint,
                headers={
                    "x-goog-api-key": self._api_key,
                    "Content-Type": "application/json",
                },
                json={
                    "input": {"ssml": ssml},
                    "voice": {"languageCode": "vi-VN", "name": voice_name},
                    "audioConfig": {
                        "audioEncoding": "MP3",
                        "speakingRate": clamped_speed,
                        "pitch": voice_pitch,
                    },
                },
            )
            if resp.status_code >= 400:
                return b""
            audio_b64 = resp.json().get("audioContent") or ""
            return base64.b64decode(audio_b64) if audio_b64 else b""
        except (httpx.HTTPError, ValueError):
            return b""
