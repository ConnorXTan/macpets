-- Phase 2: friends and leaderboards. See docs/BACKEND_PLAN.md, "Phase 2
-- contract".
--
-- Clients get no grants on the new tables. Every read and write goes through
-- these security definer functions, executable by `authenticated` only:
--   send_friend_request, respond_friend_request, remove_friend, block_user,
--   unblock_user, friends, friend_pets, leaderboard
-- Accepted friends can also read each other's photo pets' pictures in the
-- `pets` bucket. The storage policy calls a helper in the `private` schema,
-- which the API doesn't expose.
-- Error codes: not_authenticated, username_needed, user_not_found,
-- cant_friend_yourself, already_friends, too_many_friends,
-- too_many_requests, no_request, not_friends, leaderboard_invalid.

-- ---------------------------------------------------------------------------
-- friendships: one row per pair, from the person who asked
-- ---------------------------------------------------------------------------

create table public.friendships (
  requester   uuid not null references public.profiles (id) on delete cascade,
  addressee   uuid not null references public.profiles (id) on delete cascade,
  -- 'declined' is private to the addressee: the requester keeps seeing
  -- their request as waiting
  status      text not null default 'pending',
  created_at  timestamptz not null default now(),
  accepted_at timestamptz,
  primary key (requester, addressee),
  constraint friendships_not_self check (requester <> addressee),
  constraint friendships_status_check
    check (status in ('pending', 'accepted', 'declined')),
  constraint friendships_accepted_at
    check ((status = 'accepted') = (accepted_at is not null))
);

-- One row per pair either way round, so two people can't ask each other
-- twice over. Also how a pair is looked up.
create unique index friendships_one_per_pair
  on public.friendships (least(requester, addressee), greatest(requester, addressee));
-- requests to someone (the primary key covers requests from someone)
create index friendships_addressee_idx on public.friendships (addressee);

-- ---------------------------------------------------------------------------
-- blocks: separate from friendships, so two people can block each other and
-- an unblock brings nothing back
-- ---------------------------------------------------------------------------

create table public.blocks (
  blocker    uuid not null references public.profiles (id) on delete cascade,
  blocked    uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker, blocked),
  constraint blocks_not_self check (blocker <> blocked)
);

create index blocks_blocked_idx on public.blocks (blocked);

-- ---------------------------------------------------------------------------
-- Indexes for the boards and friends' pictures
-- ---------------------------------------------------------------------------

-- the global weekly board reads one week, most XP first
create index xp_weekly_week_xp_idx on public.xp_weekly (week_start, xp desc);

-- each player's top pet (most XP, oldest first). It covers lookups by owner
-- too, so the owner-only index goes.
create index pets_owner_xp_idx on public.pets (owner_id, xp desc, created_at);
drop index public.pets_owner_id_idx;

-- a friend's picture is found by its object name
create index pets_image_path_idx on public.pets (image_path);

-- ---------------------------------------------------------------------------
-- Row level security and grants: no client access at all
-- ---------------------------------------------------------------------------

alter table public.friendships enable row level security;
alter table public.blocks      enable row level security;

revoke all on table public.friendships, public.blocks from public, anon, authenticated;

grant select, insert, update, delete on table public.friendships, public.blocks
to service_role;

-- ---------------------------------------------------------------------------
-- private: helpers the functions and the storage policy call. The API only
-- exposes public, so clients can't call these directly.
-- ---------------------------------------------------------------------------

create schema private;
revoke all on schema private from public;
-- The storage policy runs as the signed-in user, so it needs to reach the
-- one helper it calls.
grant usage on schema private to authenticated;

-- Whether a and b are friends (an accepted request either way round).
create function private.are_friends(a uuid, b uuid)
returns boolean
language sql
stable
set search_path = ''
as $$
  select exists (
    select 1 from public.friendships f
     where least(f.requester, f.addressee) = least(a, b)
       and greatest(f.requester, f.addressee) = greatest(a, b)
       and f.status = 'accepted'
  );
$$;

-- How many friends someone has.
create function private.friend_count(who uuid)
returns int
language sql
stable
set search_path = ''
as $$
  select count(*)::int from public.friendships f
   where f.status = 'accepted'
     and (f.requester = who or f.addressee = who);
$$;

-- Every change to a pair takes a lock on each of the two people, lower id
-- first so two calls never wait on each other in a circle. Two people asking
-- each other at the same moment queue here, and the second one sees the
-- first one's request and accepts it. Friend and request counts are checked
-- under the lock, so the limits hold even when one person's requests race.
create function private.lock_friendships(a uuid, b uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('friendships:' || least(a, b)::text, 0));
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('friendships:' || greatest(a, b)::text, 0));
end;
$$;

-- Turns the request from `requester` to `addressee` into a friendship,
-- unless either of them already has the most friends allowed. The caller
-- holds lock_friendships for the pair.
create function private.accept_request(requester uuid, addressee uuid)
returns void
language plpgsql
set search_path = ''
as $$
declare
  max_friends constant int := 200;
begin
  if private.friend_count(accept_request.requester) >= max_friends
     or private.friend_count(accept_request.addressee) >= max_friends then
    raise exception 'too_many_friends';
  end if;

  update public.friendships f
     set status = 'accepted',
         accepted_at = pg_catalog.now()
   where f.requester = accept_request.requester
     and f.addressee = accept_request.addressee;
end;
$$;

-- Whether an object in the pets bucket is the picture of a photo pet whose
-- owner is the caller's friend. Security definer because the caller can't
-- see their friends' pets or friendships themselves.
create function private.is_friends_pet_picture(object_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.pets p
     where p.image_path = object_name
       and p.kind = 'photo'
       and private.are_friends(p.owner_id, auth.uid())
  );
$$;

revoke all on function private.are_friends(uuid, uuid) from public, anon, authenticated;
revoke all on function private.friend_count(uuid) from public, anon, authenticated;
revoke all on function private.lock_friendships(uuid, uuid) from public, anon, authenticated;
revoke all on function private.accept_request(uuid, uuid) from public, anon, authenticated;
revoke all on function private.is_friends_pet_picture(text) from public, anon, authenticated;

grant execute on function private.is_friends_pet_picture(text) to authenticated;

-- ---------------------------------------------------------------------------
-- send_friend_request: 'pending' or 'accepted'
-- ---------------------------------------------------------------------------

create function public.send_friend_request(username text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  max_requests constant int := 50;  -- waiting requests sent, declined ones included

  uid   uuid := auth.uid();
  mine  extensions.citext;
  other uuid;
  req   public.friendships;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  select p.username into mine from public.profiles p where p.id = uid;
  if not found then
    raise exception 'not_authenticated';
  end if;
  if mine is null then
    raise exception 'username_needed';
  end if;

  -- Usernames are stored lowercase. citext's own = (not text's, which an
  -- empty search_path would pick) so the unique index is used.
  select p.id into other
    from public.profiles p
   where p.username operator(extensions.=)
         lower(send_friend_request.username)::extensions.citext;
  if other is null then
    raise exception 'user_not_found';
  end if;
  if other = uid then
    raise exception 'cant_friend_yourself';
  end if;

  perform private.lock_friendships(uid, other);

  -- Asking to be friends lifts the caller's block on them.
  delete from public.blocks b where b.blocker = uid and b.blocked = other;

  select f.* into req
    from public.friendships f
   where (f.requester, f.addressee) in ((uid, other), (other, uid));

  if found then
    if req.status = 'accepted' then
      raise exception 'already_friends';
    end if;
    if req.requester = uid then
      -- Asked already. If it was declined, asking again changes nothing.
      return 'pending';
    end if;
    -- They asked first (waiting, or declined by the caller): this accepts.
    perform private.accept_request(other, uid);
    return 'accepted';
  end if;

  if (select count(*) from public.friendships f
       where f.requester = uid and f.status <> 'accepted') >= max_requests then
    raise exception 'too_many_requests';
  end if;

  -- If they have blocked the caller, the request is declined from the start:
  -- it never reaches them, and to the caller it looks like any other.
  insert into public.friendships (requester, addressee, status)
  values (
    uid, other,
    case when exists (select 1 from public.blocks b
                       where b.blocker = other and b.blocked = uid)
         then 'declined' else 'pending' end
  );
  return 'pending';
end;
$$;

-- ---------------------------------------------------------------------------
-- respond_friend_request: accept or decline a waiting request to the caller
-- ---------------------------------------------------------------------------

create function public.respond_friend_request(requester uuid, accept boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  perform private.lock_friendships(uid, respond_friend_request.requester);

  if not exists (
    select 1 from public.friendships f
     where f.requester = respond_friend_request.requester
       and f.addressee = uid
       and f.status = 'pending'
  ) then
    raise exception 'no_request';
  end if;

  -- Anything but true declines.
  if respond_friend_request.accept then
    perform private.accept_request(respond_friend_request.requester, uid);
  else
    update public.friendships f
       set status = 'declined'
     where f.requester = respond_friend_request.requester
       and f.addressee = uid;
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- remove_friend: end a friendship, or take back a request the caller sent
-- ---------------------------------------------------------------------------

create function public.remove_friend(other uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  perform private.lock_friendships(uid, remove_friend.other);

  -- A request the caller received stays: that's respond_friend_request.
  delete from public.friendships f
   where (f.requester = uid and f.addressee = remove_friend.other)
      or (f.requester = remove_friend.other and f.addressee = uid
          and f.status = 'accepted');
end;
$$;

-- ---------------------------------------------------------------------------
-- block_user: block, end any friendship, take back the caller's request and
-- decline theirs
-- ---------------------------------------------------------------------------

create function public.block_user(other uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;
  if block_user.other = uid then
    raise exception 'cant_friend_yourself';
  end if;
  if not exists (select 1 from public.profiles p where p.id = block_user.other) then
    raise exception 'user_not_found';
  end if;

  perform private.lock_friendships(uid, block_user.other);

  insert into public.blocks (blocker, blocked)
  values (uid, block_user.other)
  on conflict do nothing;

  delete from public.friendships f
   where (f.requester = uid and f.addressee = block_user.other)
      or (f.requester = block_user.other and f.addressee = uid
          and f.status = 'accepted');

  -- Declined, not deleted: they keep seeing it as waiting and can't ask
  -- again.
  update public.friendships f
     set status = 'declined'
   where f.requester = block_user.other
     and f.addressee = uid
     and f.status = 'pending';
end;
$$;

-- ---------------------------------------------------------------------------
-- unblock_user: remove the block, nothing else comes back
-- ---------------------------------------------------------------------------

create function public.unblock_user(other uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  perform private.lock_friendships(uid, unblock_user.other);

  delete from public.blocks b
   where b.blocker = uid and b.blocked = unblock_user.other;
end;
$$;

-- ---------------------------------------------------------------------------
-- friends: everyone in the caller's lists. Friends, then requests to the
-- caller, then the caller's requests, then people they blocked; each by
-- username.
-- ---------------------------------------------------------------------------

create function public.friends()
returns table (user_id uuid, username text, status text, since timestamptz)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  return query
    select l.id, p.username::text, l.list, l.since
      from (
        select case when f.requester = uid then f.addressee else f.requester end as id,
               'friend' as list, f.accepted_at as since, 1 as list_order
          from public.friendships f
         where (f.requester = uid or f.addressee = uid)
           and f.status = 'accepted'
        union all
        -- Requests the caller declined aren't listed (and neither are any
        -- from people they blocked, which blocking declined).
        select f.requester, 'incoming', f.created_at, 2
          from public.friendships f
         where f.addressee = uid
           and f.status = 'pending'
           and not exists (select 1 from public.blocks b
                            where b.blocker = uid and b.blocked = f.requester)
        union all
        -- A declined request still shows as waiting to the one who sent it.
        select f.addressee, 'outgoing', f.created_at, 3
          from public.friendships f
         where f.requester = uid
           and f.status in ('pending', 'declined')
        union all
        select b.blocked, 'blocked', b.created_at, 4
          from public.blocks b
         where b.blocker = uid
      ) as l
      join public.profiles p on p.id = l.id
     order by l.list_order, p.username::text, l.id;
end;
$$;

-- ---------------------------------------------------------------------------
-- friend_pets: an accepted friend's pets, most XP first
-- ---------------------------------------------------------------------------

create function public.friend_pets(friend uuid)
returns table (id uuid, kind text, name text, species text, is_cutout boolean,
               image_path text, xp bigint, level int)
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;
  if not private.are_friends(uid, friend_pets.friend) then
    raise exception 'not_friends';
  end if;

  return query
    select p.id, p.kind, p.name, p.species, p.is_cutout, p.image_path,
           p.xp, public.level_for_xp(p.xp)
      from public.pets p
     where p.owner_id = friend_pets.friend
     order by p.xp desc, p.created_at, p.id;
end;
$$;

-- ---------------------------------------------------------------------------
-- leaderboard: this week's XP or each player's top pet, among friends or
-- everyone. The top max_rows (1 to 100) by rank then username, plus the
-- caller's own row if it isn't among them.
-- ---------------------------------------------------------------------------

create function public.leaderboard(scope text, kind text, max_rows int default 50)
returns table (rank int, user_id uuid, username text, is_me boolean,
               xp bigint, level int, pet_id uuid, pet_name text)
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  uid       uuid := auth.uid();
  today     date := (pg_catalog.clock_timestamp() at time zone 'utc')::date;
  this_week date;
  weekly    boolean;
  top_n     int;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;

  if leaderboard.scope is null or leaderboard.scope not in ('global', 'friends')
     or leaderboard.kind is null or leaderboard.kind not in ('weekly_xp', 'top_pet_level') then
    raise exception 'leaderboard_invalid';
  end if;

  -- Monday, UTC, as report_petting writes it
  this_week := today - (extract(isodow from today)::int - 1);
  weekly    := leaderboard.kind = 'weekly_xp';
  top_n     := least(greatest(coalesce(leaderboard.max_rows, 50), 1), 100);

  return query
    with circle (id) as (
      -- The caller and their friends: the only players the board names by
      -- id and pet.
      select uid
      union
      select case when f.requester = uid then f.addressee else f.requester end
        from public.friendships f
       where (f.requester = uid or f.addressee = uid)
         and f.status = 'accepted'
    ),
    entrants (id) as (
      -- Friends board: the circle, even at 0. Global: anyone with XP there,
      -- and always the caller (for their own row).
      select c.id from circle c
       where leaderboard.scope = 'friends'
      union
      select uid
      union
      select w.user_id from public.xp_weekly w
       where leaderboard.scope = 'global' and weekly
         and w.week_start = this_week and w.xp > 0
      union
      select p.owner_id from public.pets p
       where leaderboard.scope = 'global' and not weekly and p.xp > 0
    ),
    scores as (
      select e.id, pr.username::text as username,
             coalesce(case when weekly then w.xp else tp.xp end, 0) as xp,
             tp.id as pet_id, tp.name as pet_name
        from entrants e
        join public.profiles pr on pr.id = e.id
        left join public.xp_weekly w
          on weekly and w.user_id = e.id and w.week_start = this_week
        left join lateral (
          -- the top pet: most XP, oldest first on a tie
          select p.id, p.name, p.xp
            from public.pets p
           where not weekly and p.owner_id = e.id
           order by p.xp desc, p.created_at, p.id
           limit 1
        ) as tp on true
    ),
    board as (
      select s.*,
             pg_catalog.rank() over (order by s.xp desc)::int as rk,
             pg_catalog.row_number() over (order by s.xp desc, s.username, s.id) as rn
        from scores s
       where leaderboard.scope = 'friends'
          or (s.username is not null and s.xp > 0)
    ),
    shown as (
      select b.rk, b.rn, b.id, b.username, b.xp, b.pet_id, b.pet_name
        from board b
       where b.rn <= top_n or b.id = uid
      union all
      -- The caller with nothing on the global board: their row, no rank.
      select null, null, s.id, s.username, s.xp, s.pet_id, s.pet_name
        from scores s
       where s.id = uid
         and not exists (select 1 from board b where b.id = uid)
    )
    -- Strangers show only username, XP, level and rank.
    select sh.rk,
           case when c.id is not null then sh.id end,
           sh.username,
           sh.id = uid,
           sh.xp,
           case when not weekly then public.level_for_xp(sh.xp) end,
           case when c.id is not null and not weekly then sh.pet_id end,
           case when c.id is not null and not weekly then sh.pet_name end
      from shown sh
      left join circle c on c.id = sh.id
     order by sh.rn nulls last;
end;
$$;

-- ---------------------------------------------------------------------------
-- Execute privileges: signed-in users only.
-- ---------------------------------------------------------------------------

revoke all on function public.send_friend_request(text) from public, anon, authenticated;
revoke all on function public.respond_friend_request(uuid, boolean) from public, anon, authenticated;
revoke all on function public.remove_friend(uuid) from public, anon, authenticated;
revoke all on function public.block_user(uuid) from public, anon, authenticated;
revoke all on function public.unblock_user(uuid) from public, anon, authenticated;
revoke all on function public.friends() from public, anon, authenticated;
revoke all on function public.friend_pets(uuid) from public, anon, authenticated;
revoke all on function public.leaderboard(text, text, int) from public, anon, authenticated;

grant execute on function public.send_friend_request(text) to authenticated;
grant execute on function public.respond_friend_request(uuid, boolean) to authenticated;
grant execute on function public.remove_friend(uuid) to authenticated;
grant execute on function public.block_user(uuid) to authenticated;
grant execute on function public.unblock_user(uuid) to authenticated;
grant execute on function public.friends() to authenticated;
grant execute on function public.friend_pets(uuid) to authenticated;
grant execute on function public.leaderboard(text, text, int) to authenticated;

-- ---------------------------------------------------------------------------
-- Storage: friends can read each other's photo pets' pictures
-- ---------------------------------------------------------------------------

-- Only an object that is a photo pet's image_path, and only while its owner
-- is the caller's friend. Writes stay owner-only.
create policy "pets bucket: friends can read photo pets' pictures"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'pets'
    and private.is_friends_pet_picture(objects.name)
  );
