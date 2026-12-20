from __future__ import annotations

import json

import httpx

from app.services.journal_service import correct_journal_sentence


def test_offline_corrector_fixes_missing_to_be_and_capitalization() -> None:
    res = correct_journal_sentence(
        "today i very tired",
        character="rex",
        ai_provider_mode="mock",
    )
    assert res["source"] == "offline"
    assert res["corrected_en"] == "Today I am very tired."
    assert "am" in res["explanation_vi"]
    assert res["character_comment_vi"]


def test_offline_corrector_blocks_sensitive_content() -> None:
    res = correct_journal_sentence(
        "I want medical diagnosis for my chest pain",
        character="milo",
        ai_provider_mode="mock",
    )
    assert res["source"] == "safety"
    assert "Chủ đề này" in res["explanation_vi"] or "mình" in res["explanation_vi"].lower()


def test_gemini_mode_parses_structured_correction() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(
            200,
            json={
                "candidates": [
                    {
                        "content": {
                            "parts": [
                                {
                                    "text": json.dumps(
                                        {
                                            "corrected_en": "I'm really tired today.",
                                            "explanation_vi": "Thêm động từ 'am' và dùng 'really tired' cho tự nhiên.",
                                            "character_comment_vi": "Cố lên nhé, câu này rất gần đúng rồi!",
                                        }
                                    )
                                }
                            ]
                        }
                    }
                ]
            },
        )

    client = httpx.Client(transport=httpx.MockTransport(handler))
    res = correct_journal_sentence(
        "Today I very tired",
        character="milo",
        ai_provider_mode="real",
        llm_api_key="test-key",
        client=client,
    )
    assert res["source"] == "gemini"
    assert res["corrected_en"] == "I'm really tired today."
    assert "am" in res["explanation_vi"]
