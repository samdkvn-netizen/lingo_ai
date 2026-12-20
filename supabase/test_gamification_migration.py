import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MIGRATION_PATH = ROOT / "supabase" / "migrations" / "20261218_gamification.sql"
LEGACY_SCHEMA_PATH = ROOT / "lingo_ai_schema.sql"


class TestGamificationMigrationSql(unittest.TestCase):
    def test_migration_file_exists_and_declares_required_tables(self) -> None:
        self.assertTrue(MIGRATION_PATH.is_file(), f"Missing {MIGRATION_PATH}")
        sql = MIGRATION_PATH.read_text(encoding="utf-8")

        required_tables = [
            "public.gamification_profiles",
            "public.xp_transactions",
            "public.gem_transactions",
            "public.achievement_definitions",
            "public.user_achievements",
            "public.reward_catalog",
            "public.user_inventory",
            "public.leaderboard_seasons",
            "public.season_history",
            "public.reward_claims",
        ]
        for table in required_tables:
            self.assertIn(f"CREATE TABLE IF NOT EXISTS {table}", sql)

    def test_migration_enables_rls_and_revokes_direct_client_writes(self) -> None:
        sql = MIGRATION_PATH.read_text(encoding="utf-8")

        protected_tables = [
            "public.gamification_profiles",
            "public.xp_transactions",
            "public.gem_transactions",
            "public.user_achievements",
            "public.user_inventory",
            "public.season_history",
            "public.reward_claims",
        ]
        for table in protected_tables:
            self.assertIn(f"ALTER TABLE {table} ENABLE ROW LEVEL SECURITY;", sql)
            self.assertIn(
                f"REVOKE INSERT, UPDATE, DELETE ON {table} FROM anon, authenticated;",
                sql,
            )

    def test_migration_has_no_transcript_audio_or_outfit_seeds(self) -> None:
        raw_lines = MIGRATION_PATH.read_text(encoding="utf-8").splitlines()
        code_only = "\n".join(
            line for line in raw_lines if not line.strip().startswith("--")
        ).lower()
        self.assertNotIn("transcript", code_only)
        self.assertNotIn("audio_url", code_only)
        self.assertNotIn("outfit", code_only)
        self.assertNotIn("character_expression", code_only)

    def test_legacy_schema_file_untouched(self) -> None:
        if LEGACY_SCHEMA_PATH.is_file():
            legacy_sql = LEGACY_SCHEMA_PATH.read_text(encoding="utf-8")
            self.assertNotIn("gamification_profiles", legacy_sql)
            self.assertNotIn("reward_claims", legacy_sql)


if __name__ == "__main__":
    unittest.main()
