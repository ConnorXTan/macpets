-- The pet each player has on screen, so a friends board can show it next
-- to their name. The app says which with set_active_pet when you switch
-- (null: your Mochi). Strangers never get it; the website's board doesn't
-- show pets at all.

alter table public.profiles
  add column active_pet_id uuid references public.pets (id) on delete set null;

-- set_active_pet: the caller's own pet, or null for their Mochi.
create function public.set_active_pet(pet uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;
  if set_active_pet.pet is not null and not exists (
    select 1 from public.pets p where p.id = set_active_pet.pet and p.owner_id = uid
  ) then
    raise exception 'not_your_pet';
  end if;
  update public.profiles p set active_pet_id = set_active_pet.pet where p.id = uid;
end;
$$;

revoke all on function public.set_active_pet(uuid) from public, anon, authenticated;
grant execute on function public.set_active_pet(uuid) to authenticated;

-- leaderboard: as before, plus the current pet (kind, species, picture path
-- and its version) for you and your friends.
drop function public.leaderboard(text, text, int);

create function public.leaderboard(scope text, kind text, max_rows int default 50)
returns table (rank int, user_id uuid, username text, is_me boolean,
               xp bigint, level int, pet_id uuid, pet_name text,
               avatar_kind text, avatar_species text, avatar_path text, avatar_version text)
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
      select e.id, pr.username::text as username, pr.is_tester, pr.username_held,
             coalesce(case when weekly then w.xp else tp.xp end, 0) as xp,
             tp.id as pet_id, tp.name as pet_name,
             cp.kind as avatar_kind, cp.species as avatar_species,
             cp.image_path as avatar_path, cp.image_version as avatar_version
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
        left join lateral (
          -- the pet they have on screen now (their Mochi until they say)
          select p.kind, p.species, p.image_path,
                 (select coalesce(nullif(btrim(o.metadata->>'eTag', '"'), ''), o.updated_at::text)
                    from storage.objects o
                   where o.bucket_id = 'pets' and o.name = p.image_path) as image_version
            from public.pets p
           where p.owner_id = e.id
             and (p.id = pr.active_pet_id or p.kind = 'default')
           order by (p.id = pr.active_pet_id) desc nulls last, p.created_at
           limit 1
        ) as cp on true
    ),
    board as (
      select s.*,
             pg_catalog.rank() over (order by s.xp desc)::int as rk,
             pg_catalog.row_number() over (order by s.xp desc, s.username, s.id) as rn
        from scores s
       where leaderboard.scope = 'friends'
          or (s.username is not null and s.xp > 0 and not s.is_tester and not s.username_held)
    ),
    shown as (
      select b.rk, b.rn, b.id, b.username, b.xp, b.pet_id, b.pet_name,
             b.avatar_kind, b.avatar_species, b.avatar_path, b.avatar_version
        from board b
       where b.rn <= top_n or b.id = uid
      union all
      -- The caller with nothing on the global board (or a tester, or a name
    -- held for review, never ranked there): their own row, no rank.
      select null, null, s.id, s.username, s.xp, s.pet_id, s.pet_name,
             s.avatar_kind, s.avatar_species, s.avatar_path, s.avatar_version
        from scores s
       where s.id = uid
         and not exists (select 1 from board b where b.id = uid)
    )
    -- Strangers show only username, XP, level and rank; the current pet's
    -- picture only to friends (and you).
    select sh.rk,
           case when c.id is not null then sh.id end,
           sh.username,
           sh.id = uid,
           sh.xp,
           case when not weekly then public.level_for_xp(sh.xp) end,
           case when c.id is not null and not weekly then sh.pet_id end,
           case when c.id is not null and not weekly then sh.pet_name end,
           case when c.id is not null then sh.avatar_kind end,
           case when c.id is not null then sh.avatar_species end,
           case when c.id is not null then sh.avatar_path end,
           case when c.id is not null then sh.avatar_version end
      from shown sh
      left join circle c on c.id = sh.id
     order by sh.rn nulls last;
end;
$$;

revoke all on function public.leaderboard(text, text, int) from public, anon, authenticated;
grant execute on function public.leaderboard(text, text, int) to authenticated;
