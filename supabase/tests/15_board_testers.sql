-- Tester accounts stay off the global boards (the app's "Everyone" boards and
-- the website's public board) but still play: friends see them, and they see
-- their own row, unranked. Clients can't change the flag.
begin;
\ir _helpers.psql
select plan(9);

select tests.create_named_user('tess');
select tests.create_named_user('fran');
select tests.create_named_user('stan');
update public.profiles set is_tester = true where username = 'tess';

-- Huge numbers, so nothing else in the database comes between them.
select tests.add_weekly_xp(tests.uid('tess'), 9900000);
select tests.add_weekly_xp(tests.uid('stan'), 9000000);
select tests.set_pet_xp(tests.mochi(tests.uid('tess')), 99000000);
select tests.befriend(tests.uid('tess'), tests.uid('fran'));

-- ---------------------------------------------------------------- the website's board
set local role service_role;
select is_empty($$select 1 from public.public_board('weekly_xp', 100) where username = 'tess'$$,
  'a tester is not on the public weekly board');
select is_empty($$select 1 from public.public_board('top_pet_level', 100) where username = 'tess'$$,
  'nor on the public top pet board');
select ok(exists (select 1 from public.public_board('weekly_xp', 100) where username = 'stan'),
  'everyone else still is');
reset role;

-- ---------------------------------------------------------------- the app's boards
select tests.login_as(tests.uid('stan'));
select is_empty($$select 1 from public.leaderboard('global', 'weekly_xp', 100) where username = 'tess'$$,
  'a stranger never sees a tester ranked globally');
select is_empty($$select 1 from public.leaderboard('global', 'top_pet_level', 100) where username = 'tess'$$,
  '...on either board');
select tests.login_as(tests.uid('fran'));
select ok(exists (select 1 from public.leaderboard('friends', 'weekly_xp', 50) where username = 'tess'),
  'a friend still sees the tester on the friends board');
select tests.login_as(tests.uid('tess'));
select results_eq($$select rank, is_me from public.leaderboard('global', 'weekly_xp', 100) where username = 'tess'$$,
  $$values (null::int, true)$$,
  'the tester sees their own row on the global board, unranked');

-- ---------------------------------------------------------------- the flag itself
select is((select is_tester from public.profiles where id = tests.uid('tess')), true,
  'a tester can read their own flag');
select throws_ok($$update public.profiles set is_tester = false$$, '42501', null,
  'and cannot change it');

select * from finish();
rollback;
