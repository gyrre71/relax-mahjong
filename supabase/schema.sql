-- Mahjong – databáza pre rebríček Výzvy
-- Supabase → SQL Editor → New query → vlož celý súbor → Run.

-- 1) Profily hráčov (prezývka) --------------------------------------------
create table if not exists public.profiles (
  id         uuid primary key references auth.users (id) on delete cascade,
  nickname   text not null unique check (char_length(nickname) between 3 and 20),
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;

drop policy if exists "profiles: čítať môže každý" on public.profiles;
create policy "profiles: čítať môže každý" on public.profiles
  for select using (true);

drop policy if exists "profiles: meniť len vlastný" on public.profiles;
create policy "profiles: meniť len vlastný" on public.profiles
  for update using (auth.uid() = id) with check (auth.uid() = id);

-- Profil sa vytvorí automaticky pri registrácii z prezývky v metadátach.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, nickname)
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'nickname'), ''), 'hrac_' || left(new.id::text, 6))
  );
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- 2) Výsledky výziev --------------------------------------------------------
create table if not exists public.scores (
  id         bigint generated always as identity primary key,
  user_id    uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  score      integer not null check (score between 0 and 1000000),
  boards     integer not null check (boards between 0 and 1000),
  duration_s integer not null check (duration_s between 0 and 86400),
  created_at timestamptz not null default now()
);
alter table public.scores enable row level security;

drop policy if exists "scores: čítať môže každý" on public.scores;
create policy "scores: čítať môže každý" on public.scores
  for select using (true);

drop policy if exists "scores: zapisovať len vlastné" on public.scores;
create policy "scores: zapisovať len vlastné" on public.scores
  for insert to authenticated with check (auth.uid() = user_id);

create index if not exists scores_user_idx  on public.scores (user_id);
create index if not exists scores_score_idx on public.scores (score desc);

-- 3) Rebríček: najlepší výsledok každého hráča -----------------------------
drop view if exists public.leaderboard;
create view public.leaderboard
with (security_invoker = on) as
select
  p.id                  as user_id,
  p.nickname,
  sum(s.score)::bigint  as total_score,   -- súčet bodov zo všetkých dohraných hier výzvy
  count(*)              as games,
  max(s.boards)         as best_level,    -- stĺpec boards = úroveň výzvy
  max(s.score)          as best_score,
  max(s.created_at)     as last_played
from public.scores s
join public.profiles p on p.id = s.user_id
group by p.id, p.nickname;

grant select on public.leaderboard to anon, authenticated;

-- 4) Synchronizácia údajov hráča (pomocníci, drahokamy, nastavenia, rekordy, rozohrané hry)
create table if not exists public.player_data (
  user_id    uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  data       jsonb not null default '{}'::jsonb
             check (octet_length(data::text) < 300000),
  updated_at timestamptz not null default now()
);
alter table public.player_data enable row level security;

drop policy if exists "player_data: čítať len vlastné" on public.player_data;
create policy "player_data: čítať len vlastné" on public.player_data
  for select to authenticated using (auth.uid() = user_id);

drop policy if exists "player_data: vložiť len vlastné" on public.player_data;
create policy "player_data: vložiť len vlastné" on public.player_data
  for insert to authenticated with check (auth.uid() = user_id);

drop policy if exists "player_data: meniť len vlastné" on public.player_data;
create policy "player_data: meniť len vlastné" on public.player_data
  for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);

create or replace function public.player_data_touch()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists player_data_touch on public.player_data;
create trigger player_data_touch
  before update on public.player_data
  for each row execute procedure public.player_data_touch();

-- 5) Prístupové práva pre Data API (nové projekty ich nemajú automaticky)

grant usage on schema public to anon, authenticated;

grant select         on public.profiles    to anon, authenticated;
grant update         on public.profiles    to authenticated;

grant select         on public.scores      to anon, authenticated;
grant insert         on public.scores      to authenticated;

grant select         on public.leaderboard to anon, authenticated;

grant select, insert, update on public.player_data to authenticated;

grant usage, select on all sequences in schema public to authenticated;
