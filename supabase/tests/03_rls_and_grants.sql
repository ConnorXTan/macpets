-- RLS isolation between users, column grants on pets, internal tables locked.
begin;
\ir _helpers.psql
select plan(49);

select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@macpets.test');
select tests.create_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@macpets.test');
select tests.add_photo_pet('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b0000000-0000-4000-8000-000000000001', 'Rex');
insert into public.xp_weekly (user_id, week_start, xp) values
  ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '2026-09-28', 10),
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', '2026-09-28', 20);

select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');

-- reads are isolated
select results_eq(
  $$select id from public.profiles$$,
  $$values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid)$$,
  'a user sees only their own profile'
);
select results_eq(
  $$select owner_id, kind from public.pets$$,
  $$values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, 'default')$$,
  'a user sees only their own pets'
);
select results_eq(
  $$select xp from public.xp_weekly$$,
  $$values (10::bigint)$$,
  'a user sees only their own xp_weekly rows'
);

-- inserting a photo pet with your own id
select throws_ok(
  $$insert into public.pets (id, name, species, is_cutout, image_path)
    values ('A0000000-0000-4000-8000-000000000001', 'Biscuit', 'dog', false,
            'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA/A0000000-0000-4000-8000-000000000001.png')$$,
  '23514', null,
  'image_path is lowercase, exactly the picture''s object name'
);
select lives_ok(
  $$insert into public.pets (id, name, species, is_cutout, image_path)
    values ('A0000000-0000-4000-8000-000000000001', 'Biscuit', 'dog', false,
            'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000001.png')$$,
  'a user can insert a photo pet with their own id (any case) and its image path'
);
select results_eq(
  $$select owner_id, kind, xp from public.pets where id = 'a0000000-0000-4000-8000-000000000001'$$,
  $$values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'::uuid, 'photo', 0::bigint)$$,
  'owner_id comes from the JWT, kind defaults to photo, xp to 0'
);

-- columns clients may never write on insert
select throws_ok(
  $$insert into public.pets (id, name, owner_id) values (gen_random_uuid(), 'x', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb')$$,
  '42501', null, 'insert cannot set owner_id (someone else)');
select throws_ok(
  $$insert into public.pets (id, name, owner_id) values (gen_random_uuid(), 'x', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  '42501', null, 'insert cannot set owner_id (even your own)');
select throws_ok(
  $$insert into public.pets (name, kind) values ('x', 'default')$$,
  '42501', null, 'insert cannot set kind');
select throws_ok(
  $$insert into public.pets (name, xp) values ('x', 1000000)$$,
  '42501', null, 'insert cannot set xp');
select throws_ok(
  $$insert into public.pets (name, created_at) values ('x', now() - interval '1 year')$$,
  '42501', null, 'insert cannot set created_at');

-- updates: only name, species, is_cutout, image_path
select lives_ok(
  $$update public.pets set name = 'Biscuit II', species = 'cat', is_cutout = true,
           image_path = null
     where id = 'a0000000-0000-4000-8000-000000000001'$$,
  'a user can update name, species, is_cutout and image_path');
select results_eq(
  $$select name, species, is_cutout, image_path from public.pets where id = 'a0000000-0000-4000-8000-000000000001'$$,
  $$values ('Biscuit II', 'cat', true, null::text)$$,
  'the update landed');
select throws_ok(
  $$update public.pets set xp = 999999 where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', null, 'update cannot set xp');
select throws_ok(
  $$update public.pets set kind = 'default' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', null, 'update cannot set kind');
select throws_ok(
  $$update public.pets set owner_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', null, 'update cannot set owner_id');
select throws_ok(
  $$update public.pets set id = gen_random_uuid() where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', null, 'update cannot change id');
select throws_ok(
  $$update public.pets set updated_at = now() - interval '1 day' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '42501', null, 'update cannot set updated_at');

-- constraints on client-written columns
select throws_ok(
  $$update public.pets set name = '' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', null, 'name must be at least 1 char');
select throws_ok(
  $$update public.pets set name = repeat('x', 41) where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', null, 'name must be at most 40 chars');
select throws_ok(
  $$update public.pets set species = 'bird' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', null, 'species must be cat, dog or unknown');
select throws_ok(
  $$update public.pets set name = U&'\202Eevil' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', null, 'no bidi overrides in names');
select throws_ok(
  $$update public.pets set name = U&'Bis\2066cuit' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', null, 'no bidi isolates in names');
select throws_ok(
  $$update public.pets set name = U&'Bis\200Bcuit' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', null, 'no zero-width spaces in names');
select throws_ok(
  $$update public.pets set name = E'Bis\ncuit' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', null, 'no newlines or other control characters in names');
select throws_ok(
  $$update public.pets set name = ' Biscuit' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', null, 'no leading or trailing spaces');
select throws_ok(
  $$update public.pets set name = '   ' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', null, 'a name can''t be only spaces');
select lives_ok(
  $$update public.pets set name = U&'Luna \+01F408\200D\2B1B' where id = 'a0000000-0000-4000-8000-000000000001'$$,
  'emoji joined with ZWJ (the black cat) are fine');
select throws_ok(
  $$update public.pets set image_path = 'pets/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000001.png'
     where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', null, 'image_path has no bucket prefix');
select throws_ok(
  $$update public.pets set image_path = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png'
     where id = 'a0000000-0000-4000-8000-000000000001'$$,
  '23514', null, 'image_path cannot point at another user''s picture');
select throws_ok(
  format($$update public.pets set image_path = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/%s.png' where id = '%s'$$,
         tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')),
  '23514', null, 'the default pet has no image');
select throws_ok(
  $$insert into public.pets (id, name) values ('b0000000-0000-4000-8000-000000000001', 'steal')$$,
  '23505', null, 'cannot insert over an existing pet id');

-- other users' rows are invisible to writes
select lives_ok(
  $$update public.pets set name = 'hacked' where id = 'b0000000-0000-4000-8000-000000000001'$$,
  'updating another user''s pet runs...');
select is((tests.pet('b0000000-0000-4000-8000-000000000001')).name, 'Rex', '...but changes nothing');
select lives_ok(
  $$delete from public.pets where id = 'b0000000-0000-4000-8000-000000000001'$$,
  'deleting another user''s pet runs...');
select isnt((tests.pet('b0000000-0000-4000-8000-000000000001')).id, null, '...but deletes nothing');

-- the default pet can't be deleted; photo pets can
select lives_ok(
  format($$delete from public.pets where id = '%s'$$, tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')),
  'deleting your default pet runs...');
select isnt(tests.mochi('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'), null, '...but Mochi is still there');
select lives_ok(
  $$delete from public.pets where id = 'a0000000-0000-4000-8000-000000000001'$$,
  'deleting your photo pet runs...');
select is((tests.pet('a0000000-0000-4000-8000-000000000001')).id, null, '...and removes it');

-- profiles, xp_weekly: read-only
select throws_ok($$insert into public.profiles (id) values (gen_random_uuid())$$, '42501', null, 'clients cannot insert profiles');
select throws_ok($$update public.profiles set pet_slots = 99$$, '42501', null, 'clients cannot change pet_slots');
select throws_ok($$delete from public.profiles$$, '42501', null, 'clients cannot delete profiles');
select throws_ok(
  $$insert into public.xp_weekly (user_id, week_start, xp) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', '2026-10-05', 1)$$,
  '42501', null, 'clients cannot write xp_weekly');

-- internal tables: no access at all
select throws_ok($$select * from public.petting_state$$, '42501', null, 'clients cannot read petting_state');
select throws_ok(
  $$insert into public.petting_state (user_id) values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  '42501', null, 'clients cannot write petting_state');
select throws_ok($$select * from public.petting_reports$$, '42501', null, 'clients cannot read petting_reports');

-- anon gets nothing
select tests.login_anon();
select throws_ok($$select * from public.pets$$, '42501', null, 'anon cannot read pets');
select throws_ok($$select * from public.profiles$$, '42501', null, 'anon cannot read profiles');

select * from finish();
rollback;
