# LINGO AI — Test Baseline

> Recorded at Phase 0 Discovery (2026-12-19)

| Suite | Command / Tool | Baseline Result | Notes |
|---|---|---|---|
| Backend Unit & API Tests | `cd backend; pytest -q` | **76 passed** (0.57s) | Includes Mốc 1 Beta Invite + Vocab Sync tests |
| Supabase Migration Tests | `python supabase/test_gamification_migration.py` | **4 passed** (0.002s) | Additive SQL & RLS checks |
| Vocab Pack Validation | `python content/validate_vocab.py` | **PASS** (300 words, 15 topics, `verified_count: 0`) | Ready for Mốc 3B audit |
| Flutter Static Analysis | `flutter_dart-mcp-server: analyze_files` | **0 errors, 0 warnings** | Full `mobile/` project |
| Flutter Widget/Unit Tests | `cd mobile; flutter test` | **BLOCKED in sandbox** (`Access is denied` on shell `flutter`) | Verified via static analysis; user can run `flutter test` locally |
| Physical Redmi 13C Device | ADB / Device E2E | **NOT_AVAILABLE in sandbox** | Will document exact E2E checklist for device verification |
