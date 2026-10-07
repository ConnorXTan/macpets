-- friend_pets says which version of each picture is stored: the object's
-- ETag (without its quotes), changing when the picture does; null with no
-- picture.
begin;
\ir _helpers.psql
select plan(4);

select tests.create_named_user('pic_owner');
select tests.create_named_user('pic_friend');
select tests.befriend(tests.uid('pic_owner'), tests.uid('pic_friend'));
insert into public.pets (id, owner_id, kind, name, image_path) values
  ('a1000000-0000-4000-8000-000000000001', tests.uid('pic_owner'), 'photo', 'Pip',
   tests.uid('pic_owner')::text || '/a1000000-0000-4000-8000-000000000001.png'),
  ('a1000000-0000-4000-8000-000000000002', tests.uid('pic_owner'), 'photo', 'Bo',
   tests.uid('pic_owner')::text || '/a1000000-0000-4000-8000-000000000002.png');
insert into storage.objects (bucket_id, name, metadata) values
  ('pets', tests.uid('pic_owner')::text || '/a1000000-0000-4000-8000-000000000001.png',
   '{"eTag": "\"abc123\"", "size": 1000}');

select tests.login_as(tests.uid('pic_friend'));
select is((select image_version from public.friend_pets(tests.uid('pic_owner')) where name = 'Pip'), 'abc123',
  'a picture''s version is its ETag, without the quotes');
select is((select image_version from public.friend_pets(tests.uid('pic_owner')) where name = 'Bo'), null,
  'no picture uploaded yet: no version');
select is((select image_version from public.friend_pets(tests.uid('pic_owner')) where name = 'Mochi'), null,
  'nor for Mochi, who is drawn');

reset role;
update storage.objects set metadata = '{"eTag": "\"def456\"", "size": 1200}'
 where name = tests.uid('pic_owner')::text || '/a1000000-0000-4000-8000-000000000001.png';
select tests.login_as(tests.uid('pic_friend'));
select is((select image_version from public.friend_pets(tests.uid('pic_owner')) where name = 'Pip'), 'def456',
  'a new picture is a new version');

select * from finish();
rollback;
