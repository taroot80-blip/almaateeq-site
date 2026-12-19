-- =====================================================================
-- متجر مريم المعاتيق — إعداد قاعدة Supabase (يُشغَّل مرة واحدة)
-- Supabase ← SQL Editor ← New query ← الصق الملف كله ← Run
-- =====================================================================

-- 1) من يدير المتجر (أضيفي أي بريد آخر بسطر insert مماثل)
create table if not exists public.admins (email text primary key);
insert into public.admins(email) values ('maryamamaateeq@gmail.com') on conflict do nothing;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where lower(email) = lower(coalesce(auth.jwt()->>'email','')));
$$;

-- 2) الجداول
create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text default 'أخرى',
  price numeric(10,3) not null default 0,
  description text default '',
  images text[] default '{}',
  options jsonb default '[]',          -- [{"name":"التصميم","price":1.4}]
  stock int,                           -- فارغ = بلا حد
  featured boolean default false,      -- يظهر في الواجهة الكبيرة
  active boolean default true,         -- يظهر في المتجر
  sku text,
  sort int default 100,
  created_at timestamptz default now()
);

create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  name text,
  phone text,
  email text,
  gov text, area text, block text, street text, avenue text, house text,
  address text,                        -- عنوان نصي حر (من الاستيراد)
  notes text,
  source text default 'المتجر',        -- المتجر / استيراد / يدوي
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
create unique index if not exists customers_phone_key on public.customers(phone) where phone is not null and phone <> '';
create index if not exists customers_email_idx on public.customers(lower(email));

create table if not exists public.orders (
  id bigint generated always as identity (start with 1001) primary key,
  customer_id uuid references public.customers(id) on delete set null,
  items jsonb not null,
  total numeric(10,3) not null default 0,
  delivery text,
  address jsonb,
  notes text,
  status text not null default 'جديد',  -- جديد / قيد التجهيز / تم التسليم / ملغي
  created_at timestamptz default now()
);

-- 3) الحماية: الزوار يقرؤون المنتجات الظاهرة فقط، ولا يقرؤون الزبائن ولا الطلبات أبدًا
alter table public.admins    enable row level security;
alter table public.products  enable row level security;
alter table public.customers enable row level security;
alter table public.orders    enable row level security;

drop policy if exists "products read" on public.products;
create policy "products read" on public.products for select using (active or public.is_admin());
drop policy if exists "products admin" on public.products;
create policy "products admin" on public.products for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "customers admin" on public.customers;
create policy "customers admin" on public.customers for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "orders admin" on public.orders;
create policy "orders admin" on public.orders for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "admins self" on public.admins;
create policy "admins self" on public.admins for select to authenticated using (public.is_admin());

-- 4) استلام الطلب من المتجر: يحفظ الزبون (أو يحدّث بياناته برقم هاتفه) ثم الطلب، ويعيد رقم الطلب
create or replace function public.place_order(payload jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare
  c jsonb := payload->'customer';
  ph text := right(regexp_replace(coalesce(c->>'phone',''),'\D','','g'), 8);
  cid uuid; oid bigint;
begin
  if length(ph) <> 8 or coalesce(trim(c->>'name'),'') = '' then raise exception 'بيانات الزبون ناقصة'; end if;
  if jsonb_typeof(payload->'items') <> 'array' or jsonb_array_length(payload->'items') = 0 or jsonb_array_length(payload->'items') > 60 then
    raise exception 'السلة غير صالحة'; end if;
  select id into cid from customers where phone = ph;
  if cid is null then
    insert into customers(name, phone, email, gov, area, block, street, avenue, house, source)
    values (left(c->>'name',120), ph, nullif(left(c->>'email',160),''), c->>'gov', left(c->>'area',80), left(c->>'block',20),
            left(c->>'street',80), left(c->>'avenue',40), left(c->>'house',40), 'المتجر')
    returning id into cid;
  else
    update customers set
      name = coalesce(nullif(left(c->>'name',120),''), name),
      email = coalesce(nullif(left(c->>'email',160),''), email),
      gov = case when c->>'delivery' = 'توصيل' then c->>'gov' else gov end,
      area = case when c->>'delivery' = 'توصيل' then left(c->>'area',80) else area end,
      block = case when c->>'delivery' = 'توصيل' then left(c->>'block',20) else block end,
      street = case when c->>'delivery' = 'توصيل' then left(c->>'street',80) else street end,
      avenue = case when c->>'delivery' = 'توصيل' then left(c->>'avenue',40) else avenue end,
      house = case when c->>'delivery' = 'توصيل' then left(c->>'house',40) else house end,
      updated_at = now()
    where id = cid;
  end if;
  insert into orders(customer_id, items, total, delivery, address, notes)
  values (cid, payload->'items', coalesce((payload->>'total')::numeric,0), c->>'delivery',
          jsonb_build_object('gov',c->>'gov','area',c->>'area','block',c->>'block','street',c->>'street','avenue',c->>'avenue','house',c->>'house'),
          left(payload->>'notes',1000))
  returning id into oid;
  return oid;
end $$;
revoke all on function public.place_order(jsonb) from public;
grant execute on function public.place_order(jsonb) to anon, authenticated;

-- 5) مخزن صور المنتجات
insert into storage.buckets(id, name, public) values ('maryam-products','maryam-products', true) on conflict do nothing;
drop policy if exists "maryam images write" on storage.objects;
create policy "maryam images write" on storage.objects for all to authenticated
  using (bucket_id = 'maryam-products' and public.is_admin()) with check (bucket_id = 'maryam-products' and public.is_admin());

-- 6) المنتجات المنقولة من المتجر القديم (لا تُضاف إن كان الجدول فيه منتجات)
do $seed$ begin
if not exists (select 1 from public.products) then
insert into public.products(name,category,price,description,images,options,stock,featured,sort) values
($q$مجموعة السبطين | عرض المولد$q$,$q$عروض$q$,10,$q$$q$,array[$q$https://d2j6dbq0eux0bg.cloudfront.net/images/76525814/products/820612246/5628204332.jpg$q$],$q$[]$q$::jsonb,null,true,1),
($q$أحفاد الطُّهر ٤ - ملصق معدني$q$,$q$ملصقات$q$,4.5,$q$$q$,array[$q$https://d2j6dbq0eux0bg.cloudfront.net/images/76525814/products/811003762/5536856764.jpg$q$],$q$[]$q$::jsonb,null,true,2),
($q$لوحة عيد الغدير - مضيئة$q$,$q$لوحات$q$,8.5,$q$$q$,array[$q$https://d2j6dbq0eux0bg.cloudfront.net/images/76525814/products/628657753/4121287121.jpg$q$],$q$[]$q$::jsonb,7,true,3),
($q$أحفاد الطُّهر$q$,$q$ملصقات$q$,0,$q$$q$,array[$q$https://d2j6dbq0eux0bg.cloudfront.net/images/76525814/products/724157726/4756500971.jpg$q$],$q$[{"name":"أحفاد الطُّهر ١","price":7},{"name":"أحفاد الطُّهر ٣","price":7},{"name":"أحفاد الطُّهر ٤","price":4.5}]$q$::jsonb,null,false,4),
($q$لوحة أنا وعلي من شجرةٍ واحدة$q$,$q$لوحات$q$,8,$q$$q$,array[$q$https://d2j6dbq0eux0bg.cloudfront.net/images/76525814/4726197119.jpg$q$],$q$[]$q$::jsonb,2,true,5),
($q$حُزم الملصقات$q$,$q$ملصقات$q$,0,$q$إذا اخترتِ أكثر من تصميم، أضيفي كل تصميم إلى السلة على حدة.$q$,array[$q$https://d2j6dbq0eux0bg.cloudfront.net/images/76525814/4693662296.jpg$q$],$q$[{"name":"ضامن الغزال وجواد الآل","price":1.4},{"name":"سنا الزهراء","price":1.4},{"name":"وعد الله المضمون","price":1.4}]$q$::jsonb,null,false,6),
($q$دبابيس$q$,$q$دبابيس$q$,0,$q$إذا اخترتِ أكثر من تصميم، أضيفي كل تصميم إلى السلة على حدة.$q$,array[$q$https://d2j6dbq0eux0bg.cloudfront.net/images/76525814/products/474541988/5619156241.jpg$q$],$q$[{"name":"الحُسين طفلاً","price":7},{"name":"جناح فطرس","price":7},{"name":"لا تبرد أبدًا","price":7},{"name":"هُوني","price":7},{"name":"خطوة الوصول","price":7},{"name":"الحسن طفلاً","price":7}]$q$::jsonb,null,false,7),
($q$ملصقات$q$,$q$ملصقات$q$,0,$q$إذا اخترتِ أكثر من تصميم، أضيفي كل تصميم إلى السلة على حدة.$q$,array[$q$https://d2j6dbq0eux0bg.cloudfront.net/images/76525814/4089975183.jpg$q$],$q$[{"name":"تصميم ١","price":0.5},{"name":"تصميم ٢","price":0.5},{"name":"تصميم ٣","price":0.5},{"name":"تصميم ٤","price":0.5},{"name":"تصميم ٥","price":0.5},{"name":"تصميم ٦","price":0.5},{"name":"تصميم ٧","price":0.5},{"name":"تصميم ٨","price":0.5},{"name":"تصميم ٩","price":0.5}]$q$::jsonb,null,false,8),
($q$بطاقة هدايا$q$,$q$أخرى$q$,0,$q$بطاقة رقمية تُستعمل في شراء أي منتج من المتجر.$q$,array[$q$https://d2j6dbq0eux0bg.cloudfront.net/images/76525814/3128174453.jpg$q$],$q$[{"name":"٥ د.ك","price":5},{"name":"١٠ د.ك","price":10},{"name":"١٥ د.ك","price":15}]$q$::jsonb,null,false,9);
end if;
end $seed$;
