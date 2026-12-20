-- ============================================================================
-- LINGO AI — Stage B Gamification Migration (Additive, Non-Destructive)
-- ============================================================================
-- Strictly additive migration on top of `supabase/lingo_ai_schema.sql`.
-- Privacy invariants:
--   - NO conversation transcript or raw audio tables.
--   - RLS enabled on ALL gamification tables.
--   - Clients have READ-ONLY access to their own rows / public catalog.
--   - Clients CANNOT directly INSERT/UPDATE/DELETE XP, Gems, Level,
--     Achievements, Inventory, Season History, or Reward Claims.
--     All mutations go through the FastAPI backend (service role) or
--     controlled SECURITY DEFINER RPCs.
-- ============================================================================

-- 1. Gamification Profile (per-user summary + leaderboard privacy toggle)
CREATE TABLE IF NOT EXISTS public.gamification_profiles (
    user_id TEXT PRIMARY KEY,
    nickname TEXT NOT NULL DEFAULT 'Người học LINGO',
    cefr_group TEXT NOT NULL DEFAULT 'A1' CHECK (cefr_group IN ('A1', 'A2')),
    leaderboard_opt_in BOOLEAN NOT NULL DEFAULT TRUE,
    total_xp INTEGER NOT NULL DEFAULT 0 CHECK (total_xp >= 0),
    level INTEGER NOT NULL DEFAULT 1 CHECK (level >= 1 AND level <= 50),
    total_gems INTEGER NOT NULL DEFAULT 0 CHECK (total_gems >= 0),
    last_celebrated_level INTEGER NOT NULL DEFAULT 1 CHECK (last_celebrated_level >= 1 AND last_celebrated_level <= 50),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. XP Ledger (append-only, idempotent by `event_id`)
CREATE TABLE IF NOT EXISTS public.xp_transactions (
    transaction_id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    event_id TEXT NOT NULL UNIQUE,
    activity_type TEXT NOT NULL,
    xp_delta INTEGER NOT NULL CHECK (xp_delta >= 0),
    source_id TEXT,
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_xp_transactions_user_created
    ON public.xp_transactions (user_id, created_at DESC);

-- 3. Gem Ledger (append-only, idempotent by `event_id`)
CREATE TABLE IF NOT EXISTS public.gem_transactions (
    transaction_id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    event_id TEXT NOT NULL UNIQUE,
    transaction_type TEXT NOT NULL CHECK (
        transaction_type IN (
            'EARN',
            'SPEND',
            'WEEKLY_REWARD',
            'SEASON_REWARD',
            'ACHIEVEMENT_REWARD'
        )
    ),
    amount INTEGER NOT NULL,
    reference_id TEXT,
    description TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_gem_transactions_user_created
    ON public.gem_transactions (user_id, created_at DESC);

-- 4. Achievement Definitions & User Progress
CREATE TABLE IF NOT EXISTS public.achievement_definitions (
    achievement_id TEXT PRIMARY KEY,
    group_code TEXT NOT NULL CHECK (
        group_code IN (
            'learning_journey',
            'vocabulary_master',
            'grammar_master',
            'pronunciation_explorer',
            'srs_master'
        )
    ),
    title_vi TEXT NOT NULL,
    description_vi TEXT NOT NULL,
    target INTEGER NOT NULL CHECK (target > 0),
    gem_reward INTEGER NOT NULL DEFAULT 0 CHECK (gem_reward >= 0),
    note_vi TEXT
);

CREATE TABLE IF NOT EXISTS public.user_achievements (
    user_id TEXT NOT NULL,
    achievement_id TEXT NOT NULL REFERENCES public.achievement_definitions(achievement_id) ON DELETE CASCADE,
    progress INTEGER NOT NULL DEFAULT 0 CHECK (progress >= 0),
    status TEXT NOT NULL DEFAULT 'locked' CHECK (status IN ('locked', 'in_progress', 'unlocked')),
    reward_claimed BOOLEAN NOT NULL DEFAULT FALSE,
    unlocked_at TIMESTAMPTZ,
    PRIMARY KEY (user_id, achievement_id)
);

-- 5. Reward Catalog (ONLY Flutter-code-rendered Avatar Frames & Profile Themes)
CREATE TABLE IF NOT EXISTS public.reward_catalog (
    item_id TEXT PRIMARY KEY,
    category TEXT NOT NULL CHECK (category IN ('avatar_frame', 'profile_theme')),
    name_vi TEXT NOT NULL,
    description_vi TEXT NOT NULL,
    price_gems INTEGER NOT NULL CHECK (price_gems > 0),
    is_unique BOOLEAN NOT NULL DEFAULT TRUE,
    style_json JSONB NOT NULL DEFAULT '{}'::jsonb
);

-- 6. User Inventory
CREATE TABLE IF NOT EXISTS public.user_inventory (
    user_id TEXT NOT NULL,
    item_id TEXT NOT NULL REFERENCES public.reward_catalog(item_id) ON DELETE CASCADE,
    acquired_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    source TEXT NOT NULL DEFAULT 'shop',
    is_equipped BOOLEAN NOT NULL DEFAULT FALSE,
    PRIMARY KEY (user_id, item_id)
);

-- 7. Leaderboard Seasons (4-week seasons)
CREATE TABLE IF NOT EXISTS public.leaderboard_seasons (
    season_id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('upcoming', 'active', 'settled')),
    reward_config JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 8. Season History (immutable per settled season & user)
CREATE TABLE IF NOT EXISTS public.season_history (
    id TEXT PRIMARY KEY,
    season_id TEXT NOT NULL REFERENCES public.leaderboard_seasons(season_id) ON DELETE CASCADE,
    user_id TEXT NOT NULL,
    final_rank INTEGER NOT NULL CHECK (final_rank >= 1),
    final_xp INTEGER NOT NULL DEFAULT 0 CHECK (final_xp >= 0),
    gems_awarded INTEGER NOT NULL DEFAULT 0 CHECK (gems_awarded >= 0),
    reward_item_id TEXT REFERENCES public.reward_catalog(item_id),
    settled_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (season_id, user_id)
);

-- 9. Reward Claims (strict anti-double-payout guard for weekly/season/achievement)
CREATE TABLE IF NOT EXISTS public.reward_claims (
    claim_id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    claim_type TEXT NOT NULL CHECK (claim_type IN ('weekly', 'season', 'achievement')),
    period_key TEXT NOT NULL,
    event_id TEXT NOT NULL UNIQUE,
    gems_awarded INTEGER NOT NULL DEFAULT 0 CHECK (gems_awarded >= 0),
    item_id TEXT REFERENCES public.reward_catalog(item_id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, claim_type, period_key)
);

-- ============================================================================
-- Seed Reward Catalog (matching Stage A — NO Outfits, NO Expressions)
-- ============================================================================
INSERT INTO public.reward_catalog (item_id, category, name_vi, description_vi, price_gems, is_unique, style_json)
VALUES
    ('frame_emerald_ring', 'avatar_frame', 'Khung Ngọc Bích', 'Viền tròn xanh ngọc thanh lịch quanh ảnh đại diện', 150, TRUE, '{"tier":"basic","borderHex":"#0F766E","glowHex":"#2DD4BF"}'::jsonb),
    ('frame_amber_glow', 'avatar_frame', 'Khung Hổ Phách Ấm', 'Viền cam ấm năng động lấy cảm hứng từ Rex', 150, TRUE, '{"tier":"basic","borderHex":"#D97706","glowHex":"#F59E0B"}'::jsonb),
    ('frame_royal_gold', 'avatar_frame', 'Khung Vàng Hoàng Gia', 'Khung ánh kim đặc biệt nổi bật khi học tập', 300, TRUE, '{"tier":"special","borderHex":"#CA8A04","glowHex":"#FACC15"}'::jsonb),
    ('frame_aurora_teal', 'avatar_frame', 'Khung Cực Quang', 'Khung chuyển sắc xanh ngọc – lam hiện đại', 300, TRUE, '{"tier":"special","borderHex":"#0284C7","glowHex":"#2DD4BF"}'::jsonb),
    ('theme_emerald_mist', 'profile_theme', 'Chủ đề Sương Ngọc', 'Nền thẻ hồ sơ xanh ngọc dịu mắt, dễ đọc', 300, TRUE, '{"startHex":"#E6F7F4","endHex":"#CCFBF1"}'::jsonb),
    ('theme_warm_sunset', 'profile_theme', 'Chủ đề Hoàng Hôn Ấm', 'Nền thẻ hồ sơ cam nhạt ấm áp, nhẹ nhàng', 300, TRUE, '{"startHex":"#FFF8EC","endHex":"#FEF3C7"}'::jsonb)
ON CONFLICT (item_id) DO NOTHING;

-- ============================================================================
-- Seed Achievement Definitions (5 groups, 19 milestones matching Stage A)
-- ============================================================================
INSERT INTO public.achievement_definitions (achievement_id, group_code, title_vi, description_vi, target, gem_reward, note_vi)
VALUES
    ('journey_first_lesson', 'learning_journey', 'Bài học đầu tiên', 'Hoàn thành phiên học đầu tiên của bạn', 1, 20, NULL),
    ('journey_streak_3', 'learning_journey', '3 ngày liên tiếp', 'Duy trì chuỗi học 3 ngày liên tiếp', 3, 30, NULL),
    ('journey_streak_7', 'learning_journey', '7 ngày liên tiếp', 'Duy trì chuỗi học 7 ngày liên tiếp', 7, 50, NULL),
    ('journey_streak_30', 'learning_journey', '30 ngày liên tiếp', 'Duy trì chuỗi học bền bỉ 30 ngày liên tiếp', 30, 100, NULL),
    ('journey_sessions_100', 'learning_journey', '100 phiên học', 'Hoàn thành 100 phiên học trên LINGO AI', 100, 100, NULL),
    ('vocab_master_25', 'vocabulary_master', 'Thành thạo 25 từ', 'Đạt trạng thái thành thạo (mastered) 25 từ theo SRS', 25, 25, NULL),
    ('vocab_master_50', 'vocabulary_master', 'Thành thạo 50 từ', 'Đạt trạng thái thành thạo (mastered) 50 từ theo SRS', 50, 40, NULL),
    ('vocab_master_100', 'vocabulary_master', 'Thành thạo 100 từ', 'Đạt trạng thái thành thạo (mastered) 100 từ theo SRS', 100, 80, NULL),
    ('vocab_master_300', 'vocabulary_master', 'Thành thạo 300 từ', 'Đạt trạng thái thành thạo (mastered) toàn bộ 300 từ A1–A2', 300, 150, NULL),
    ('grammar_10_lessons', 'grammar_master', '10 bài ngữ pháp', 'Hoàn thành 10 bài luyện ngữ pháp A1', 10, 30, NULL),
    ('grammar_to_be_done', 'grammar_master', 'Hoàn thành To Be', 'Hoàn thành bài luyện động từ to be (am / is / are)', 1, 50, NULL),
    ('grammar_sentence_50', 'grammar_master', '50 Sentence Builder', 'Hoàn thành 50 lượt sắp xếp câu (Sentence Builder)', 50, 100, NULL),
    ('grammar_sentence_100', 'grammar_master', '100 bài luyện câu', 'Hoàn thành 100 lượt sắp xếp câu thành thạo', 100, 120, NULL),
    ('pron_explore_50', 'pronunciation_explorer', '50 lượt nghe phát âm', 'Nghe & luyện phát âm 50 lượt qua TTS', 50, 15, 'Ghi chú: Nghe TTS ≠ chấm phát âm chính xác.'),
    ('pron_explore_100', 'pronunciation_explorer', '100 lượt nghe phát âm', 'Nghe & luyện phát âm 100 lượt qua TTS', 100, 30, 'Ghi chú: Nghe TTS ≠ chấm phát âm chính xác.'),
    ('pron_explore_300', 'pronunciation_explorer', '300 lượt nghe phát âm', 'Nghe & luyện phát âm 300 lượt qua TTS', 300, 60, 'Ghi chú: Nghe TTS ≠ chấm phát âm chính xác.'),
    ('srs_master_50', 'srs_master', '50 lượt ôn SRS', 'Hoàn thành 50 lượt ôn tập SRS hợp lệ', 50, 20, NULL),
    ('srs_master_200', 'srs_master', '200 lượt ôn SRS', 'Hoàn thành 200 lượt ôn tập SRS hợp lệ', 200, 50, NULL),
    ('srs_master_500', 'srs_master', '500 lượt ôn SRS', 'Hoàn thành 500 lượt ôn tập SRS hợp lệ', 500, 100, NULL)
ON CONFLICT (achievement_id) DO NOTHING;

-- ============================================================================
-- Row Level Security (RLS) — Server-Authoritative Write Protection
-- ============================================================================
ALTER TABLE public.gamification_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.xp_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gem_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.achievement_definitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_achievements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reward_catalog ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.leaderboard_seasons ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.season_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reward_claims ENABLE ROW LEVEL SECURITY;

-- Revoke ALL direct client write privileges on gamification tables.
REVOKE INSERT, UPDATE, DELETE ON public.gamification_profiles FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.xp_transactions FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.gem_transactions FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.achievement_definitions FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.user_achievements FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.reward_catalog FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.user_inventory FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.leaderboard_seasons FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.season_history FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.reward_claims FROM anon, authenticated;

-- User-owned tables: authenticated users may ONLY SELECT their own rows.
DROP POLICY IF EXISTS gamification_profiles_select_own ON public.gamification_profiles;
CREATE POLICY gamification_profiles_select_own ON public.gamification_profiles
    FOR SELECT TO authenticated
    USING (auth.uid()::text = user_id);

DROP POLICY IF EXISTS xp_transactions_select_own ON public.xp_transactions;
CREATE POLICY xp_transactions_select_own ON public.xp_transactions
    FOR SELECT TO authenticated
    USING (auth.uid()::text = user_id);

DROP POLICY IF EXISTS gem_transactions_select_own ON public.gem_transactions;
CREATE POLICY gem_transactions_select_own ON public.gem_transactions
    FOR SELECT TO authenticated
    USING (auth.uid()::text = user_id);

DROP POLICY IF EXISTS user_achievements_select_own ON public.user_achievements;
CREATE POLICY user_achievements_select_own ON public.user_achievements
    FOR SELECT TO authenticated
    USING (auth.uid()::text = user_id);

DROP POLICY IF EXISTS user_inventory_select_own ON public.user_inventory;
CREATE POLICY user_inventory_select_own ON public.user_inventory
    FOR SELECT TO authenticated
    USING (auth.uid()::text = user_id);

DROP POLICY IF EXISTS season_history_select_own ON public.season_history;
CREATE POLICY season_history_select_own ON public.season_history
    FOR SELECT TO authenticated
    USING (auth.uid()::text = user_id);

DROP POLICY IF EXISTS reward_claims_select_own ON public.reward_claims;
CREATE POLICY reward_claims_select_own ON public.reward_claims
    FOR SELECT TO authenticated
    USING (auth.uid()::text = user_id);

-- Public read-only reference tables (catalog, definitions, seasons).
DROP POLICY IF EXISTS achievement_definitions_select_all ON public.achievement_definitions;
CREATE POLICY achievement_definitions_select_all ON public.achievement_definitions
    FOR SELECT TO authenticated
    USING (TRUE);

DROP POLICY IF EXISTS reward_catalog_select_all ON public.reward_catalog;
CREATE POLICY reward_catalog_select_all ON public.reward_catalog
    FOR SELECT TO authenticated
    USING (TRUE);

DROP POLICY IF EXISTS leaderboard_seasons_select_all ON public.leaderboard_seasons;
CREATE POLICY leaderboard_seasons_select_all ON public.leaderboard_seasons
    FOR SELECT TO authenticated
    USING (TRUE);

-- PII-free leaderboard view (opt-in users only, zero email/phone).
CREATE OR REPLACE VIEW public.public_leaderboard_profiles AS
SELECT
    user_id,
    nickname,
    cefr_group,
    total_xp,
    level
FROM public.gamification_profiles
WHERE leaderboard_opt_in = TRUE;
