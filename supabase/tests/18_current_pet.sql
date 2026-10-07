-- The pet each player has on screen: set with set_active_pet (own pets
-- only, null for Mochi), shown on the friends board to friends and to you,
-- never to strangers, and back to Mochi if that pet is deleted.
begin;
\ir _helpers.psql
select plan(11);

select tests.create_named_user('cp_me');
select tests.create_named_user('cp_pal');
select tests.create_named_user('cp_stranger');
select tests.befriend(tests.uid('cp_me'), tests.uid('cp_pal'));
select tests.add_weekly_xp(tests.uid('cp_me'), 8800000);
select tests.add_weekly_xp(tests.uid('cp_stranger'), 8900000);
insert into public.pets (id, owner_id, kind, name, species, image_path) values
  ('c1000000-0000-4000-8000-000000000001', tests.uid('cp_me'), 'photo', 'Pip', 'dog',
   tests.uid('cp_me')::text || '/c1000000-0000-4000-8000-000000000001.png'),
  ('c1000000-0000-4000-8000-000000000002', tests.uid('cp_pal'), 'photo', 'Bo', 'cat',
   tests.uid('cp_pal')::text || '/c1000000-0000-4000-8000-000000000002.png');
insert into storage.objects (bucket_id, name, metadata) values
  ('pets', tests.uid('cp_me')::text || '/c1000000-0000-4000-8000-000000000001.png', '{"eTag": "\"v1\""}');

-- Until they say, a player's current pet is their Mochi.
select tests.login_as(tests.uid('cp_pal'));
select results_eq($$select avatar_kind, avatar_species, avatar_path from public.leaderboard('friends', 'weekly_xp', 50) where username = 'cp_me'$$,
  $$values ('default'::text, 'cat'::text, null::text)$$, 'until they choose, a friend shows as their Mochi');

-- Choosing a pet.
select tests.login_as(tests.uid('cp_me'));
select lives_ok($$select public.set_active_pet('c1000000-0000-4000-8000-000000000001')$$, 'you can choose your own pet');
select throws_ok($$select public.set_active_pet('c1000000-0000-4000-8000-000000000002')$$, 'P0001', 'not_your_pet',
  'not someone else''s');
select results_eq($$select avatar_kind, avatar_species, avatar_version from public.leaderboard('friends', 'weekly_xp', 50) where is_me$$,
  $$values ('photo'::text, 'dog'::text, 'v1'::text)$$, 'your own row shows it, with its picture''s version');
select tests.login_as(tests.uid('cp_pal'));
select is((select avatar_path from public.leaderboard('friends', 'weekly_xp', 50) where username = 'cp_me'),
  tests.uid('cp_me')::text || '/c1000000-0000-4000-8000-000000000001.png', 'a friend sees its picture');

-- Strangers never get it.
select tests.login_as(tests.uid('cp_stranger'));
select results_eq($$select avatar_kind, avatar_path from public.leaderboard('global', 'weekly_xp', 50) where username = 'cp_me'$$,
  $$values (null::text, null::text)$$, 'a stranger on the global board sees no pet');

-- Back to Mochi, by choice or because the pet is gone.
select tests.login_as(tests.uid('cp_me'));
select lives_ok($$select public.set_active_pet(null)$$, 'null means your Mochi');
select is((select avatar_kind from public.leaderboard('friends', 'weekly_xp', 50) where is_me), 'default', 'and shows as Mochi');
select public.set_active_pet('c1000000-0000-4000-8000-000000000001');
reset role;
delete from public.pets where id = 'c1000000-0000-4000-8000-000000000001';
select tests.login_as(tests.uid('cp_me'));
select is((select avatar_kind from public.leaderboard('friends', 'weekly_xp', 50) where is_me), 'default',
  'a deleted current pet falls back to Mochi');

select tests.login_anon();
select throws_ok($$select public.set_active_pet(null)$$, '42501', null, 'anon cannot set a pet');
select tests.logout();
set local role authenticated;
select throws_ok($$select public.set_active_pet(null)$$, 'P0001', 'not_authenticated', 'no caller, no pet');
reset role;

select * from finish();
rollback;
