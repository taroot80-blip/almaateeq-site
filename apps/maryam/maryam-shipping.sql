-- متجر مريم المعاتيق: طرق الدفع وطرق التوصيل والشحن (كما في لوحة Ecwid)، ورقم التتبع
-- يُشغَّل بعد maryam-checkout.sql و maryam-visitors.sql

-- 1) طرق الشحن والدفع: تتحكم فيها مريم من تبويب «الدفع والشحن» في اللوحة
insert into public.store_settings(key, value) values
('ship_methods', '[
 {"id":"kw","name":"توصيل داخل الكويت","on":true,"zone":"kw","countries":[],"type":"flat","flat":1.5,"rows":[],"min":0,"desc":"","eta":""},
 {"id":"gcc","name":"الشحن إلى دول الخليج","on":true,"zone":"countries","countries":["السعودية","الإمارات","البحرين","قطر","عُمان"],"type":"table","flat":0,"rows":[{"from":0,"rate":6.5},{"from":21,"rate":0}],"min":0,"desc":"للشحن خارج دولة الكويت","eta":"3 – 5 أيام"},
 {"id":"arab","name":"الشحن إلى الأردن ولبنان ومصر","on":true,"zone":"countries","countries":["الأردن","لبنان","مصر"],"type":"table","flat":0,"rows":[{"from":0,"rate":6.75},{"from":30,"rate":0}],"min":0,"desc":"للشحن خارج دولة الكويت","eta":""},
 {"id":"world","name":"الشحن الدولي","on":true,"zone":"world","countries":[],"type":"table","flat":0,"rows":[{"from":0,"rate":12}],"min":0,"desc":"لبقية دول العالم","eta":""}
]'::jsonb),
('pay_methods', '[
 {"id":"link","name":"رابط دفع أونلاين (كي نت أو بطاقة)","on":true,"kw":false,"info":"بعد أن تؤكد مريم طلبك يصلك رابط الدفع الإلكتروني على واتساب، ويبدأ تجهيز طلبك بعد الدفع."},
 {"id":"cash","name":"الدفع نقدًا عند الاستلام","on":true,"kw":true,"info":"تدفع المبلغ للمندوب عند وصول طلبك."},
 {"id":"paypal","name":"PayPal","on":false,"kw":false,"info":"يصلك رابط الدفع عبر PayPal بعد تأكيد الطلب."}
]'::jsonb)
on conflict do nothing;

-- 2) حقول جديدة في الطلب
alter table public.orders add column if not exists country text;
alter table public.orders add column if not exists ship_method text;
alter table public.orders add column if not exists pay_method text;
alter table public.orders add column if not exists tracking text;

-- 3) سعر الشحن لطريقة وبلد ومجموع (بعد الخصم). يعيد null إن لم تكن الطريقة متاحة
create or replace function public.ship_fee(p_id text, p_country text, p_base numeric) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare ms jsonb; m jsonb; fee numeric := null; kw boolean := coalesce(nullif(trim(p_country),''),'الكويت') = 'الكويت';
begin
  select value into ms from store_settings where key = 'ship_methods';
  if ms is null or jsonb_typeof(ms) <> 'array' then return null; end if;
  select e into m from jsonb_array_elements(ms) e where e->>'id' = p_id limit 1;
  if m is null or coalesce((m->>'on')::boolean, false) = false then return null; end if;
  if m->>'zone' = 'kw' and not kw then return null; end if;
  if m->>'zone' = 'world' and kw then return null; end if;
  if m->>'zone' = 'countries' and not exists (select 1 from jsonb_array_elements_text(coalesce(m->'countries','[]'::jsonb)) x where x = p_country) then return null; end if;
  if p_base < coalesce((m->>'min')::numeric, 0) then return null; end if;
  if m->>'type' = 'table' then
    -- الصف الأخير الذي بلغه المجموع (الصفوف مرتبة تصاعديًا بقيمة «من»)
    select coalesce((x->>'rate')::numeric,0) into fee from jsonb_array_elements(coalesce(m->'rows','[]'::jsonb)) x
      where p_base >= coalesce((x->>'from')::numeric,0) order by (x->>'from')::numeric desc limit 1;
    return coalesce(fee, 0);
  end if;
  return coalesce((m->>'flat')::numeric, 0);
end $$;
revoke all on function public.ship_fee(text, text, numeric) from public;
grant execute on function public.ship_fee(text, text, numeric) to anon, authenticated;

-- 4) حفظ الطلب: البلد وطريقة الشحن وطريقة الدفع، والشحن يُحسب بعد الخصم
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
  nb timestamptz; r record; st int;
begin
  if kw then ph := right(digits, 8); else ph := left(digits, 15); end if;
  if (kw and length(ph) <> 8) or (not kw and length(ph) < 7) or coalesce(trim(c->>'name'),'') = '' then raise exception 'بيانات الزبون ناقصة'; end if;
  if jsonb_typeof(payload->'items') <> 'array' or jsonb_array_length(payload->'items') = 0 or jsonb_array_length(payload->'items') > 60 then
    raise exception 'السلة غير صالحة'; end if;
  select coalesce(sum(greatest(coalesce((i->>'unit')::numeric,0),0) * greatest(coalesce((i->>'qty')::int,1),1)),0)
    into sub from jsonb_array_elements(payload->'items') i;
  if code is not null then
    off := public.discount_for(code, sub);
    if off is null or off < 0 then off := 0; code := null;
    else update discount_codes set used = used + 1 where discount_codes.code = upper(trim(payload->>'code')); end if;
  end if;
  if sid is not null then
    fee := public.ship_fee(sid, ctry, greatest(sub - off, 0));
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
