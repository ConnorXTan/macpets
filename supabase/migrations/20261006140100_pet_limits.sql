-- Limits on what one account can store, so a signed-in client can't fill the
-- database or the bucket:
--   * at most 50 photo pets per owner (pets_enforce_limit, safe when inserts
--     race or come as one bulk insert);
--   * a picture can only be uploaded for an existing photo pet of the caller,
--     at exactly that pet's image_path ('<owner_id>/<pet_id>.png', lowercase),
--     so the app inserts the row first and uploads second;
--   * image_path is stored lowercase, exactly as the picture's object name;
--   * pet names can't hold control, zero-width or bidi characters, or start
--     or end with a space. ZWJ (U+200D) stays: emoji like the black cat need it.
-- Error codes: too_many_saved_pets.

-- ---------------------------------------------------------------------------
-- pets: 50 photo pets per owner
-- ---------------------------------------------------------------------------

create function public.pets_enforce_limit()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  max_photo_pets constant int := 50;
begin
  if new.kind <> 'photo' then
    return new;
  end if;

  -- One insert at a time per owner, so two racing inserts can't both see 49.
  -- Rows a bulk insert already added are counted (a row-level BEFORE trigger
  -- sees the earlier rows of its own statement).
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('pets_enforce_limit:' || new.owner_id::text, 0));

  -- Runs as the caller: row level security shows a client only its own
  -- pets, which are the ones to count.
  if (select count(*) from public.pets p
       where p.owner_id = new.owner_id and p.kind = 'photo') >= max_photo_pets then
    raise exception 'too_many_saved_pets';
  end if;
  return new;
end;
$$;

create trigger pets_enforce_limit
  before insert on public.pets
  for each row execute function public.pets_enforce_limit();

revoke all on function public.pets_enforce_limit() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- pets: image_path and name
-- ---------------------------------------------------------------------------

alter table public.pets drop constraint pets_image_path_format;
alter table public.pets add constraint pets_image_path_format
  check (image_path is null
         or image_path = owner_id::text || '/' || id::text || '.png');

alter table public.pets add constraint pets_name_clean
  check (name !~ '[\u0001-\u001f\u007f-\u009f­؜᠎​‌‎‏ -‮⁠-⁤⁦-⁩﻿]'
         and name = btrim(name));

-- ---------------------------------------------------------------------------
-- Storage: uploads and replacements only for an existing photo pet
-- ---------------------------------------------------------------------------

drop policy "pets bucket: owner can upload to own folder" on storage.objects;
drop policy "pets bucket: owner can replace in own folder" on storage.objects;

-- `objects.name` is qualified on purpose: inside the subquery a bare `name`
-- would be the pet's name.
create policy "pets bucket: owner can upload a photo pet's picture"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'pets'
    and exists (
      select 1 from public.pets p
       where p.owner_id = (select auth.uid())
         and p.kind = 'photo'
         and p.image_path = objects.name
         and objects.name = p.owner_id::text || '/' || p.id::text || '.png'
    )
  );

create policy "pets bucket: owner can replace a photo pet's picture"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'pets'
    and exists (
      select 1 from public.pets p
       where p.owner_id = (select auth.uid())
         and p.kind = 'photo'
         and p.image_path = objects.name
         and objects.name = p.owner_id::text || '/' || p.id::text || '.png'
    )
  )
  with check (
    bucket_id = 'pets'
    and exists (
      select 1 from public.pets p
       where p.owner_id = (select auth.uid())
         and p.kind = 'photo'
         and p.image_path = objects.name
         and objects.name = p.owner_id::text || '/' || p.id::text || '.png'
    )
  );
