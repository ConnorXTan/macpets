-- New-user trigger: profile without a username, plus the default pet Mochi.
begin;
\ir _helpers.psql
select plan(14);

select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@macpets.test');
select tests.create_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@macpets.test');

select results_eq(
  $$select username::text, pet_slots from public.profiles
     where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'$$,
  $$values (null::text, 1)$$,
  'a new user gets a profile with no username and 1 pet slot'
);

select results_eq(
  $$select kind, name, species, is_cutout, image_path, xp
      from public.pets where owner_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'$$,
  $$values ('default', 'Mochi', 'cat', true, null::text, 0::bigint)$$,
  'a new user gets exactly one pet: the default Mochi, a cat, 0 XP, no image'
);

select is(
  (select count(*)::int from public.pets where owner_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' and kind = 'default'),
  1,
  'each user gets their own Mochi'
);

select isnt(
  tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  tests.mochi('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  'the two Mochis are different rows'
);

select is(
  (select count(*)::int from public.petting_state
    where user_id in ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')),
  0,
  'no petting_state until the first report'
);

select throws_ok(
  $$insert into public.pets (owner_id, kind, name)
    values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'default', 'Mochi 2')$$,
  '23505', null,
  'a user can never have a second default pet'
);

select throws_ok(
  $$insert into public.pets (owner_id, kind, name, image_path)
    values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'photo', 'x', 'nope.png')$$,
  '23514', null,
  'image_path must be <owner_id>/<pet_id>.png'
);

-- schema facts the contract relies on
select is(
  (select extnamespace::regnamespace::text from pg_extension where extname = 'citext'),
  'extensions',
  'citext lives in the extensions schema'
);

select col_type_is('public', 'profiles', 'username', 'extensions', 'citext', 'profiles.username is citext');
select col_is_unique('public', 'profiles', 'username', 'profiles.username is unique');

select is(
  (select array_agg(relname::text order by relname)
     from pg_class
    where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity),
  null,
  'RLS is enabled on every public table'
);

select trigger_is('auth', 'users', 'on_auth_user_created', 'public', 'handle_new_user',
  'auth.users insert runs handle_new_user');

select is(
  (select prosecdef from pg_proc where oid = 'public.handle_new_user'::regproc),
  true,
  'handle_new_user is security definer'
);

-- deleting the auth user cascades to the profile and the default pet
delete from auth.users where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
select is(
  (select count(*)::int from public.pets where owner_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')
  + (select count(*)::int from public.profiles where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  0,
  'deleting the auth user removes the profile and pets'
);

select * from finish();
rollback;
