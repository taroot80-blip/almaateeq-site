-- =====================================================================
-- Glow Fitness: حماية أسعار الباقات (يُشغَّل مرة واحدة، وإعادة تشغيله لا تضر)
-- السعر واسم الباقة في طلب الاشتراك يُكتبان من هذا الجدول، لا من متصفح الزائرة.
-- عند تغيير سعر باقة: عدّله هنا وفي products.js معًا.
-- =====================================================================
create table if not exists public.packages (
  id text primary key,
  name text not null,
  price numeric not null check (price > 0)
);
alter table public.packages enable row level security;
grant select, insert, update, delete on public.packages to authenticated;
drop policy if exists "admin packages" on public.packages;
create policy "admin packages" on public.packages for all to authenticated using (public.is_admin()) with check (public.is_admin());

insert into public.packages(id, name, price) values
  ('g1',   'اشتراك شهر', 490),
  ('g3',   'اشتراك ٣ أشهر', 1290),
  ('g6',   'اشتراك ٦ أشهر', 2390),
  ('g12',  'اشتراك سنة', 3700),
  ('pt12', 'تدريب شخصي ١٢ حصة', 1500),
  ('pt16', 'تدريب شخصي ١٦ حصة', 1800),
  ('pt20', 'تدريب شخصي ٢٠ حصة', 2000)
on conflict (id) do nothing;

create or replace function public.request_price_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare k packages;
begin
  select * into k from packages where id = new.package_id;
  if not found then raise exception 'الباقة غير متاحة'; end if;
  new.package_name := k.name;
  new.price := k.price;
  return new;
end $$;
revoke all on function public.request_price_guard() from public;
drop trigger if exists requests_price_guard on public.requests;
create trigger requests_price_guard before insert on public.requests
  for each row execute function public.request_price_guard();
notify pgrst, 'reload schema';

select case when exists (select 1 from pg_trigger where tgname = 'requests_price_guard' and tgenabled = 'O')
  then 'الحماية تعمل ✓' else 'لم تُفعَّل الحماية' end as "النتيجة";
