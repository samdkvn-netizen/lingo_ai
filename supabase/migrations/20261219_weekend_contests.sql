-- LINGO AI — Pha 2: Weekend Contests (Sprint & Sudden Death, A1/A2 tiers)
-- Zero-cost, strictly Weekend (Sat-Sun UTC+7), RLS enabled.

create table if not exists public.weekend_contest_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  weekend_id text not null,
  cefr_tier text not null check (cefr_tier in ('A1', 'A2')),
  mode text not null check (mode in ('sprint', 'sudden_death')),
  score integer not null check (score >= 0),
  total_questions integer not null check (total_questions >= 1),
  accuracy_pct numeric(5,2) not null check (accuracy_pct >= 0 and accuracy_pct <= 100),
  duration_ms integer not null check (duration_ms >= 0),
  created_at timestamptz not null default now()
);

create index if not exists idx_weekend_contest_ranking
  on public.weekend_contest_attempts (weekend_id, cefr_tier, mode, score desc, duration_ms asc);

create index if not exists idx_weekend_contest_user_weekend
  on public.weekend_contest_attempts (user_id, weekend_id, mode);

alter table public.weekend_contest_attempts enable row level security;

drop policy if exists "Authenticated users can read contest rankings" on public.weekend_contest_attempts;
create policy "Authenticated users can read contest rankings"
  on public.weekend_contest_attempts
  for select
  to authenticated
  using (true);

drop policy if exists "Users can insert own contest attempts" on public.weekend_contest_attempts;
create policy "Users can insert own contest attempts"
  on public.weekend_contest_attempts
  for insert
  to authenticated
  with check (auth.uid() = user_id);
