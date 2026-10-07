-- friend_pets also says which version of each picture is in the bucket (the
-- stored object's ETag, a hash of its bytes), so the app can keep friends'
-- pictures on disk and fetch one again only when it changed. The path never
-- changes: a new picture overwrites <owner>/<pet>.png. Null when there's no
-- picture yet. Apps from before this ignore the extra column.

drop function public.friend_pets(uuid);

create function public.friend_pets(friend uuid)
returns table (id uuid, kind text, name text, species text, is_cutout boolean,
               image_path text, xp bigint, level int, image_version text)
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
           p.xp, public.level_for_xp(p.xp),
           (select coalesce(nullif(btrim(o.metadata->>'eTag', '"'), ''), o.updated_at::text)
              from storage.objects o
             where o.bucket_id = 'pets' and o.name = p.image_path)
      from public.pets p
     where p.owner_id = friend_pets.friend
     order by p.xp desc, p.created_at, p.id;
end;
$$;

revoke all on function public.friend_pets(uuid) from public, anon, authenticated;
grant execute on function public.friend_pets(uuid) to authenticated;
