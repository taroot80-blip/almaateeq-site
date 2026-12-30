-- Glow Fitness: إكمال الدفع بالبطاقة: الاشتراك، والسلة، ورابط الدفع، والاسترجاع. يُشغَّل بعد glow-stock.sql وglow-pre.sql، وإعادة تشغيله لا تضر
-- المبلغ من القاعدة وحدها، وعلامة «مدفوع» من جواب بوابة ميسر للخادم وحده، لا من متصفح الدافعة. ولا يصل إلى هنا رقم بطاقة ولا جزء منه

-- ===== الجداول =====
alter table pay_orders add column if not exists kind text not null default 'plan';
alter table pay_orders add column if not exists request_id bigint references requests(id) on delete set null;
alter table pay_orders add column if not exists shop_id bigint references shop_orders(id) on delete set null;
alter table pay_orders add column if not exists msg text;
alter table pay_orders alter column package_id drop not null;
do $$ begin alter table pay_orders add constraint pay_orders_kind check (kind in ('plan','shop','request')); exception when duplicate_object then null; end $$;
create index if not exists pay_orders_shop on pay_orders(shop_id) where shop_id is not null;
create index if not exists pay_orders_req on pay_orders(request_id) where request_id is not null;

alter table shop_orders add column if not exists pay text not null default 'gym';
alter table shop_orders add column if not exists paid_at timestamptz;
alter table shop_orders add column if not exists paid_mode text;
alter table shop_orders add column if not exists refunded_at timestamptz;
do $$ begin alter table shop_orders add constraint shop_orders_pay check (pay in ('gym','card')); exception when duplicate_object then null; end $$;
alter table requests add column if not exists refunded_at timestamptz;

-- كل خبر وصل من البوابة عن كل عملية، بترتيبه. لا يُعدَّل ولا يُحذف من اللوحة
create table if not exists pay_events (id bigint generated always as identity primary key, order_id bigint not null references pay_orders(id) on delete cascade,
  pay_id text not null, st text not null, amount numeric(10,2) not null, back numeric(10,2) not null default 0, src text, msg text, at timestamptz not null default now(), unique (pay_id, st, back));
-- المال الذي يجب ردّه، والذي رُدّ. الرد نفسه من لوحة ميسر، ويُسجَّل هنا وحده حين تخبرنا البوابة
create table if not exists pay_refunds (pay_id text primary key, order_id bigint not null references pay_orders(id) on delete cascade,
  why text not null check (why in ('amount','dup','stock','closed','cancel','manual')), amount numeric(10,2) not null, back numeric(10,2) not null default 0, back_at timestamptz, created_at timestamptz not null default now());
alter table pay_events enable row level security; alter table pay_refunds enable row level security;
revoke all on pay_events, pay_refunds from anon, authenticated;

-- السعر المدفوع يبقى كما دُفع ولو انتهى العرض بعده. ولا تكتب paid_at إلا دالة الخادم: سياسة الطلبات تمنعها عن الجميع
do $$ declare d text := pg_get_functiondef('request_price_guard()'::regprocedure); begin
  if d !~ 'new\.paid_at' then execute regexp_replace(d, '\mbegin\M', E'begin\n  if new.paid_at is not null then return new; end if;'); end if; end $$;

-- ===== المتجر =====
-- طلب البطاقة الذي لم يُدفع يُحجز نصف ساعة. والمدفوع لا ينتهي حتى يُستلم أو يُلغى
create or replace function shop_late(o shop_orders) returns boolean language sql stable set search_path = public as
$$ select o.status = 'new' and o.paid_at is null and o.created_at < now() - case when o.pay = 'card' then interval '30 minutes' else interval '3 days' end $$;
create or replace function shop_sweep() returns void language plpgsql security definer set search_path = public as $$
declare o shop_orders; begin
  for o in select * from shop_orders s where status = 'new' and shop_late(s) order by id for update skip locked loop
    update shop_orders set status = 'expired', closed_at = now() where id = o.id; perform shop_back(o); end loop; end $$;
-- أسطر تُبدَّل في دوال المتجر، ويبقى ما عداها كما هو. وإن لم يوجد السطر توقف الملف كله، حتى لا يُنشر نصفه
do $$ declare d text; r record; begin
  for r in select * from (values
    ('shop_public()', 'shop_late', $a$from shop_orders where status = 'new' and created_at < now() - interval '3 days'$a$, $a$from shop_orders s where shop_late(s)$a$),
    ('shop_buy(jsonb,text,text,text,text)', 'paid_at', $a$where status = 'new' and kind = 'buy' and$a$, $a$where status = 'new' and paid_at is null and kind = 'buy' and$a$),
    ('shop_drop(text,text,bigint)', 'paid_at', $a$and status = 'new' returning$a$, $a$and status = 'new' and paid_at is null returning$a$),
    ('shop_mine(text)', 'paid_at', $a$'status', o.status, 'at', o.created_at)$a$, $a$'status', o.status, 'at', o.created_at, 'pay', o.pay, 'paid', o.paid_at is not null, 'back', o.refunded_at is not null, 't', (select x.token from pay_orders x where x.shop_id = o.id order by x.id desc limit 1))$a$)
  ) v(f, mark, a, b) loop
    d := pg_get_functiondef(r.f::regprocedure); continue when position(r.mark in d) > 0;
    if position(r.a in d) = 0 then raise exception 'changed since: %', r.f; end if;
    execute replace(d, r.a, r.b); end loop; end $$;

-- ===== بدء الدفع =====
-- الدفع يعمل للجميع بالمفتاح الحقيقي، وللمديرة وحدها بمفتاح التجربة
create or replace function pay_open() returns text language sql stable security definer set search_path = public as
$$ select case when pay_mode() = 'live' or (pay_mode() = 'test' and is_owner()) then pay_mode() end $$;

-- الشراء بالبطاقة: يُحجز الطلب أولًا بالكمية والسعر من القاعدة، ثم تُفتح صفحة الدفع برابط سري
create or replace function pay_shop(p_items jsonb, p_name text, p_phone text default null, p_email text default null, tk text default null) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare m text := pay_open(); r jsonb; o shop_orders; t text; begin
  if m is null then return jsonb_build_object('err', 'off'); end if;
  r := shop_buy(p_items, p_name, p_phone, p_email, tk);
  if r ? 'err' or r ? 'demo' then return r; end if;
  update shop_orders set pay = 'card' where id = (r->>'no')::bigint returning * into o;
  insert into pay_orders(mode, kind, shop_id, package_name, price, name, phone, email) values (m, 'shop', o.id, 'مشتريات من متجر النادي', o.total, o.name, o.phone, o.email) returning token into t;
  return r || jsonb_build_object('t', t); end $$;

-- من رابط الدفع الذي أرسلته الإدارة إلى نموذج البطاقة، بمبلغ الطلب نفسه. والرابط الواحد عملية واحدة
create or replace function pay_ask(tk text) returns text language plpgsql security definer set search_path = public, extensions as $$
declare m text := pay_open(); r requests; t text; begin
  if m is null then return null; end if;
  select q.* into r from pay_links l join requests q on q.id = l.request_id where l.token = tk and l.until > now() and q.status = 'new' and q.paid_at is null and q.price > 0 for update of q; if not found then return null; end if;
  select token into t from pay_orders where request_id = r.id and kind = 'request' and mode = m and price = r.price and status <> 'paid' order by id desc limit 1;
  if t is null then insert into pay_orders(mode, kind, request_id, package_id, package_name, price, name, phone, email, start_date) values (m, 'request', r.id, r.package_id, r.package_name, r.price, r.name, r.phone, r.email, r.start_date) returning token into t; end if;
  return t; end $$;
create or replace function pay_page(tk text) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('no', r.id, 'name', split_part(r.name, ' ', 1), 'pkg', r.package_name, 'amount', r.price, 'until', l.until, 'claimed', l.claimed_at is not null,
    'st', case when r.paid_at is not null then 'paid' when r.status <> 'new' or l.until < now() then 'end' else 'open' end,
    'card', r.paid_at is null and r.status = 'new' and l.until > now() and pay_open() is not null,
    'bank', case when r.paid_at is null and r.status = 'new' and l.until > now() then (select data from pay_ways where k = 'bank' and on_) end,
    'tamara', case when r.paid_at is null and r.status = 'new' and l.until > now() then l.tamara end, 'tabby', case when r.paid_at is null and r.status = 'new' and l.until > now() then l.tabby end)
  from pay_links l join requests r on r.id = l.request_id where l.token = tk $$;

-- من معها الرابط السري ترى طلبها وحده. can: هل يُفتح نموذج البطاقة الآن. st: form | paid | end | gym
create or replace function pay_info(t text) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('no', coalesce(o.shop_id, o.id), 'kind', o.kind, 'plan', o.package_name, 'price', o.price, 'name', o.name, 'status', o.status, 'mode', o.mode, 'paid', o.paid_at, 'src', o.source, 'msg', o.msg,
    'ref', o.pay_id, 'back', coalesce((select back from pay_refunds x where x.pay_id = o.pay_id), 0),
    'due', exists (select 1 from pay_refunds x where x.pay_id = o.pay_id and x.why <> 'manual' and x.back < x.amount),
    'twice', exists (select 1 from pay_refunds x where x.order_id = o.id and x.why = 'dup' and x.pay_id is distinct from o.pay_id and x.back < x.amount),
    'items', (select jsonb_agg(jsonb_build_object('name', i->>'name', 'name_en', i->>'name_en', 'qty', i->'qty', 'price', i->'price')) from jsonb_array_elements(s.items) i),
    'till', case o.kind when 'shop' then s.created_at + interval '30 minutes' when 'plan' then o.created_at + interval '2 hours' end, 'st', z.st,
    'key', case when z.st = 'form' and pay_mode() = o.mode then (select v from staff_settings where k = 'pay_key') end)
  from pay_orders o left join shop_orders s on s.id = o.shop_id left join requests r on r.id = o.request_id
  cross join lateral (select case when o.status = 'paid' then 'paid'
    when o.kind = 'shop' then case when s.id is null or s.status <> 'new' or shop_late(s) then 'end' when s.pay = 'gym' then 'gym' else 'form' end
    when o.kind = 'request' then case when r.id is null or r.status <> 'new' or r.paid_at is not null then 'end' when exists (select 1 from pay_links l where l.request_id = r.id and l.until > now()) then 'form' else 'end' end
    when o.created_at < now() - interval '2 hours' then 'end' else 'form' end st) z
  where o.token = t and length(t) = 36 $$;

-- لم تنجح البطاقة: تبقي مشترياتها وتدفع في النادي، أو تلغيها فترجع الكمية. ولا يُلغى المدفوع من هنا
create or replace function pay_swap(t text, act text) returns boolean language plpgsql security definer set search_path = public as $$
declare o shop_orders; begin
  select s.* into o from pay_orders p join shop_orders s on s.id = p.shop_id where p.token = t and length(t) = 36 and s.status = 'new' and s.paid_at is null and s.pay = 'card' and not shop_late(s) for update of s; if not found then return false; end if;
  if act = 'gym' then update shop_orders set pay = 'gym' where id = o.id; return true; end if;
  if act <> 'drop' then return false; end if;
  update shop_orders set status = 'cancelled', closed_at = now(), closed_by = 'buyer' where id = o.id; perform shop_back(o); return true; end $$;

-- ===== جواب البوابة =====
create or replace function pay_mail(o pay_orders) returns void language plpgsql security definer set search_path = public, extensions as $$
declare k text; a text := trim(to_char(o.price, 'FM999,990.##'), '.'); u text := 'https://glowfitness.app/pay.html?o=' || o.token; w text; begin
  if o.email is null then return; end if;
  if (select count(*) from pay_orders where paid_at > now() - interval '1 day') > 80 then return; end if;   -- حد البريد المجاني لليوم الواحد
  select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'resend_key'; if coalesce(k, '') = '' then return; end if;
  w := case when o.kind = 'shop' then 'مشترياتكِ محفوظة لكِ في النادي. استلميها من الاستقبال برقم الطلب ' || o.shop_id || '.' else 'تراجع الإدارة طلبكِ، ثم تفعّل اشتراككِ وتخبركِ بموعد البدء.' end;
  perform net.http_post(url := 'https://api.resend.com/emails', headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object('from', 'Glow Fitness <glow@glowfitness.app>', 'reply_to', public.glow_reply(), 'to', jsonb_build_array(o.email), 'subject', case when o.mode = 'test' then 'تجربة: ' else '' end || 'وصل دفعكِ: ' || a || ' ر.س | Glow Fitness',
      'html', glow_card('وصل دفعكِ يا ' || split_part(o.name, ' ', 1), case when o.mode = 'test' then '<p style="margin:0 0 10px;text-align:center;font-weight:bold;color:#8A4B00">هذه تجربة، ولم يُخصم أي مبلغ.</p>' else '' end
        || '<p style="margin:0;font-size:15px;line-height:1.9;color:#6B5236;text-align:center">' || h(o.package_name) || '</p><p style="margin:14px 0;padding:16px;background:#F6EFDC;border:1px solid #D9C48F;border-radius:12px;font-size:26px;font-weight:bold;text-align:center">' || a || ' ر.س<br><span style="font-size:13px;font-weight:normal;color:#6B5236">شامل الضريبة</span></p>'
        || '<p style="margin:0;font-size:15px;line-height:1.9;text-align:center">' || w || '</p><p style="margin:20px 0 0"><a href="' || u || '" style="display:block;text-align:center;background:#1F4A3A;color:#ffffff;text-decoration:none;font-weight:bold;font-size:17px;padding:14px 28px;border-radius:12px">افتحي إيصال الدفع</a></p>'),
      'text', 'وصل دفعكِ يا ' || split_part(o.name, ' ', 1) || E'\n' || o.package_name || E'\nالمبلغ: ' || a || E' ر.س شامل الضريبة\n' || w || E'\n\nإيصال الدفع: ' || u));
exception when others then null; end $$;

create or replace function pay_owe(o pay_orders, pid text, why text, amt numeric) returns void language sql security definer set search_path = public as
$$ insert into pay_refunds(pay_id, order_id, why, amount) values (pid, o.id, why, amt) on conflict (pay_id) do nothing $$;

-- يستدعيها الخادم وحده، بعد أن يسأل البوابة عن العملية نفسها. تُنادى مرات للعملية الواحدة، فلا تُسجَّل إلا مرة
-- p: id, status, amount (هللات), refunded (هللات), currency, src, msg, live. الجواب: paid | failed | pending | review | refunded | none
create or replace function pay_sync(t text, p jsonb) returns text language plpgsql security definer set search_path = public as $$
declare o pay_orders; r requests; s shop_orders; x pay_refunds; i jsonb; pid text := p->>'id'; st text := p->>'status'; amt numeric := coalesce((p->>'amount')::numeric, 0) / 100; back numeric := coalesce((p->>'refunded')::numeric, 0) / 100;
  src text := left(lower(coalesce(p->>'src', 'card')), 20); m text := left(p->>'msg', 160); okk boolean := true;
begin
  select * into o from pay_orders where token = t for update; if not found or pid is null or st is null then return 'none'; end if;
  if st = 'voided' then back := amt; end if;
  if st = 'refunded' and back = 0 then back := amt; end if;
  if st in ('initiated', 'authorized', 'verified') then return case when o.status = 'paid' then 'paid' else 'pending' end; end if;
  insert into pay_events(order_id, pay_id, st, amount, back, src, msg) values (o.id, pid, st, amt, back, src, m) on conflict do nothing;

  -- مال رجع إليها، كله أو بعضه
  if back > 0 then
    insert into pay_refunds(pay_id, order_id, why, amount, back, back_at) values (pid, o.id, 'manual', amt, back, now())
      on conflict (pay_id) do update set back = greatest(pay_refunds.back, excluded.back), back_at = case when excluded.back > pay_refunds.back then now() else pay_refunds.back_at end returning * into x;
    if x.back >= amt then
      if o.pay_id = pid then
        update requests set refunded_at = coalesce(refunded_at, now()) where id = o.request_id;
        select * into s from shop_orders where id = o.shop_id for update;
        if s.id is not null then
          update shop_orders set refunded_at = coalesce(refunded_at, now()) where id = s.id;
          -- لم تُستلم بعد: يُلغى الطلب وترجع الكمية إلى البيع
          if s.status = 'new' then update shop_orders set status = 'cancelled', closed_at = now(), closed_by = 'refund' where id = s.id; perform shop_back(s); end if;
        end if;
      end if;
      return 'refunded';
    end if;
    if o.pay_id = pid then return 'paid'; end if;
  end if;

  if o.pay_id = pid then return 'paid'; end if;                       -- وصل خبرها من قبل
  if exists (select 1 from pay_refunds z where z.pay_id = pid) then return case when o.status = 'paid' then 'paid' else 'review' end; end if;
  if st not in ('paid', 'captured') then
    if o.status = 'paid' then return 'paid'; end if;
    update pay_orders set status = 'failed', msg = m where id = o.id; return 'failed'; end if;

  -- مال وصل فعلًا، ولا يطابق الطلب: لا يُعدّ مدفوعًا، ويظهر للمديرة لترده
  if p->>'currency' is distinct from 'SAR' or amt <> o.price or (p ? 'live' and (p->>'live')::boolean is distinct from (o.mode = 'live')) then perform pay_owe(o, pid, 'amount', amt); return 'review'; end if;
  if o.status = 'paid' then perform pay_owe(o, pid, 'dup', amt); return 'paid'; end if;   -- دُفع الطلب نفسه مرتين

  update pay_orders set status = 'paid', pay_id = pid, source = src, paid_at = now(), msg = null where id = o.id returning * into o;
  if o.kind = 'plan' then
    insert into requests(package_id, package_name, price, name, phone, email, start_date, pay, note, paid_at, paid_mode)
      values (o.package_id, o.package_name, o.price, o.name, o.phone, o.email, o.start_date, case when src = 'mada' then 'مدى' else 'بطاقة ائتمان' end, case when o.mode = 'test' then 'تجربة دفع، وليست اشتراكًا' end, now(), o.mode) returning id into r.id;
    update pay_orders set request_id = r.id where id = o.id;
  elsif o.kind = 'request' then
    select * into r from requests where id = o.request_id for update;
    if r.id is null or r.status = 'rejected' then perform pay_owe(o, pid, 'closed', amt);
    elsif r.paid_at is not null then perform pay_owe(o, pid, 'dup', amt);
    else update requests set paid_at = now(), paid_mode = o.mode, pay = case when src = 'mada' then 'مدى' else 'بطاقة ائتمان' end where id = r.id; end if;
  else
    select * into s from shop_orders where id = o.shop_id for update;
    if s.id is null or s.status in ('cancelled', 'done') then perform pay_owe(o, pid, 'closed', amt);
    elsif s.status = 'expired' then
      -- وصل الدفع بعد انتهاء الحجز: تُؤخذ الكمية من جديد إن بقيت، وإلا يُرد المبلغ
      for i in select value from jsonb_array_elements(s.items) order by (value->>'id')::bigint loop
        if not exists (select 1 from shop_products z where z.id = (i->>'id')::bigint and (coalesce((i->>'open')::boolean, false) or z.stock >= (i->>'qty')::int) for update) then okk := false; end if; end loop;
      if okk then
        update shop_products z set stock = z.stock - (j->>'qty')::int from jsonb_array_elements(s.items) j where z.id = (j->>'id')::bigint and not coalesce((j->>'open')::boolean, false);
        update shop_orders set status = 'new', closed_at = null, closed_by = null, pay = 'card', paid_at = now(), paid_mode = o.mode where id = s.id;
      else update shop_orders set paid_at = now(), paid_mode = o.mode, pay = 'card' where id = s.id; perform pay_owe(o, pid, 'stock', amt); end if;
    else update shop_orders set pay = 'card', paid_at = now(), paid_mode = o.mode where id = s.id; end if;
  end if;
  if not exists (select 1 from pay_refunds z where z.pay_id = pid) then perform pay_mail(o); end if;
  return 'paid'; end $$;

-- الدالة السابقة تبقى باسمها حتى تُنشر دالة الخادم الجديدة، وتمر من الباب نفسه
create or replace function pay_finish(t text, pid text, ok boolean, src text) returns text language sql security definer set search_path = public as
$$ select pay_sync(t, jsonb_build_object('id', pid, 'status', case when ok then 'paid' else 'failed' end, 'amount', (select price * 100 from pay_orders where token = t), 'currency', 'SAR', 'src', src)) $$;

-- الإدارة ألغت طلبًا مدفوعًا أو رفضته: يصير مبلغه مستحق الرد، حتى لا يُنسى
create or replace function pay_undo() returns trigger language plpgsql security definer set search_path = public as $$
declare o pay_orders; begin
  if new.paid_at is null or new.refunded_at is not null or old.status = new.status then return new; end if;
  if tg_table_name = 'shop_orders' then select * into o from pay_orders where shop_id = new.id and status = 'paid' order by id desc limit 1;
  else select * into o from pay_orders where request_id = new.id and status = 'paid' order by id desc limit 1; end if;
  if o.id is not null then perform pay_owe(o, o.pay_id, 'cancel', o.price); end if; return new; end $$;
drop trigger if exists pay_undo on shop_orders; create trigger pay_undo after update of status on shop_orders for each row when (new.status = 'cancelled') execute function pay_undo();
drop trigger if exists pay_undo on requests;    create trigger pay_undo after update of status on requests    for each row when (new.status = 'rejected') execute function pay_undo();

-- ===== لوحة الإدارة =====
alter table staff_settings drop constraint if exists staff_settings_k_check;
alter table staff_settings add constraint staff_settings_k_check check (k in ('wa_group', 'pay_key', 'pay_hook'));
create or replace function pay_list() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  return jsonb_build_object('mode', pay_mode(),
    'hook', (select v from staff_settings where k = 'pay_hook' and updated_at > now() - interval '30 minutes'),
    'heard', (select max(at) from pay_events),
    'due', coalesce((select jsonb_agg(jsonb_build_object('pid', x.pay_id, 'why', x.why, 'amount', x.amount - x.back, 'name', o.name, 'phone', o.phone, 'what', o.package_name, 'no', coalesce(o.shop_id, o.id), 'kind', o.kind, 'mode', o.mode, 't', o.token, 'at', x.created_at) order by x.created_at) from pay_refunds x join pay_orders o on o.id = x.order_id where x.why <> 'manual' and x.back < x.amount), '[]'),
    'rows', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'no', coalesce(o.shop_id, o.id), 'kind', o.kind, 'mode', o.mode, 'what', o.package_name, 'price', o.price, 'name', o.name, 'status', o.status, 'msg', o.msg, 'pid', o.pay_id, 't', o.token, 'at', o.created_at, 'paid', o.paid_at, 'src', o.source, 'back', coalesce((select x.back from pay_refunds x where x.pay_id = o.pay_id), 0)) order by o.id desc) from (select * from pay_orders order by id desc limit 20) o), '[]')); end $$;
-- رقم التحقق الذي ترسله ميسر إلى الخادم عند إضافة رابط الإشعارات، لتنسخه المديرة إلى لوحة ميسر
create or replace function pay_hook(code text) returns void language sql security definer set search_path = public as
$$ insert into staff_settings(k, v) select 'pay_hook', code where code ~ '^[0-9]{4,8}$' on conflict (k) do update set v = excluded.v, updated_at = now() $$;

do $$ declare f text; begin
  for f in select oid::regprocedure::text from pg_proc where pronamespace = 'public'::regnamespace and proname in ('shop_late','shop_sweep','pay_open','pay_shop','pay_ask','pay_page','pay_info','pay_swap','pay_mail','pay_owe','pay_sync','pay_finish','pay_undo','pay_list','pay_hook') loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  for f in select oid::regprocedure::text from pg_proc where pronamespace = 'public'::regnamespace and proname in ('pay_shop','pay_ask','pay_page','pay_info','pay_swap') loop execute 'grant execute on function ' || f || ' to anon, authenticated'; end loop;
  grant execute on function pay_list() to authenticated;
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    revoke all on function pay_mail(pay_orders), pay_owe(pay_orders, text, text, numeric) from service_role;
    grant execute on function pay_sync(text, jsonb), pay_finish(text, text, boolean, text), pay_hook(text) to service_role; end if; end $$;
notify pgrst, 'reload schema';
