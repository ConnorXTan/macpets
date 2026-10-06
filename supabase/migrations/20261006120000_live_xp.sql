-- Live XP: the app now reports when petting stops (at most every 10 s) as
-- well as every 60 s while it goes on, so report_petting must not reward
-- reporting often.
--   * The elapsed-time clamp's slack becomes 10% of the elapsed time instead
--     of a flat 2 s, which a client reporting many times a second could farm.
--   * Fractional XP from the streak factors carries between reports
--     (petting_state.xp_fraction) instead of being floored away each time.

alter table public.petting_state
  add column xp_fraction numeric not null default 0;

-- ---------------------------------------------------------------------------
-- report_petting: called by the app when petting stops and every 60 s while
-- it goes on, with the pets on screen. Returns one row per (distinct) pet:
-- XP gained, new total, new level.
-- ---------------------------------------------------------------------------

create or replace function public.report_petting(pet_ids uuid[], seconds int)
returns table (pet_id uuid, xp_gained int, xp bigint, level int)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  -- Tunables: every XP number lives here (the level curve is level_for_xp).
  window_seconds constant int      := 60;    -- max seconds credited per report
  clock_slack    constant numeric  := 1.1;   -- elapsed time may run 10% short (network jitter)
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
  exact    numeric;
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
  -- server time since the last report. The slack is a share of that time,
  -- not a flat few seconds, so reporting more often never earns more.
  credited := greatest(0, least(coalesce(report_petting.seconds, 0), window_seconds));
  if st.last_report_at is not null then
    elapsed  := extract(epoch from ts - st.last_report_at);
    credited := least(credited, greatest(0, floor(elapsed * clock_slack))::int);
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
  -- Fractions of XP (from the 0.5 and 0.25 factors) carry to the next
  -- report, so many short reports earn what one long one would.
  day_base := case when st.day = today then st.day_base_xp else 0 end;
  exact    := credited * factor + st.xp_fraction;
  base     := least(floor(exact)::int, greatest(0, daily_cap - day_base));
  day_base := day_base + base;
  gained   := base * multiplier;

  update public.petting_state s
     set last_report_at = ts,
         streak_seconds = streak,
         day            = today,
         day_base_xp    = day_base,
         xp_fraction    = case when base < floor(exact) then 0 else exact - floor(exact) end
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
