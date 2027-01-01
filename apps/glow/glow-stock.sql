-- Glow Fitness: حالة كل سلعة في المبيعات. يُشغَّل بعد glow-perms.sql، وإعادة تشغيله لا تضر
-- auto: العدد الباقي، ينقص مع كل شراء حتى ينفد · available: متوفر بلا عدد · soon: قريبًا يتوفر · out: نفد
alter table shop_products add column if not exists state text not null default 'auto';
do $$ begin alter table shop_products add constraint shop_products_state check (state in ('auto','available','soon','out')); exception when duplicate_object then null; end $$;

-- ما يمكن بيعه الآن من السلعة، بحسب حالتها
create or replace function shop_left(p shop_products) returns int language sql immutable set search_path = public as
$$ select case p.state when 'auto' then p.stock when 'available' then 99 else 0 end $$;

create or replace function shop_fill(pid bigint) returns int language plpgsql security definer set search_path = public, extensions as $$
declare p shop_products; r shop_pre; m members; q int; oid bigint; n int := 0; k text;
begin
  select * into p from shop_products where id = pid for update; if not found or p.state in ('soon','out') then return 0; end if;
  for r in select * from shop_pre where product_id = pid and status = 'wait' order by id for update loop
    exit when shop_left(p) <= 0;
    m := shop_member(r.email); continue when m.id is null;
    q := least(r.qty, shop_left(p)); if p.state = 'auto' then p.stock := p.stock - q; end if;
    insert into shop_orders(kind, who, name, phone, email, member_id, items, total) values ('pre', 'active', r.name, r.phone, r.email, m.id,
      jsonb_build_array(jsonb_build_object('id', pid, 'name', p.name, 'name_en', p.name_en, 'price', r.price, 'qty', q, 'img', p.images[1], 'open', p.state = 'available')), r.price * q) returning id into oid;
    update shop_pre set status = 'held', order_id = oid where id = r.id; n := n + 1;
    begin
      select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'resend_key';
      if coalesce(k, '') <> '' then perform net.http_post(url := 'https://api.resend.com/emails', headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
        body := jsonb_build_object('from', 'Glow Fitness <glow@glowfitness.app>', 'to', jsonb_build_array(r.email), 'subject', 'وصل ما حجزتِه: ' || p.name,
          'text', 'أهلًا ' || r.name || E'\nوصل ما حجزتِه من متجر النادي، وهو محفوظ لكِ ثلاثة أيام:\n' || p.name || ' × ' || q || E'\nالمبلغ: ' || (r.price * q)::text || ' ر.س' || E'\nرقم الطلب: ' || oid || E'\nاستلميه من الاستقبال وادفعي عند الاستلام.')); end if;
    exception when others then null; end;
  end loop;
  update shop_products set stock = p.stock where id = pid; return n;
end $$;

create or replace function shop_back(o shop_orders) returns void language plpgsql security definer set search_path = public as $$
declare i jsonb; begin
  for i in select value from jsonb_array_elements(o.items) order by (value->>'id')::bigint loop
    continue when coalesce((i->>'open')::boolean, false);
    update shop_products set stock = stock + (i->>'qty')::int where id = (i->>'id')::bigint; perform shop_fill((i->>'id')::bigint); end loop; end $$;

create or replace function shop_public() returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from shop_orders where status = 'new' and created_at < now() - interval '3 days') then perform shop_sweep(); end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'name_en', p.name_en, 'category', p.category, 'about', p.about, 'about_en', p.about_en, 'price', p.price, 'images', p.images, 'stock', shop_left(p), 'state', p.state, 'pre', p.pre,
    'likes', (select count(*) from shop_likes l where l.product_id = p.id),
    'n', (select count(*) from shop_reviews r where r.product_id = p.id and not hidden), 'avg', (select round(avg(rating), 1) from shop_reviews r where r.product_id = p.id and not hidden),
    'says', (select coalesce(jsonb_agg(jsonb_build_object('n', x.name, 'r', x.rating, 'c', x.comment)), '[]') from (select * from shop_reviews r where r.product_id = p.id and not hidden and comment is not null order by r.id desc limit 6) x))
    order by p.sort, p.id desc) from shop_products p where p.shown), '[]'); end $$;

create or replace function shop_buy(p_items jsonb, p_name text, p_phone text default null, p_email text default null, tk text default null) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare e text := shop_acc(tk); m members; w text; a text; ph text := nullif(trim(p_phone), ''); em text := lower(nullif(trim(p_email), '')); i record; p shop_products; its jsonb := '[]'; tot numeric := 0; oid bigint; nm text := trim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
begin
  if length(nm) not between 2 and 60 or (ph is null and em is null and e is null) or (ph is not null and ph !~ '^05[0-9]{8}$')
    or (em is not null and (length(em) > 120 or em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')) then return jsonb_build_object('err', 'data'); end if;
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) not between 1 and 10 then return jsonb_build_object('err', 'data'); end if;
  if e = (select v from gate_settings where k = 'demo_email') then return jsonb_build_object('no', 1000, 'total', 0, 'demo', true); end if;
  select role into a from admins where active and lower(email) = lower(coalesce(auth.jwt()->>'email', ''));
  if a is not null then w := a;
  elsif e is not null then em := e; select * into m from members where lower(email) = e order by (status = 'active') desc, end_date desc limit 1;
    w := case when m.id is null then 'registered' when (shop_member(e)).id is not null then 'active' when m.status = 'frozen' then 'frozen' else 'expired' end;
  else w := 'guest'; end if;
  perform pg_advisory_xact_lock(7788);
  perform shop_sweep();
  -- حتى لا يحجز أحد المخزون بطلبات وهمية: ثلاثة طلبات مفتوحة لكل جوال أو إيميل، وحد للضيفات مجتمعات في الساعة
  if a is null and (select count(*) from shop_orders where status = 'new' and kind = 'buy' and (phone = ph or lower(email) = em)) >= 3 then return jsonb_build_object('err', 'many'); end if;
  if w = 'guest' and (select count(*) from shop_orders where who = 'guest' and created_at > now() - interval '1 hour') >= 25 then return jsonb_build_object('err', 'busy'); end if;
  for i in select (x->>'id')::bigint as id, sum((x->>'qty')::int) as qty from jsonb_array_elements(p_items) x group by 1 order by 1 loop
    if i.qty is null or i.qty not between 1 and 5 then return jsonb_build_object('err', 'qty'); end if;
    select * into p from shop_products where id = i.id and shown for update;
    if not found or shop_left(p) < i.qty then return jsonb_build_object('err', 'stock', 'id', i.id, 'left', coalesce(shop_left(p), 0), 'name', p.name); end if;
    its := its || jsonb_build_object('id', p.id, 'name', p.name, 'name_en', p.name_en, 'price', p.price, 'qty', i.qty, 'img', p.images[1], 'open', p.state = 'available'); tot := tot + p.price * i.qty; end loop;
  update shop_products s set stock = s.stock - (x->>'qty')::int from jsonb_array_elements(its) x where s.id = (x->>'id')::bigint and s.state = 'auto';
  insert into shop_orders(who, name, phone, email, member_id, items, total) values (w, nm, ph, em, m.id, its, tot) returning id into oid;
  return jsonb_build_object('no', oid, 'total', tot, 'items', its);
exception when invalid_text_representation or numeric_value_out_of_range then return jsonb_build_object('err', 'data'); end $$;

create or replace function shop_reserve(tk text, pid bigint, q int) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare e text := shop_acc(tk); m members; p shop_products; r shop_pre; begin
  if e is null then return jsonb_build_object('err', 'login'); end if;
  if e = (select v from gate_settings where k = 'demo_email') then return jsonb_build_object('place', 1); end if;
  m := shop_member(e); if m.id is null then return jsonb_build_object('err', 'member'); end if;
  select * into p from shop_products where id = pid and shown for update;
  if not found or not p.pre then return jsonb_build_object('err', 'closed'); end if;
  if shop_left(p) > 0 then return jsonb_build_object('err', 'instock'); end if;
  if q is null or q not between 1 and 2 then return jsonb_build_object('err', 'qty'); end if;
  insert into shop_pre(product_id, email, member_id, name, phone, qty, price) values (pid, e, m.id, m.name, m.phone, q, p.price)
    on conflict (product_id, email) where status = 'wait' do update set qty = excluded.qty returning * into r;
  return jsonb_build_object('place', (select count(*) from shop_pre where product_id = pid and status = 'wait' and id <= r.id)); end $$;

create or replace function shop_save(p jsonb) returns bigint language plpgsql security definer set search_path = public as $$
declare i bigint := nullif(p->>'id', '')::bigint; im text[]; begin if not is_owner() then raise exception 'not allowed'; end if;
  select coalesce(array_agg(x), '{}') into im from jsonb_array_elements_text(coalesce(p->'images', '[]')) x where x like 'https://%';
  if i is null then insert into shop_products(name, name_en, category, about, about_en, price, images, stock, state, pre, shown) values (trim(p->>'name'), nullif(trim(p->>'name_en'), ''), trim(p->>'category'), nullif(trim(p->>'about'), ''), nullif(trim(p->>'about_en'), ''), (p->>'price')::numeric, im, greatest(0, coalesce((p->>'stock')::int, 0)), coalesce(nullif(p->>'state', ''), 'auto'), coalesce((p->>'pre')::boolean, true), coalesce((p->>'shown')::boolean, true)) returning id into i;
  else update shop_products set name = trim(p->>'name'), name_en = nullif(trim(p->>'name_en'), ''), category = trim(p->>'category'), about = nullif(trim(p->>'about'), ''), about_en = nullif(trim(p->>'about_en'), ''), price = (p->>'price')::numeric, images = im, pre = coalesce((p->>'pre')::boolean, true), shown = coalesce((p->>'shown')::boolean, true) where id = i; end if;
  return i; end $$;

-- تختار الإدارة الحالة، وتكتب العدد. والعدد يصل فرقًا عما رأته، حتى لا يضيع بيع تم أثناء الكتابة
create or replace function shop_set(pid bigint, st text, d int default 0) returns jsonb language plpgsql security definer set search_path = public as $$
declare f int := 0; begin if not is_owner() then raise exception 'not allowed'; end if;
  if st is null or st not in ('auto','available','soon','out') or d is null or abs(d) > 10000 then raise exception 'bad'; end if;
  update shop_products set state = st, stock = case when st = 'auto' then greatest(0, stock + d) else stock end where id = pid; if not found then raise exception 'gone'; end if;
  f := shop_fill(pid);
  return jsonb_build_object('stock', (select stock from shop_products where id = pid), 'state', st, 'held', f); end $$;

-- أمنيات الزائرات: ماذا يتمنين أن يوفره النادي. تكتبها كل زائرة، ولا تقرؤها إلا المديرة
create table if not exists shop_wishes (id bigint generated always as identity primary key, body text not null check (length(body) between 2 and 300), dev text not null check (length(dev) between 8 and 60), done boolean not null default false, created_at timestamptz not null default now());
create index if not exists shop_wishes_at on shop_wishes(created_at);
alter table shop_wishes enable row level security; revoke all on shop_wishes from anon, authenticated;
create or replace function shop_wish(t text, d text) returns text language plpgsql security definer set search_path = public as $$
declare b text := trim(regexp_replace(coalesce(t, ''), '\s+', ' ', 'g')); begin
  if length(b) not between 2 and 300 or length(coalesce(d, '')) not between 8 and 60 then return 'bad'; end if;
  perform pg_advisory_xact_lock(7789);
  if exists (select 1 from shop_wishes w where w.dev = d and w.body = b and w.created_at > now() - interval '1 day') then return 'ok'; end if;
  -- خمس في اليوم لكل جهاز، ومئتان للجميع، حتى لا تُملأ القاعدة
  if (select count(*) from shop_wishes w where w.dev = d and w.created_at > now() - interval '1 day') >= 5 or (select count(*) from shop_wishes w where w.created_at > now() - interval '1 day') >= 200 then return 'many'; end if;
  insert into shop_wishes(body, dev) values (b, d); return 'ok'; end $$;
create or replace function shop_wish_list() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'body', w.body, 'done', w.done, 'at', w.created_at) order by w.done, w.id desc) from (select * from shop_wishes order by done, id desc limit 300) w), '[]'); end $$;
create or replace function shop_wish_set(wid bigint, act text) returns boolean language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  if act = 'del' then delete from shop_wishes where id = wid; elsif act in ('done','new') then update shop_wishes set done = act = 'done' where id = wid; else return false; end if; return found; end $$;

revoke all on function shop_left(shop_products), shop_set(bigint, text, int), shop_wish(text, text), shop_wish_list(), shop_wish_set(bigint, text) from public, anon, authenticated;
grant execute on function shop_set(bigint, text, int), shop_wish_list(), shop_wish_set(bigint, text) to authenticated;
grant execute on function shop_wish(text, text) to anon, authenticated;
notify pgrst, 'reload schema';
