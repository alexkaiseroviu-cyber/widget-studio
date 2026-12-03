-- Widget Studio initial Supabase schema. Apply only to a verified project.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  avatar_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.designs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 120),
  schema_version integer not null default 1 check (schema_version > 0),
  family text not null check (family in ('systemSmall','systemMedium','systemLarge','systemExtraLarge','accessoryInline','accessoryCircular','accessoryRectangular')),
  document jsonb not null,
  is_public boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists designs_user_updated_idx on public.designs(user_id, updated_at desc);
create index if not exists designs_public_updated_idx on public.designs(updated_at desc) where is_public = true;

create table if not exists public.assets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  storage_path text not null unique,
  mime_type text not null check (mime_type in ('image/jpeg','image/png','image/heic','image/webp')),
  byte_count bigint not null check (byte_count > 0),
  created_at timestamptz not null default now()
);

create table if not exists public.templates (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid references auth.users(id) on delete set null,
  name text not null check (char_length(name) between 1 and 120),
  description text not null default '',
  family text not null check (family in ('systemSmall','systemMedium','systemLarge','systemExtraLarge','accessoryInline','accessoryCircular','accessoryRectangular')),
  document jsonb not null,
  visibility text not null default 'private' check (visibility in ('private','unlisted','public')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;
alter table public.designs enable row level security;
alter table public.assets enable row level security;
alter table public.templates enable row level security;

-- Profiles: users can read and update only their own profile.
create policy "profile_select_own" on public.profiles for select to authenticated using ((select auth.uid()) = id);
create policy "profile_insert_own" on public.profiles for insert to authenticated with check ((select auth.uid()) = id);
create policy "profile_update_own" on public.profiles for update to authenticated using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

-- Designs: owners have full CRUD; public designs are read-only to other signed-in users.
create policy "design_select_owner_or_public" on public.designs for select to authenticated using ((select auth.uid()) = user_id or is_public = true);
create policy "design_insert_owner" on public.designs for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "design_update_owner" on public.designs for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "design_delete_owner" on public.designs for delete to authenticated using ((select auth.uid()) = user_id);

-- Asset metadata is private to its owner.
create policy "asset_select_owner" on public.assets for select to authenticated using ((select auth.uid()) = user_id);
create policy "asset_insert_owner" on public.assets for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "asset_update_owner" on public.assets for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "asset_delete_owner" on public.assets for delete to authenticated using ((select auth.uid()) = user_id);

-- Public templates can be browsed; only creator may mutate a template.
create policy "template_select_visible" on public.templates for select to authenticated using (visibility = 'public' or creator_id = (select auth.uid()));
create policy "template_insert_creator" on public.templates for insert to authenticated with check (creator_id = (select auth.uid()));
create policy "template_update_creator" on public.templates for update to authenticated using (creator_id = (select auth.uid())) with check (creator_id = (select auth.uid()));
create policy "template_delete_creator" on public.templates for delete to authenticated using (creator_id = (select auth.uid()));

grant select, insert, update, delete on public.profiles, public.designs, public.assets, public.templates to authenticated;


-- Private object storage. Asset paths must begin with the authenticated user's UUID.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('widget-assets', 'widget-assets', false, 10485760, array['image/jpeg','image/png','image/heic','image/webp'])
on conflict (id) do nothing;

create policy "widget_asset_read_own" on storage.objects
for select to authenticated
using (bucket_id = 'widget-assets' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "widget_asset_insert_own" on storage.objects
for insert to authenticated
with check (bucket_id = 'widget-assets' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "widget_asset_update_own" on storage.objects
for update to authenticated
using (bucket_id = 'widget-assets' and (storage.foldername(name))[1] = (select auth.uid())::text)
with check (bucket_id = 'widget-assets' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "widget_asset_delete_own" on storage.objects
for delete to authenticated
using (bucket_id = 'widget-assets' and (storage.foldername(name))[1] = (select auth.uid())::text);
