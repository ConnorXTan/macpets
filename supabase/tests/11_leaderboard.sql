-- leaderboard(scope, kind, max_rows): both scopes and both kinds, shared
-- ranks on ties, the max_rows clamp, the caller's own row, what strangers
-- show, and that only this week's XP counts. Players here have millions of
-- XP so they rank above anyone already in a local database.
begin;
\ir _helpers.psql
select plan(31);

-- the caller (mia) and her friends fox, gnu and hen
select tests.create_named_user(n) from unnest(array[
  'mia', 'fox', 'gnu', 'hen', 'ant', 'bee', 'cow', 'owl', 'eel', 'zoe']) n;
select tests.create_user('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee', 'nameless@macpets.test');
select tests.befriend(tests.uid('mia'), tests.uid('fox'));
select tests.befriend(tests.uid('gnu'), tests.uid('mia'));
select tests.befriend(tests.uid('mia'), tests.uid('hen'));
-- owl asked mia (still waiting): not a friend
select tests.request(tests.uid('owl'), tests.uid('mia'));
-- friends of friends aren't friends
select tests.befriend(tests.uid('fox'), tests.uid('ant'));

-- this week's XP
select tests.add_weekly_xp(tests.uid('mia'), 2000000);
select tests.add_weekly_xp(tests.uid('fox'), 5000000);
select tests.add_weekly_xp(tests.uid('hen'), 3000000);
select tests.add_weekly_xp(tests.uid('ant'), 5000000);
select tests.add_weekly_xp(tests.uid('bee'), 4000000);
select tests.add_weekly_xp(tests.uid('cow'), 1000000);
select tests.add_weekly_xp(tests.uid('owl'), 6000000);
select tests.add_weekly_xp('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee', 8000000);
-- last week's
select tests.add_weekly_xp(tests.uid('gnu'), 9000000, tests.this_week() - 7);
select tests.add_weekly_xp(tests.uid('eel'), 20000000, tests.this_week() - 7);

-- pets (everyone also has Mochi at 0)
select tests.add_photo_pet(tests.uid('mia'), 'a0000000-0000-4000-8000-000000000001', 'Pip');
select tests.add_photo_pet(tests.uid('fox'), 'f0000000-0000-4000-8000-000000000001', 'Rex');
select tests.add_photo_pet(tests.uid('fox'), 'f0000000-0000-4000-8000-000000000002', 'Ace');
select tests.add_photo_pet(tests.uid('ant'), 'b0000000-0000-4000-8000-000000000001', 'Zed');
select tests.set_pet_xp('a0000000-0000-4000-8000-000000000001', 4000000);
select tests.set_pet_xp('f0000000-0000-4000-8000-000000000001', 7000000);
select tests.set_pet_xp('f0000000-0000-4000-8000-000000000002', 7000000);
select tests.set_pet_xp('b0000000-0000-4000-8000-000000000001', 7000000);
select tests.set_pet_xp(tests.mochi(tests.uid('hen')), 2500000);
select tests.set_pet_xp(tests.mochi(tests.uid('bee')), 1000000);
select tests.set_pet_xp(tests.mochi(tests.uid('owl')), 5000000);
select tests.set_pet_xp(tests.mochi('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee'), 9000000);
-- Rex and Ace tie: Rex is older, so Rex is fox's top pet
update public.pets set created_at = now() - interval '1 day'
 where id = 'f0000000-0000-4000-8000-000000000001';

select tests.login_as(tests.uid('mia'));

-- ---------------------------------------------------------------- weekly_xp, friends
select results_eq(
  $$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('friends', 'weekly_xp')$$,
  $$values
    (1, tests.uid('fox'), 'fox', false, 5000000::bigint, null::int, null::uuid, null::text),
    (2, tests.uid('hen'), 'hen', false, 3000000::bigint, null, null, null),
    (3, tests.uid('mia'), 'mia', true,  2000000::bigint, null, null, null),
    (4, tests.uid('gnu'), 'gnu', false, 0::bigint,       null, null, null)$$,
  'friends board: the caller and every friend, even at 0; only this week counts; no level or pet');

-- ---------------------------------------------------------------- weekly_xp, global
select results_eq(
  $$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('global', 'weekly_xp', 5)$$,
  $$values
    (1, null::uuid,       'owl', false, 6000000::bigint, null::int, null::uuid, null::text),
    (2, null,             'ant', false, 5000000::bigint, null, null, null),
    (2, tests.uid('fox'), 'fox', false, 5000000::bigint, null, null, null),
    (4, null,             'bee', false, 4000000::bigint, null, null, null),
    (5, tests.uid('hen'), 'hen', false, 3000000::bigint, null, null, null),
    (6, tests.uid('mia'), 'mia', true,  2000000::bigint, null, null, null)$$,
  'global board: ties share a rank, then by username; strangers have no user_id; '
  'the caller''s row comes after the top 5');
select results_eq(
  $$select rank, username, is_me from public.leaderboard('global', 'weekly_xp', 7)$$,
  $$values (1, 'owl', false), (2, 'ant', false), (2, 'fox', false), (4, 'bee', false),
           (5, 'hen', false), (6, 'mia', true), (7, 'cow', false)$$,
  'the caller in the top rows is listed once, in place');
select results_eq(
  $$select rank, username from public.leaderboard('global', 'weekly_xp', 2)$$,
  $$values (1, 'owl'), (2, 'ant'), (6, 'mia')$$,
  'max_rows cuts a tie by username');
select is_empty(
  $$select 1 from public.leaderboard('global', 'weekly_xp', 100)
     where username is null or username in ('gnu', 'eel', 'zoe') or xp = 8000000$$,
  'no one without a username, and no one with nothing this week (last week''s XP doesn''t count)');
select ok(
  (select bool_and(user_id is null and pet_id is null and pet_name is null)
     from public.leaderboard('global', 'weekly_xp', 100)
    where username not in ('mia', 'fox', 'hen')),
  'every stranger on the board shows no user_id or pet');
select is(
  (select count(*)::int from public.leaderboard('global', 'weekly_xp', 100) where is_me),
  1, 'exactly one row is the caller''s');

-- ---------------------------------------------------------------- top_pet_level, friends
select results_eq(
  $$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('friends', 'top_pet_level')$$,
  $$values
    (1, tests.uid('fox'), 'fox', false, 7000000::bigint, public.level_for_xp(7000000),
        'f0000000-0000-4000-8000-000000000001'::uuid, 'Rex'),
    (2, tests.uid('mia'), 'mia', true,  4000000::bigint, public.level_for_xp(4000000),
        'a0000000-0000-4000-8000-000000000001'::uuid, 'Pip'),
    (3, tests.uid('hen'), 'hen', false, 2500000::bigint, public.level_for_xp(2500000),
        tests.mochi(tests.uid('hen')), 'Mochi'),
    (4, tests.uid('gnu'), 'gnu', false, 0::bigint, 1,
        tests.mochi(tests.uid('gnu')), 'Mochi')$$,
  'top pet among friends: each one''s pet with the most XP (the older on a tie), its level, '
  'id and name; Mochi counts');

-- ---------------------------------------------------------------- top_pet_level, global
select results_eq(
  $$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('global', 'top_pet_level', 6)$$,
  $$values
    (1, null::uuid, 'ant', false, 7000000::bigint, public.level_for_xp(7000000), null::uuid, null::text),
    (1, tests.uid('fox'), 'fox', false, 7000000::bigint, public.level_for_xp(7000000),
        'f0000000-0000-4000-8000-000000000001'::uuid, 'Rex'),
    (3, null, 'owl', false, 5000000::bigint, public.level_for_xp(5000000), null, null),
    (4, tests.uid('mia'), 'mia', true, 4000000::bigint, public.level_for_xp(4000000),
        'a0000000-0000-4000-8000-000000000001'::uuid, 'Pip'),
    (5, tests.uid('hen'), 'hen', false, 2500000::bigint, public.level_for_xp(2500000),
        tests.mochi(tests.uid('hen')), 'Mochi'),
    (6, null, 'bee', false, 1000000::bigint, public.level_for_xp(1000000), null, null)$$,
  'global top pet: strangers show username, XP, level and rank, never their pet');
select is_empty(
  $$select 1 from public.leaderboard('global', 'top_pet_level', 100)
     where username is null or username in ('gnu', 'cow', 'zoe') or xp = 9000000$$,
  'no one without a username, and no one whose best pet has 0 XP');
select results_eq(
  $$select rank, username from public.leaderboard('global', 'top_pet_level', 1)$$,
  $$values (1, 'ant'), (4, 'mia')$$,
  'the caller''s row after the top 1');

-- ---------------------------------------------------------------- the caller with nothing there
select tests.login_as(tests.uid('zoe'));
select results_eq(
  $$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('global', 'weekly_xp', 1)$$,
  $$values
    (1, null::uuid, 'owl', false, 6000000::bigint, null::int, null::uuid, null::text),
    (null, tests.uid('zoe'), 'zoe', true, 0::bigint, null, null, null)$$,
  'a caller with no XP this week: their row has rank null');
select results_eq(
  $$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('global', 'top_pet_level', 1)$$,
  $$values
    (1, null::uuid, 'ant', false, 7000000::bigint, public.level_for_xp(7000000), null::uuid, null::text),
    (null, tests.uid('zoe'), 'zoe', true, 0::bigint, 1, tests.mochi(tests.uid('zoe')), 'Mochi')$$,
  'and on the top pet board, still with their own pet');
select results_eq(
  $$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('friends', 'weekly_xp')$$,
  $$values (1, tests.uid('zoe'), 'zoe', true, 0::bigint, null::int, null::uuid, null::text)$$,
  'with no friends, the friends board is just the caller, ranked');
select tests.login_as('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee');
select results_eq(
  $$select rank, user_id, username, is_me, xp from public.leaderboard('global', 'weekly_xp', 1)$$,
  $$values (1, null::uuid, 'owl', false, 6000000::bigint),
           (null, 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee'::uuid, null, true, 8000000::bigint)$$,
  'a caller without a username isn''t on the global board: rank null, their XP');

-- ---------------------------------------------------------------- max_rows
select tests.login_as(tests.uid('mia'));
select results_eq(
  $$select rank, username from public.leaderboard('friends', 'weekly_xp', 1)$$,
  $$values (1, 'fox'), (3, 'mia')$$,
  'max_rows 1');
select results_eq(
  $$select rank, username from public.leaderboard('friends', 'weekly_xp', 0)$$,
  $$values (1, 'fox'), (3, 'mia')$$,
  'max_rows 0 is clamped to 1');
select results_eq(
  $$select rank, username from public.leaderboard('friends', 'weekly_xp', -5)$$,
  $$values (1, 'fox'), (3, 'mia')$$,
  'so is a negative one');
select is(
  (select count(*)::int from public.leaderboard('friends', 'weekly_xp', null)), 4,
  'null max_rows is the default');

select tests.logout();
select tests.create_named_user('crowd' || i) from generate_series(1, 101) i;
select tests.add_weekly_xp(tests.uid('crowd' || i), 10000000 + i) from generate_series(1, 101) i;
select tests.befriend(tests.uid('mia'), tests.uid('crowd' || i)) from generate_series(1, 101) i;
select tests.login_as(tests.uid('mia'));
select results_eq(
  $$select count(*)::int, count(*) filter (where is_me)::int, max(rank) filter (where not is_me)
      from public.leaderboard('global', 'weekly_xp', 1000)$$,
  $$values (101, 1, 100)$$,
  'max_rows 1000 is clamped to 100 (plus the caller)');
select is(
  (select rank from public.leaderboard('global', 'weekly_xp', 1000) where is_me),
  107, 'the caller''s rank counts everyone above them');
select results_eq(
  $$select count(*)::int, count(*) filter (where is_me)::int
      from public.leaderboard('global', 'weekly_xp')$$,
  $$values (51, 1)$$,
  'the default is 50 (plus the caller)');
select results_eq(
  $$select count(*)::int, max(rank) from public.leaderboard('friends', 'weekly_xp', 1000)$$,
  $$values (101, 104)$$,
  'the friends board is clamped too: 105 players, the top 100 and the caller...');
select results_eq(
  $$select count(*)::int, max(rank) from public.leaderboard('friends', 'weekly_xp', 100)
     where not is_me$$,
  $$values (100, 100)$$,
  '...and its top 100 don''t include the caller...');
select is(
  (select rank from public.leaderboard('friends', 'weekly_xp', 100) where is_me),
  104, '...who comes after them with their rank');

-- ---------------------------------------------------------------- errors
select throws_ok($$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('everyone', 'weekly_xp')$$,
  'P0001', 'leaderboard_invalid', 'an unknown scope');
select throws_ok($$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('global', 'xp')$$,
  'P0001', 'leaderboard_invalid', 'an unknown kind');
select throws_ok($$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard(null, 'weekly_xp')$$,
  'P0001', 'leaderboard_invalid', 'a null scope');
select throws_ok($$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('friends', null)$$,
  'P0001', 'leaderboard_invalid', 'a null kind');
select tests.logout();
set local role authenticated;
select throws_ok($$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('global', 'weekly_xp')$$,
  'P0001', 'not_authenticated', 'no JWT sub: not_authenticated');
reset role;
select tests.login_anon();
select throws_ok($$select rank, user_id, username, is_me, xp, level, pet_id, pet_name from public.leaderboard('global', 'weekly_xp')$$,
  '42501', null, 'anon cannot see the boards');

select * from finish();
rollback;
