-- متجر مريم المعاتيق: التوصيل الموحّد، أكواد الخصم، الطلب المستعجل، الشحن الدولي
-- يُشغَّل بعد maryam-setup.sql و maryam-reviews.sql و maryam-accounts.sql

-- 1) إعدادات تتحكم فيها مريم من اللوحة: سعر التوصيل ونص الشحن الدولي
insert into public.store_settings(key, value) values
  ('delivery_fee', '1.5'),
  ('shipping_info', to_jsonb('نشحن منتجاتنا إلى دول الخليج والعالم.
• تُحسب تكلفة الشحن حسب البلد ووزن الطلب.
• مدة الوصول عادةً من 5 إلى 10 أيام عمل.
• للطلب الدولي راسلنا على واتساب مع اسم البلد والمدينة، ونرسل لك التكلفة قبل التأكيد.'::text))
on conflict do nothing;

-- 2) حقول جديدة في الطلب
alter table public.orders add column if not exists subtotal numeric(10,3);
alter table public.orders add column if not exists delivery_fee numeric(10,3) not null default 0;
alter table public.orders add column if not exists discount_code text;
alter table public.orders add column if not exists discount numeric(10,3) not null default 0;
alter table public.orders add column if not exists need_by timestamptz;   -- الطلب المستعجل: تحتاجه قبل هذا الوقت

-- 3) أكواد الخصم (لا يقرؤها الزوار، تُفحص بدالة فقط)
create table if not exists public.discount_codes (
  code text primary key check (code = upper(code) and length(code) between 2 and 30),
  kind text not null default 'percent' check (kind in ('percent','amount')),  -- نسبة أو مبلغ ثابت
  value numeric(10,3) not null check (value > 0),
  min_total numeric(10,3) not null default 0,
  max_uses int,
  used int not null default 0,
  expires date,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.discount_codes enable row level security;
drop policy if exists "codes admin" on public.discount_codes;
create policy "codes admin" on public.discount_codes for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- حساب الخصم لكود ومجموع (يُستعمل في الصفحة وفي حفظ الطلب)
create or replace function public.discount_for(p_code text, p_subtotal numeric) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare d discount_codes;
begin
  select * into d from discount_codes where code = upper(trim(coalesce(p_code,'')));
  if not found or not d.active then return null; end if;
  if d.expires is not null and d.expires < (now() at time zone 'Asia/Kuwait')::date then return null; end if;
  if d.max_uses is not null and d.used >= d.max_uses then return null; end if;
  if p_subtotal < d.min_total then return -d.min_total; end if;   -- سالب = لم يبلغ الحد الأدنى
  return round(least(p_subtotal, case when d.kind = 'percent' then p_subtotal * least(d.value,100) / 100 else d.value end), 3);
end $$;
revoke all on function public.discount_for(text, numeric) from public;

create or replace function public.check_discount(p_code text, p_subtotal numeric) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare off numeric := public.discount_for(p_code, coalesce(p_subtotal,0));
begin
  if off is null then return jsonb_build_object('ok', false, 'msg', 'الكود غير صالح أو انتهت صلاحيته'); end if;
  if off < 0 then return jsonb_build_object('ok', false, 'msg', 'هذا الكود لطلب مجموعه ' || (-off)::text || ' د.ك فأكثر'); end if;
  return jsonb_build_object('ok', true, 'off', off);
end $$;
revoke all on function public.check_discount(text, numeric) from public;
grant execute on function public.check_discount(text, numeric) to anon, authenticated;

-- 4) حفظ الطلب: المجموع يُحسب هنا مع التوصيل والخصم
create or replace function public.place_order(payload jsonb) returns bigint
language plpgsql security definer set search_path = public as $$
declare
  c jsonb := payload->'customer';
  ph text := right(regexp_replace(coalesce(c->>'phone',''),'\D','','g'), 8);
  uid uuid := auth.uid();
  cid uuid; oid bigint; dlv boolean := (c->>'delivery') = 'توصيل';
  sub numeric; fee numeric := 0; off numeric := 0; code text := nullif(upper(trim(coalesce(payload->>'code',''))),'');
  nb timestamptz; r record; st int;
begin
  if length(ph) <> 8 or coalesce(trim(c->>'name'),'') = '' then raise exception 'بيانات الزبون ناقصة'; end if;
  if jsonb_typeof(payload->'items') <> 'array' or jsonb_array_length(payload->'items') = 0 or jsonb_array_length(payload->'items') > 60 then
    raise exception 'السلة غير صالحة'; end if;
  select coalesce(sum(greatest(coalesce((i->>'unit')::numeric,0),0) * greatest(coalesce((i->>'qty')::int,1),1)),0)
    into sub from jsonb_array_elements(payload->'items') i;
  if dlv then select coalesce((value #>> '{}')::numeric, 1.5) into fee from store_settings where key = 'delivery_fee'; fee := coalesce(fee, 1.5); end if;
  if code is not null then
    off := public.discount_for(code, sub);
    if off is null or off < 0 then off := 0; code := null;
    else update discount_codes set used = used + 1 where discount_codes.code = upper(trim(payload->>'code')); end if;
  end if;
  begin nb := nullif(payload->>'need_by','')::timestamptz; exception when others then nb := null; end;

  -- الكمية المتوفرة: تُخصم عند الطلب، ويُرفض الطلب إن نفدت (مع قفل الصف حتى لا يشتري اثنان آخر قطعة معًا)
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
  insert into orders(customer_id, items, subtotal, delivery_fee, discount_code, discount, total, delivery, address, notes, need_by)
  values (cid, payload->'items', sub, fee, code, off, greatest(sub - off, 0) + fee, c->>'delivery',
          jsonb_build_object('gov',c->>'gov','area',c->>'area','block',c->>'block','street',c->>'street','avenue',c->>'avenue','house',c->>'house'),
          left(payload->>'notes',1000), nb)
  returning id into oid;
  if uid is not null then delete from carts where user_id = uid; end if;
  return oid;
end $$;
revoke all on function public.place_order(jsonb) from public;
grant execute on function public.place_order(jsonb) to anon, authenticated;

-- 5) إلغاء الطلب يعيد الكمية إلى المخزون، وإرجاعه من «ملغي» يخصمها من جديد
create or replace function public.order_stock_back() returns trigger
language plpgsql security definer set search_path = public as $$
declare sg int;
begin
  if old.status is distinct from new.status and (old.status = 'ملغي' or new.status = 'ملغي') then
    sg := case when new.status = 'ملغي' then 1 else -1 end;
    update products p set stock = greatest(p.stock + sg * x.q, 0)
    from (select i->>'id' as pid, sum(greatest(coalesce((i->>'qty')::int,1),1))::int as q
          from jsonb_array_elements(new.items) i group by 1) x
    where p.id::text = x.pid and p.stock is not null;
  end if;
  return new;
end $$;
drop trigger if exists orders_stock_back on public.orders;
create trigger orders_stock_back after update of status on public.orders
  for each row execute function public.order_stock_back();
