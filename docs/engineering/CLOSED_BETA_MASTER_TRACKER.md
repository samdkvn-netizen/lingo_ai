# LINGO AI — Closed Beta Phase 1 Master Tracker

> Last Updated: 2026-12-19  
> Workspace: `D:\Projects\KYRON\NOVATECH\VELORA\Zentrix`

| Milestone | Scope | Status | Evidence / Notes |
|---|---|---|---|
| **Mốc 1** | Supabase Auth (Email + Beta Invite Gate) & Vocab Hot-Sync | `VERIFIED` | Backend pytest + migration tests pass; 0 Dart analyzer errors. Live Supabase project push requires `.env` credentials. |
| **Mốc 2A** | Design System Midnight (`#F8F7F4`, Deep Indigo, `#0B1020`, Typography, Scale 0.97, Haptics, Flashcard 3D, Theme persistence) | `VERIFIED` | Centralized in `theme.dart` + `lingo_motion.dart`; 0 Dart analyzer errors. Drop `.ttf` fonts into `mobile/assets/fonts/` for bundled Be Vietnam Pro / Noto Sans Mono. |
| **Mốc 2B** | Gamification Core (XP, Streak UTC+7, 48h offline window, max 2 auto Streak Freezes, 22 Achievements, Profile Themes, Offline Sync Queue) | `VERIFIED` | Backend `test_streak_and_freeze.py` + `test_gamification_stage_b.py` pass (82/82 total pytest); Mobile `GamificationEngine` + `GamificationSyncService` 0 analyzer errors. |
| **Mốc 2C** | Learn Tab 3 Tầng (1-line status bar, 5-min Hero, SRS, Wrong Words, 15 Topics A1/A2, 2 stages × 10 words, 4 steps, 3 expansion cards) | `VERIFIED` | `LearnHubScreen` + `TopicHubScreen` wired to single `VocabRepository` SRS & `GamificationEngine`; 0 analyzer errors. |
| **Mốc 2D** | Home, Progress, Profile, Reward Shop, Inventory & Settings UI | `VERIFIED` | Hero Profile Theme + Avatar Frame + 7-day `WeekStreakStrip` + 22 Achievements + `LeaderboardSection` + 2-tab `RewardShopInventoryScreen` + Haptic/Theme settings; 0 analyzer errors. |
| **Mốc 3A** | Real AI Integration (Groq Whisper STT, Gemini 2.5 Flash LLM, OpenAI/Google TTS, Tap-to-toggle PTT max 30s + Cancel + `flutter_tts` fallback) | `TESTED` *(Live API `BLOCKED` on `.env` keys)* | Backend adapters (`real_ai_adapters.py`) + `PttController` implemented & passing mocked HTTP tests (82/82 pytest) + 0 Dart analyzer errors. Live API verification requires `STT_API_KEY`, `LLM_API_KEY`, `TTS_API_KEY` in `backend/.env`. |
| **Mốc 3B** | 300-word Vocabulary Audit (`is_verified: true`, `content_version: 2`) + Redmi 13C Device Verification | `TESTED` *(Device E2E `BLOCKED` — no Redmi 13C attached)* | All 300 words audited (0 bad IPA, 0 duplicates, 0 missing stems), promoted to `content_version: 2`, `is_verified: true`; `validate_vocab.py` & `test_vocab_seed.py` (5/5) pass. Physical Redmi 13C E2E pending connected device. |
