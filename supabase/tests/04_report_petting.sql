-- report_petting: clamps, streak factors, daily cap, errors, xp_weekly rollup.
-- Time is controlled by writing petting_state directly (tests.set_state puts
-- last_report_at a given interval before the clock).
begin;
\ir _helpers.psql
select plan(51);

select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@macpets.test');
select tests.create_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@macpets.test');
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

select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');

-- ---------------------------------------------------------------- clamps
select is(tests.gain(500), 60, 'first report: credited = least(seconds, 60)');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds, 60, 'first report starts the streak');
select is(tests.gain(60), 0, 'immediate second report: credited = elapsed (0), no flat slack');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds, 60, 'a report under 90 s later adds its credited seconds (0) to the streak');

select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30 seconds');
select is(tests.gain(60), 33, '30 s since the last report: credited = floor(30 x 1.1)');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30 seconds');
select is(tests.gain(10), 10, 'claimed seconds under the elapsed time are credited as claimed');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10 minutes');
select is(tests.gain(600), 60, 'never more than 60 s per report');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30 seconds');
select is(tests.gain(-50), 0, 'negative seconds credit nothing');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '30 seconds');
select is(tests.gain(null), 0, 'null seconds credit nothing');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '-30 seconds');
select is(tests.gain(60), 0, 'a last report in the future credits nothing');

-- ---------------------------------------------------------------- streak
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 540);
select is(tests.gain(60), 60, 'streak 540 -> 600: factor 1.0');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds, 600, 'streak_seconds is now 600');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 600);
select is(tests.gain(60), 30, 'streak 600 -> 660: factor 0.5');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 1140);
select is(tests.gain(60), 30, 'streak 1140 -> 1200: factor 0.5');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 1200);
select is(tests.gain(60), 15, 'streak 1200 -> 1260: factor 0.25');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '89 seconds', 5000);
select is(tests.gain(60), 15, 'a gap under 90 s keeps the streak going');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds, 5060, 'streak_seconds grew to 5060');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '90 seconds', 5000);
select is(tests.gain(60), 60, 'a gap of 90 s resets the streak: factor 1.0 again');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).streak_seconds, 60, 'streak_seconds restarted at 60');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 610);
select is(tests.gain(25), 12, 'factor applies to the credited seconds, rounded down (25 x 0.5)');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).xp_fraction, 0.5::numeric, 'the half XP left over is kept for the next report');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 635, 0, (clock_timestamp() at time zone 'utc')::date, 0.5);
select is(tests.gain(25), 13, 'a carried half makes the next report whole (25 x 0.5 + 0.5)');

-- ---------------------------------------------------------------- reporting often
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '900 milliseconds');
select is(tests.gain(60), 0, 'under a second since the last report credits nothing, however often it comes');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '10 seconds');
select is(tests.gain(60), 11, '10 s since the last report: floor(10 x 1.1) = 11, at most 10% over');

-- ---------------------------------------------------------------- daily cap
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 0, 3590);
select is(tests.gain(60), 10, 'only 10 base XP left before the 3600 daily cap');
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).day_base_xp, 3600, 'day_base_xp is at the cap');
select tests.logout();
select results_eq(
  $$select seconds_claimed, seconds_credited, base_xp from public.petting_reports
     where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' order by id desc limit 1$$,
  $$values (60, 60, 10)$$,
  'the audit row records claimed, credited and capped base XP'
);
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 0, 3600);
select is(tests.gain(60), 0, 'nothing once the cap is hit');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 1200, 3590);
select is(tests.gain(60), 10, 'cap applies after the streak factor (15 -> 10)');
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 0, 3600,
  (clock_timestamp() at time zone 'utc')::date - 1);
select is(tests.gain(60), 60, 'a new UTC day resets the cap');
select results_eq(
  $$select day, day_base_xp from tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  $$values ((clock_timestamp() at time zone 'utc')::date, 60)$$,
  'day moved to today and day_base_xp restarted'
);

-- ---------------------------------------------------------------- several pets
select tests.set_slots('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 2);
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 0, 3590);
select results_eq(
  format($$select pet_id, xp_gained from public.report_petting(array['%s', 'a0000000-0000-4000-8000-000000000001']::uuid[], 60) order by xp_gained, pet_id$$,
         tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')),
  format($$select * from (values ('%s'::uuid, 10), ('a0000000-0000-4000-8000-000000000001'::uuid, 10)) v order by 2, 1$$,
         tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')),
  'every listed pet gains the same base XP'
);
select is((tests.state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')).day_base_xp, 3600,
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
select tests.set_state('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '60 seconds', 0, 3600);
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
  (select count(*)::int from public.petting_reports where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  26,
  'every successful report with pets wrote an audit row'
);

select * from finish();
rollback;
