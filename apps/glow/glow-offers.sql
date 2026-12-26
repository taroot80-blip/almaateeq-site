-- Glow Fitness: عروض الافتتاح (يُشغَّل بعد glow-prices.sql وglow-plans.sql وglow-pay.sql، وإعادة تشغيله لا تضر)
-- price هو السعر الأصلي. وoffer_price سعر العرض حتى offer_until، ثم يعود السعر الأصلي وحده دون أي تدخل.
-- عند تغيير سعر أو عرض: عدّله هنا وفي products.js معًا.
alter table packages add column if not exists offer_price numeric check (offer_price > 0);
alter table packages add column if not exists offer_until timestamptz;

insert into packages(id, name, price) values ('e1', 'أجهزة فقط، شهر', 450) on conflict (id) do nothing;
update packages p set price = r.p, offer_price = r.o, offer_until = '2027-01-02 15:00+03', freeze_days = r.d, freeze_times = r.t, inbody = r.i
  from (values ('e1', 450, 400, 0, 0, null::int), ('g1', 550, 490, 0, 0, null), ('g3', 1350, 1200, 15, 1, 2),
               ('g6', 2390, 2200, 25, 2, 3), ('g12', 3700, 3200, 40, 5, 5)) r(id, p, o, d, t, i)
  where p.id = r.id;

create or replace function package_price(k packages) returns numeric language sql stable set search_path = public as
$$ select case when k.offer_price is not null and now() < k.offer_until then k.offer_price else k.price end $$;
revoke all on function package_price(packages) from public, anon, authenticated;

create or replace function request_price_guard() returns trigger language plpgsql security definer set search_path = public as $$
declare k packages;
begin
  select * into k from packages where id = new.package_id;
  if not found then raise exception 'الباقة غير متاحة'; end if;
  new.package_name := k.name;
  new.price := package_price(k);
  return new;
end $$;

create or replace function pay_new(pkg text, nm text, ph text, em text, sd date default null) returns text language plpgsql security definer set search_path = public as $$
declare k packages; m text := pay_mode(); t text;
begin
  if m = 'off' or (m = 'test' and not is_owner()) then raise exception 'pay off'; end if;
  if (select count(*) from pay_orders where created_at > now() - interval '1 hour') > 200 then raise exception 'busy'; end if;
  select * into k from packages where id = pkg; if not found then raise exception 'no package'; end if;
  insert into pay_orders(mode, package_id, package_name, price, name, phone, email, start_date) values (m, k.id, k.name, package_price(k), trim(nm), nullif(ph, ''), nullif(lower(em), ''), sd) returning token into t;
  return t; end $$;
notify pgrst, 'reload schema';
