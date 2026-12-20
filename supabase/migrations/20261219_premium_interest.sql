-- ============================================================================
-- LINGO AI — Closed Beta Premium Interest Signal (Strictly Additive)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.beta_premium_interest (
    user_id TEXT PRIMARY KEY,
    email TEXT NOT NULL DEFAULT '',
    source TEXT NOT NULL DEFAULT 'profile_preview',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.beta_premium_interest ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.beta_premium_interest FROM anon, authenticated;
