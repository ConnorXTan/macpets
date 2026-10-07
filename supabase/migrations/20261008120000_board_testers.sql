-- Tester accounts stay off the global boards. A tester still plays: they
-- earn XP, have friends, see their friends board and their own row on the
-- global one (unranked), but strangers never see them ranked, in the app's
-- "Everyone" boards or on the website's public board. Set by hand
-- (service_role or SQL); clients can read their own flag but never change it.

alter table public.profiles add column is_tester boolean not null default false;

-- ---------------------------------------------------------------------------
-- leaderboard: as before, minus testers on the global boards
-- ---------------------------------------------------------------------------

create or replace function public.leaderboard(scope text, kind text, max_rows int default 50)
returns table (rank int, user_id uuid, username text, is_me boolean,
               xp bigint, level int, pet_id uuid, pet_name text)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid       uuid := auth.uid();
  today     date := (pg_catalog.clock_timestamp() at time zone 'utc')::date;
  this_week date;
  weekly    boolean;
  top_n     int;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  if leaderboard.scope is null or leaderboard.scope not in ('global', 'friends')
     or leaderboard.kind is null or leaderboard.kind not in ('weekly_xp', 'top_pet_level') then
    raise exception 'leaderboard_invalid';
  end if;

  -- Monday, UTC, as report_petting writes it
  this_week := today - (extract(isodow from today)::int - 1);
  weekly    := leaderboard.kind = 'weekly_xp';
  top_n     := least(greatest(coalesce(leaderboard.max_rows, 50), 1), 100);

  return query
    with circle (id) as (
      -- The caller and their friends: the only players the board names by
      -- id and pet.
      select uid
      union
      select case when f.requester = uid then f.addressee else f.requester end
        from public.friendships f
       where (f.requester = uid or f.addressee = uid)
         and f.status = 'accepted'
    ),
    entrants (id) as (
      -- Friends board: the circle, even at 0. Global: anyone with XP there,
      -- and always the caller (for their own row).
      select c.id from circle c
       where leaderboard.scope = 'friends'
      union
      select uid
      union
      select w.user_id from public.xp_weekly w
       where leaderboard.scope = 'global' and weekly
         and w.week_start = this_week and w.xp > 0
      union
      select p.owner_id from public.pets p
       where leaderboard.scope = 'global' and not weekly and p.xp > 0
    ),
    scores as (
      select e.id, pr.username::text as username, pr.is_tester,
             coalesce(case when weekly then w.xp else tp.xp end, 0) as xp,
             tp.id as pet_id, tp.name as pet_name
        from entrants e
        join public.profiles pr on pr.id = e.id
        left join public.xp_weekly w
          on weekly and w.user_id = e.id and w.week_start = this_week
        left join lateral (
          -- the top pet: most XP, oldest first on a tie
          select p.id, p.name, p.xp
            from public.pets p
           where not weekly and p.owner_id = e.id
           order by p.xp desc, p.created_at, p.id
           limit 1
        ) as tp on true
    ),
    board as (
      select s.*,
             pg_catalog.rank() over (order by s.xp desc)::int as rk,
             pg_catalog.row_number() over (order by s.xp desc, s.username, s.id) as rn
        from scores s
       where leaderboard.scope = 'friends'
          or (s.username is not null and s.xp > 0 and not s.is_tester)
    ),
    shown as (
      select b.rk, b.rn, b.id, b.username, b.xp, b.pet_id, b.pet_name
        from board b
       where b.rn <= top_n or b.id = uid
      union all
      -- The caller with nothing on the global board (or a tester, who is never
    -- ranked there): their own row, no rank.
      select null, null, s.id, s.username, s.xp, s.pet_id, s.pet_name
        from scores s
       where s.id = uid
         and not exists (select 1 from board b where b.id = uid)
    )
    -- Strangers show only username, XP, level and rank.
    select sh.rk,
           case when c.id is not null then sh.id end,
           sh.username,
           sh.id = uid,
           sh.xp,
           case when not weekly then public.level_for_xp(sh.xp) end,
           case when c.id is not null and not weekly then sh.pet_id end,
           case when c.id is not null and not weekly then sh.pet_name end
      from shown sh
      left join circle c on c.id = sh.id
     order by sh.rn nulls last;
end;
$$;

-- ---------------------------------------------------------------------------
-- public_board: the website's board, minus testers
-- ---------------------------------------------------------------------------

create or replace function public.public_board(kind text, max_rows int default 20)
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
         and not p.is_tester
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
                 and not pr.is_tester
                 and p.xp > 0
               order by p.owner_id, p.xp desc, p.created_at, p.id) as t
       order by t.xp desc, t.username
       limit top_n;
  end if;
end;
$$;
