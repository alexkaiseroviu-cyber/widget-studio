-- UUID.uuidString is uppercase on the Swift client, while auth.uid()::text
-- is lowercase in PostgreSQL. Compare normalized folder names so authenticated
-- users can access both legacy uppercase and canonical lowercase owner paths.
drop policy if exists "widget_asset_read_own" on storage.objects;
drop policy if exists "widget_asset_insert_own" on storage.objects;
drop policy if exists "widget_asset_update_own" on storage.objects;
drop policy if exists "widget_asset_delete_own" on storage.objects;

create policy "widget_asset_read_own" on storage.objects
for select to authenticated
using (
  bucket_id = 'widget-assets'
  and lower((storage.foldername(name))[1]) = lower((select auth.uid())::text)
);

create policy "widget_asset_insert_own" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'widget-assets'
  and lower((storage.foldername(name))[1]) = lower((select auth.uid())::text)
);

create policy "widget_asset_update_own" on storage.objects
for update to authenticated
using (
  bucket_id = 'widget-assets'
  and lower((storage.foldername(name))[1]) = lower((select auth.uid())::text)
)
with check (
  bucket_id = 'widget-assets'
  and lower((storage.foldername(name))[1]) = lower((select auth.uid())::text)
);

create policy "widget_asset_delete_own" on storage.objects
for delete to authenticated
using (
  bucket_id = 'widget-assets'
  and lower((storage.foldername(name))[1]) = lower((select auth.uid())::text)
);
