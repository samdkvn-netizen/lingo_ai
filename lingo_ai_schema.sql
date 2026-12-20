
create extension if not exists "pgcrypto";

-- ----------------------------------------------------------------------------
-- 1. CHARACTERS (3D Animal Companions)
-- ----------------------------------------------------------------------------
create table if not exists public.characters (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,                    -- e.g. 'bunny_gentle', 'wolf_strict'
  name text not null,
  species text not null,                        -- animal species
  default_personality text not null check (default_personality in ('gentle', 'funny', 'strict', 'savage')),
  tier_required text not null default 'free' check (tier_required in ('free', 'premium')),
  model_asset_url text not null default '',
  preview_image_url text not null default '',
  voice_profile_json jsonb not null default '{}'::jsonb,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- Seed 2 MVP v1.0 animal characters
insert into public.characters (code, name, species, default_personality, tier_required, voice_profile_json)
values
  (
    'bunny_gentle',
    'Milo',
    'Rabbit',
    'gentle',
    'free',
    '{"accent":"en-US","default_speed":0.9,"tone":"warm_patient"}'::jsonb
  ),
  (
    'fox_strict',
    'Rex',
    'Wolf/Fox',
    'strict',
    'premium',
    '{"accent":"en-US","default_speed":1.0,"tone":"witty_playful_tease"}'::jsonb
  )
on conflict (code) do nothing;

-- ----------------------------------------------------------------------------
-- 2. USERS (Profile synced with Supabase auth.users)
-- ----------------------------------------------------------------------------
create table if not exists public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  display_name text not null default 'Learner',
  is_adult_verified boolean not null default false,  -- Must be true (18+) for MVP v1.0
  ui_language text not null default 'vi',
  learning_language text not null default 'en',
  cefr_level text not null default 'A1' check (cefr_level in ('A1', 'A2', 'B1', 'B2', 'C1', 'C2')),
  daily_word_goal int not null default 5 check (daily_word_goal in (5, 10, 15, 20)),
  selected_character_id uuid references public.characters(id) on delete set null,
  streak_count int not null default 0,
  last_study_date date,
  xp_total int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 3. LEARNING GOALS (User can pick multiple goals)
-- ----------------------------------------------------------------------------
create table if not exists public.learning_goals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  goal_code text not null check (goal_code in ('daily_comm', 'career', 'travel', 'study', 'comprehensive')),
  created_at timestamptz not null default now(),
  unique (user_id, goal_code)
);

-- ----------------------------------------------------------------------------
-- 4. VOCAB MASTER (100% manually verified A1-A2 content, multilingual-ready)
-- ----------------------------------------------------------------------------
create table if not exists public.vocab_master (
  id uuid primary key default gen_random_uuid(),
  language_code text not null default 'en',
  cefr_level text not null default 'A1' check (cefr_level in ('A1', 'A2', 'B1', 'B2', 'C1', 'C2')),
  topic text not null,                          -- e.g. 'daily_life', 'family', 'travel'
  day_index int not null default 1,
  word text not null,
  phonetic_ipa text not null,
  part_of_speech text not null,
  meaning_vi text not null,
  example_sentence text not null,
  example_translation_vi text not null,
  audio_url text not null default '',           -- Pre-recorded reference word audio
  content_version int not null default 1,
  is_verified boolean not null default false,
  created_at timestamptz not null default now(),
  unique (language_code, word, part_of_speech)
);

create index if not exists idx_vocab_master_lang_level_day
  on public.vocab_master (language_code, cefr_level, day_index)
  where is_verified = true;

-- ----------------------------------------------------------------------------
-- 5. USER VOCAB PROGRESS (Vocabulary-Only Memory & SRS State)
-- ----------------------------------------------------------------------------
create table if not exists public.user_vocab_progress (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  vocab_id uuid references public.vocab_master(id) on delete set null,
  -- For AI-suggested words explicitly confirmed by user via [SAVE]
  custom_word_json jsonb,
  status text not null default 'new' check (status in ('new', 'learning', 'review_due', 'mastered')),
  ease_factor real not null default 2.5,
  interval_days int not null default 0,
  repetitions int not null default 0,
  next_review_at timestamptz not null default now(),
  recall_score real not null default 0,
  listening_score real not null default 0,
  speaking_ok boolean not null default false,
  updated_at timestamptz not null default now(),
  constraint chk_vocab_or_custom check (vocab_id is not null or custom_word_json is not null)
);

create index if not exists idx_user_vocab_review_due
  on public.user_vocab_progress (user_id, next_review_at);

create unique index if not exists uq_user_master_vocab
  on public.user_vocab_progress (user_id, vocab_id)
  where vocab_id is not null;

-- ----------------------------------------------------------------------------
-- 6. LEARNING METRICS LOGS (Aggregated non-personal academic metrics ONLY)
-- NO transcripts. NO audio recordings. NO Companion Mode content.
-- ----------------------------------------------------------------------------
create table if not exists public.learning_metrics_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  session_type text not null check (session_type in ('vocab', 'call_learning', 'call_companion')),
  duration_seconds int not null default 0 check (duration_seconds >= 0),
  words_used_count int not null default 0 check (words_used_count >= 0),
  -- Academic error labels ONLY for call_learning, e.g. ["missing_final_s"]
  error_tags jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  constraint chk_companion_no_error_tags check (
    session_type <> 'call_companion' or error_tags = '[]'::jsonb
  )
);

create index if not exists idx_metrics_user_created
  on public.learning_metrics_logs (user_id, created_at desc);

-- ----------------------------------------------------------------------------
-- 7. SUBSCRIPTIONS & QUOTA (Controls Free/Premium AI Call cost limits)
-- ----------------------------------------------------------------------------
create table if not exists public.subscriptions_and_quota (
  user_id uuid primary key references public.users(id) on delete cascade,
  plan_tier text not null default 'free' check (plan_tier in ('free', 'premium')),
  status text not null default 'active' check (status in ('active', 'expired', 'canceled')),
  play_purchase_token text,                     -- Stored encrypted / backend-only
  daily_call_seconds_used int not null default 0 check (daily_call_seconds_used >= 0),
  daily_call_count int not null default 0 check (daily_call_count >= 0),
  monthly_call_seconds_used int not null default 0 check (monthly_call_seconds_used >= 0),
  last_reset_date date not null default current_date,
  expires_at timestamptz,
  updated_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 8. ROW LEVEL SECURITY (RLS)
-- ----------------------------------------------------------------------------
alter table public.characters enable row level security;
alter table public.users enable row level security;
alter table public.learning_goals enable row level security;
alter table public.vocab_master enable row level security;
alter table public.user_vocab_progress enable row level security;
alter table public.learning_metrics_logs enable row level security;
alter table public.subscriptions_and_quota enable row level security;

-- Public read for active characters & verified vocab
create policy "characters_read_active" on public.characters
  for select using (is_active = true);

create policy "vocab_master_read_verified" on public.vocab_master
  for select using (is_verified = true);

-- User-owned records
create policy "users_select_own" on public.users
  for select using (auth.uid() = id);
create policy "users_insert_own" on public.users
  for insert with check (auth.uid() = id);
create policy "users_update_own" on public.users
  for update using (auth.uid() = id);
create policy "users_delete_own" on public.users
  for delete using (auth.uid() = id);

create policy "goals_all_own" on public.learning_goals
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "vocab_progress_all_own" on public.user_vocab_progress
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "metrics_select_insert_own" on public.learning_metrics_logs
  for select using (auth.uid() = user_id);
create policy "metrics_insert_own" on public.learning_metrics_logs
  for insert with check (auth.uid() = user_id);

-- Quota is read-only for clients; updates happen via Backend service role
create policy "quota_select_own" on public.subscriptions_and_quota
  for select using (auth.uid() = user_id);