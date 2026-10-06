-- delete_account: removes the caller's auth user, everything that cascades
-- from it, and their pictures; nobody else's.
begin;
\ir _helpers.psql
select plan(12);

select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@macpets.test');
select tests.create_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@macpets.test');
select tests.set_joined('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '1 day');
select tests.set_joined('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '1 day');
select tests.add_photo_pet('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a0000000-0000-4000-8000-000000000001', 'Biscuit');
select tests.add_photo_pet('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b0000000-0000-4000-8000-000000000001', 'Rex');
insert into storage.objects (bucket_id, name, owner_id) values
  ('pets', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000001.png', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  ('pets', 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA/A0000000-0000-4000-8000-000000000002.png', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  ('pets', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');

-- give both users petting history and weekly XP
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select * from public.report_petting(array['a0000000-0000-4000-8000-000000000001']::uuid[], 60);
select public.claim_username('alice');
select tests.login_as('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select * from public.report_petting(array['b0000000-0000-4000-8000-000000000001']::uuid[], 60);

-- anon and JWT-less callers can't
select tests.login_anon();
select throws_ok($$select public.delete_account()$$, '42501', null, 'anon cannot call delete_account');
select tests.logout();
set local role authenticated;
select throws_ok($$select public.delete_account()$$, 'P0001', 'not_authenticated', 'no JWT sub: not_authenticated');
reset role;

select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select lives_ok($$select public.delete_account()$$, 'a user can delete their account');
select tests.logout();

select is((select count(*)::int from auth.users where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), 0, 'auth user is gone');
select is((select count(*)::int from public.profiles where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), 0, 'profile is gone');
select is((select count(*)::int from public.pets where owner_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), 0, 'pets are gone, Mochi included');
select is((select count(*)::int from public.petting_state where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), 0, 'petting_state is gone');
select is((select count(*)::int from public.petting_reports where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), 0, 'petting_reports are gone');
select is((select count(*)::int from public.xp_weekly where user_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), 0, 'xp_weekly is gone');
select is((select count(*)::int from storage.objects where lower(name) like 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/%'), 0,
  'their pictures are gone (either case)');

select results_eq(
  $$select (select count(*)::int from public.pets where owner_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
           (select count(*)::int from public.xp_weekly where user_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
           (select count(*)::int from storage.objects where name like 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/%')$$,
  $$values (2, 1, 1)$$,
  'the other user keeps their pets, weekly XP and pictures'
);
select is(current_setting('storage.allow_delete_query', true), 'false',
  'the storage delete guard is switched back on afterwards');

select * from finish();
rollback;
