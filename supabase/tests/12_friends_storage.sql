-- Friends' pictures: an accepted friend can read the picture of each of the
-- other's photo pets (an object at a photo pet's image_path), and nothing
-- else: not a stranger's, a former friend's, someone waiting on a request,
-- other objects in a friend's folder, or another bucket. Friends still can't
-- write or delete. Exercised as the signed-in user against storage.objects,
-- the way the Storage API does.
begin;
\ir _helpers.psql
select plan(31);

-- A signed-in download, as the local Storage API marks it (the hosted one
-- says 'object.get_authenticated_info'). Friends can read pictures only this
-- way (see the last section for the others).
select set_config('storage.operation', 'storage.object.get_authenticated', true);

-- every object in a bucket, bypassing RLS (to check what a client changed)
create function tests.objects_as_postgres()
returns setof storage.objects
language sql
security definer
set search_path = ''
as $$
  select * from storage.objects;
$$;
grant execute on function tests.objects_as_postgres() to authenticated;

-- a photo pet with its image_path set, as the app inserts it before uploading
create function tests.add_pictured_pet(uid uuid, pet uuid)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.pets (id, owner_id, kind, name, image_path)
  values (pet, uid, 'photo', 'Pet', uid::text || '/' || pet::text || '.png');
$$;

-- the pets-bucket objects the caller can see
create function tests.visible()
returns setof text
language sql
set search_path = ''
as $$
  select o.name from storage.objects o where o.bucket_id = 'pets' order by o.name;
$$;

select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@macpets.test');
select tests.create_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@macpets.test');
select tests.create_user('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'c@macpets.test');
select tests.create_user('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'd@macpets.test');
select tests.create_user('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee', 'e@macpets.test');
select tests.create_user('ffffffff-ffff-4fff-8fff-ffffffffffff', 'f@macpets.test');

-- A is friends with B, D and E; C is a stranger; A asked F (waiting)
select tests.befriend('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select tests.befriend('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select tests.befriend('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee');
select tests.request('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'ffffffff-ffff-4fff-8fff-ffffffffffff');

select tests.add_pictured_pet('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a0000000-0000-4000-8000-000000000001');
select tests.add_pictured_pet('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b0000000-0000-4000-8000-000000000001');
select tests.add_pictured_pet('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b0000000-0000-4000-8000-000000000002');
select tests.add_pictured_pet('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b0000000-0000-4000-8000-000000000003');
select tests.add_pictured_pet('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'c0000000-0000-4000-8000-000000000001');
select tests.add_pictured_pet('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'd0000000-0000-4000-8000-000000000001');
select tests.add_pictured_pet('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee', 'e0000000-0000-4000-8000-000000000001');
select tests.add_pictured_pet('ffffffff-ffff-4fff-8fff-ffffffffffff', 'f0000000-0000-4000-8000-000000000001');

insert into storage.buckets (id, name, public) values ('zz_other', 'zz_other', false);
insert into storage.objects (bucket_id, name, owner_id) values
  ('pets', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000001.png', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'),
  ('pets', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  ('pets', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000002.png', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  -- not pictures of a pet: no pet behind it, a case variant, something else
  ('pets', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-0000000000ff.png', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  ('pets', 'BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBBB/B0000000-0000-4000-8000-000000000001.png', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  ('pets', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/notes.txt', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'),
  ('pets', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc/c0000000-0000-4000-8000-000000000001.png', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'),
  ('pets', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd/d0000000-0000-4000-8000-000000000001.png', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd'),
  ('pets', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee/e0000000-0000-4000-8000-000000000001.png', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee'),
  ('pets', 'ffffffff-ffff-4fff-8fff-ffffffffffff/f0000000-0000-4000-8000-000000000001.png', 'ffffffff-ffff-4fff-8fff-ffffffffffff'),
  -- a friend's picture's name in another bucket
  ('zz_other', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');

-- ---------------------------------------------------------------- reads
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select results_eq(
  $$select * from tests.visible()$$,
  $$values ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000001.png'),
           ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png'),
           ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000002.png'),
           ('dddddddd-dddd-4ddd-8ddd-dddddddddddd/d0000000-0000-4000-8000-000000000001.png'),
           ('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee/e0000000-0000-4000-8000-000000000001.png')$$,
  'A sees their own picture and their friends'' photo pets'' pictures');
select is_empty(
  $$select 1 from storage.objects where name like 'cccccccc-%'$$,
  'not a stranger''s');
select is_empty(
  $$select 1 from storage.objects where name like 'ffffffff-%'$$,
  'not of someone A asked who hasn''t accepted');
select is_empty(
  $$select 1 from storage.objects where name = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-0000000000ff.png'$$,
  'not an object in a friend''s folder with no pet behind it');
select is_empty(
  $$select 1 from storage.objects where lower(name) like 'bbbbbbbb-%' and name <> lower(name)$$,
  'not a case variant of a friend''s picture');
select is_empty(
  $$select 1 from storage.objects where name like '%/notes.txt'$$,
  'not anything else in a friend''s folder');
select is_empty(
  $$select 1 from storage.objects where bucket_id <> 'pets'$$,
  'not the same name in another bucket');

select tests.login_as('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select ok(
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000001.png' in (select * from tests.visible()),
  'and the other way round');
select tests.login_as('ffffffff-ffff-4fff-8fff-ffffffffffff');
select results_eq(
  $$select * from tests.visible()$$,
  $$values ('ffffffff-ffff-4fff-8fff-ffffffffffff/f0000000-0000-4000-8000-000000000001.png')$$,
  'someone with a request waiting for them sees only their own');

-- ---------------------------------------------------------------- friends can't write
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values
    ('pets', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000003.png')$$,
  '42501', null, 'a friend can''t upload a picture for their friend''s pet');
select lives_ok(
  $$update storage.objects set metadata = '{"size": 666}'
     where name = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png'$$,
  'replacing a friend''s picture runs...');
select is(
  (select metadata from tests.objects_as_postgres()
    where bucket_id = 'pets' and name = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png'),
  null,
  '...but changes nothing');
select lives_ok(
  $$update storage.objects set name = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/b0000000-0000-4000-8000-000000000001.png'
     where name = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png'$$,
  'moving a friend''s picture into your own folder runs...');
select is(
  (select owner_id from tests.objects_as_postgres()
    where bucket_id = 'pets' and name = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png'),
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  '...but moves nothing');
select set_config('storage.allow_delete_query', 'true', true);
select lives_ok(
  $$delete from storage.objects where name like 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/%'$$,
  'deleting a friend''s pictures runs...');
select is(
  (select count(*)::int from tests.objects_as_postgres()
    where bucket_id = 'pets' and name like 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/%'),
  4,
  '...but deletes nothing');
select set_config('storage.allow_delete_query', 'false', true);

-- ---------------------------------------------------------------- friendships ending
select lives_ok($$select public.remove_friend('dddddddd-dddd-4ddd-8ddd-dddddddddddd')$$,
  'A removes D');
select is_empty(
  $$select 1 from storage.objects where name like 'dddddddd-%'$$,
  'a former friend''s pictures close again');
select tests.login_as('dddddddd-dddd-4ddd-8ddd-dddddddddddd');
select is_empty(
  $$select 1 from storage.objects where name like 'aaaaaaaa-%'$$,
  'both ways');

select tests.login_as('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee');
select ok(
  'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000001.png' in (select * from tests.visible()),
  'E sees A''s picture...');
select lives_ok($$select public.block_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  '...until E blocks A');
select is_empty(
  $$select 1 from storage.objects where name like 'aaaaaaaa-%'$$,
  'then E can''t see A''s pictures');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select is_empty(
  $$select 1 from storage.objects where name like 'eeeeeeee-%'$$,
  'nor A E''s');

-- a picture outlives its pet until the owner removes it; friends lose it
-- with the pet
select tests.logout();
delete from public.pets where id = 'b0000000-0000-4000-8000-000000000002';
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select is_empty(
  $$select 1 from storage.objects where name = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000002.png'$$,
  'the picture of a deleted pet closes to friends');
select tests.login_as('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select ok(
  'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000002.png' in (select * from tests.visible()),
  'the owner still sees it (to delete it)');

-- ---------------------------------------------------------------- anon
select tests.login_anon();
select is_empty($$select 1 from storage.objects$$, 'anon sees no pictures');
select throws_ok($$select private.is_friends_pet_picture('x')$$, '42501', null,
  'anon can''t reach the private helper');

-- ---------------------------------------------------------------- other operations
-- A signed URL would work without signing in and outlive the friendship;
-- listings and the rest aren't needed. Friends only download.
select tests.logout();
select tests.forget('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select tests.befriend('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc');
select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
select set_config('storage.operation', 'storage.object.sign', true);
select is_empty(
  $$select 1 from storage.objects where name like 'cccccccc-%'$$,
  'a friend can''t sign a URL to a friend''s picture');
select set_config('storage.operation', 'storage.object.list', true);
select is_empty(
  $$select 1 from storage.objects where name like 'cccccccc-%'$$,
  'nor list a friend''s folder');
select set_config('storage.operation', '', true);
select is_empty(
  $$select 1 from storage.objects where name like 'cccccccc-%'$$,
  'nor read with no operation set');
select set_config('storage.operation', 'object.get_authenticated_info', true);
select isnt_empty(
  $$select 1 from storage.objects where name like 'cccccccc-%'$$,
  'but can download the way the hosted platform labels it');
select set_config('storage.operation', 'storage.object.get_authenticated', true);

select * from finish();
rollback;
