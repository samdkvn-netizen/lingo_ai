-- ============================================================================
-- LINGO AI — Milestone 1 Migration: Beta Invite Gate + Streak & Freeze Schema
-- ============================================================================
-- Strictly additive, idempotent migration on top of `lingo_ai_schema.sql` and
-- `20261218_gamification.sql`.
-- Privacy & Security invariants:
--   - RLS enabled on ALL new tables.
--   - Clients CANNOT read or write `beta_invites` or `beta_invite_redemptions`
--     directly; all validation goes through the FastAPI backend (service role).
--   - Clients have READ-ONLY access to their own `streak_daily_logs`.
-- ============================================================================

-- 1. Closed Beta Invite Codes & Optional Email Whitelist
CREATE TABLE IF NOT EXISTS public.beta_invites (
    code TEXT PRIMARY KEY,
    allowed_email TEXT,                        -- NULL = any email may use this code
    max_uses INTEGER NOT NULL DEFAULT 1 CHECK (max_uses >= 1),
    used_count INTEGER NOT NULL DEFAULT 0 CHECK (used_count >= 0),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    expires_at TIMESTAMPTZ,
    note TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Track which user redeemed which invite code (idempotent per user_id)
CREATE TABLE IF NOT EXISTS public.beta_invite_redemptions (
    user_id TEXT PRIMARY KEY,
    invite_code TEXT NOT NULL REFERENCES public.beta_invites(code) ON DELETE RESTRICT,
    email TEXT NOT NULL DEFAULT '',
    redeemed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_beta_invites_allowed_email
    ON public.beta_invites (LOWER(allowed_email))
    WHERE allowed_email IS NOT NULL;

-- 2. Streak & Streak Freeze Columns on `gamification_profiles`
ALTER TABLE public.gamification_profiles
    ADD COLUMN IF NOT EXISTS current_streak INTEGER NOT NULL DEFAULT 0 CHECK (current_streak >= 0),
    ADD COLUMN IF NOT EXISTS longest_streak INTEGER NOT NULL DEFAULT 0 CHECK (longest_streak >= 0),
    ADD COLUMN IF NOT EXISTS last_active_date DATE,
    ADD COLUMN IF NOT EXISTS streak_freeze_count INTEGER NOT NULL DEFAULT 0 CHECK (streak_freeze_count >= 0 AND streak_freeze_count <= 2),
    ADD COLUMN IF NOT EXISTS last_freeze_used_date DATE;

-- 3. Daily Streak Logs (UTC+7 activity_date, powers 7-day Mon-Sun strip)
CREATE TABLE IF NOT EXISTS public.streak_daily_logs (
    user_id TEXT NOT NULL,
    activity_date DATE NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('completed', 'frozen')),
    xp_earned INTEGER NOT NULL DEFAULT 0 CHECK (xp_earned >= 0),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, activity_date)
);

CREATE INDEX IF NOT EXISTS idx_streak_daily_logs_user_date
    ON public.streak_daily_logs (user_id, activity_date DESC);

-- 4. Expand `reward_catalog.category` to support `consumable` (Streak Freeze)
--    and seed the 3 new streak achievement milestones (14 / 60 / 100 days).
ALTER TABLE public.reward_catalog
    DROP CONSTRAINT IF EXISTS reward_catalog_category_check;

ALTER TABLE public.reward_catalog
    ADD CONSTRAINT reward_catalog_category_check
    CHECK (category IN ('avatar_frame', 'profile_theme', 'consumable'));

INSERT INTO public.reward_catalog (
    item_id, category, name_vi, description_vi, price_gems, is_unique, style_json
)
VALUES (
    'streak_freeze',
    'consumable',
    'Thẻ Đóng băng chuỗi',
    'Tự động giữ nguyên chuỗi ngày học khi bạn lỡ quên 1 ngày (giữ tối đa 2 thẻ)',
    100,
    FALSE,
    '{"maxStack": 2, "icon": "ac_unit", "accentHex": "#38BDF8"}'::jsonb
)
ON CONFLICT (item_id) DO NOTHING;

INSERT INTO public.achievement_definitions (
    achievement_id, group_code, title_vi, description_vi, target, gem_reward, note_vi
)
VALUES
    ('journey_streak_14', 'learning_journey', '14 ngày liên tiếp', 'Duy trì chuỗi học 14 ngày liên tiếp', 14, 75, NULL),
    ('journey_streak_60', 'learning_journey', '60 ngày liên tiếp', 'Duy trì chuỗi học bền bỉ 60 ngày liên tiếp', 60, 150, NULL),
    ('journey_streak_100', 'learning_journey', '100 ngày liên tiếp', 'Chinh phục cột mốc chuỗi học 100 ngày liên tiếp', 100, 250, NULL)
ON CONFLICT (achievement_id) DO NOTHING;

-- 5. Row Level Security (RLS)
ALTER TABLE public.beta_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.beta_invite_redemptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.streak_daily_logs ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.beta_invites FROM anon, authenticated;
REVOKE ALL ON public.beta_invite_redemptions FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.streak_daily_logs FROM anon, authenticated;

DROP POLICY IF EXISTS streak_daily_logs_select_own ON public.streak_daily_logs;
CREATE POLICY streak_daily_logs_select_own ON public.streak_daily_logs
    FOR SELECT TO authenticated
    USING (auth.uid()::text = user_id);
