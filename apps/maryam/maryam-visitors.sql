-- =====================================================================
-- متجر مريم المعاتيق — لائحة المسجّلين: كل حساب وكل ضيف (ضيف رقم 1، 2، ...)
-- مع الحظر والحذف وإرسال الملاحظات، وإحصاء التسجيل
-- يُشغَّل مرة واحدة بعد maryam-accounts.sql
-- Supabase ← SQL Editor ← Run
-- =====================================================================

-- 1) اللائحة
create sequence if not exists public.guest_no_seq;
create table if not exists public.visitors (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('guest','member')),   -- ضيف / مسجّل رسميًا
  guest_no int unique,                                     -- رقم الضيف
  device text unique,                                      -- معرّف جهاز الضيف
  user_id uuid unique references auth.users(id) on delete cascade,
  last_device text,                                        -- آخر جهاز دخل منه المسجّل
  email text, name text, phone text,
  blocked boolean not null default false,
  blocked_at timestamptz,
  visits int not null default 1,
  created_at timestamptz not null default now(),           -- توقيت التسجيل
  last_seen timestamptz not null default now()
);
create index if not exists visitors_created_idx on public.visitors(created_at desc);
create index if not exists visitors_last_device_idx on public.visitors(last_device);

-- 2) الرسائل والملاحظات المرسلة لكل فرد (ملاحظة داخل المتجر، أو سجل إيميل/واتساب)
create table if not exists public.visitor_notes (
  id bigint generated always as identity primary key,
  visitor_id bigint not null references public.visitors(id) on delete cascade,
  body text not null,
  via text not null default 'store' check (via in ('store','email','whatsapp')),
  created_at timestamptz not null default now(),
  read_at timestamptz
);

-- أجهزة ضيوف حُذفوا: يعودون إلى شاشة البداية مرة واحدة
create table if not exists public.visitor_gone (device text primary key, at timestamptz default now());

alter table public.visitors      enable row level security;
alter table public.visitor_notes enable row level security;
alter table public.visitor_gone  enable row level security;
drop policy if exists "visitors admin" on public.visitors;
create policy "visitors admin" on public.visitors for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "vnotes admin" on public.visitor_notes;
create policy "vnotes admin" on public.visitor_notes for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- 3) المتجر يسلّم على القاعدة عند كل فتح: يسجّل الضيف أو المسجّل، ويعرف الحظر، ويأخذ الملاحظات الجديدة
create or replace function public.visitor_hello(p_dev text, p_guest boolean, p_name text default null, p_phone text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); v visitors; blk boolean; notes jsonb := '[]'; ph text;
begin
  p_dev := left(nullif(trim(p_dev),''), 80);
  ph := nullif(right(regexp_replace(coalesce(p_phone,''),'\D','','g'),8),'');
  if uid is not null then
    if not exists (select 1 from auth.users where id = uid) then return jsonb_build_object('gone', true); end if;
    if public.is_admin() then return jsonb_build_object('admin', true); end if;
    insert into visitors(kind, user_id, email, last_device)
      values ('member', uid, auth.jwt()->>'email', p_dev)
    on conflict (user_id) do update set
      last_device = coalesce(excluded.last_device, visitors.last_device), email = coalesce(excluded.email, visitors.email),
      visits = visitors.visits + case when visitors.last_seen < now() - interval '30 minutes' then 1 else 0 end, last_seen = now()
    returning * into v;
    update visitors set name = coalesce(c.name, visitors.name), phone = coalesce(c.phone, visitors.phone)
      from customers c where c.user_id = uid and visitors.id = v.id;
  elsif p_guest and p_dev is not null then
    if exists (select 1 from visitor_gone where device = p_dev) then
      delete from visitor_gone where device = p_dev; return jsonb_build_object('gone', true); end if;
    insert into visitors(kind, device, guest_no) values ('guest', p_dev, nextval('guest_no_seq'))
    on conflict (device) do update set
      visits = visitors.visits + case when visitors.last_seen < now() - interval '30 minutes' then 1 else 0 end, last_seen = now()
    returning * into v;
    if p_name is not null or ph is not null then
      update visitors set name = coalesce(nullif(left(trim(p_name),120),''), name), phone = coalesce(ph, phone) where id = v.id;
    end if;
  end if;

  -- محظور؟ بحسابه أو بضيفه أو بجهازه
  select exists (select 1 from visitors x where x.blocked and (
      (v.id is not null and x.id = v.id) or (p_dev is not null and (x.device = p_dev or x.last_device = p_dev)))) into blk;
  if blk then return jsonb_build_object('blocked', true); end if;
  if v.id is null then return jsonb_build_object('ok', true); end if;

  with n as (update visitor_notes set read_at = now() where visitor_id = v.id and via = 'store' and read_at is null returning body, created_at)
  select coalesce(jsonb_agg(jsonb_build_object('body', body, 'at', created_at) order by created_at), '[]') into notes from n;
  return jsonb_build_object('ok', true, 'kind', v.kind, 'no', v.guest_no, 'notes', notes);
end $$;
revoke all on function public.visitor_hello(text, boolean, text, text) from public;
grant execute on function public.visitor_hello(text, boolean, text, text) to anon, authenticated;

-- 4) الحذف من اللوحة: المسجّل يُحذف حسابه كله، والضيف يُحذف من اللائحة ويعود إلى شاشة البداية
create or replace function public.admin_delete_visitor(p_id bigint) returns void
language plpgsql security definer set search_path = public, auth as $$
declare v visitors;
begin
  if not public.is_admin() then raise exception 'للإدارة فقط'; end if;
  select * into v from visitors where id = p_id;
  if v.id is null then return; end if;
  if v.kind = 'member' and v.user_id is not null then
    if exists (select 1 from admins a join auth.users u on lower(u.email) = lower(a.email) where u.id = v.user_id) then
      raise exception 'لا يُحذف حساب الإدارة'; end if;
    delete from auth.users where id = v.user_id;          -- يحذف سطره في اللائحة وسلته، ويبقي طلباته بلا حساب
  else
    if v.device is not null then insert into visitor_gone(device) values (v.device) on conflict do nothing; end if;
  end if;
  delete from visitors where id = p_id;
end $$;
revoke all on function public.admin_delete_visitor(bigint) from public;
grant execute on function public.admin_delete_visitor(bigint) to authenticated;

-- 5) المحظور لا يرسل طلبًا ولا تقييمًا (حماية في القاعدة نفسها، لا في الصفحة فقط)
create or replace function public.blocked_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and exists (select 1 from visitors where user_id = auth.uid() and blocked) then
    raise exception 'عذرًا، حسابك موقوف في المتجر'; end if;
  return new;
end $$;
drop trigger if exists orders_blocked_guard on public.orders;
create trigger orders_blocked_guard before insert on public.orders for each row execute function public.blocked_guard();
drop trigger if exists reviews_blocked_guard on public.product_reviews;
create trigger reviews_blocked_guard before insert or update on public.product_reviews for each row execute function public.blocked_guard();

-- =====================================================================
-- المؤشرات: من أعجب بماذا، ومتى دُفع الطلب ومتى سُلِّم
-- =====================================================================
create table if not exists public.product_like_log (
  device text not null,                   -- جهاز الضيف أو رقم حساب المسجّل
  user_id uuid references auth.users(id) on delete set null,
  product_id text not null,
  created_at timestamptz not null default now(),
  primary key (device, product_id)
);
alter table public.product_like_log enable row level security;
drop policy if exists "likelog admin" on public.product_like_log;
create policy "likelog admin" on public.product_like_log for select to authenticated using (public.is_admin());

-- الإعجاب مع اسم صاحبه (الدالة القديمة بلا صاحب تبقى للنسخ المحفوظة على الهواتف)
create or replace function public.like_product(p text, d int, dev text) returns int
language plpgsql security definer set search_path = public as $$
declare v int;
begin
  v := public.like_product(p, d);
  dev := left(nullif(trim(dev),''), 80);
  if dev is not null then
    if d = 1 then insert into product_like_log(device, user_id, product_id) values (dev, auth.uid(), left(p,64)) on conflict do nothing;
    else delete from product_like_log where device = dev and product_id = left(p,64); end if;
  end if;
  return v;
end $$;
revoke all on function public.like_product(text,int,text) from public;
grant execute on function public.like_product(text,int,text) to anon, authenticated;

-- أوقات الطلب: الدفع والتسليم وسجل تغيّر الحالة
alter table public.orders add column if not exists paid_at timestamptz;
alter table public.orders add column if not exists delivered_at timestamptz;
alter table public.orders add column if not exists status_log jsonb not null default '[]';
create or replace function public.order_times() returns trigger language plpgsql as $$
begin
  if new.status is distinct from old.status then
    new.status_log := coalesce(old.status_log,'[]') || jsonb_build_array(jsonb_build_object('s', new.status, 'at', now()));
    if new.status = 'تم التسليم' and new.delivered_at is null then new.delivered_at := now(); end if;
    if new.status <> 'تم التسليم' then new.delivered_at := null; end if;
  end if;
  return new;
end $$;
drop trigger if exists orders_times on public.orders;
create trigger orders_times before update on public.orders for each row execute function public.order_times();
