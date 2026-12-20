-- ============================================================================
-- LINGO AI — Social Phase 1 Migration (Strictly Additive, Zero UGC Risk)
-- ============================================================================
-- Tables: friend_codes, friendships, friend_cheers (preset-only), buddy_streaks
-- Privacy & Security:
--   - RLS enabled on ALL tables.
--   - Clients have ZERO direct write access; all mutations go through FastAPI.
--   - Only real users; no fake friends, no free-text chat.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.friend_codes (
    user_id TEXT PRIMARY KEY,
    code TEXT NOT NULL UNIQUE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.friendships (
    user_a TEXT NOT NULL,
    user_b TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_a, user_b),
    CHECK (user_a < user_b)
);

CREATE TABLE IF NOT EXISTS public.friend_cheers (
    cheer_id TEXT PRIMARY KEY,
    sender_id TEXT NOT NULL,
    recipient_id TEXT NOT NULL,
    preset_code TEXT NOT NULL CHECK (
        preset_code IN (
            'cheer_awesome',
            'cheer_keep_streak',
            'nudge_milo',
            'nudge_rex'
        )
    ),
    activity_date DATE NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (sender_id, recipient_id, activity_date)
);

CREATE TABLE IF NOT EXISTS public.buddy_streaks (
    pair_key TEXT PRIMARY KEY,
    user_a TEXT NOT NULL,
    user_b TEXT NOT NULL,
    joint_streak_days INTEGER NOT NULL DEFAULT 0 CHECK (joint_streak_days >= 0),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CHECK (user_a < user_b)
);

ALTER TABLE public.friend_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friendships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.friend_cheers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.buddy_streaks ENABLE ROW LEVEL SECURITY;

REVOKE INSERT, UPDATE, DELETE ON public.friend_codes FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.friendships FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.friend_cheers FROM anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.buddy_streaks FROM anon, authenticated;

DROP POLICY IF EXISTS friend_codes_select_own ON public.friend_codes;
CREATE POLICY friend_codes_select_own ON public.friend_codes
    FOR SELECT TO authenticated
    USING (auth.uid()::text = user_id);

DROP POLICY IF EXISTS friendships_select_own ON public.friendships;
CREATE POLICY friendships_select_own ON public.friendships
    FOR SELECT TO authenticated
    USING (auth.uid()::text = user_a OR auth.uid()::text = user_b);

DROP POLICY IF EXISTS friend_cheers_select_own ON public.friend_cheers;
CREATE POLICY friend_cheers_select_own ON public.friend_cheers
    FOR SELECT TO authenticated
    USING (auth.uid()::text = sender_id OR auth.uid()::text = recipient_id);

DROP POLICY IF EXISTS buddy_streaks_select_own ON public.buddy_streaks;
CREATE POLICY buddy_streaks_select_own ON public.buddy_streaks
    FOR SELECT TO authenticated
    USING (auth.uid()::text = user_a OR auth.uid()::text = user_b);
