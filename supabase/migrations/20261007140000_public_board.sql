-- The website's public leaderboard: the global boards as a stranger sees
-- them in the app (rank, username, XP, level; no ids, no pet names), for
-- the site's server only. It calls this with its own secret key and caches
-- the result, so the database never faces the public directly: no grant to
-- anon or authenticated.

create function public.public_board(kind text, max_rows int default 20)
returns table (rank int, username text, xp bigint, level int)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  today     date := (pg_catalog.clock_timestamp() at time zone 'utc')::date;
  this_week date;
  top_n     int;
begin
  if public_board.kind is null or public_board.kind not in ('weekly_xp', 'top_pet_level') then
    raise exception 'leaderboard_invalid';
  end if;

  -- Monday, UTC, as report_petting writes it
  this_week := today - (extract(isodow from today)::int - 1);
  top_n     := least(greatest(coalesce(public_board.max_rows, 20), 1), 100);

  if public_board.kind = 'weekly_xp' then
    return query
      select (pg_catalog.rank() over (order by w.xp desc))::int, p.username::text, w.xp, null::int
        from public.xp_weekly w
        join public.profiles p on p.id = w.user_id
       where w.week_start = this_week
         and w.xp > 0
         and p.username is not null
       order by w.xp desc, p.username::text
       limit top_n;
  else
    -- each player's pet with the most XP, oldest first on a tie
    return query
      select (pg_catalog.rank() over (order by t.xp desc))::int, t.username, t.xp,
             public.level_for_xp(t.xp)
        from (select distinct on (p.owner_id) pr.username::text as username, p.xp
                from public.pets p
                join public.profiles pr on pr.id = p.owner_id
               where pr.username is not null
                 and p.xp > 0
               order by p.owner_id, p.xp desc, p.created_at, p.id) as t
       order by t.xp desc, t.username
       limit top_n;
  end if;
end;
$$;

revoke all on function public.public_board(text, int) from public, anon, authenticated;
grant execute on function public.public_board(text, int) to service_role;
