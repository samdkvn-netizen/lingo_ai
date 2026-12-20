from __future__ import annotations

import json
import re
from typing import Any

import httpx

from .ai_prompt_engine import check_safety

"""Stateless 1-Sentence Daily Journal correction service.

Privacy invariant:
- Never persists user journal entries on the server or logs personal sentences.
- Runs local `check_safety` before calling any external LLM.
- Uses Gemini 2.5 Flash when `AI_PROVIDER_MODE=real` and `LLM_API_KEY` is set;
  otherwise falls back cleanly to a zero-cost deterministic A1-A2 corrector.
"""


def _offline_correct_sentence(sentence: str, character: str) -> dict[str, str]:
    raw = " ".join((sentence or "").strip().split())
    if not raw:
        return {
            "corrected_en": "Today was a good day.",
            "explanation_vi": "Hãy viết 1 câu tiếng Anh ngắn về ngày hôm nay của bạn nhé.",
            "character_comment_vi": (
                "Rex đang chờ câu của bạn đây — viết ngắn thôi cũng được."
                if character == "fox_strict"
                else "Cứ viết 1 câu thật ngắn về hôm nay nhé, Milo sẽ sửa giúp bạn!"
            ),
        }

    corrected = raw
    notes: list[str] = []

    # 1. Fix standalone lowercase 'i' -> 'I'
    fixed_i = re.sub(r"\bi\b", "I", corrected)
    if fixed_i != corrected:
        corrected = fixed_i
        notes.append("Đại từ 'I' trong tiếng Anh luôn viết hoa")

    # 2. Common A1 missing 'to be' patterns: "I very tired" / "Today I very busy"
    fixed_be = re.sub(
        r"\b(I)\s+(very\s+|so\s+|really\s+)?(tired|busy|happy|hungry|sleepy|sad|excited|good|fine|ready|late)\b",
        lambda m: f"I am {m.group(2) or ''}{m.group(3)}",
        corrected,
        flags=re.IGNORECASE,
    )
    if fixed_be != corrected:
        corrected = fixed_be
        notes.append("Cần có động từ 'am' trước tính từ (ví dụ: I am very tired)")

    # 3. Common A1 past tense with 'yesterday'
    if "yesterday" in corrected.lower():
        past_map = {
            r"\bgo\b": "went",
            r"\beat\b": "ate",
            r"\bdrink\b": "drank",
            r"\bwork\b": "worked",
            r"\bstudy\b": "studied",
        }
        for pat, repl in past_map.items():
            updated = re.sub(pat, repl, corrected, flags=re.IGNORECASE)
            if updated != corrected:
                corrected = updated
                notes.append("Có 'yesterday' nên động từ chia ở quá khứ đơn")
                break

    # 4. Capitalize first character & end with punctuation
    if corrected and corrected[0].islower():
        corrected = corrected[0].upper() + corrected[1:]
        notes.append("Viết hoa chữ cái đầu câu")
    if corrected and corrected[-1] not in ".!?":
        corrected = f"{corrected}."

    changed = corrected.lower() != raw.lower()
    if not notes:
        explanation = (
            "Câu của bạn đã tự nhiên và rõ ý rồi!"
            if not changed
            else "Đã chỉnh lại dấu câu và cách diễn đạt cho tự nhiên hơn."
        )
    else:
        explanation = "; ".join(notes[:2]) + "."

    is_rex = character == "fox_strict"
    if not changed:
        comment = (
            "Câu này sạch lỗi đấy. Đừng chủ quan, mai viết dài hơn chút xem nào."
            if is_rex
            else "Câu của bạn viết tự nhiên lắm luôn! Giữ thói quen mỗi ngày 1 câu nhé."
        )
    else:
        comment = (
            "Sai mấy lỗi kinh điển của người mới, nhưng sửa xong nghe ổn hẳn. Đọc lại câu chuẩn đi."
            if is_rex
            else "Ý của bạn rất rõ rồi! Mình chỉnh nhẹ một chút để nghe tự nhiên hơn như người bản xứ nhé."
        )

    return {
        "corrected_en": corrected,
        "explanation_vi": explanation,
        "character_comment_vi": comment,
    }


def correct_journal_sentence(
    sentence: str,
    *,
    character: str = "bunny_gentle",
    ai_provider_mode: str = "mock",
    llm_api_key: str = "",
    client: httpx.Client | None = None,
) -> dict[str, Any]:
    cleaned = (sentence or "").strip()[:280]
    norm_char = "fox_strict" if character.strip().lower() in ("rex", "fox", "fox_strict") else "bunny_gentle"

    # Safety screen runs locally BEFORE any LLM call.
    safety = check_safety(cleaned)
    if safety:
        return {
            "corrected_en": "Today I focused on learning English.",
            "explanation_vi": safety["reply_vi"],
            "character_comment_vi": safety["reply_vi"],
            "source": "safety",
        }

    if ai_provider_mode == "real" and llm_api_key.strip():
        tone = (
            "Rex: nam nghiêm khắc, cà khịa có gu, không tục tĩu/xúc phạm."
            if norm_char == "fox_strict"
            else "Milo: nữ dịu dàng, ấm áp, kiên nhẫn cho người lớn 18+."
        )
        system_prompt = (
            "Bạn là gia sư tiếng Anh A1-A2 cho người Việt trưởng thành. "
            f"Tính cách: {tone} "
            "Sửa 1 câu nhật ký ngắn của người học sang câu tiếng Anh tự nhiên hơn. "
            'CHỈ trả JSON: {"corrected_en": str, "explanation_vi": str (tối đa 1 câu ngắn), '
            '"character_comment_vi": str (tối đa 1 câu đúng tính cách)}.'
        )
        url = (
            "https://generativelanguage.googleapis.com/v1beta/models/"
            "gemini-2.5-flash:generateContent"
        )
        http = client or httpx.Client(timeout=12.0)
        try:
            resp = http.post(
                url,
                headers={
                    "x-goog-api-key": llm_api_key.strip(),
                    "Content-Type": "application/json",
                },
                json={
                    "system_instruction": {"parts": [{"text": system_prompt}]},
                    "contents": [{"role": "user", "parts": [{"text": cleaned}]}],
                    "generationConfig": {
                        "responseMimeType": "application/json",
                        "temperature": 0.4,
                        "maxOutputTokens": 220,
                    },
                },
            )
            if resp.status_code < 400:
                body = resp.json()
                cands = body.get("candidates") or []
                if cands and isinstance(cands[0], dict):
                    parts = (cands[0].get("content") or {}).get("parts") or []
                    if parts and isinstance(parts[0], dict):
                        parsed = json.loads(str(parts[0].get("text") or "{}"))
                        if isinstance(parsed, dict) and parsed.get("corrected_en"):
                            return {
                                "corrected_en": str(parsed["corrected_en"]).strip(),
                                "explanation_vi": str(
                                    parsed.get("explanation_vi")
                                    or "Đã chỉnh câu tự nhiên hơn theo ngữ pháp chuẩn."
                                ).strip(),
                                "character_comment_vi": str(
                                    parsed.get("character_comment_vi") or ""
                                ).strip(),
                                "source": "gemini",
                            }
        except Exception:
            # Graceful fallback to zero-cost offline corrector on timeout/network failure.
            pass
        finally:
            if client is None:
                http.close()

    fallback = _offline_correct_sentence(cleaned, norm_char)
    return {**fallback, "source": "offline"}
