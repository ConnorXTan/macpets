-- pets_enforce_limit: at most 50 photo pets per owner, one by one or in bulk.
-- (Racing inserts queue on a per-owner advisory lock; one session can't race
-- itself, so that part is covered by the lock being taken, not by a race.)
begin;
\ir _helpers.psql
select plan(9);

select tests.create_user('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', 'a@macpets.test');
select tests.create_user('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'b@macpets.test');

select tests.login_as('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');

select throws_ok(
  $$insert into public.pets (id, name) select gen_random_uuid(), 'p' || i from generate_series(1, 5000) i$$,
  'P0001', 'too_many_saved_pets',
  'a bulk insert of 5000 pets is refused'
);
select is((select count(*)::int from public.pets where kind = 'photo'), 0, '...and adds none of them');

select lives_ok(
  $$insert into public.pets (id, name) select gen_random_uuid(), 'p' || i from generate_series(1, 49) i$$,
  '49 photo pets in one insert are fine'
);
select lives_ok(
  $$insert into public.pets (id, name) values (gen_random_uuid(), 'fiftieth')$$,
  'the 50th is fine'
);
select throws_ok(
  $$insert into public.pets (id, name) values (gen_random_uuid(), 'fifty-first')$$,
  'P0001', 'too_many_saved_pets',
  'the 51st is refused'
);
select results_eq(
  $$select kind, count(*)::int from public.pets group by kind order by kind$$,
  $$values ('default', 1), ('photo', 50)$$,
  'Mochi doesn''t count towards the 50'
);

-- deleting one frees a place
select lives_ok(
  $$delete from public.pets where id = (select id from public.pets where kind = 'photo' limit 1)$$,
  'deleting a photo pet...');
select lives_ok(
  $$insert into public.pets (id, name) values (gen_random_uuid(), 'replacement')$$,
  '...makes room for another');

-- the limit is per owner
select tests.login_as('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb');
select lives_ok(
  $$insert into public.pets (id, name) values (gen_random_uuid(), 'mine')$$,
  'another user''s pets don''t count against you'
);

select * from finish();
rollback;
