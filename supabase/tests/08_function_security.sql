-- Contract signatures, security definer hardening, execute and table grants,
-- the private schema.
begin;
\ir _helpers.psql
select plan(36);

-- exact signatures the Swift client is built against
select results_eq(
  $$select p.proname::text collate "default", pg_get_function_identity_arguments(p.oid), pg_get_function_result(p.oid)
      from pg_proc p
     where p.pronamespace = 'public'::regnamespace
       and p.proname in ('level_for_xp', 'claim_username', 'report_petting', 'delete_account',
                         'send_friend_request', 'respond_friend_request', 'remove_friend',
                         'block_user', 'unblock_user', 'friends', 'friend_pets', 'leaderboard',
                         'report_username', 'set_active_pet')
     order by 1$$,
  $$values
    ('block_user', 'other uuid', 'void'),
    ('claim_username', 'name text', 'profiles'),
    ('friend_pets', 'friend uuid',
     'TABLE(id uuid, kind text, name text, species text, is_cutout boolean, image_path text, xp bigint, level integer, image_version text)'),
    ('friends', '', 'TABLE(user_id uuid, username text, status text, since timestamp with time zone)'),
    ('leaderboard', 'scope text, kind text, max_rows integer',
     'TABLE(rank integer, user_id uuid, username text, is_me boolean, xp bigint, level integer, pet_id uuid, pet_name text, avatar_kind text, avatar_species text, avatar_path text, avatar_version text)'),
    ('level_for_xp', 'xp bigint', 'integer'),
    ('remove_friend', 'other uuid', 'void'),
    ('report_petting', 'pet_ids uuid[], seconds integer',
     'TABLE(pet_id uuid, xp_gained integer, xp bigint, level integer)'),
    ('report_username', 'username text', 'void'),
    ('respond_friend_request', 'requester uuid, accept boolean', 'void'),
    ('send_friend_request', 'username text', 'text'),
    ('set_active_pet', 'pet uuid', 'void'),
    ('unblock_user', 'other uuid', 'void')$$,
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
  $$values ('block_user'), ('claim_username'), ('friend_pets'), ('friends'),
           ('handle_new_user'), ('leaderboard'), ('public_board'), ('remove_friend'), ('report_petting'),
           ('report_username'), ('respond_friend_request'), ('send_friend_request'), ('set_active_pet'),
           ('unblock_user')$$,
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
  $$values ('block_user'), ('claim_username'), ('friend_pets'), ('friends'),
           ('leaderboard'), ('level_for_xp'), ('remove_friend'), ('report_petting'),
           ('report_username'), ('respond_friend_request'), ('send_friend_request'), ('set_active_pet'),
           ('unblock_user')$$,
  'authenticated can execute exactly the RPCs'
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
  'pets bucket: owner can delete from own folder',
  'pets bucket: friends can read photo pets'' pictures'
], 'storage.objects has exactly the five pets bucket policies');

-- friendships, blocks: no client access at all, RLS on, no policies
select ok(
  not has_table_privilege('authenticated', 'public.friendships', 'select, insert, update, delete, truncate, references, trigger')
  and not has_any_column_privilege('authenticated', 'public.friendships', 'select, insert, update, references'),
  'authenticated has no access to friendships'
);
select ok(
  not has_table_privilege('authenticated', 'public.blocks', 'select, insert, update, delete, truncate, references, trigger')
  and not has_any_column_privilege('authenticated', 'public.blocks', 'select, insert, update, references'),
  'authenticated has no access to blocks'
);
select results_eq(
  $$select c.relname::text collate "default", c.relrowsecurity from pg_class c
     where c.oid in ('public.friendships'::regclass, 'public.blocks'::regclass) order by 1$$,
  $$values ('blocks', true), ('friendships', true)$$,
  'RLS is on for friendships and blocks'
);
select policies_are('public', 'friendships', array[]::name[], 'friendships has no policies');
select policies_are('public', 'blocks', array[]::name[], 'blocks has no policies');
select ok(
  has_table_privilege('service_role', 'public.friendships', 'select, insert, update, delete')
  and has_table_privilege('service_role', 'public.blocks', 'select, insert, update, delete'),
  'service_role can manage friendships and blocks'
);

-- private: only the storage policy's helper is reachable, by authenticated
select ok(
  has_schema_privilege('authenticated', 'private', 'usage')
  and not has_schema_privilege('anon', 'private', 'usage')
  and not has_schema_privilege('authenticated', 'private', 'create'),
  'authenticated (not anon) can use the private schema, not create in it'
);
select results_eq(
  $$select p.proname::text collate "default" from pg_proc p
     where p.pronamespace = 'private'::regnamespace
       and has_function_privilege('authenticated', p.oid, 'execute')
     order by 1$$,
  $$values ('is_friends_pet_picture')$$,
  'authenticated can execute only the storage policy''s helper in private'
);
select is(
  (select array_agg(p.proname::text order by p.proname)
     from pg_proc p, aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
    where p.pronamespace = 'private'::regnamespace
      and (a.grantee = 0 or a.grantee = 'anon'::regrole) and a.privilege_type = 'EXECUTE'),
  null,
  'no private function is executable by PUBLIC or anon'
);
select is(
  (select array_agg(p.proname::text order by p.proname)
     from pg_proc p
    where p.pronamespace = 'private'::regnamespace
      and not coalesce(p.proconfig @> array['search_path=""'], false)),
  null,
  'all private functions set search_path = '''''
);
select results_eq(
  $$select p.proname::text collate "default" from pg_proc p
     where p.pronamespace = 'private'::regnamespace and p.prosecdef order by 1$$,
  $$values ('is_friends_pet_picture')$$,
  'only the storage policy''s helper is security definer in private'
);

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
