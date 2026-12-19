-- =====================================================================
-- متجر مريم المعاتيق — حسابات الزبونات (الدخول بكود الإيميل)، وحفظ السلة
-- يُشغَّل مرة واحدة بعد maryam-setup.sql وmaryam-reviews.sql
-- Supabase ← SQL Editor ← Run
-- =====================================================================

-- 1) ربط الزبونة بحسابها
alter table public.customers add column if not exists user_id uuid unique references auth.users(id) on delete set null;
drop index if exists public.customers_phone_key;
-- رقم الهاتف لا يتكرر بين طلبات الضيفات، وحساب المسجّلة مستقل برقمه
create unique index if not exists customers_phone_guest_key on public.customers(phone)
  where phone is not null and phone <> '' and user_id is null;

drop policy if exists "customers own read" on public.customers;
create policy "customers own read" on public.customers for select to authenticated using (user_id = auth.uid());
drop policy if exists "orders own read" on public.orders;
create policy "orders own read" on public.orders for select to authenticated
  using (customer_id in (select id from public.customers where user_id = auth.uid()));

-- 2) حفظ بيانات المسجّلة وعنوانها
create or replace function public.save_profile(c jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); em text := auth.jwt()->>'email';
begin
  if uid is null then raise exception 'سجّلي الدخول أولًا'; end if;
  insert into customers(user_id, name, phone, email, gov, area, block, street, avenue, house, source)
  values (uid, left(c->>'name',120), nullif(right(regexp_replace(coalesce(c->>'phone',''),'\D','','g'),8),''), coalesce(nullif(c->>'email',''), em),
          c->>'gov', left(c->>'area',80), left(c->>'block',20), left(c->>'street',80), left(c->>'avenue',40), left(c->>'house',40), 'حساب')
  on conflict (user_id) do update set
    name = coalesce(nullif(excluded.name,''), customers.name), phone = coalesce(excluded.phone, customers.phone),
    email = coalesce(excluded.email, customers.email), gov = excluded.gov, area = excluded.area, block = excluded.block,
    street = excluded.street, avenue = excluded.avenue, house = excluded.house, updated_at = now();
end $$;
revoke all on function public.save_profile(jsonb) from public;
grant execute on function public.save_profile(jsonb) to authenticated;

-- 3) استلام الطلب: المسجّلة تُربط بحسابها، والضيفة برقم هاتفها كما كان
create or replace function public.place_order(payload jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare
  c jsonb := payload->'customer';
  ph text := right(regexp_replace(coalesce(c->>'phone',''),'\D','','g'), 8);
  uid uuid := auth.uid();
  cid uuid; oid bigint; dlv boolean := (c->>'delivery') = 'توصيل';
begin
  if length(ph) <> 8 or coalesce(trim(c->>'name'),'') = '' then raise exception 'بيانات الزبون ناقصة'; end if;
  if jsonb_typeof(payload->'items') <> 'array' or jsonb_array_length(payload->'items') = 0 or jsonb_array_length(payload->'items') > 60 then
    raise exception 'السلة غير صالحة'; end if;
  if uid is not null then
    select id into cid from customers where user_id = uid;
  else
    select id into cid from customers where phone = ph and user_id is null;
  end if;
  if cid is null then
    insert into customers(user_id, name, phone, email, gov, area, block, street, avenue, house, source)
    values (uid, left(c->>'name',120), ph, nullif(left(c->>'email',160),''), c->>'gov', left(c->>'area',80), left(c->>'block',20),
            left(c->>'street',80), left(c->>'avenue',40), left(c->>'house',40), case when uid is null then 'المتجر' else 'حساب' end)
    returning id into cid;
  else
    update customers set
      name = coalesce(nullif(left(c->>'name',120),''), name), phone = ph,
      email = coalesce(nullif(left(c->>'email',160),''), email),
      gov = case when dlv then c->>'gov' else gov end, area = case when dlv then left(c->>'area',80) else area end,
      block = case when dlv then left(c->>'block',20) else block end, street = case when dlv then left(c->>'street',80) else street end,
      avenue = case when dlv then left(c->>'avenue',40) else avenue end, house = case when dlv then left(c->>'house',40) else house end,
      updated_at = now()
    where id = cid;
  end if;
  insert into orders(customer_id, items, total, delivery, address, notes)
  values (cid, payload->'items', coalesce((payload->>'total')::numeric,0), c->>'delivery',
          jsonb_build_object('gov',c->>'gov','area',c->>'area','block',c->>'block','street',c->>'street','avenue',c->>'avenue','house',c->>'house'),
          left(payload->>'notes',1000))
  returning id into oid;
  if uid is not null then delete from carts where user_id = uid; end if;
  return oid;
end $$;
revoke all on function public.place_order(jsonb) from public;
grant execute on function public.place_order(jsonb) to anon, authenticated;

-- 4) سلة المسجّلة محفوظة في القاعدة (للتذكير بعد يوم، وتُفرَّغ بعد 3 أيام)
create table if not exists public.carts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  items jsonb not null default '[]',
  updated_at timestamptz not null default now(),
  reminded_at timestamptz
);
alter table public.carts enable row level security;
drop policy if exists "carts own" on public.carts;
create policy "carts own" on public.carts for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "carts admin" on public.carts;
create policy "carts admin" on public.carts for select to authenticated using (public.is_admin());

-- سلات متروكة لمريم: صاحبتها واسمها ورقمها (للتذكير على واتساب)
create or replace function public.abandoned_carts() returns table(user_id uuid, name text, phone text, email text, items jsonb, updated_at timestamptz)
language sql stable security definer set search_path = public as $$
  select c.user_id, cu.name, cu.phone, coalesce(cu.email, u.email), c.items, c.updated_at
  from carts c left join customers cu on cu.user_id = c.user_id left join auth.users u on u.id = c.user_id
  where public.is_admin() and jsonb_array_length(c.items) > 0 and c.updated_at < now() - interval '1 hour'
  order by c.updated_at desc;
$$;
revoke all on function public.abandoned_carts() from public;
grant execute on function public.abandoned_carts() to authenticated;

-- 5) التقييم والتعليق للمسجّلات فقط (تقييم واحد لكل حساب على كل منتج)
create or replace function public.add_review(p text, r int, c text, n text, dev text) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); nm text;
begin
  if uid is null then raise exception 'التقييم للمسجّلات فقط'; end if;
  if p is null or r not between 1 and 5 then raise exception 'تقييم غير صالح'; end if;
  select split_part(name,' ',1) into nm from customers where user_id = uid;
  insert into product_reviews(product_id, rating, comment, name, device)
  values (left(p,64), r, nullif(left(trim(regexp_replace(coalesce(c,''),'\s+',' ','g')),140),''), coalesce(nm, nullif(left(trim(coalesce(n,'')),40),'')), uid::text)
  on conflict (product_id, device) do update set rating = excluded.rating, comment = excluded.comment, name = excluded.name, created_at = now();
end $$;
revoke all on function public.add_review(text,int,text,text,text) from public;
grant execute on function public.add_review(text,int,text,text,text) to authenticated;
