-- LINGO AI — Closed Beta Mini Boss Feedback (`app_feedback`)
-- Stores user feedback with safe non-PII UI context only. RLS enabled.

create table if not exists public.app_feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category text not null check (category in ('bug', 'feature', 'ui_content')),
  message text not null check (char_length(message) between 1 and 500),
  screen_name text not null default 'unknown',
  app_version text not null default '0.1.0',
  theme_mode text not null default 'system',
  created_at timestamptz not null default now()
);

create index if not exists idx_app_feedback_created
  on public.app_feedback (created_at desc);

create index if not exists idx_app_feedback_user_day
  on public.app_feedback (user_id, created_at desc);

alter table public.app_feedback enable row level security;

drop policy if exists "Users can insert own feedback" on public.app_feedback;
create policy "Users can insert own feedback"
  on public.app_feedback
  for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "Users can view own feedback" on public.app_feedback;
create policy "Users can view own feedback"
  on public.app_feedback
  for select
  to authenticated
  using (auth.uid() = user_id);
