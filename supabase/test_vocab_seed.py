import json
import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "content"))
sys.path.insert(0, str(REPO_ROOT / "supabase"))

import seed_vocab  # noqa: E402
import validate_vocab  # noqa: E402


class TestVocabPackAndSeed(unittest.TestCase):
    def test_content_and_mobile_packs_are_valid_and_identical(self) -> None:
        content_pack = REPO_ROOT / "content" / "vocab_en_a1_a2_beta_300.json"
        mobile_pack = REPO_ROOT / "mobile" / "assets" / "data" / "vocab_en_a1_a2_beta_300.json"

        self.assertTrue(content_pack.is_file())
        self.assertTrue(mobile_pack.is_file())
        self.assertEqual(
            content_pack.read_text(encoding="utf-8"),
            mobile_pack.read_text(encoding="utf-8"),
        )

        summary = validate_vocab.validate_vocab_pack(content_pack, expected_count=300)
        self.assertEqual(summary["total_words"], 300)
        self.assertEqual(summary["days_count"], 30)
        self.assertEqual(summary["topics_count"], 15)
        self.assertEqual(summary["content_version"], 2)
        self.assertEqual(summary["verified_count"], 300)
        self.assertEqual(summary["unverified_count"], 0)

    def test_duplicate_detection_stops_and_reports_duplicates(self) -> None:
        sample = {
            "pack_id": "dup_pack",
            "language_code": "en",
            "content_version": 1,
            "words": [
                {
                    "id": "w001",
                    "language_code": "en",
                    "cefr_level": "A1",
                    "topic": "greetings",
                    "day_index": 1,
                    "word": "hello",
                    "phonetic_ipa": "/həˈloʊ/",
                    "part_of_speech": "interjection",
                    "meaning_vi": "xin chào",
                    "example_sentence": "Hello!",
                    "example_translation_vi": "Xin chào!",
                    "is_verified": False,
                },
                {
                    "id": "w002",
                    "language_code": "en",
                    "cefr_level": "A1",
                    "topic": "greetings",
                    "day_index": 1,
                    "word": "Hello",
                    "phonetic_ipa": "/həˈloʊ/",
                    "part_of_speech": "Interjection",
                    "meaning_vi": "xin chào",
                    "example_sentence": "Hello there!",
                    "example_translation_vi": "Xin chào bạn!",
                    "is_verified": False,
                },
            ],
        }
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "dup.json"
            p.write_text(json.dumps(sample), encoding="utf-8")
            with self.assertRaises(ValueError) as ctx:
                validate_vocab.validate_vocab_pack(p, expected_count=2)
            self.assertIn("Duplicate (language_code, word, part_of_speech)", str(ctx.exception))
            self.assertIn("hello", str(ctx.exception))

            with self.assertRaises(ValueError) as seed_ctx:
                seed_vocab.load_and_validate_rows(p)
            self.assertIn("Duplicate (language_code, word, part_of_speech)", str(seed_ctx.exception))

    def test_seed_vocab_preserves_unverified_by_default_and_guards_flag(self) -> None:
        pack_path = REPO_ROOT / "content" / "vocab_en_a1_a2_beta_300.json"
        rows = seed_vocab.load_and_validate_rows(pack_path)
        self.assertEqual(len(rows), 300)
        self.assertTrue(all(r["is_verified"] is True for r in rows))
        self.assertTrue(all(r["content_version"] == 2 for r in rows))

        with self.assertRaises(ValueError):
            seed_vocab.load_and_validate_rows(pack_path, mark_verified=True, confirm_reviewed=False)

        verified_rows = seed_vocab.load_and_validate_rows(
            pack_path, mark_verified=True, confirm_reviewed=True
        )
        self.assertTrue(all(r["is_verified"] is True for r in verified_rows))

    def test_seed_vocab_dry_run_cli_succeeds(self) -> None:
        exit_code = seed_vocab.main(["--dry-run"])
        self.assertEqual(exit_code, 0)

    def test_no_service_role_key_in_mobile(self) -> None:
        mobile_lib = REPO_ROOT / "mobile" / "lib"
        for dart_file in mobile_lib.rglob("*.dart"):
            content = dart_file.read_text(encoding="utf-8")
            self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", content)


if __name__ == "__main__":
    unittest.main()
