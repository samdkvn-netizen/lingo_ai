import json
import sys
from pathlib import Path

REQUIRED_FIELDS = (
    "id",
    "language_code",
    "cefr_level",
    "topic",
    "day_index",
    "word",
    "phonetic_ipa",
    "part_of_speech",
    "meaning_vi",
    "example_sentence",
    "example_translation_vi",
    "is_verified",
)
VALID_CEFR_LEVELS = {"A1", "A2", "B1", "B2", "C1", "C2"}


def validate_vocab_pack(path: Path, expected_count: int = 300) -> dict:
    """Validate vocabulary JSON pack and return summary dict.

    Raises ValueError with clear details if any validation rule fails,
    including listing all duplicate (language_code, word, part_of_speech) tuples.
    """
    raw = path.read_text(encoding="utf-8")
    data = json.loads(raw)

    if not isinstance(data, dict) or "words" not in data or not isinstance(data["words"], list):
        raise ValueError("Invalid pack structure: root must be a JSON object with a 'words' list.")

    words = data["words"]
    pack_lang = data.get("language_code", "en")

    if expected_count is not None and len(words) != expected_count:
        raise ValueError(f"Expected {expected_count} words, found {len(words)}.")

    seen_keys: dict[tuple[str, str, str], str] = {}
    seen_ids: set[str] = set()
    duplicates: list[tuple[str, str, str, str, str]] = []
    missing_errors: list[str] = []
    days: dict[int, int] = {}
    topics: dict[str, int] = {}

    for idx, item in enumerate(words):
        if not isinstance(item, dict):
            missing_errors.append(f"Item #{idx} is not a JSON object.")
            continue

        for field in REQUIRED_FIELDS:
            if field not in item:
                missing_errors.append(f"Item #{idx} ({item.get('id', '?')}): missing field '{field}'.")
            elif field != "is_verified" and field != "day_index":
                val = item[field]
                if not isinstance(val, str) or not val.strip():
                    missing_errors.append(
                        f"Item #{idx} ({item.get('id', '?')}): field '{field}' must be a non-empty string."
                    )

        item_id = str(item.get("id", ""))
        if item_id in seen_ids:
            missing_errors.append(f"Duplicate id '{item_id}' at index {idx}.")
        seen_ids.add(item_id)

        cefr = item.get("cefr_level")
        if cefr not in VALID_CEFR_LEVELS:
            missing_errors.append(f"Item {item_id}: invalid cefr_level '{cefr}'.")

        day_idx = item.get("day_index")
        if not isinstance(day_idx, int) or day_idx < 1:
            missing_errors.append(f"Item {item_id}: invalid day_index '{day_idx}'.")
        else:
            days[day_idx] = days.get(day_idx, 0) + 1

        topic = str(item.get("topic", ""))
        topics[topic] = topics.get(topic, 0) + 1

        if not isinstance(item.get("is_verified"), bool):
            missing_errors.append(f"Item {item_id}: 'is_verified' must be boolean.")

        lang = str(item.get("language_code", pack_lang)).strip().lower()
        word = str(item.get("word", "")).strip().lower()
        pos = str(item.get("part_of_speech", "")).strip().lower()
        key = (lang, word, pos)
        if key in seen_keys:
            duplicates.append((lang, word, pos, seen_keys[key], item_id))
        else:
            seen_keys[key] = item_id

    if duplicates:
        dup_lines = "\n".join(
            f"  - ({lang}, '{word}', {pos}): {first_id} vs {dup_id}"
            for lang, word, pos, first_id, dup_id in duplicates
        )
        raise ValueError(f"Duplicate (language_code, word, part_of_speech) detected:\n{dup_lines}")

    if missing_errors:
        raise ValueError("Validation errors:\n  " + "\n  ".join(missing_errors[:20]))

    verified_count = sum(1 for w in words if w.get("is_verified") is True)
    return {
        "pack_id": data.get("pack_id"),
        "content_version": data.get("content_version"),
        "total_words": len(words),
        "days_count": len(days),
        "topics_count": len(topics),
        "verified_count": verified_count,
        "unverified_count": len(words) - verified_count,
    }


def main() -> int:
    target = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("content/vocab_en_a1_a2_beta_300.json")
    summary = validate_vocab_pack(target, expected_count=300)
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
