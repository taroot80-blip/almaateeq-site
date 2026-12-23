-- Glow Fitness: ترتيب الإعلانات في الصفحة الأولى وإظهارها، من لوحة الإدارة. إعادة تشغيله لا تضر
create table if not exists site_layout (
  k text primary key check (k in ('hero', 'news')),
  v jsonb not null check (jsonb_typeof(v) = 'array' and length(v::text) < 4000),
  updated_at timestamptz not null default now()
);
alter table site_layout enable row level security;
revoke all on site_layout from anon, authenticated;
grant select on site_layout to anon, authenticated;
grant insert, update on site_layout to authenticated;
drop policy if exists "layout read" on site_layout;
create policy "layout read" on site_layout for select to anon, authenticated using (true);
drop policy if exists "layout add" on site_layout;
create policy "layout add" on site_layout for insert to authenticated with check (is_admin());
drop policy if exists "layout edit" on site_layout;
create policy "layout edit" on site_layout for update to authenticated using (is_admin()) with check (is_admin());
notify pgrst, 'reload schema';
