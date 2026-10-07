-- Username rules (like Roblox's): the format, the word list and how it's
-- read (underscores, numbers for letters, repeated letters), innocent words
-- that hide a bad one, phone numbers, reports, the hold, and the owner's
-- review.
begin;
\ir _helpers.psql
select plan(47);

-- ---------------------------------------------------------------- the format
select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@macpets.test');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select is((public.claim_username('one_two')).username::text, 'one_two', 'one underscore in the middle is fine');
select throws_ok($$select public.claim_username('one_two_three')$$, 'P0001', 'username_invalid', 'two underscores are not');
select throws_ok($$select public.claim_username('_lead')$$, 'P0001', 'username_invalid', 'nor one first');
select throws_ok($$select public.claim_username('trail_')$$, 'P0001', 'username_invalid', 'nor one last');
select throws_ok($$select public.claim_username('a__b')$$, 'P0001', 'username_invalid', 'nor two together');
reset role;
select throws_ok(
  $$update public.profiles set username = 'x_y_z' where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'$$,
  '23514', null, 'the table backs the underscore rule up');

-- ---------------------------------------------------------------- the word list
select is(
  array(select n from unnest(array[
    'fuck', 'FuCk_you', 'f_uck', 'fuuuuck', 'phuck', 'sh1t', 'b1tch', 'a55', 'b00bs', 'pet_80085',
    'pussy', 'porn_star', 'xxx', 'hitler', 'nigga', 'x1488x', 'kkk_member', 'isis', 'kys',
    'kill_yourself', 'cocaine', 'weed_lover', 'drunk_dave', 'heroin'
  ]) n where private.username_problem(n) is distinct from 'inappropriate'),
  '{}'::text[],
  'swearing, sexual, hateful, extremist, self-harm and drug names are caught, disguised or not');

select is(
  array(select n from unnest(array[
    'class', 'bass_player', 'grapes', 'therapist', 'scunthorpe', 'cockatoo', 'cocker_spaniel',
    'peacock', 'pussycat', 'shitzu', 'seaweed', 'heroine', 'nigeria', 'raccoon', 'sussex',
    'assassin', 'classic', 'analyst', 'document', 'titanic', 'hello', 'shell', 'skyscraper',
    'mississippi', 'dickens', 'spicy', 'cumulus', 'montenegro', 'thorny', 'mood', 'basement',
    'pitbull', 'dachshund', 'bichon', 'user123456', 'connortan', 'louie_cat', 'mochi_fan',
    'harshit', 'ishita', 'kshitij', 'fukuda', 'nazia', 'shiite', 'speedometer', 'booboo_bear',
    'whiskers', 'coonhound', 'cockapoo'
  ]) n where private.username_problem(n) is not null),
  '{}'::text[],
  'innocent names that hide a bad word (or a pet) still pass');

select is(
  array(select n from unnest(array['adm1n', 'm0d', 'supp0rt', 'staff_bob', 'macpets_hq'])
         n where private.username_problem(n) is distinct from 'reserved'),
  '{}'::text[],
  'names passing for the team are reserved, numbers for letters too');

select is(private.username_problem('call5551234567'), 'private', 'seven digits in a row look like a phone number');
select is(private.username_problem('ab123456'), null, 'six are fine');

select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select throws_ok($$select public.claim_username('fuuuck')$$, 'P0001', 'username_inappropriate', 'claiming says inappropriate');
select throws_ok($$select public.claim_username('adm1n')$$, 'P0001', 'username_reserved', 'or reserved');
select throws_ok($$select public.claim_username('ab1234567')$$, 'P0001', 'username_private', 'or private');

-- The list can grow without breaking anyone who already has the name.
select is((public.claim_username('pebble')).username::text, 'pebble', 'pebble is fine today');
reset role;
insert into private.username_terms (term, kind, category) values ('pebble', 'exact', 'profanity');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select lives_ok($$select public.claim_username('pebble')$$, 'keeping your own name passes a list that grew');
select tests.create_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@macpets.test');
select tests.login_as('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select throws_ok($$select public.claim_username('pebb1e')$$, 'P0001', 'username_inappropriate', 'but nobody new gets it');

-- ---------------------------------------------------------------- the list is private
select throws_ok($$select * from private.username_terms$$, '42501', null, 'clients cannot read the word list');
select throws_ok($$select private.username_problem('x')$$, '42501', null, 'nor test names against it');

-- ---------------------------------------------------------------- reports
select tests.create_named_user('grumpy_gus');
select tests.create_named_user('rita');
select tests.create_named_user('rob');
select tests.create_named_user('ray');
select tests.create_named_user('gus_pal');
select tests.uid('grumpy_gus') as gus \gset
select tests.add_weekly_xp(tests.uid('grumpy_gus'), 9900000);
select tests.befriend(tests.uid('grumpy_gus'), tests.uid('gus_pal'));

select tests.login_anon();
select throws_ok($$select public.report_username('grumpy_gus')$$, '42501', null, 'anon cannot report');

select tests.login_as(tests.uid('rita'));
select throws_ok($$select public.report_username('rita')$$, 'P0001', 'cant_report_yourself', 'nobody reports themselves');
select throws_ok($$select public.report_username('nobody_here')$$, 'P0001', 'user_not_found', 'an unknown name is not found');
select lives_ok($$select public.report_username('GRUMPY_GUS')$$, 'a report ignores capitals');
select lives_ok($$select public.report_username('grumpy_gus')$$, 'reporting again is fine');
select throws_ok($$select * from private.username_reports$$, '42501', null, 'clients cannot read reports');
select throws_ok($$update public.profiles set username_held = false$$, '42501', null, 'nor clear a hold');
reset role;
select is((select count(*)::int from private.username_reports where reporter_id = tests.uid('rita')), 1,
  'but it counts once');

select tests.login_as(tests.uid('rob'));
select public.report_username('grumpy_gus');
reset role;
select is((select username_held from public.profiles where id = tests.uid('grumpy_gus')), false,
  'two reporters are not enough to hold a name');

select tests.login_as(tests.uid('ray'));
select public.report_username('grumpy_gus');
reset role;
select is((select username_held from public.profiles where id = tests.uid('grumpy_gus')), true,
  'three different reporters hold it');

-- ---------------------------------------------------------------- held: off the global boards
set local role service_role;
select is_empty($$select 1 from public.public_board('weekly_xp', 100) where username = 'grumpy_gus'$$,
  'a held name is off the website board');
reset role;
select tests.login_as(tests.uid('rita'));
select is_empty($$select 1 from public.leaderboard('global', 'weekly_xp', 100) where username = 'grumpy_gus'$$,
  'and the app''s global board');
select tests.login_as(tests.uid('gus_pal'));
select ok(exists (select 1 from public.leaderboard('friends', 'weekly_xp', 50) where username = 'grumpy_gus'),
  'friends still see them');
select tests.login_as(tests.uid('grumpy_gus'));
select results_eq($$select rank, is_me from public.leaderboard('global', 'weekly_xp', 100) where username = 'grumpy_gus'$$,
  $$values (null::int, true)$$, 'they see their own row, unranked');

-- The hold belongs to the name: renaming lifts it, renaming back brings it back.
select is((public.claim_username('sunny_gus')).username_held, false, 'a new name starts clean');
select is((public.claim_username('grumpy_gus')).username_held, true, 'the reported name is still held');

-- ---------------------------------------------------------------- the owner's review
reset role;
select results_eq($$select reported_name, held, reports::int from private.username_review$$,
  $$values ('grumpy_gus', true, 3)$$, 'the review lists the name, held, with three reports');

select private.moderate_username('Grumpy_Gus', 'keep');
select is((select username_held from public.profiles where id = tests.uid('grumpy_gus')), false, 'keep lifts the hold');
select is_empty($$select 1 from private.username_review$$, 'and closes its reports');
select tests.login_as(tests.uid('rita'));
select public.report_username('grumpy_gus');
reset role;
select is((select count(*)::int from private.username_reports where resolved_at is null), 0,
  'the same people cannot hold a kept name again');

select private.moderate_username('grumpy_gus', 'remove');
select results_eq(
  format($$select username::text, username_held, username_removed from public.profiles where id = %L$$, :'gus'),
  $$values (null::text, false, true)$$, 'remove clears the name and says so');
select tests.login_as(tests.uid('rob'));
select throws_ok($$select public.claim_username('grumpy_gu5')$$, 'P0001', 'username_inappropriate',
  'nobody can take a removed name, however it''s spelled');
select tests.login_as(:'gus');
select is((public.claim_username('happy_gus')).username_removed, false, 'picking a new name clears the notice');
reset role;
select throws_ok($$select private.moderate_username('happy_gus', 'ban')$$, 'P0001', 'action_invalid', 'only remove or keep');
select throws_ok($$select private.moderate_username('nobody_here', 'keep')$$, 'P0001', 'user_not_found', 'an unknown name is not found');

select tests.login_as(tests.uid('rita'));
select throws_ok($$select private.moderate_username('happy_gus', 'remove')$$, '42501', null, 'clients cannot moderate');

-- ---------------------------------------------------------------- 20 a day
reset role;
insert into private.username_reports (reporter_id, reported_id, username)
select tests.uid('rob'), tests.uid('happy_gus'), 'old_name' || g from generate_series(1, 18) g;  -- plus grumpy_gus
select tests.login_as(tests.uid('rob'));
select lives_ok($$select public.report_username('ray')$$, 'the 20th report of the day goes through');
select throws_ok($$select public.report_username('rita')$$, 'P0001', 'too_many_reports', 'the 21st does not');

select * from finish();
rollback;
