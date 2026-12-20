# LINGO AI — Milestone Acceptance Log

## Mốc 1 — Supabase Auth & Vocab Hot-Sync (`VERIFIED` in code/tests)
- Additive migration `supabase/migrations/20261219_beta_gate_and_streak.sql` with RLS on `beta_invites`, `beta_invite_redemptions`, `streak_daily_logs`.
- Backend endpoints `POST /v1/beta/verify-invite`, `POST /v1/beta/redeem-invite`, `GET /v1/vocab/sync`.
- Mobile `SupabaseAuthService` (GoTrue REST + SQLite cache), `BetaAuthStep`, `VocabSyncService`, and SRS-preserving `applyRemoteVocabSync`.

## Mốc 2A — Design System Midnight (`VERIFIED` via Dart static analysis)
- Upgraded `mobile/lib/core/theme.dart` to Warm Ivory `#F8F7F4`, Deep Indigo `#1E1B4B -> #4338CA`, Midnight Dark `#0B1020` / `#141B2D`, `LingoTypography.ipaStyle`, corner radii `22/24/14`.
- Created `mobile/lib/core/widgets/lingo_motion.dart` (`LingoHaptics`, `LingoPressable` scale 0.97, `LingoGlassPill`, `LingoAnimatedProgressBar`, `LingoStreakFlameBadge`, `LingoProfileThemeStyle`, `LingoAvatarFrameStyle`).
- Persisted `haptics_enabled` in `UserProfile` / `SqliteUserProfileRepository` and synced in `main.dart`.
- Enhanced `FlashcardScreen` with haptics, monospace IPA, and `Reduce Motion` respect.

## Mốc 2B — Gamification Core (`VERIFIED` via 82/82 pytest + 0 Dart analyzer errors)
- Authoritative UTC+7 Streak (`>= 10 XP/day`), 48h offline sync grace window (clamps backdated >48h to `server_now`), max 2 auto-consumed Streak Freeze cards, 7-day Mon–Sun (`T2..CN`) calendar strip.
- Expanded `learning_journey` achievements from 19 → 22 (`3, 7, 14, 30, 60, 100` days).
- Upgraded Reward Catalog with `theme_warm_espresso`, `theme_nordic_sage`, `theme_royal_plum`, and consumable `streak_freeze` (100 Gem, max 2).
- Implemented `StreakSnapshot`, `GamificationSyncService`, and `/v1/gamification/*` methods on `BackendApiClient`.

## Mốc 2C — Learn Tab 3 Tầng (`VERIFIED` via 0 Dart analyzer errors)
- Created `LearnHubScreen` & `TopicHubScreen` wired into Tab 2 (`main.dart`).
- Single-line status bar (`Lv · XP/120 | 🔥 | 💎`), Tier 1 Quick 5-min Hero + SRS + Weak Words, Tier 2 15 topics (`Tất cả | A1 | A2`, 2 stages × 10 words, 4 learning steps), Tier 3 3 expansion cards (Grammar, Mini Situations, 300-Word Library).

## Mốc 2D — Home, Progress, Profile & Shop (`VERIFIED` via 0 Dart analyzer errors)
- Home: Profile Theme gradient Hero + soft `RadialGradient` glow + equipped Avatar Frame + `LingoGlassPill` stats + `WeekStreakStrip`.
- Progress: `WeekStreakStrip` + 22 Achievements card + Daily/Weekly `LeaderboardSection` with privacy opt-in toggle.
- Profile: Profile Theme + Avatar Frame banner + `RewardShopInventoryScreen` (2 tabs: Cửa hàng / Kho đồ) + Light/Dark/System + Haptic switch.

## Mốc 3A — Real AI Integration (`TESTED` with mocked HTTP; live API `BLOCKED` on `.env` keys)
- Implemented `GroqWhisperSTTAdapter`, `GeminiFlashLLMAdapter` (with local safety pre-check), `OpenAITTSAdapter`, `GoogleCloudTTSAdapter` in `backend/app/services/real_ai_adapters.py` and wired into `pipeline_registry.py`.
- Implemented `PttController` (Tap-to-toggle, 30s countdown, Cancel, recording/processing/playing states) in `mobile/lib/features/ai_call/data/ptt_audio_controller.dart`, wired into `AiCallScreen`, and added `RECORD_AUDIO` permission (no `CAMERA`) in `AndroidManifest.xml`.
- **Not yet verified**: live external calls to Groq / Gemini / TTS (requires keys in `backend/.env`).

## Mốc 3B — 300-Word Audit & Device Verification (`TESTED` for content; Redmi 13C `BLOCKED`)
- Audited all 300 words (`bad_ipa: 0`, `bad_pos: 0`, `empty_fields: 0`, `dups: 0`, `word_not_in_example_stem: 0`) and promoted both `content/` and `mobile/assets/data/` packs to `content_version: 2`, `is_verified: true`.
- `validate_vocab.py` and `supabase/test_vocab_seed.py` (5/5) pass.
- **Not yet verified**: physical Redmi 13C E2E test & `flutter test` shell execution (blocked in sandbox).
