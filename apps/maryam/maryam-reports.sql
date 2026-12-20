-- متجر مريم المعاتيق: تقارير الزوار والمشاهدات، وزن المنتج والشحن حسب الوزن، ورسائل البريد الآلية
-- يُشغَّل بعد maryam-shipping.sql

-- 1) سجل الحركة: زيارة، مشاهدة منتج، إضافة إلى السلة، فتح صفحة الطلب (مرة لكل جهاز في اليوم لكل نوع ومنتج)
create table if not exists public.site_events (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('visit','view','cart','checkout')),
  product text not null default '',
  device text not null,
  day date not null default ((now() at time zone 'Asia/Kuwait')::date),
  at timestamptz not null default now(),
  unique (kind, product, device, day)
);
create index if not exists site_events_day_idx on public.site_events(day);
alter table public.site_events enable row level security;
drop policy if exists "events admin read" on public.site_events;
create policy "events admin read" on public.site_events for select to authenticated using (public.is_admin());

create or replace function public.track(p_kind text, p_product text default '', p_dev text default '') returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_kind not in ('visit','view','cart','checkout') or coalesce(trim(p_dev),'') = '' then return; end if;
  if public.is_admin() then return; end if;   -- زيارات مريم لا تُحسب
  insert into site_events(kind, product, device) values (p_kind, left(coalesce(p_product,''),60), left(p_dev,80))
  on conflict do nothing;
end $$;
revoke all on function public.track(text, text, text) from public;
grant execute on function public.track(text, text, text) to anon, authenticated;

-- ملخص للوحة: بالسنة وبالشهر، وقمع المبيعات، وأكثر المنتجات مشاهدة
create or replace function public.store_report() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare res jsonb;
begin
  if not public.is_admin() then raise exception 'للمديرة فقط'; end if;
  select jsonb_build_object(
    'years', (select coalesce(jsonb_agg(y order by y->>'y'),'[]') from (
       select jsonb_build_object('y', extract(year from day)::int,
         'visitors', count(distinct device) filter (where kind='visit'),
         'views', count(*) filter (where kind='view'),
         'viewers', count(distinct device) filter (where kind='view')) y
       from site_events group by extract(year from day)) t),
    'months', (select coalesce(jsonb_agg(m order by m->>'m'),'[]') from (
       select jsonb_build_object('m', to_char(day,'YYYY-MM'),
         'visitors', count(distinct device) filter (where kind='visit'),
         'views', count(*) filter (where kind='view')) m
       from site_events where day > (now() - interval '12 months')::date group by to_char(day,'YYYY-MM')) t),
    'funnel', jsonb_build_object(
       'visitors', (select count(distinct device) from site_events where kind='visit'),
       'viewers', (select count(distinct device) from site_events where kind='view'),
       'carted', (select count(distinct device) from site_events where kind='cart'),
       'checkout', (select count(distinct device) from site_events where kind='checkout'),
       'orders', (select count(*) from orders where status <> 'ملغي')),
    'funnel30', jsonb_build_object(
       'visitors', (select count(distinct device) from site_events where kind='visit' and day > current_date - 30),
       'viewers', (select count(distinct device) from site_events where kind='view' and day > current_date - 30),
       'carted', (select count(distinct device) from site_events where kind='cart' and day > current_date - 30),
       'checkout', (select count(distinct device) from site_events where kind='checkout' and day > current_date - 30),
       'orders', (select count(*) from orders where status <> 'ملغي' and created_at > now() - interval '30 days')),
    'top_viewed', (select coalesce(jsonb_agg(jsonb_build_array(product, n) order by n desc),'[]') from (
       select product, count(*) n from site_events where kind='view' and product <> '' group by product order by n desc limit 12) t)
  ) into res;
  return res;
end $$;
revoke all on function public.store_report() from public;
grant execute on function public.store_report() to authenticated;

-- 2) وزن المنتج (كغ) وهل يحتاج شحنًا، وحقول الطلب (إن لم يُشغَّل ملف الشحن قبله)
alter table public.orders add column if not exists country text;
alter table public.orders add column if not exists ship_method text;
alter table public.orders add column if not exists pay_method text;
alter table public.orders add column if not exists tracking text;
alter table public.products add column if not exists weight numeric(10,3);
alter table public.products add column if not exists needs_shipping boolean not null default true;

-- 3) سعر الشحن: ثابت، أو حسب المجموع، أو حسب الوزن
drop function if exists public.ship_fee(text, text, numeric);
create or replace function public.ship_fee(p_id text, p_country text, p_base numeric, p_weight numeric default 0) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare ms jsonb; m jsonb; fee numeric := null; kw boolean := coalesce(nullif(trim(p_country),''),'الكويت') = 'الكويت'; v numeric;
begin
  select value into ms from store_settings where key = 'ship_methods';
  if ms is null or jsonb_typeof(ms) <> 'array' then return null; end if;
  select e into m from jsonb_array_elements(ms) e where e->>'id' = p_id limit 1;
  if m is null or coalesce((m->>'on')::boolean, false) = false then return null; end if;
  if m->>'zone' = 'kw' and not kw then return null; end if;
  if m->>'zone' = 'world' and kw then return null; end if;
  if m->>'zone' = 'countries' and not exists (select 1 from jsonb_array_elements_text(coalesce(m->'countries','[]'::jsonb)) x where x = p_country) then return null; end if;
  if p_base < coalesce((m->>'min')::numeric, 0) then return null; end if;
  if m->>'type' in ('table','weight') then
    v := case when m->>'type' = 'weight' then coalesce(p_weight,0) else p_base end;
    select coalesce((x->>'rate')::numeric,0) into fee from jsonb_array_elements(coalesce(m->'rows','[]'::jsonb)) x
      where v >= coalesce((x->>'from')::numeric,0) order by (x->>'from')::numeric desc limit 1;
    return coalesce(fee, 0);
  end if;
  return coalesce((m->>'flat')::numeric, 0);
end $$;
revoke all on function public.ship_fee(text, text, numeric, numeric) from public;
grant execute on function public.ship_fee(text, text, numeric, numeric) to anon, authenticated;

-- 4) حفظ الطلب مع وزن الطلب، ودون شحن إن كانت كل المنتجات لا تحتاجه
create or replace function public.place_order(payload jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare
  c jsonb := payload->'customer';
  ctry text := coalesce(nullif(trim(c->>'country'),''),'الكويت');
  kw boolean := ctry = 'الكويت';
  digits text := regexp_replace(coalesce(c->>'phone',''),'\D','','g');
  ph text;
  uid uuid := auth.uid();
  cid uuid; oid bigint; dlv boolean := (c->>'delivery') = 'توصيل';
  sid text := nullif(payload->>'ship','');
  sub numeric; fee numeric := 0; off numeric := 0; code text := nullif(upper(trim(coalesce(payload->>'code',''))),'');
  wt numeric := 0; needship boolean := true;
  nb timestamptz; r record; st int;
begin
  if kw then ph := right(digits, 8); else ph := left(digits, 15); end if;
  if (kw and length(ph) <> 8) or (not kw and length(ph) < 7) or coalesce(trim(c->>'name'),'') = '' then raise exception 'بيانات الزبون ناقصة'; end if;
  if jsonb_typeof(payload->'items') <> 'array' or jsonb_array_length(payload->'items') = 0 or jsonb_array_length(payload->'items') > 60 then
    raise exception 'السلة غير صالحة'; end if;
  select coalesce(sum(greatest(coalesce((i->>'unit')::numeric,0),0) * greatest(coalesce((i->>'qty')::int,1),1)),0)
    into sub from jsonb_array_elements(payload->'items') i;
  select coalesce(sum(coalesce(p.weight,0) * greatest(coalesce((i->>'qty')::int,1),1)),0), coalesce(bool_or(p.needs_shipping), true)
    into wt, needship from jsonb_array_elements(payload->'items') i join products p on p.id::text = i->>'id';
  if code is not null then
    off := public.discount_for(code, sub);
    if off is null or off < 0 then off := 0; code := null;
    else update discount_codes set used = used + 1 where discount_codes.code = place_order.code; end if;
  end if;
  if not needship then fee := 0;
  elsif sid is not null then
    fee := public.ship_fee(sid, ctry, greatest(sub - off, 0), wt);
    if fee is null then raise exception 'طريقة الشحن هذه غير متاحة لبلدك أو لمجموع طلبك'; end if;
  elsif dlv then
    select coalesce((value #>> '{}')::numeric, 1.5) into fee from store_settings where key = 'delivery_fee'; fee := coalesce(fee, 1.5);
  end if;
  begin nb := nullif(payload->>'need_by','')::timestamptz; exception when others then nb := null; end;

  for r in
    select p.id, p.name, p.stock, sum(greatest(coalesce((i->>'qty')::int,1),1))::int as q
    from jsonb_array_elements(payload->'items') i
    join products p on p.id::text = i->>'id'
    group by p.id, p.name, p.stock
  loop
    perform 1 from products where id = r.id for update;
    select stock into st from products where id = r.id;
    if st is not null and st < r.q then
      if st <= 0 then raise exception 'نفدت الكمية: %', r.name;
      else raise exception 'المتوفر من «%» % فقط', r.name, st; end if;
    end if;
    if st is not null then update products set stock = stock - r.q where id = r.id; end if;
  end loop;
  if nb is not null and nb < now() - interval '1 day' then nb := null; end if;

  if uid is not null then
    select id into cid from customers where user_id = uid;
  else
    select id into cid from customers where phone = ph and user_id is null;
  end if;
  if cid is null then
    insert into customers(user_id, name, phone, email, gov, area, block, street, avenue, house, source)
    values (uid, left(c->>'name',120), ph, nullif(left(c->>'email',160),''), case when kw then c->>'gov' else ctry end,
            left(case when kw then c->>'area' else c->>'city' end,80), left(c->>'block',20),
            left(c->>'street',80), left(c->>'avenue',40), left(c->>'house',40), case when uid is null then 'المتجر' else 'حساب' end)
    returning id into cid;
  else
    update customers set
      name = coalesce(nullif(left(c->>'name',120),''), name), phone = ph,
      email = coalesce(nullif(left(c->>'email',160),''), email),
      gov = case when kw then c->>'gov' else ctry end, area = left(case when kw then c->>'area' else c->>'city' end,80),
      block = left(c->>'block',20), street = left(c->>'street',80),
      avenue = left(c->>'avenue',40), house = left(c->>'house',40),
      updated_at = now()
    where id = cid;
  end if;
  insert into orders(customer_id, items, subtotal, delivery_fee, discount_code, discount, total, delivery, address, notes, need_by, country, ship_method, pay_method)
  values (cid, payload->'items', sub, fee, code, off, greatest(sub - off, 0) + fee, c->>'delivery',
          jsonb_build_object('gov',c->>'gov','area',c->>'area','block',c->>'block','street',c->>'street','avenue',c->>'avenue','house',c->>'house',
                             'country',ctry,'city',c->>'city','line',c->>'line','zip',c->>'zip'),
          left(payload->>'notes',1000), nb, ctry, left(payload->>'ship_name',120), left(payload->>'pay_name',120))
  returning id into oid;
  if uid is not null then delete from carts where user_id = uid; end if;
  return oid;
end $$;
revoke all on function public.place_order(jsonb) from public;
grant execute on function public.place_order(jsonb) to anon, authenticated;

-- 5) رسائل البريد الآلية (تعمل بعد وضع مفتاح Resend في الخزنة بملف maryam-reminders.sql، ولا تفعل شيئًا قبله)
create extension if not exists pg_net;
create or replace function public.order_mail() returns trigger
language plpgsql security definer set search_path = public as $$
declare k text; em text; nm text; owner text; subj text; body text; lines text;
begin
  begin select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_key'; exception when others then k := null; end;
  if k is null or k = 'RESEND_API_KEY' then return new; end if;
  select email, coalesce(split_part(name,' ',1),'') into em, nm from customers where id = new.customer_id;
  select coalesce(nullif(value #>> '{}',''),'maryamamaateeq@gmail.com') into owner from store_settings where key = 'site_email';
  owner := coalesce(owner, 'maryamamaateeq@gmail.com');
  select string_agg('<li>'||(i->>'name')||coalesce(' ('||nullif(i->>'option','')||')','')||' × '||coalesce(i->>'qty','1')||'</li>','') into lines from jsonb_array_elements(new.items) i;
  if tg_op = 'INSERT' then
    -- إلى الزبون: استلمنا طلبك
    if em is not null then
      perform net.http_post(url := 'https://api.resend.com/emails',
        headers := jsonb_build_object('Authorization','Bearer '||k,'Content-Type','application/json'),
        body := jsonb_build_object('from','متجر مريم المعاتيق <store@almaateeq.com>','to',jsonb_build_array(em),
          'subject','استلمنا طلبك رقم '||new.id,
          'html','<div dir="rtl" style="font-family:Tahoma,Arial;font-size:16px;line-height:1.8"><p>أهلًا '||coalesce(nullif(nm,''),'بك')||'،</p><p>وصل طلبك رقم <b>'||new.id||'</b> إلى مريم، وستتواصل معك لتأكيده.</p><ul>'||coalesce(lines,'')||'</ul><p>المجموع: <b>'||new.total||' د.ك</b>'||coalesce('<br>الشحن: '||new.ship_method,'')||coalesce('<br>الدفع: '||new.pay_method,'')||'</p><p style="color:#777;font-size:13px">صُنِع بحُبّ الحسين عليه السلام · صُنع في الكويت</p></div>'));
    end if;
    -- إلى مريم: طلب جديد
    perform net.http_post(url := 'https://api.resend.com/emails',
      headers := jsonb_build_object('Authorization','Bearer '||k,'Content-Type','application/json'),
      body := jsonb_build_object('from','متجر مريم المعاتيق <store@almaateeq.com>','to',jsonb_build_array(owner),
        'subject','طلب جديد رقم '||new.id||' · '||new.total||' د.ك',
        'html','<div dir="rtl" style="font-family:Tahoma,Arial;font-size:16px;line-height:1.8"><p>طلب جديد رقم <b>'||new.id||'</b>'||coalesce(' من '||nm,'')||'</p><ul>'||coalesce(lines,'')||'</ul><p>المجموع: <b>'||new.total||' د.ك</b>'||coalesce('<br>البلد: '||new.country,'')||'</p><p><a href="https://www.almaateeq.com/apps/maryam/admin.html">افتحي اللوحة</a></p></div>'));
  elsif new.status is distinct from old.status and em is not null and new.status <> 'جديد' then
    -- إلى الزبون: تغيّرت حالة طلبك
    perform net.http_post(url := 'https://api.resend.com/emails',
      headers := jsonb_build_object('Authorization','Bearer '||k,'Content-Type','application/json'),
      body := jsonb_build_object('from','متجر مريم المعاتيق <store@almaateeq.com>','to',jsonb_build_array(em),
        'subject','طلبك رقم '||new.id||': '||new.status,
        'html','<div dir="rtl" style="font-family:Tahoma,Arial;font-size:16px;line-height:1.8"><p>أهلًا '||coalesce(nullif(nm,''),'بك')||'،</p><p>حالة طلبك رقم <b>'||new.id||'</b> الآن: <b>'||new.status||'</b>.</p>'||coalesce('<p>رقم التتبع: <b dir="ltr">'||nullif(new.tracking,'')||'</b></p>','')||'<p style="color:#777;font-size:13px">متجر مريم المعاتيق · almaateeq.com/maryam</p></div>'));
  end if;
  return new;
exception when others then return new;   -- لا يتعطل حفظ الطلب أبدًا بسبب البريد
end $$;
drop trigger if exists order_mail_trg on public.orders;
create trigger order_mail_trg after insert or update of status on public.orders for each row execute function public.order_mail();
