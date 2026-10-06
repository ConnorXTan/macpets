-- report_petting: clamps, the 5 s refusal, streaks and their clock budget,
-- split factors, daily cap, errors, xp_weekly rollup, and the cheat review's
-- exploits. Time is controlled by writing petting_state directly
-- (tests.set_state puts last_report_at a given interval before the clock,
-- tests.wait moves it further back).
begin;
\ir _helpers.psql
select plan(82);

select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@macpets.test');
select tests.create_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@macpets.test');
select tests.create_user('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'c@macpets.test');
select tests.set_joined('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '1 day');
select tests.set_joined('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '1 day');
select tests.add_photo_pet('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a0000000-0000-4000-8000-000000000001', 'Biscuit');
select tests.add_photo_pet('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b0000000-0000-4000-8000-000000000001', 'Rex');

-- XP gained by the caller's Mochi for one report of `secs` seconds
create function tests.gain(secs int)
returns int
language sql
set search_path = ''
as $$
  select r.xp_gained
    from public.report_petting(array[tests.mochi(auth.uid())], secs) r;
$$;

-- XP from `n` reports of `secs` claimed seconds, `gap` seconds apart (the
-- first one right away)
create function tests.gain_every(n int, secs int, gap numeric)
returns int
language plpgsql
set search_path = ''
as $$
declare
  total int := 0;
begin
  for i in 1..n loop
    if i > 1 then
      perform tests.wait(auth.uid(), gap);
    end if;
    total := total + tests.gain(secs);
  end loop;
  return total;
end;
$$;

-- audit rows written for user A
create function tests.audit_rows()
returns int
language sql
security definer
set search_path = ''
as $$
  select count(*)::int from public.petting_reports
   where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
$$;

select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');

-- ---------------------------------------------------------------- clamps
select is(tests.gain(500), 60, 'first report: credited = least(seconds, 60)');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds, 60, 'first report starts the streak');
select ok(
  extract(epoch from clock_timestamp() - (tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_started_at)
    between 60 and 61,
  'the streak started the report''s seconds before it');

select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30 seconds');
select is(tests.gain(10), 10, 'claimed seconds under the elapsed time are credited as claimed');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10 minutes');
select is(tests.gain(600), 60, 'never more than 60 s per report');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30 seconds');
select is(tests.gain(-50), 0, 'negative seconds credit nothing');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30 seconds');
select is(tests.gain(null), 0, 'null seconds credit nothing');

-- ---------------------------------------------------------------- too soon
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '4.9 seconds', 100, 50);
select set_config('tests.state_before',
  (select row(s.*)::text from tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa') s), true);
select set_config('tests.audit_before', tests.audit_rows()::text, true);
select set_config('tests.xp_before', (tests.pet(tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'))).xp::text, true);
select throws_ok($$select tests.gain(60)$$, 'P0001', 'too_soon', 'a report under 5 s after the last one is refused');
select is(
  (select row(s.*)::text from tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa') s),
  current_setting('tests.state_before'),
  '...and leaves the state exactly as it was');
select is(tests.audit_rows(), current_setting('tests.audit_before')::int, '...and writes no audit row');
select is((tests.pet(tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'))).xp,
          current_setting('tests.xp_before')::bigint, '...and no XP');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '-30 seconds');
select throws_ok($$select tests.gain(60)$$, 'P0001', 'too_soon', 'a last report in the future is refused too');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '5 seconds');
select is(tests.gain(60), 8, '5 s after the last report is fine: 5 s + the 3 s grace');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', null);
select is(tests.gain(60), 60, 'a first report is never too soon');
select throws_ok($$select tests.gain(60)$$, 'P0001', 'too_soon', 'a second report straight after it is');

-- ---------------------------------------------------------------- first report
select tests.login_as('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select is(tests.gain(60), 0, 'a brand-new account''s first report gets only the seconds since it was made');
select tests.set_state('cccccccc-cccc-4ccc-8ccc-cccccccccccc', null);
select tests.set_joined('cccccccc-cccc-4ccc-8ccc-cccccccccccc', '20.7 seconds');
select is(tests.gain(60), 20, 'a 20 s old account''s first report gets 20');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');

-- ---------------------------------------------------------------- streak factors
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 540);
select is(tests.gain(60), 60, 'streak 540 -> 600: factor 1.0');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds, 600, 'streak_seconds is now 600');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 600);
select is(tests.gain(60), 30, 'streak 600 -> 660: factor 0.5');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 1140);
select is(tests.gain(60), 30, 'streak 1140 -> 1200: factor 0.5');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 1200);
select is(tests.gain(60), 15, 'streak 1200 -> 1260: factor 0.25');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 590);
select is(tests.gain(60), 35, 'a report crossing 600 is split: 10 s at 1.0 + 50 s at 0.5');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 1180);
select is(tests.gain(60), 20, 'a report crossing 1200 is split: 20 s at 0.5 + 40 s at 0.25');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 560);
select is(tests.gain(60), 50, 'crossing at 620: 40 s at 1.0 + 20 s at 0.5');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 610);
select is(tests.gain(25), 12, 'factor applies to the credited seconds, rounded down (25 x 0.5)');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).xp_fraction, 0.5::numeric, 'the half XP left over is kept for the next report');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 635, 0, (clock_timestamp() at time zone 'utc')::date, 0.5);
select is(tests.gain(25), 13, 'a carried half makes the next report whole (25 x 0.5 + 0.5)');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 1210, 0, (clock_timestamp() at time zone 'utc')::date, 0.75);
select is(tests.gain(5), 2, 'fractions carry past 1200 too (5 x 0.25 + 0.75)');

-- ---------------------------------------------------------------- breaks
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '89 seconds', 5000);
select is(tests.gain(60), 15, 'a gap under 90 s keeps the streak going');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds, 5060, 'streak_seconds grew to 5060');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90.5 seconds', 5000);
select is(tests.gain(60), 15, 'claiming 60 s after a 90.5 s gap is no break: only 30.5 s without petting');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '149 seconds', 5000);
select is(tests.gain(60), 15, 'nor is 149 s with 60 claimed (89 s without petting)');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '150 seconds', 5000);
select is(tests.gain(60), 60, '90 s without petting resets the streak: factor 1.0 again');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds, 60, 'streak_seconds restarted at 60');
select ok(
  extract(epoch from clock_timestamp() - (tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_started_at)
    between 60 and 61,
  'the new streak started 60 s before the report');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '95 seconds', 5000);
select is(tests.gain(0), 0, 'an empty report after 95 s idle...');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds, 0, '...ends the streak too');

-- ---------------------------------------------------------------- clock budget
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30 seconds');
select is(tests.gain(60), 33, '30 s into a streak: at most 30 s + the 3 s grace');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10 seconds');
select is(tests.gain(60), 13, '10 s since the last report, streak empty: 10 + 3 = 13');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '54.6 seconds', 300, 0,
  (clock_timestamp() at time zone 'utc')::date, 0, '300 seconds');
select is(tests.gain(60), 3, 'a streak already holding all its time gets just the grace');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '20 seconds', 100, 0,
  (clock_timestamp() at time zone 'utc')::date, 0, '400 seconds');
select is(tests.gain(60), 60, 'time the streak didn''t use is still there (60 of the 303 left)');

-- ---------------------------------------------------------------- the cheat review's exploits
-- 1. Timing breaks: 60 s every 54.6 s until the streak reaches 600, then
--    claim 60 after 90.5 s. The streak no longer resets, so the half rate holds.
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', null);
select tests.gain_every(11, 60, 54.6);
select tests.wait('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 90.5);
select is(tests.gain(60), 30, 'exploit 1: claiming 60 s after a 90.5 s pause pays half, not full');
select ok((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds > 600, 'exploit 1: the streak carried on');
-- the simplest version: 60 s every 90.5 s
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', null);
select is(tests.gain_every(12, 60, 90.5), 660,
  'exploit 1b: 60 s every 90.5 s builds a streak like anyone else (600 at 1.0, then half)');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds, 720, 'exploit 1b: streak 720, never reset');
-- the honest way to reset: really stop for 90 s
select tests.wait('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 150);
select is(tests.gain(60), 60, 'a real 90 s rest (150 s gap, 60 claimed) still resets');

-- 2. Clock slack: 60 s every 54.6 s used to earn 1.1x real time.
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', null);
-- (offset 0 keeps the volatile call from being run twice by `between`)
select ok(g between 550 and 60 + 491 + 3,
  'exploit 2: 60 s every 54.6 s earns real time (60 + 491.4 s, + 3 s grace), not 1.1x (600)')
  from (select tests.gain_every(10, 60, 54.6) as g offset 0) as t;
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', null);
select ok(tests.gain_every(10, 22, 20.1) <= 22 + 180 + 3,
  'exploit 2: 22 s every 20.1 s earns real time too, not 1.1x');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', null);
select ok(tests.gain_every(60, 60, 5) <= 60 + 295 + 3,
  'reporting every 5 s (the closest allowed) can''t beat real time either');

-- 7. Reports that credit nothing leave no audit row.
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30 seconds');
select set_config('tests.audit_before', tests.audit_rows()::text, true);
select is(tests.gain(0), 0, 'a report of 0 s...');
select is(tests.audit_rows(), current_setting('tests.audit_before')::int, '...writes no audit row');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '54.6 seconds', 300, 0,
  (clock_timestamp() at time zone 'utc')::date, 0, '297 seconds');
select is(tests.gain(60), 0, 'nor does a report the clock budget credits nothing');
select is(tests.audit_rows(), current_setting('tests.audit_before')::int, '...no audit row');

-- ---------------------------------------------------------------- daily cap
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 0, 14390);
select is(tests.gain(60), 10, 'only 10 base XP left before the 14400 daily cap');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).day_base_xp, 14400, 'day_base_xp is at the cap');
select tests.logout();
select results_eq(
  $$select seconds_claimed, seconds_credited, base_xp from public.petting_reports
     where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' order by id desc limit 1$$,
  $$values (60, 60, 10)$$,
  'the audit row records claimed, credited and capped base XP'
);
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 0, 14400);
select is(tests.gain(60), 0, 'nothing once the cap is hit');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 1200, 14390);
select is(tests.gain(60), 10, 'cap applies after the streak factor (15 -> 10)');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 0, 14400,
  (clock_timestamp() at time zone 'utc')::date - 1);
select is(tests.gain(60), 60, 'a new UTC day resets the cap');
select results_eq(
  $$select day, day_base_xp from tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  $$values ((clock_timestamp() at time zone 'utc')::date, 60)$$,
  'day moved to today and day_base_xp restarted'
);

-- ---------------------------------------------------------------- several pets
select tests.set_slots('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 2);
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 0, 14390);
select results_eq(
  format($$select pet_id, xp_gained from public.report_petting(array['%s', 'a0000000-0000-4000-8000-000000000001']::uuid[], 60) order by xp_gained, pet_id$$,
         tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')),
  format($$select * from (values ('%s'::uuid, 10), ('a0000000-0000-4000-8000-000000000001'::uuid, 10)) v order by 2, 1$$,
         tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')),
  'every listed pet gains the same base XP'
);
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).day_base_xp, 14400,
  'the cap counts base XP once per report, not once per pet');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds');
select is(
  (select count(*)::int from public.report_petting(
     array[tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')], 60)),
  1,
  'a pet listed twice is credited once'
);

-- ---------------------------------------------------------------- errors
select tests.set_slots('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 1);
select throws_ok(
  format($$select * from public.report_petting(array['%s', 'a0000000-0000-4000-8000-000000000001']::uuid[], 60)$$,
         tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')),
  'P0001', 'too_many_pets', 'more pets than pet_slots');
select throws_ok(
  $$select * from public.report_petting(array['b0000000-0000-4000-8000-000000000001']::uuid[], 60)$$,
  'P0001', 'not_your_pet', 'another user''s pet');
select throws_ok(
  $$select * from public.report_petting(array[gen_random_uuid()], 60)$$,
  'P0001', 'not_your_pet', 'a pet that doesn''t exist');
select throws_ok(
  $$select * from public.report_petting(array[null]::uuid[], 60)$$,
  'P0001', 'not_your_pet', 'a null pet id');

select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 7, 8);
select is_empty($$select * from public.report_petting('{}'::uuid[], 60)$$, 'no pets: no rows');
select is_empty($$select * from public.report_petting(null, 60)$$, 'null pets: no rows');
select results_eq(
  $$select streak_seconds, day_base_xp from tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  $$values (7, 8)$$,
  'a report with no pets leaves the state alone'
);

-- ---------------------------------------------------------------- xp_weekly
select is(
  tests.weekly_xp('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  (select sum(xp)::bigint from public.pets),
  'xp_weekly holds every XP point the user''s pets gained this week'
);
select is(
  (select week_start from public.xp_weekly),
  date_trunc('week', clock_timestamp() at time zone 'utc')::date,
  'the row is for this week, starting Monday (UTC)'
);
select is(
  tests.weekly_xp('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  null,
  'other users'' weekly XP is untouched'
);

-- ---------------------------------------------------------------- return shape
select tests.logout();
update public.pets set xp = 9990 where id = 'a0000000-0000-4000-8000-000000000001';
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10 seconds');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select results_eq(
  $$select pet_id, xp_gained, xp, level
      from public.report_petting(array['a0000000-0000-4000-8000-000000000001']::uuid[], 10)$$,
  $$values ('a0000000-0000-4000-8000-000000000001'::uuid, 10, 10000::bigint, 11)$$,
  'returns pet_id, xp_gained, the new xp total and its level'
);
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 0, 14400);
select results_eq(
  $$select xp_gained, xp, level
      from public.report_petting(array['a0000000-0000-4000-8000-000000000001']::uuid[], 60)$$,
  $$values (0, 10000::bigint, 11)$$,
  'a capped report still returns the pet with 0 gained'
);

-- ---------------------------------------------------------------- who may call
select tests.login_as('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select is(
  (select count(*)::int from public.report_petting(array['b0000000-0000-4000-8000-000000000001']::uuid[], 60)),
  1,
  'B can credit their own pet'
);
select is(
  (select xp from public.pets where id = 'b0000000-0000-4000-8000-000000000001'),
  60::bigint,
  'B''s pet gained 60'
);
select tests.logout();
set local role authenticated;
select throws_ok(
  $$select * from public.report_petting(array['b0000000-0000-4000-8000-000000000001']::uuid[], 60)$$,
  'P0001', 'not_authenticated', 'no JWT sub: not_authenticated');
reset role;
select tests.login_anon();
select throws_ok(
  $$select * from public.report_petting(array['b0000000-0000-4000-8000-000000000001']::uuid[], 60)$$,
  '42501', null, 'anon cannot call report_petting');

select tests.logout();
select is(
  (select count(*)::int from public.petting_reports
    where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' and seconds_credited = 0),
  0,
  'no audit row anywhere above is for a report that credited nothing'
);
select ok(
  (select count(*)::int from public.petting_reports where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa') > 0,
  'reports that credited something did leave rows'
);

select * from finish();
rollback;
