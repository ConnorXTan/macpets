-- Contract signatures, security definer hardening, execute and table grants.
begin;
\ir _helpers.psql
select plan(25);

-- exact signatures the Swift client is built against
select results_eq(
  $$select p.proname::text collate "default", pg_get_function_identity_arguments(p.oid), pg_get_function_result(p.oid)
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and p.proname in ('level_for_xp', 'claim_username', 'report_petting', 'delete_account')
     order by 1$$,
  $$values
    ('claim_username', 'name text', 'profiles'),
    ('level_for_xp', 'xp bigint', 'integer'),
    ('report_petting', 'pet_ids uuid[], seconds integer',
     'TABLE(pet_id uuid, xp_gained integer, xp bigint, level integer)')$$,
  'callable functions match the contract'
);
select hasnt_function('public', 'delete_account',
  'delete_account is gone: the delete-account Edge Function deletes accounts');

-- every security definer function pins search_path to ''
select is(
  (select array_agg(p.proname::text order by p.proname)
     from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and p.prosecdef
      and not coalesce(p.proconfig @> array['search_path=""'], false)),
  null,
  'all public security definer functions set search_path = '''''
);
select results_eq(
  $$select p.proname::text collate "default" from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.prosecdef order by 1$$,
  $$values ('claim_username'), ('handle_new_user'), ('report_petting')$$,
  'exactly these functions are security definer'
);

-- execute: nobody via PUBLIC, nothing for anon
select is(
  (select array_agg(p.proname::text order by p.proname)
     from pg_proc p, aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
    where p.pronamespace = 'public'::regnamespace
      and a.grantee = 0 and a.privilege_type = 'EXECUTE'),
  null,
  'no public function is executable by PUBLIC'
);
select is(
  (select array_agg(p.proname::text order by p.proname)
     from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and has_function_privilege('anon', p.oid, 'execute')),
  null,
  'anon can execute no public function'
);
select results_eq(
  $$select p.proname::text collate "default" from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and has_function_privilege('authenticated', p.oid, 'execute')
     order by 1$$,
  $$values ('claim_username'), ('level_for_xp'), ('report_petting')$$,
  'authenticated can execute exactly the three RPCs'
);

-- tables: anon has nothing anywhere; internal tables closed to clients
select is(
  (select array_agg(c.relname::text order by c.relname)
     from pg_class c
    where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
      and has_table_privilege('anon', c.oid, 'select, insert, update, delete, truncate, references, trigger')),
  null,
  'anon has no table privileges in public'
);
select ok(
  not has_table_privilege('authenticated', 'public.petting_state', 'select, insert, update, delete, truncate, references, trigger')
  and not has_any_column_privilege('authenticated', 'public.petting_state', 'select, insert, update, references'),
  'authenticated has no access to petting_state'
);
select ok(
  not has_table_privilege('authenticated', 'public.petting_reports', 'select, insert, update, delete, truncate, references, trigger')
  and not has_any_column_privilege('authenticated', 'public.petting_reports', 'select, insert, update, references'),
  'authenticated has no access to petting_reports'
);
select ok(
  not has_any_column_privilege('authenticated', 'public.profiles', 'insert, update')
  and not has_table_privilege('authenticated', 'public.profiles', 'delete, truncate'),
  'authenticated cannot write profiles (username, pet_slots)'
);
select ok(
  not has_any_column_privilege('authenticated', 'public.xp_weekly', 'insert, update')
  and not has_table_privilege('authenticated', 'public.xp_weekly', 'delete, truncate'),
  'authenticated cannot write xp_weekly'
);

select is(
  (select array_agg(c.relname::text order by c.relname)
     from pg_class c
    where c.relnamespace = 'public'::regnamespace and c.relkind = 'S'
      and (has_sequence_privilege('anon', c.oid, 'usage, select, update')
           or has_sequence_privilege('authenticated', c.oid, 'usage, select, update'))),
  null,
  'clients have no sequence privileges in public'
);

-- pets column grants
select results_eq(
  $$select a.attname::text collate "default" from pg_attribute a
     where a.attrelid = 'public.pets'::regclass and a.attnum > 0 and not a.attisdropped
       and has_column_privilege('authenticated', 'public.pets', a.attname, 'update')
     order by 1$$,
  $$values ('image_path'), ('is_cutout'), ('name'), ('species')$$,
  'authenticated can update only name, species, is_cutout, image_path'
);
select results_eq(
  $$select a.attname::text collate "default" from pg_attribute a
     where a.attrelid = 'public.pets'::regclass and a.attnum > 0 and not a.attisdropped
       and has_column_privilege('authenticated', 'public.pets', a.attname, 'insert')
     order by 1$$,
  $$values ('id'), ('image_path'), ('is_cutout'), ('name'), ('species')$$,
  'authenticated can insert only id, name, species, is_cutout, image_path'
);
select ok(
  not has_table_privilege('authenticated', 'public.pets', 'truncate, references, trigger'),
  'authenticated cannot truncate pets'
);

-- defaults that make client inserts safe
select col_default_is('public', 'pets', 'owner_id', 'auth.uid()', 'pets.owner_id defaults to auth.uid()');
select col_default_is('public', 'pets', 'kind', 'photo'::text, 'pets.kind defaults to photo');

-- RLS policies exist where clients have grants
select policies_are('public', 'pets', array[
  'pets: owner can read', 'pets: owner can add photo pets',
  'pets: owner can edit', 'pets: owner can delete photo pets'
], 'pets has exactly the four owner policies');
select policies_are('public', 'petting_state', array[]::name[], 'petting_state has no policies');
select policies_are('storage', 'objects', array[
  'pets bucket: owner can read own folder',
  'pets bucket: owner can upload a photo pet''s picture',
  'pets bucket: owner can replace a photo pet''s picture',
  'pets bucket: owner can delete from own folder'
], 'storage.objects has exactly the four pets bucket policies');

-- default privileges: what postgres makes in public next is closed until
-- granted (made here, rolled back with the test)
create table public.zz_probe (id int generated always as identity);
create function public.zz_probe_fn() returns int language sql as 'select 1';
create view public.zz_probe_view as select 1 as one;
select ok(
  not has_table_privilege('anon', 'public.zz_probe', 'select, insert, update, delete')
  and not has_table_privilege('authenticated', 'public.zz_probe', 'select, insert, update, delete'),
  'a new table is closed to anon and authenticated by default');
select ok(
  not has_table_privilege('anon', 'public.zz_probe_view', 'select')
  and not has_table_privilege('authenticated', 'public.zz_probe_view', 'select'),
  'so is a new view');
select ok(
  not has_sequence_privilege('anon', 'public.zz_probe_id_seq', 'usage, select, update')
  and not has_sequence_privilege('authenticated', 'public.zz_probe_id_seq', 'usage, select, update'),
  'and a new sequence');
select ok(
  not has_function_privilege('anon', 'public.zz_probe_fn()', 'execute')
  and not has_function_privilege('authenticated', 'public.zz_probe_fn()', 'execute'),
  'and a new function, which PUBLIC can''t execute either');

select * from finish();
rollback;
