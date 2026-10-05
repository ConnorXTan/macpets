-- Phase 1: the private `pets` bucket for pet pictures.
--
-- Objects live at '<owner_id>/<pet_id>.png' (UUIDs; matched case-insensitively,
-- lowercase preferred). PNG only, 2 MiB max. Owners read and write their own
-- folder; phase 2 adds read access for accepted friends.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('pets', 'pets', false, 2097152, array['image/png'])
on conflict (id) do update
  set public             = excluded.public,
      file_size_limit    = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

create policy "pets bucket: owner can read own folder"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'pets'
    and lower(name) like (select auth.uid())::text || '/%'
  );

create policy "pets bucket: owner can upload to own folder"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'pets'
    and lower(name) ~ ('^' || (select auth.uid())::text
      || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.png$')
  );

create policy "pets bucket: owner can replace in own folder"
  on storage.objects for update to authenticated
  using (
    bucket_id = 'pets'
    and lower(name) like (select auth.uid())::text || '/%'
  )
  with check (
    bucket_id = 'pets'
    and lower(name) ~ ('^' || (select auth.uid())::text
      || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.png$')
  );

create policy "pets bucket: owner can delete from own folder"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'pets'
    and lower(name) like (select auth.uid())::text || '/%'
  );
