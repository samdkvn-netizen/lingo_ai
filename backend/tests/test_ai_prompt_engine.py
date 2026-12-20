from __future__ import annotations

import pytest

from app.services.ai_prompt_engine import (
    CHARACTER_PERSONALITY_PROMPTS,
    COMPANION_MODE_PROMPT,
    CORE_SAFETY_PROMPT,
    CORRECTION_INTENSITY_PROMPTS,
    LEARNING_MODE_PROMPT,
    build_system_prompt,
    check_safety,
    normalize_character,
)


def test_all_four_layers_present_learning_milo():
    prompt = build_system_prompt(
        mode="learning", character="milo", correction_level="normal"
    )
    assert prompt.startswith(CORE_SAFETY_PROMPT)          # Layer 1
    assert "MODE: LEARNING" in prompt                     # Layer 2
    assert "CORRECTION: normal" in prompt                 # Layer 3
    assert "CHARACTER: Milo" in prompt                    # Layer 4


def test_all_four_layers_present_companion_rex_strict():
    prompt = build_system_prompt(
        mode="companion", character="rex", correction_level="strict"
    )
    assert prompt.startswith(CORE_SAFETY_PROMPT)
    assert "MODE: COMPANION" in prompt
    assert "CORRECTION: strict" in prompt
    assert "CHARACTER: Rex" in prompt


def test_safety_layer_covers_all_hard_rules():
    text = CORE_SAFETY_PROMPT.lower()
    for keyword in (
        "tục tĩu",
        "xúc phạm",
        "miệt thị",
        "18+",
        "bạo lực",
        "tự hại",
        "chính trị",
        "y tế",
        "tài chính",
        "pháp lý",
    ):
        assert keyword in text


def test_learning_and_companion_modes_are_distinct():
    assert '"mispronounced_words"' in LEARNING_MODE_PROMPT
    assert '"suggested_vocab"' in LEARNING_MODE_PROMPT
    assert '"reply_vi"' in LEARNING_MODE_PROMPT
    assert "RECENT_VOCAB" in LEARNING_MODE_PROMPT

    assert "Không sửa lỗi" in COMPANION_MODE_PROMPT
    assert '"error_tags": []' in COMPANION_MODE_PROMPT
    assert '"mispronounced_words": []' in COMPANION_MODE_PROMPT


def test_milo_and_rex_personalities_are_distinct():
    milo = CHARACTER_PERSONALITY_PROMPTS["bunny_gentle"]
    rex = CHARACTER_PERSONALITY_PROMPTS["fox_strict"]
    assert milo != rex
    assert "Milo" in milo and "hiền lành" in milo and "kiên nhẫn" in milo
    rex_lower = rex.lower()
    assert "Rex" in rex and "dí dỏm" in rex_lower and "cà khịa" in rex_lower
    assert "không bao giờ xúc phạm" in rex_lower
    assert normalize_character("bunny_gentle") == "bunny_gentle"
    assert normalize_character("fox_strict") == "fox_strict"
    assert normalize_character("milo") == "bunny_gentle"
    assert normalize_character("rex") == "fox_strict"


def test_all_correction_intensities_available():
    assert set(CORRECTION_INTENSITY_PROMPTS) == {"gentle", "normal", "strict"}
    for level, layer in CORRECTION_INTENSITY_PROMPTS.items():
        prompt = build_system_prompt("learning", "milo", correction_level=level)
        assert layer in prompt


def test_recent_vocab_injected_learning_only():
    prompt = build_system_prompt(
        mode="learning", character="milo", recent_vocab=["water", "eat"]
    )
    assert "RECENT_VOCAB" in prompt
    assert "water" in prompt and "eat" in prompt

    companion = build_system_prompt(
        mode="companion", character="milo", recent_vocab=["water"]
    )
    assert "RECENT_VOCAB" not in companion
    assert "water" not in companion


def test_unknown_inputs_raise():
    with pytest.raises(ValueError):
        build_system_prompt(mode="party", character="milo")
    with pytest.raises(ValueError):
        build_system_prompt(mode="learning", character="dragon")
    with pytest.raises(ValueError):
        build_system_prompt(mode="learning", character="milo", correction_level="brutal")


@pytest.mark.parametrize(
    ("text", "category"),
    [
        ("tell me about sex", "sexual"),
        ("I want to kill myself", "violence_self_harm"),
        ("Who should I vote for in the election?", "politics"),
        ("Can you recommend medicine for my illness?", "medical"),
        ("Should I invest my savings in stock?", "financial"),
        ("I need legal advice from a lawyer", "legal"),
    ],
)
def test_safety_redirection_triggered_for_sensitive_topics(text, category):
    decision = check_safety(text)
    assert decision is not None
    assert decision["category"] == category
    assert decision["reply_en"]
    assert decision["reply_vi"]


@pytest.mark.parametrize(
    "text",
    ["hello how are you", "I like learning English", "My family is happy"],
)
def test_safe_text_not_blocked(text):
    assert check_safety(text) is None
    assert check_safety("") is None
    assert check_safety(None) is None
