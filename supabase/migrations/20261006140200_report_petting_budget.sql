-- report_petting, hardened against the cheat review's exploits:
--   * A report under 5 s after the last one is refused (`too_soon`) and
--     writes nothing. The app never reports sooner than 10 s.
--   * A break only ends a streak if there were 90 s without petting between
--     two reports (elapsed - credited), not just 90 s between them: claiming
--     60 s after a 90 s gap is not a break.
--   * The 10% clock slack per report becomes one budget per streak: a streak
--     can't hold more seconds than the time since it started (plus a few for
--     network jitter), so reporting early and often never beats real time.
--     petting_state.streak_started_at remembers when it started.
--   * A report that crosses 600 or 1200 streak seconds is split there; only
--     the part past the threshold gets the lower factor.
--   * The very first report is clamped to the time since the profile was made.
--   * Only reports that credited something leave an audit row.
-- Error codes: too_soon.

alter table public.petting_state
  add column streak_started_at timestamptz;

-- Streaks from before: as if their seconds ran back to back up to the last
-- report.
update public.petting_state
   set streak_started_at = last_report_at - make_interval(secs => streak_seconds)
 where last_report_at is not null;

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
  min_gap        constant interval := interval '5 seconds'; -- sooner is refused (the app waits 10 s)
  clock_grace    constant int      := 3;     -- seconds a streak may run ahead of the clock (network jitter)
  streak_gap     constant int      := 90;    -- seconds without petting that end a streak
  full_until     constant int      := 600;   -- streak seconds at factor 1.0
  half_until     constant int      := 1200;  -- then 0.5; beyond this 0.25
  daily_cap      constant int      := 3600;  -- base XP per user per UTC day
  multiplier     constant int      := 1;     -- treat multiplier (phase 3)

  uid      uuid := auth.uid();
  slots    int;
  joined   timestamptz;
  ids      uuid[];
  st       public.petting_state;
  ts       timestamptz;
  today    date;
  elapsed  numeric;
  credited int;
  prev     int;           -- streak seconds before this report
  streak   int;           -- and after it
  started  timestamptz;   -- when the streak began
  day_base int;
  base     int;
  exact    numeric;
  gained   int;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  select p.pet_slots, p.created_at into slots, joined
    from public.profiles p where p.id = uid;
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

  -- Too soon after the last report: refused, and the exception undoes
  -- everything above, so the seconds can come with the next report.
  if st.last_report_at is not null and ts - st.last_report_at < min_gap then
    raise exception 'too_soon';
  end if;

  -- Seconds credited: what the app claims, at most the window...
  credited := greatest(0, least(coalesce(report_petting.seconds, 0), window_seconds));

  if st.last_report_at is null then
    -- ...and on the very first report, at most the account's age.
    credited := least(credited, greatest(0, floor(extract(epoch from ts - joined)))::int);
    prev     := 0;
    started  := ts - make_interval(secs => credited);
  else
    elapsed := extract(epoch from ts - st.last_report_at);
    if elapsed - credited >= streak_gap then
      -- A real break: that long without petting. A new streak starts with
      -- this report's seconds (which fit in the time since the last one).
      prev    := 0;
      started := ts - make_interval(secs => credited);
    else
      -- The same streak: all its seconds must fit in the time since it
      -- started, so reporting early and often never beats the clock.
      prev     := st.streak_seconds;
      started  := coalesce(st.streak_started_at,
                           st.last_report_at - make_interval(secs => prev));
      credited := least(credited, greatest(0,
                    floor(extract(epoch from ts - started))::int + clock_grace - prev));
    end if;
  end if;
  streak := prev + credited;

  -- The pet gets content after a while: 1.0 up to full_until, 0.5 up to
  -- half_until, 0.25 beyond, each for the seconds that fall in its range.
  -- Fractions of XP carry to the next report, so many short reports earn
  -- what one long one would.
  exact := greatest(0, least(streak, full_until) - least(prev, full_until))
         + 0.5  * greatest(0, least(streak, half_until) - greatest(prev, full_until))
         + 0.25 * greatest(0, streak - greatest(prev, half_until))
         + st.xp_fraction;

  -- Daily cap on base XP; the multiplier applies after it.
  day_base := case when st.day = today then st.day_base_xp else 0 end;
  base     := least(floor(exact)::int, greatest(0, daily_cap - day_base));
  day_base := day_base + base;
  gained   := base * multiplier;

  update public.petting_state s
     set last_report_at    = ts,
         streak_seconds    = streak,
         streak_started_at = started,
         day               = today,
         day_base_xp       = day_base,
         xp_fraction       = case when base < floor(exact) then 0 else exact - floor(exact) end
   where s.user_id = uid;

  -- The audit trail keeps the reports that credited something.
  if credited > 0 then
    insert into public.petting_reports
      (user_id, reported_at, pet_ids, seconds_claimed, seconds_credited, base_xp)
    values
      (uid, ts, ids, report_petting.seconds, credited, base);
  end if;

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
