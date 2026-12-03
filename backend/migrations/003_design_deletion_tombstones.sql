-- Durable, owner-scoped deletion tombstones keep deletes synchronized across devices.
create table if not exists public.design_deletions (
  design_id uuid not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  deleted_at timestamptz not null default now(),
  primary key (user_id, design_id)
);

create index if not exists design_deletions_user_deleted_idx
  on public.design_deletions(user_id, deleted_at desc);

alter table public.design_deletions enable row level security;

create policy "design_deletion_select_own" on public.design_deletions
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "design_deletion_insert_own" on public.design_deletions
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "design_deletion_update_own" on public.design_deletions
  for update to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

grant select, insert, update on public.design_deletions to authenticated;
