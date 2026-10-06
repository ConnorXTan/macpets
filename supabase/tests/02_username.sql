-- claim_username: format, reserved names, taken (case-insensitive), rename.
begin;
\ir _helpers.psql
select plan(42);

select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@macpets.test');
select tests.create_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@macpets.test');

select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');

-- invalid
select throws_ok($$select public.claim_username('ab')$$, 'P0001', 'username_invalid', 'too short (2)');
select throws_ok($$select public.claim_username('abcdefghijklmnopqrstu')$$, 'P0001', 'username_invalid', 'too long (21)');
select throws_ok($$select public.claim_username('has space')$$, 'P0001', 'username_invalid', 'spaces are invalid');
select throws_ok($$select public.claim_username('dash-name')$$, 'P0001', 'username_invalid', 'dashes are invalid');
select throws_ok($$select public.claim_username('émile')$$, 'P0001', 'username_invalid', 'non-ASCII letters are invalid');
select throws_ok($$select public.claim_username(' bob')$$, 'P0001', 'username_invalid', 'whitespace is not trimmed');
select throws_ok($$select public.claim_username('')$$, 'P0001', 'username_invalid', 'empty is invalid');
select throws_ok($$select public.claim_username(null)$$, 'P0001', 'username_invalid', 'null is invalid');

-- reserved
select throws_ok($$select public.claim_username('admin')$$, 'P0001', 'username_reserved', 'admin is reserved');
select throws_ok($$select public.claim_username('Support')$$, 'P0001', 'username_reserved', 'reserved check runs after lowercasing');
select throws_ok($$select public.claim_username('MOCHI')$$, 'P0001', 'username_reserved', 'mochi is reserved');
select throws_ok($$select public.claim_username('notchpet_team')$$, 'P0001', 'username_reserved', 'names starting with notchpet are reserved');
select throws_ok($$select public.claim_username('MacPets_HQ')$$, 'P0001', 'username_reserved', 'names starting with macpets are reserved');
select throws_ok($$select public.claim_username('MacPets')$$, 'P0001', 'username_reserved', 'macpets is reserved');
select throws_ok($$select public.claim_username('mac_pet_help')$$, 'P0001', 'username_reserved', 'names starting with mac_pet are reserved');
select throws_ok($$select public.claim_username('notchpet')$$, 'P0001', 'username_reserved', 'the old app name stays reserved');
-- reserved anywhere in the name, not just exactly
select throws_ok($$select public.claim_username('admin1')$$, 'P0001', 'username_reserved', 'admin1 is reserved');
select throws_ok($$select public.claim_username('support_team')$$, 'P0001', 'username_reserved', 'support_team is reserved');
select throws_ok($$select public.claim_username('the_macpets')$$, 'P0001', 'username_reserved', 'the_macpets is reserved');
select throws_ok($$select public.claim_username('official_mac_pets')$$, 'P0001', 'username_reserved', 'official_mac_pets is reserved');
select throws_ok($$select public.claim_username('real_staff')$$, 'P0001', 'username_reserved', 'names containing staff are reserved');
select throws_ok($$select public.claim_username('chief_moderator')$$, 'P0001', 'username_reserved', 'names containing moderator are reserved');
select throws_ok($$select public.claim_username('i_am_notch_pet')$$, 'P0001', 'username_reserved', 'names containing notch_pet are reserved');
select throws_ok($$select public.claim_username('xmac_petx')$$, 'P0001', 'username_reserved', 'names containing mac_pet are reserved');
select throws_ok($$select public.claim_username('SysAdmin42')$$, 'P0001', 'username_reserved', 'the contains check runs after lowercasing');
select is((public.claim_username('mochi_cat')).username::text, 'mochi_cat', 'mochi is reserved exactly, mochi_cat is fine');
select is((public.claim_username('mac_fan')).username::text, 'mac_fan', 'mac on its own is only reserved exactly');
select is((public.claim_username('helpful_hal')).username::text, 'helpful_hal', 'other reserved words (help) are exact-only');

-- valid, lowercased
select is((public.claim_username('Connor_1')).username::text, 'connor_1', 'valid name is stored lowercased');
select is((public.claim_username('abc')).username::text, 'abc', '3 chars is valid');
select is((public.claim_username('abcdefghijklmnopqrst')).username::text, 'abcdefghijklmnopqrst', '20 chars is valid');
select is((public.claim_username('Connor_1')).id, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, 'returns the caller''s profile row');
select lives_ok($$select public.claim_username('connor_1')$$, 're-claiming your own name is fine');

-- taken, case-insensitively
select tests.login_as('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select throws_ok($$select public.claim_username('connor_1')$$, 'P0001', 'username_taken', 'another user''s name is taken');
select throws_ok($$select public.claim_username('CONNOR_1')$$, 'P0001', 'username_taken', 'taken is case-insensitive');

-- rename frees the old name
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select is((public.claim_username('connor_2')).username::text, 'connor_2', 'a user can rename');
select tests.login_as('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select is((public.claim_username('Connor_1')).username::text, 'connor_1', 'the old name is free after a rename');

-- clients can't write username directly
select throws_ok(
  $$update public.profiles set username = 'sneaky' where id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'$$,
  '42501', null,
  'clients cannot update profiles directly'
);

-- anon can't call it
select tests.login_anon();
select throws_ok($$select public.claim_username('anon_name')$$, '42501', null, 'anon cannot call claim_username');

-- no JWT: authenticated role without a sub
select tests.logout();
set local role authenticated;
select throws_ok($$select public.claim_username('ghost')$$, 'P0001', 'not_authenticated', 'no caller means not_authenticated');
reset role;

-- the table backs the rules up, even for direct writes
select throws_ok(
  $$update public.profiles set username = 'UPPER' where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'$$,
  '23514', null,
  'stored usernames must be lowercase a-z 0-9 _'
);
select throws_ok(
  $$update public.profiles set username = 'connor_1'::extensions.citext where id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'$$,
  '23505', null,
  'the unique index rejects a duplicate username'
);

select * from finish();
rollback;
