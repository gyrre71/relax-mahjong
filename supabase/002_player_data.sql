-- Mahjong – synchronizácia údajov hráča medzi zariadeniami
-- Ak si už spustil schema.sql, spusti v Supabase (SQL Editor → New query) len tento súbor.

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
