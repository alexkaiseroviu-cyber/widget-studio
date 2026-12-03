-- Cover the owner foreign keys used by RLS predicates and ownership queries.
create index if not exists assets_user_id_idx on public.assets(user_id);
create index if not exists templates_creator_id_idx on public.templates(creator_id);
