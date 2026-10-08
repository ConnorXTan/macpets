-- Friends couldn't download each other's pet pictures in the cloud. The
-- hosted platform labels a signed-in download 'object.get_authenticated_info'
-- (the local stack says 'storage.object.get_authenticated'), so the friends
-- policy turned every one down and the app showed initials instead of pets.
-- Found 2026-10-08 by trying each label with a throwaway policy. Both labels
-- are a download; signed URLs, listings and the rest are still refused.

drop policy "pets bucket: friends can read photo pets' pictures" on storage.objects;

create policy "pets bucket: friends can read photo pets' pictures"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'pets'
    -- A signed-in download, as either Storage labels it.
    and storage.allow_any_operation(array['storage.object.get_authenticated', 'object.get_authenticated_info'])
    and private.is_friends_pet_picture(objects.name)
  );
