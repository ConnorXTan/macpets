-- Fixes from the phase 2 security review:
--   * Friends could ask Storage for a signed URL to a friend's pet picture.
--     The link works with no sign-in and outlives the friendship (and keeps
--     serving whatever picture is at that path). Friends may now only
--     download a picture while signed in, nothing else (no signed URLs,
--     listings, info, copies). The cheaper operation check runs first, so a
--     listing no longer costs a friendship lookup per object.
--   * A declined request could be re-sent forever: take it back (or block),
--     ask again, and it showed up as new. A declined request taken back is
--     now kept as `withdrawn`: neither side sees it, and asking again only
--     brings it back as declined (to the asker it looks like it's waiting).
--     If the one who declined asks later, that's a new request of theirs.
--   * block_user on an id with no account said user_not_found, telling a
--     caller whether a uuid is a user. It now does nothing.

-- ---------------------------------------------------------------------------
-- Storage: friends download pictures, nothing else
-- ---------------------------------------------------------------------------

drop policy "pets bucket: friends can read photo pets' pictures" on storage.objects;

create policy "pets bucket: friends can read photo pets' pictures"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'pets'
    -- Set by the Storage API for a signed-in download
    -- (GET /object/pets/... and /object/authenticated/pets/...).
    and storage.allow_only_operation('storage.object.get_authenticated')
    and private.is_friends_pet_picture(objects.name)
  );

-- So the planner tries the cheap checks above first.
alter function private.is_friends_pet_picture(text) cost 1000;

-- ---------------------------------------------------------------------------
-- friendships: withdrawn
-- ---------------------------------------------------------------------------

alter table public.friendships drop constraint friendships_status_check;
alter table public.friendships add constraint friendships_status_check
  check (status in ('pending', 'accepted', 'declined', 'withdrawn'));

-- ---------------------------------------------------------------------------
-- send_friend_request: 'pending' or 'accepted'
-- ---------------------------------------------------------------------------

create or replace function public.send_friend_request(username text)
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
      -- Asked already. A declined request stays declined; one taken back
      -- after it was declined comes back declined (waiting, to the caller).
      if req.status = 'withdrawn' then
        if (select count(*) from public.friendships f
             where f.requester = uid and f.status in ('pending', 'declined')) >= max_requests then
          raise exception 'too_many_requests';
        end if;
        update public.friendships f
           set status = 'declined'
         where f.requester = uid and f.addressee = other;
      end if;
      return 'pending';
    end if;
    if req.status in ('pending', 'declined') then
      -- They asked first (waiting, or declined by the caller): this accepts.
      perform private.accept_request(other, uid);
      return 'accepted';
    end if;
    -- They took back a request the caller had declined. It no longer
    -- counts: this is a new request of the caller's own.
    delete from public.friendships f where f.requester = other and f.addressee = uid;
  end if;

  if (select count(*) from public.friendships f
       where f.requester = uid and f.status in ('pending', 'declined')) >= max_requests then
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
-- remove_friend: end a friendship, or take back a request the caller sent
-- ---------------------------------------------------------------------------

create or replace function public.remove_friend(other uuid)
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

  -- A declined request taken back is kept, withdrawn: the decline stands.
  update public.friendships f
     set status = 'withdrawn'
   where f.requester = uid and f.addressee = remove_friend.other
     and f.status = 'declined';

  -- A request the caller received stays: that's respond_friend_request.
  delete from public.friendships f
   where (f.requester = uid and f.addressee = remove_friend.other
          and f.status = 'pending')
      or ((f.requester, f.addressee) in ((uid, remove_friend.other), (remove_friend.other, uid))
          and f.status = 'accepted');
end;
$$;

-- ---------------------------------------------------------------------------
-- block_user: block, end any friendship, take back the caller's request and
-- decline theirs
-- ---------------------------------------------------------------------------

create or replace function public.block_user(other uuid)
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
  -- Blocking an id with no account does nothing, and says nothing about it.
  if not exists (select 1 from public.profiles p where p.id = block_user.other) then
    return;
  end if;

  perform private.lock_friendships(uid, block_user.other);

  insert into public.blocks (blocker, blocked)
  values (uid, block_user.other)
  on conflict do nothing;

  -- The caller's own request: a waiting one goes, a declined one is kept,
  -- withdrawn (as remove_friend does).
  update public.friendships f
     set status = 'withdrawn'
   where f.requester = uid and f.addressee = block_user.other
     and f.status = 'declined';

  delete from public.friendships f
   where (f.requester = uid and f.addressee = block_user.other
          and f.status = 'pending')
      or ((f.requester, f.addressee) in ((uid, block_user.other), (block_user.other, uid))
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
