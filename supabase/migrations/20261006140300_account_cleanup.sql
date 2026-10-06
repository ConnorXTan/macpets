-- Accounts and defaults:
--   * delete_account() is dropped. Deleting storage.objects rows from SQL
--     leaves the picture files behind for good, so accounts are now deleted
--     by the `delete-account` Edge Function: it removes the pictures through
--     the Storage API, then deletes the auth user (which cascades).
--   * Usernames that contain admin, support, official, staff, moderator,
--     macpet, mac_pet, notchpet or notch_pet are reserved, not just those
--     names exactly (admin1, the_macpets, ...). Mochi stays exact-only.
--   * New tables, sequences and functions that postgres makes in public are
--     no longer open to anon and authenticated by default, and new functions
--     are no longer executable by PUBLIC: every grant is written out.

drop function public.delete_account();

-- ---------------------------------------------------------------------------
-- claim_username: set or change the caller's username
-- ---------------------------------------------------------------------------

create or replace function public.claim_username(name text)
returns public.profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  reserved constant text[] := array[
    'admin', 'administrator', 'root', 'superuser', 'sysadmin', 'system',
    'support', 'help', 'helpdesk', 'contact', 'info', 'feedback',
    'staff', 'team', 'official', 'moderator', 'mod', 'mods',
    'security', 'abuse', 'privacy', 'legal', 'billing', 'payments',
    'store', 'shop', 'notch', 'notchpet', 'notch_pet', 'mochi',
    'mac', 'macpet', 'macpets', 'mac_pet', 'mac_pets',
    'supabase', 'api', 'www', 'mail', 'email', 'noreply', 'no_reply',
    'null', 'nil', 'none', 'undefined', 'anonymous', 'guest', 'user',
    'username', 'everyone', 'friends', 'leaderboard', 'settings',
    'account', 'login', 'signin', 'signup', 'logout'
  ];
  -- Reserved anywhere in the name, so nobody passes as the team.
  reserved_parts constant text :=
    '(admin|support|official|staff|moderator|macpet|mac_pet|notchpet|notch_pet)';
  uid    uuid := auth.uid();
  wanted text := lower(claim_username.name);
  result public.profiles;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  if wanted is null or wanted !~ '^[a-z0-9_]{3,20}$' then
    raise exception 'username_invalid';
  end if;

  if wanted = any (reserved) or wanted ~ reserved_parts then
    raise exception 'username_reserved';
  end if;

  -- Stored usernames are always lowercase (profiles_username_format), so a
  -- text comparison is the case-insensitive one. The citext unique index
  -- backs this up against races.
  if exists (
    select 1 from public.profiles p
    where p.username::text = wanted and p.id <> uid
  ) then
    raise exception 'username_taken';
  end if;

  begin
    update public.profiles p
       set username = wanted
     where p.id = uid
    returning p.* into result;
  exception when unique_violation then
    raise exception 'username_taken';
  end;

  if result.id is null then
    raise exception 'not_authenticated';
  end if;

  return result;
end;
$$;

-- ---------------------------------------------------------------------------
-- Default privileges: nothing new is exposed without an explicit grant
-- (service_role keeps its defaults).
-- ---------------------------------------------------------------------------

alter default privileges for role postgres in schema public
  revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on functions from anon, authenticated;
-- PUBLIC's EXECUTE on new functions is a built-in default, which can only be
-- revoked for every schema at once.
alter default privileges for role postgres
  revoke execute on functions from public;
