# LINGO AI — Architecture Decisions (ADR)

## ADR-001: Supabase Auth via GoTrue REST API + SQLite Session Cache
- **Decision**: Implemented `SupabaseAuthService` over `package:http` + `sqflite` (`auth_session` table in `lingo_ai_vocab.db`) instead of adding heavy native SDKs.
- **Rationale**: Zero extra APK bloat on Redmi 13C, 100% offline-first session persistence, full compatibility with `backend/app/auth.py` Supabase JWT verification.

## ADR-002: Single Source of Truth for Gamification & Streak
- **Decision**: Maintain one `GamificationEngine` on Mobile (SQLite offline-first) and one `GamificationService` on Backend (authoritative anti-cheat).
- **Rules**:
  - Canonical timezone: `UTC+7` (`VIETNAM_TZ`).
  - Valid streak day: `>= 10 XP` earned on that UTC+7 day.
  - Offline sync window: server accepts `occurred_at` within `48 hours` in the past and `<= 5 minutes` in the future; older events clamp to server receive date.
  - Streak Freeze: consumable item (`streak_freeze`, 100 Gem, max 2 held), auto-consumes up to available cards when `current_streak > 0` across 1–2 consecutive missed days (preserves streak without `+1`).
  - Achievements: expanded `learning_journey` from 19 → 22 milestones (`3, 7, 14, 30, 60, 100` days) reusing `user_achievements` + `reward_claims`.

## ADR-003: Design System Midnight & 60fps Redmi 13C Guardrails
- **Decision**: Centralize all Light (`#F8F7F4`, Deep Indigo `#1E1B4B → #4338CA`) and Dark Midnight (`#0B1020`, card `#141B2D`) tokens in `mobile/lib/core/theme.dart`.
- **Performance**: Avoid `BackdropFilter` blur inside scrollable lists; use translucent surfaces (`white` alpha + `1px` border) and `RadialGradient` soft glow for 60fps on Helio G85.
- **Profile Themes**: Rich deep-toned gradients (`Midnight Indigo`, `Warm Espresso`, `Nordic Sage`, `Royal Plum`) with crisp white foregrounds that maintain WCAG AAA contrast in both Light and Dark mode.

## ADR-004: Privacy-First Real AI Pipeline
- **Decision**: All AI API keys (Groq, Gemini, TTS) live strictly on FastAPI backend (`backend/.env`). Raw audio lives only in RAM (`SecureAudioBuffer`) and is zeroed in `finally`. Companion Mode never stores transcripts or `error_tags`.
