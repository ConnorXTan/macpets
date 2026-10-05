-- Phase 1 server functions: level_for_xp, claim_username, report_petting,
-- delete_account. Errors are raised as the exception message so clients can
-- match on them:
--   not_authenticated  no caller (or the caller's profile is gone)
--   username_invalid, username_reserved, username_taken
--   not_your_pet, too_many_pets

-- ---------------------------------------------------------------------------
-- level_for_xp: level L starts at 100 * (L - 1)^2 XP. The Swift client mirrors
-- this: floor(sqrt(xp / 100.0)) + 1.
--
-- Computed exactly over the whole bigint range: floor(sqrt(x)) is the integer
-- square root of floor(x), and the numeric sqrt estimate is nudged by one
-- where rounding would cross a boundary (only happens above ~1e16 XP).
-- ---------------------------------------------------------------------------

create function public.level_for_xp(xp bigint)
returns int
language sql
immutable
strict
parallel safe
set search_path = ''
as $$
  select (r.s
          - (r.s * r.s > r.q)::int
          + ((r.s + 1) * (r.s + 1) <= r.q)::int
          + 1)::int
    from (select q.q, floor(sqrt(q.q::numeric))::bigint as s
            from (select greatest(xp, 0) / 100 as q) as q) as r;
$$;

-- ---------------------------------------------------------------------------
-- claim_username: set or change the caller's username
-- ---------------------------------------------------------------------------

create function public.claim_username(name text)
returns public.profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  reserved constant text[] := array[
    'admin', 'administrator', 'root', 'superuser', 'sysadmin', 'system',
    'support', 'help', 'helpdesk', 'contact', 'info', 'feedback',
    'staff', 'team', 'official', 'moderator', 'mod', 'mods',
    'security', 'abuse', 'privacy', 'legal', 'billing', 'payments',
    'store', 'shop', 'notch', 'notchpet', 'notch_pet', 'mochi',
    'mac', 'macpet', 'macpets', 'mac_pet', 'mac_pets',
    'supabase', 'api', 'www', 'mail', 'email', 'noreply', 'no_reply',
    'null', 'nil', 'none', 'undefined', 'anonymous', 'guest', 'user',
    'username', 'everyone', 'friends', 'leaderboard', 'settings',
    'account', 'login', 'signin', 'signup', 'logout'
  ];
  uid    uuid := auth.uid();
  wanted text := lower(claim_username.name);
  result public.profiles;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  if wanted is null or wanted !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'username_invalid';
  end if;

  if wanted = any (reserved)
     or starts_with(wanted, 'macpet')
     or starts_with(wanted, 'mac_pet')
     or starts_with(wanted, 'notchpet')
     or starts_with(wanted, 'notch_pet') then
    raise exception 'username_reserved';
  end if;

  -- Stored usernames are always lowercase (profiles_username_format), so a
  -- text comparison is the case-insensitive one. The citext unique index
  -- backs this up against races.
  if exists (
    select 1 from public.profiles p
    where p.username::text = wanted and p.id <> uid
  ) then
    raise exception 'username_taken';
  end if;

  begin
    update public.profiles p
       set username = wanted
     where p.id = uid
    returning p.* into result;
  exception when unique_violation then
    raise exception 'username_taken';
  end;

  if result.id is null then
    raise exception 'not_authenticated';
  end if;

  return result;
end;
$$;

-- ---------------------------------------------------------------------------
-- report_petting: called by the app every 60 s with the pets on screen.
-- Returns one row per (distinct) pet: XP gained, new total, new level.
-- ---------------------------------------------------------------------------

create function public.report_petting(pet_ids uuid[], seconds int)
returns table (pet_id uuid, xp_gained int, xp bigint, level int)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  -- Tunables: every XP number lives here (the level curve is level_for_xp).
  window_seconds constant int      := 60;    -- max seconds credited per report
  clock_grace    constant int      := 2;     -- slack on the elapsed-time clamp
  streak_gap     constant interval := interval '90 seconds'; -- gap that ends a streak
  full_until     constant int      := 600;   -- streak seconds at factor 1.0
  half_until     constant int      := 1200;  -- then 0.5; beyond this 0.25
  daily_cap      constant int      := 3600;  -- base XP per user per UTC day
  multiplier     constant int      := 1;     -- treat multiplier (phase 3)

  uid      uuid := auth.uid();
  slots    int;
  ids      uuid[];
  st       public.petting_state;
  ts       timestamptz;
  today    date;
  elapsed  numeric;
  credited int;
  streak   int;
  factor   numeric;
  day_base int;
  base     int;
  gained   int;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  select p.pet_slots into slots from public.profiles p where p.id = uid;
  if not found then
    raise exception 'not_authenticated';
  end if;

  if coalesce(cardinality(report_petting.pet_ids), 0) > slots then
    raise exception 'too_many_pets';
  end if;

  if exists (
    select 1
      from unnest(report_petting.pet_ids) as t (id)
     where t.id is null
        or not exists (
             select 1 from public.pets p
              where p.id = t.id and p.owner_id = uid
           )
  ) then
    raise exception 'not_your_pet';
  end if;

  ids := array(select distinct t.id from unnest(report_petting.pet_ids) as t (id));
  if cardinality(ids) = 0 then
    return;  -- no pets on screen: nothing to credit, state untouched
  end if;

  -- One report at a time per user: parallel calls queue here and each sees
  -- the previous call's last_report_at.
  insert into public.petting_state (user_id) values (uid)
  on conflict (user_id) do nothing;

  select s.* into st
    from public.petting_state s
   where s.user_id = uid
     for update;

  -- Read the clock after taking the lock so a queued call measures from the
  -- report that just finished.
  ts    := clock_timestamp();
  today := (ts at time zone 'utc')::date;

  -- Seconds credited: what the app claims, at most the window, at most the
  -- server time since the last report (plus a little slack).
  credited := greatest(0, least(coalesce(report_petting.seconds, 0), window_seconds));
  if st.last_report_at is not null then
    elapsed  := extract(epoch from ts - st.last_report_at);
    credited := least(credited, greatest(0, floor(elapsed) + clock_grace));
  end if;

  -- Streak of continuous petting; the pet gets content after a while.
  if st.last_report_at is not null and ts - st.last_report_at < streak_gap then
    streak := st.streak_seconds + credited;
  else
    streak := credited;
  end if;

  factor := case
              when streak <= full_until then 1.0
              when streak <= half_until then 0.5
              else 0.25
            end;

  -- Daily cap on base XP; the multiplier applies after it.
  day_base := case when st.day = today then st.day_base_xp else 0 end;
  base     := least(floor(credited * factor)::int, greatest(0, daily_cap - day_base));
  day_base := day_base + base;
  gained   := base * multiplier;

  update public.petting_state s
     set last_report_at = ts,
         streak_seconds = streak,
         day            = today,
         day_base_xp    = day_base
   where s.user_id = uid;

  insert into public.petting_reports
    (user_id, reported_at, pet_ids, seconds_claimed, seconds_credited, base_xp)
  values
    (uid, ts, ids, report_petting.seconds, credited, base);

  -- Every listed pet gains the same XP; the week's rollup gets all of it.
  if gained > 0 then
    insert into public.xp_weekly as w (user_id, week_start, xp)
    values (
      uid,
      today - (extract(isodow from today)::int - 1),
      gained::bigint * cardinality(ids)
    )
    on conflict (user_id, week_start)
    do update set xp = w.xp + excluded.xp;
  end if;

  return query
    update public.pets p
       set xp = p.xp + gained
     where p.id = any (ids)
       and p.owner_id = uid
    returning p.id, gained, p.xp, public.level_for_xp(p.xp);
end;
$$;

-- ---------------------------------------------------------------------------
-- delete_account: removes the caller's pictures and auth user. Deleting the
-- auth user cascades to profiles, pets, petting_state, petting_reports and
-- xp_weekly.
-- ---------------------------------------------------------------------------

create function public.delete_account()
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

  -- Storage blocks direct deletes unless this is set; scoped to this
  -- transaction and switched off again straight after.
  perform pg_catalog.set_config('storage.allow_delete_query', 'true', true);
  delete from storage.objects o
   where o.bucket_id = 'pets'
     and lower(o.name) like uid::text || '/%';
  perform pg_catalog.set_config('storage.allow_delete_query', 'false', true);

  delete from auth.users u where u.id = uid;
end;
$$;

-- ---------------------------------------------------------------------------
-- Execute privileges: nothing for public/anon, signed-in users only.
-- ---------------------------------------------------------------------------

revoke all on function public.level_for_xp(bigint) from public, anon, authenticated;
revoke all on function public.claim_username(text) from public, anon, authenticated;
revoke all on function public.report_petting(uuid[], int) from public, anon, authenticated;
revoke all on function public.delete_account() from public, anon, authenticated;

grant execute on function public.level_for_xp(bigint) to authenticated, service_role;
grant execute on function public.claim_username(text) to authenticated;
grant execute on function public.report_petting(uuid[], int) to authenticated;
grant execute on function public.delete_account() to authenticated;
