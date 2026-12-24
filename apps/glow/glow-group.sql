-- Glow Fitness: إعدادات تخص الموظفات وحدهن، مثل رابط مجموعة الواتساب. لا يراها زوار الموقع. إعادة تشغيله لا تضر
create table if not exists staff_settings (
  k text primary key check (k in ('wa_group')),
  v text not null check (length(v) <= 200),
  updated_at timestamptz not null default now()
);
alter table staff_settings enable row level security;
revoke all on staff_settings from anon, authenticated;
grant select, insert, update on staff_settings to authenticated;
drop policy if exists "staff settings" on staff_settings;
create policy "staff settings" on staff_settings for all to authenticated using (is_admin()) with check (is_admin());
notify pgrst, 'reload schema';
