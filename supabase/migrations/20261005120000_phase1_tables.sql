-- Phase 1: accounts, pets and server-side XP. Tables, RLS, grants and the
-- new-user trigger. See docs/BACKEND_PLAN.md, "Phase 1 contract".
--
-- Clients (the `authenticated` role) can:
--   profiles         read their own row
--   pets             read their own; insert `photo` pets (id, name, species,
--                    is_cutout, image_path); update name, species, is_cutout,
--                    image_path; delete their own `photo` pets
--   xp_weekly        read their own rows
--   petting_state,
--   petting_reports  nothing
-- Everything else (xp, owner_id, kind, pet_slots, username) changes only
-- through the security definer functions in the functions migration.

create extension if not exists citext with schema extensions;

-- ---------------------------------------------------------------------------
-- profiles
-- ---------------------------------------------------------------------------

create table public.profiles (
  id         uuid primary key references auth.users (id) on delete cascade,
  -- null until claimed with claim_username(); always stored lowercase
  username   extensions.citext unique,
  pet_slots  int not null default 1,
  created_at timestamptz not null default now(),
  constraint profiles_username_format
    check (username is null or username::text ~ '^[a-z0-9_]{3,20}$'),
  constraint profiles_pet_slots_positive check (pet_slots >= 1)
);

-- ---------------------------------------------------------------------------
-- pets
-- ---------------------------------------------------------------------------

create table public.pets (
  -- clients insert with their own id (the local pet folder's UUID)
  id         uuid primary key default gen_random_uuid(),
  -- never sent by clients: filled from the caller's JWT
  owner_id   uuid not null default auth.uid()
             references public.profiles (id) on delete cascade,
  -- never sent by clients: their inserts are always 'photo'
  kind       text not null default 'photo',
  name       text not null,
  species    text not null default 'unknown',
  is_cutout  boolean not null default true,
  -- object name in the `pets` bucket: '<owner_id>/<pet_id>.png'
  image_path text,
  xp         bigint not null default 0,
  created_at timestamptz not null default now(),
  -- bumped when name, species, is_cutout or image_path change (not on XP)
  updated_at timestamptz not null default now(),
  constraint pets_kind_check check (kind in ('default', 'photo')),
  constraint pets_name_length check (char_length(name) between 1 and 40),
  constraint pets_species_check check (species in ('cat', 'dog', 'unknown')),
  constraint pets_xp_nonnegative check (xp >= 0),
  constraint pets_default_has_no_image
    check (kind = 'photo' or image_path is null),
  constraint pets_image_path_format
    check (image_path is null
           or lower(image_path) = owner_id::text || '/' || id::text || '.png')
);

create index pets_owner_id_idx on public.pets (owner_id);
-- exactly one built-in pet (Mochi) per user
create unique index pets_one_default_per_owner
  on public.pets (owner_id) where kind = 'default';

create function public.pets_set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (new.name, new.species, new.is_cutout, new.image_path)
     is distinct from (old.name, old.species, old.is_cutout, old.image_path) then
    new.updated_at := now();
  end if;
  return new;
end;
$$;

create trigger pets_set_updated_at
  before update on public.pets
  for each row execute function public.pets_set_updated_at();

-- ---------------------------------------------------------------------------
-- petting_state: per-user clamp state for report_petting (internal)
-- ---------------------------------------------------------------------------

create table public.petting_state (
  user_id        uuid primary key references public.profiles (id) on delete cascade,
  last_report_at timestamptz,
  streak_seconds int not null default 0,
  day            date,          -- UTC day that day_base_xp counts
  day_base_xp    int not null default 0
);

-- ---------------------------------------------------------------------------
-- petting_reports: audit trail of every report (internal)
-- ---------------------------------------------------------------------------

create table public.petting_reports (
  id               bigint generated always as identity primary key,
  user_id          uuid not null references public.profiles (id) on delete cascade,
  reported_at      timestamptz not null default now(),
  pet_ids          uuid[] not null,
  seconds_claimed  int,
  seconds_credited int not null,
  base_xp          int not null
);

create index petting_reports_user_reported_at_idx
  on public.petting_reports (user_id, reported_at desc);

-- ---------------------------------------------------------------------------
-- xp_weekly: leaderboard rollup, one row per user per week (Monday, UTC)
-- ---------------------------------------------------------------------------

create table public.xp_weekly (
  user_id    uuid not null references public.profiles (id) on delete cascade,
  week_start date not null,
  xp         bigint not null default 0,
  primary key (user_id, week_start),
  constraint xp_weekly_week_start_is_monday
    check (extract(isodow from week_start) = 1)
);

-- ---------------------------------------------------------------------------
-- Row level security and grants
-- ---------------------------------------------------------------------------

alter table public.profiles        enable row level security;
alter table public.pets            enable row level security;
alter table public.petting_state   enable row level security;
alter table public.petting_reports enable row level security;
alter table public.xp_weekly       enable row level security;

-- Start from nothing: Supabase's default privileges grant everything on new
-- public tables to anon and authenticated.
revoke all on table
  public.profiles, public.pets, public.petting_state,
  public.petting_reports, public.xp_weekly
from public, anon, authenticated;
revoke all on sequence public.petting_reports_id_seq from public, anon, authenticated;

-- Server-side code (future Edge Functions) uses service_role, which bypasses
-- RLS. Granted explicitly so it doesn't depend on default privileges.
grant select, insert, update, delete on table
  public.profiles, public.pets, public.petting_state,
  public.petting_reports, public.xp_weekly
to service_role;

-- profiles: read own row only. Writes go through claim_username() and the
-- new-user trigger.
grant select on table public.profiles to authenticated;

create policy "profiles: owner can read"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()));

-- pets
grant select on table public.pets to authenticated;
grant insert (id, name, species, is_cutout, image_path)
  on table public.pets to authenticated;
grant update (name, species, is_cutout, image_path)
  on table public.pets to authenticated;
grant delete on table public.pets to authenticated;

create policy "pets: owner can read"
  on public.pets for select to authenticated
  using (owner_id = (select auth.uid()));

create policy "pets: owner can add photo pets"
  on public.pets for insert to authenticated
  with check (owner_id = (select auth.uid()) and kind = 'photo');

create policy "pets: owner can edit"
  on public.pets for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

create policy "pets: owner can delete photo pets"
  on public.pets for delete to authenticated
  using (owner_id = (select auth.uid()) and kind = 'photo');

-- xp_weekly: read own rows only
grant select on table public.xp_weekly to authenticated;

create policy "xp_weekly: owner can read"
  on public.xp_weekly for select to authenticated
  using (user_id = (select auth.uid()));

-- petting_state, petting_reports: RLS on, no policies, no grants. Only
-- report_petting() (security definer) and service_role touch them.

-- ---------------------------------------------------------------------------
-- New user: profile (no username) + the default pet, Mochi
-- ---------------------------------------------------------------------------

create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id) values (new.id);
  insert into public.pets (owner_id, kind, name, species)
  values (new.id, 'default', 'Mochi', 'cat');
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Trigger functions are never called directly.
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.pets_set_updated_at() from public, anon, authenticated;
