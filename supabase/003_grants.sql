-- Mahjong – prístupové práva pre Data API
-- Od leta 2026 Supabase v nových projektoch nesprístupňuje tabuľky automaticky,
-- preto treba práva prideliť ručne. Pravidlá RLS ďalej chránia dáta:
-- každý môže čítať rebríček, ale zapisovať len vlastné výsledky a údaje.
-- Supabase → SQL Editor → New query → vlož tento súbor → Run.

grant usage on schema public to anon, authenticated;

grant select         on public.profiles    to anon, authenticated;
grant update         on public.profiles    to authenticated;

grant select         on public.scores      to anon, authenticated;
grant insert         on public.scores      to authenticated;

grant select         on public.leaderboard to anon, authenticated;

grant select, insert, update on public.player_data to authenticated;

grant usage, select on all sequences in schema public to authenticated;
