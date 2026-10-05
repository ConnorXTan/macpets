-- The private `pets` bucket and its policies, exercised the way the Storage
-- API does: as the signed-in user against storage.objects.
begin;
\ir _helpers.psql
select plan(20);

-- every pets-bucket object, bypassing RLS (to check what a client changed)
create function tests.objects_as_postgres()
returns setof storage.objects
language sql
security definer
set search_path = ''
as $$
  select * from storage.objects where bucket_id = 'pets';
$$;
grant execute on function tests.objects_as_postgres() to authenticated;

select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@notchpet.test');
select tests.create_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@notchpet.test');
insert into storage.objects (bucket_id, name, owner_id) values
  ('pets', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');

-- bucket settings
select results_eq(
  $$select public, file_size_limit, allowed_mime_types from storage.buckets where id = 'pets'$$,
  $$values (false, 2097152::bigint, array['image/png'])$$,
  'pets bucket is private, PNG only, 2 MiB max'
);

select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');

-- uploads (insert)
select lives_ok(
  $$insert into storage.objects (bucket_id, name, owner_id) values
    ('pets', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000001.png', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  'owner can upload <owner_id>/<pet_id>.png');
select lives_ok(
  $$insert into storage.objects (bucket_id, name, owner_id) values
    ('pets', 'AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA/A0000000-0000-4000-8000-000000000002.PNG', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')$$,
  'uppercase UUIDs (Swift uuidString) are accepted');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values
    ('pets', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/a0000000-0000-4000-8000-000000000003.png')$$,
  '42501', null, 'cannot upload into another user''s folder');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('pets', 'a0000000-0000-4000-8000-000000000003.png')$$,
  '42501', null, 'cannot upload outside a folder');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values ('pets', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/cat.png')$$,
  '42501', null, 'file name must be a pet UUID');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values
    ('pets', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000003.jpg')$$,
  '42501', null, 'file must be .png');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values
    ('pets', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/x/a0000000-0000-4000-8000-000000000003.png')$$,
  '42501', null, 'no subfolders');
select throws_ok(
  $$insert into storage.objects (bucket_id, name) values
    ('pets', 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000003.png.exe')$$,
  '42501', null, 'no trailing junk after .png');

-- reads (select)
select is(
  (select count(*)::int from storage.objects where bucket_id = 'pets'),
  2,
  'owner sees only their own two pictures'
);
select is_empty(
  $$select 1 from storage.objects where name like 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/%'$$,
  'owner cannot see another user''s pictures'
);

-- replace (update)
select lives_ok(
  $$update storage.objects set metadata = '{"size": 1}'
     where name = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000001.png'$$,
  'owner can replace their own picture');
select throws_ok(
  $$update storage.objects set name = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/a0000000-0000-4000-8000-000000000001.png'
     where name = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000001.png'$$,
  '42501', null, 'cannot move a picture into another user''s folder');
select lives_ok(
  $$update storage.objects set metadata = '{"size": 666}'
     where name = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/b0000000-0000-4000-8000-000000000001.png'$$,
  'updating another user''s picture runs...');
select is(
  (select metadata from tests.objects_as_postgres() where name like 'bbbbbbbb%'),
  null,
  '...but changes nothing'
);

-- delete (Storage blocks SQL deletes unless this guard is lifted, as the
-- Storage API does; lift it to reach the policy)
select set_config('storage.allow_delete_query', 'true', true);
select lives_ok(
  $$delete from storage.objects where name like 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb/%'$$,
  'deleting another user''s picture runs...');
select is(
  (select count(*)::int from tests.objects_as_postgres() where name like 'bbbbbbbb%'),
  1,
  '...but deletes nothing'
);
select lives_ok(
  $$delete from storage.objects where name = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/a0000000-0000-4000-8000-000000000001.png'$$,
  'owner can delete their own picture');
select is(
  (select count(*)::int from tests.objects_as_postgres() where name like 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/%'),
  0,
  '...and it is gone'
);
select set_config('storage.allow_delete_query', 'false', true);

-- anon sees nothing
select tests.login_anon();
select is_empty($$select 1 from storage.objects where bucket_id = 'pets'$$, 'anon cannot list or read pet pictures');

select * from finish();
rollback;
