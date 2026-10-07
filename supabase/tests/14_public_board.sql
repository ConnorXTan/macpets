-- public_board: the website's leaderboard. Only the site's server
-- (service_role) can call it, and it shows what a stranger sees in the app:
-- rank, username, XP and level, nothing else.
begin;
\ir _helpers.psql
select plan(11);

select tests.create_named_user('ann');
select tests.create_named_user('bob');
select tests.create_named_user('cat');
select tests.create_user('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'nameless@macpets.test');

-- Huge numbers, so whatever else is in the database can't get between them.
select tests.add_weekly_xp(tests.uid('ann'), 9000000);
select tests.add_weekly_xp(tests.uid('bob'), 9000000);
select tests.add_weekly_xp(tests.uid('cat'), 8000000);
select tests.add_weekly_xp('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 9900000);
select tests.add_weekly_xp(tests.uid('cat'), 9999999, (date_trunc('week', now() at time zone 'utc') - interval '7 days')::date);
select tests.set_pet_xp(tests.mochi(tests.uid('cat')), 40000000);

-- ---------------------------------------------------------------- who can call it
select tests.login_anon();
select throws_ok($$select * from public.public_board('weekly_xp')$$, '42501', null, 'anon can''t');
select tests.login_as(tests.uid('ann'));
select throws_ok($$select * from public.public_board('weekly_xp')$$, '42501', null, 'a signed-in user can''t');
select tests.logout();
set local role service_role;

-- ---------------------------------------------------------------- what it shows
select results_eq(
  $$select rank, username, xp from public.public_board('weekly_xp', 100)
     where username in ('ann', 'bob', 'cat')$$,
  $$values (1, 'ann', 9000000::bigint), (1, 'bob', 9000000::bigint), (3, 'cat', 8000000::bigint)$$,
  'this week, ties share a rank, by username; last week doesn''t count');
select is_empty(
  $$select 1 from public.public_board('weekly_xp', 100) where username is null$$,
  'players without a username aren''t on it');
select is(
  (select level from public.public_board('weekly_xp', 1) limit 1), null,
  'no level on the weekly board');
select results_eq(
  $$select rank, username, level from public.public_board('top_pet_level', 1)$$,
  $$values (1, 'cat', public.level_for_xp(40000000))$$,
  'top pet: the best pet''s XP and level');
select is(
  (select count(*)::int from public.public_board('weekly_xp', 2)), 2, 'max_rows rows at most');
select ok(
  (select count(*) from public.public_board('weekly_xp', 100000)) <= 100, 'and never more than 100');
select is(
  (select count(*)::int from public.public_board('weekly_xp', null)) <= 20, true, 'null means the default (20)');
select throws_ok($$select * from public.public_board('everything')$$,
  'P0001', 'leaderboard_invalid', 'an unknown board');
select is(
  pg_get_function_result('public.public_board(text, int)'::regprocedure),
  'TABLE(rank integer, username text, xp bigint, level integer)',
  'rank, username, XP and level: no ids, no pet names');

select * from finish();
rollback;
