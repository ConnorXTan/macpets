-- New-user trigger: once the email is confirmed, a profile without a
-- username plus the default pet Mochi. And the token hook that keeps
-- sign-in to email codes.
begin;
\ir _helpers.psql
select plan(27);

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

select trigger_is('auth', 'users', 'on_auth_user_confirmed', 'public', 'handle_new_user',
  'confirming an auth user runs handle_new_user');
select hasnt_trigger('auth', 'users', 'on_auth_user_created',
  'the old insert trigger is gone');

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

-- ---------------------------------------------------------------- unconfirmed
-- Asking for a code, or a password sign-up, writes an unconfirmed user:
-- no account until the code is typed in.
select tests.create_user('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'c@macpets.test', false);
select is(
  (select count(*)::int from public.profiles where id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc')
  + (select count(*)::int from public.pets where owner_id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'),
  0,
  'an unconfirmed user has no profile and no Mochi'
);
update auth.users set raw_user_meta_data = '{"x": 1}' where id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
select is(
  (select count(*)::int from public.profiles where id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'),
  0,
  'other updates to an unconfirmed user make nothing'
);
select tests.confirm('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select results_eq(
  $$select (select count(*)::int from public.profiles where id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'),
           (select count(*)::int from public.pets
             where owner_id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc' and kind = 'default' and name = 'Mochi')$$,
  $$values (1, 1)$$,
  'typing in the code (confirming) makes the profile and Mochi'
);
select tests.confirm('cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select results_eq(
  $$select (select count(*)::int from public.profiles where id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'),
           (select count(*)::int from public.pets where owner_id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc')$$,
  $$values (1, 1)$$,
  'confirming again (an email change) makes nothing new'
);
select is(
  (select count(*)::int from public.pets where owner_id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  1,
  'a user confirmed on insert still has just their one Mochi'
);

-- ---------------------------------------------------------------- token hook
select is(
  public.block_password_sessions('{"user_id": "x", "authentication_method": "password",
    "claims": {"amr": [{"method": "password", "timestamp": 1}]}}'::jsonb),
  '{"error": {"http_code": 403, "message": "Sign in with the code from your email."}}'::jsonb,
  'a password sign-in gets no token'
);
select is(
  public.block_password_sessions('{"authentication_method": "token_refresh",
    "claims": {"amr": [{"method": "password", "timestamp": 1}]}}'::jsonb) -> 'error' ->> 'http_code',
  '403',
  'refreshing a session that began with a password gets no token'
);
select is(
  public.block_password_sessions('{"authentication_method": "token_refresh",
    "claims": {"amr": [{"method": "otp", "timestamp": 1}, {"method": "password", "timestamp": 2}]}}'::jsonb) -> 'error' ->> 'http_code',
  '403',
  'a password anywhere in amr gets no token'
);
select is(
  public.block_password_sessions('{"authentication_method": "otp",
    "claims": {"sub": "x", "amr": [{"method": "otp", "timestamp": 1}]}}'::jsonb),
  '{"authentication_method": "otp", "claims": {"sub": "x", "amr": [{"method": "otp", "timestamp": 1}]}}'::jsonb,
  'a code sign-in passes through unchanged'
);
select is(
  public.block_password_sessions('{"authentication_method": "token_refresh",
    "claims": {"sub": "x", "amr": [{"method": "magiclink", "timestamp": 1}]}}'::jsonb) -> 'claims' ->> 'sub',
  'x',
  'refreshing a code session passes through'
);
select is(
  public.block_password_sessions('{"authentication_method": "email/signup", "claims": {"sub": "x"}}'::jsonb) -> 'claims' ->> 'sub',
  'x',
  'no amr at all passes through'
);
select ok(
  has_function_privilege('supabase_auth_admin', 'public.block_password_sessions(jsonb)', 'execute')
  and not has_function_privilege('authenticated', 'public.block_password_sessions(jsonb)', 'execute')
  and not has_function_privilege('anon', 'public.block_password_sessions(jsonb)', 'execute'),
  'only Auth can run the hook'
);

select * from finish();
rollback;
