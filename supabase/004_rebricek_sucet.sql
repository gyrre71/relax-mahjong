-- Mahjong – rebríček podľa súčtu bodov
-- Výzva sa už nekončí: do tabuľky scores sa zapíše každá dohraná hra
-- (score = body za hru, boards = úroveň výzvy, duration_s = čas hry).
-- Hráči sú zoradení podľa súčtu všetkých bodov.
-- Supabase → SQL Editor → New query → vlož tento súbor → Run.

drop view if exists public.leaderboard;

create view public.leaderboard
with (security_invoker = on) as
select
  p.id                  as user_id,
  p.nickname,
  sum(s.score)::bigint  as total_score,
  count(*)              as games,
  max(s.boards)         as best_level,
  max(s.score)          as best_score,
  max(s.created_at)     as last_played
from public.scores s
join public.profiles p on p.id = s.user_id
group by p.id, p.nickname;

grant select on public.leaderboard to anon, authenticated;
