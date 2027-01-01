-- Glow Fitness: متجر النادي. يُشغَّل بعد glow-signup.sql، وإعادة تشغيله لا تضر
-- الشراء مباشر بلا موافقة: الكمية والسعر من القاعدة، لا من متصفح المشترية. والحجز المسبق لما نفد، لصاحبة الاشتراك الساري وحدها

create table if not exists shop_products (
  id bigint generated always as identity primary key,
  name text not null check (length(trim(name)) between 2 and 90), name_en text check (length(name_en) <= 90),
  category text not null default 'مستلزمات رياضية' check (length(category) between 2 and 40),
  about text check (length(about) <= 900), about_en text check (length(about_en) <= 900),
  price numeric(10,2) not null check (price > 0 and price < 100000),
  images text[] not null default '{}' check (cardinality(images) <= 6),
  stock int not null default 0 check (stock >= 0), pre boolean not null default true, shown boolean not null default true,
  sort int not null default 0, created_at timestamptz not null default now());

create table if not exists shop_orders (
  id bigint generated always as identity (start with 5001) primary key,
  kind text not null default 'buy' check (kind in ('buy','pre')),
  who text not null check (who in ('guest','registered','active','frozen','expired','staff','owner')),
  name text not null check (length(trim(name)) between 2 and 60), phone text check (phone ~ '^05[0-9]{8}$'), email text check (length(email) <= 120),
  member_id bigint, items jsonb not null, total numeric(10,2) not null check (total > 0),
  status text not null default 'new' check (status in ('new','done','cancelled','expired')),
  created_at timestamptz not null default now(), closed_at timestamptz, closed_by text,
  check (phone is not null or email is not null));
create index if not exists shop_orders_email on shop_orders(lower(email));
create index if not exists shop_orders_new on shop_orders(created_at) where status = 'new';

create table if not exists shop_pre (
  id bigint generated always as identity primary key,
  product_id bigint not null references shop_products(id) on delete cascade, email text not null, member_id bigint not null,
  name text not null, phone text, qty int not null check (qty between 1 and 2), price numeric(10,2) not null,
  status text not null default 'wait' check (status in ('wait','held','cancelled')), order_id bigint, created_at timestamptz not null default now());
create unique index if not exists shop_pre_one on shop_pre(product_id, email) where status = 'wait';

create table if not exists shop_likes (product_id bigint not null references shop_products(id) on delete cascade, dev text not null check (length(dev) between 8 and 60), created_at timestamptz not null default now(), primary key (product_id, dev));
create table if not exists shop_reviews (id bigint generated always as identity primary key, product_id bigint not null references shop_products(id) on delete cascade, email text not null,
  name text, rating int not null check (rating between 1 and 5), comment text check (length(comment) <= 140), hidden boolean not null default false, created_at timestamptz not null default now(), unique (product_id, email));
create table if not exists member_programs (member_id bigint primary key references members(id) on delete cascade, body text not null check (length(body) between 1 and 3000), updated_at timestamptz not null default now());

-- لا يصل أحد إلى الجداول مباشرة. كل شيء من الدوال أدناه
do $$ declare t text; begin
  foreach t in array array['shop_products','shop_orders','shop_pre','shop_likes','shop_reviews','member_programs'] loop
    execute format('alter table %I enable row level security', t); execute format('revoke all on %I from anon, authenticated', t); end loop; end $$;

-- صاحبة الحساب المفتوح، وصفتها اليوم
create or replace function shop_acc(tk text) returns text language sql stable security definer set search_path = public, extensions as
$$ select email from member_sessions where tk is not null and hash = sha(tk) and seen_at > now() - interval '180 days' $$;
create or replace function shop_member(e text) returns members language sql stable security definer set search_path = public as
$$ select m from members m where lower(m.email) = e and m.status = 'active' and m.start_date <= (now() at time zone 'Asia/Riyadh')::date and m.end_date >= (now() at time zone 'Asia/Riyadh')::date order by m.id limit 1 $$;

-- كمية وصلت أو رجعت: من حجزن أولًا يأخذن أولًا، قبل أن تظهر للبيع. ومن جُمّد اشتراكها أو انتهى تبقى في مكانها وتتقدم غيرها
create or replace function shop_fill(pid bigint) returns int language plpgsql security definer set search_path = public, extensions as $$
declare p shop_products; r shop_pre; m members; q int; oid bigint; n int := 0; k text;
begin
  select * into p from shop_products where id = pid for update; if not found then return 0; end if;
  for r in select * from shop_pre where product_id = pid and status = 'wait' order by id for update loop
    exit when p.stock <= 0;
    m := shop_member(r.email); continue when m.id is null;
    q := least(r.qty, p.stock); p.stock := p.stock - q;
    insert into shop_orders(kind, who, name, phone, email, member_id, items, total) values ('pre', 'active', r.name, r.phone, r.email, m.id,
      jsonb_build_array(jsonb_build_object('id', pid, 'name', p.name, 'name_en', p.name_en, 'price', r.price, 'qty', q, 'img', p.images[1])), r.price * q) returning id into oid;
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
    update shop_products set stock = stock + (i->>'qty')::int where id = (i->>'id')::bigint; perform shop_fill((i->>'id')::bigint); end loop; end $$;

-- ما لم يُستلم خلال ثلاثة أيام يرجع إلى البيع
create or replace function shop_sweep() returns void language plpgsql security definer set search_path = public as $$
declare o shop_orders; begin
  for o in select * from shop_orders where status = 'new' and created_at < now() - interval '3 days' order by id for update skip locked loop
    update shop_orders set status = 'expired', closed_at = now() where id = o.id; perform shop_back(o); end loop; end $$;

create or replace function shop_public() returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from shop_orders where status = 'new' and created_at < now() - interval '3 days') then perform shop_sweep(); end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'name_en', p.name_en, 'category', p.category, 'about', p.about, 'about_en', p.about_en, 'price', p.price, 'images', p.images, 'stock', p.stock, 'pre', p.pre,
    'likes', (select count(*) from shop_likes l where l.product_id = p.id),
    'n', (select count(*) from shop_reviews r where r.product_id = p.id and not hidden), 'avg', (select round(avg(rating), 1) from shop_reviews r where r.product_id = p.id and not hidden),
    'says', (select coalesce(jsonb_agg(jsonb_build_object('n', x.name, 'r', x.rating, 'c', x.comment)), '[]') from (select * from shop_reviews r where r.product_id = p.id and not hidden and comment is not null order by r.id desc limit 6) x))
    order by p.sort, p.id desc) from shop_products p where p.shown), '[]'); end $$;

-- الشراء لكل أحد ما دامت الكمية متوفرة. إما أن يُحجز الطلب كله، أو لا يُحجز شيء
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
    if not found or p.stock < i.qty then return jsonb_build_object('err', 'stock', 'id', i.id, 'left', coalesce(p.stock, 0), 'name', p.name); end if;
    its := its || jsonb_build_object('id', p.id, 'name', p.name, 'name_en', p.name_en, 'price', p.price, 'qty', i.qty, 'img', p.images[1]); tot := tot + p.price * i.qty; end loop;
  update shop_products s set stock = s.stock - (x->>'qty')::int from jsonb_array_elements(its) x where s.id = (x->>'id')::bigint;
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
  if p.stock > 0 then return jsonb_build_object('err', 'instock'); end if;
  if q is null or q not between 1 and 2 then return jsonb_build_object('err', 'qty'); end if;
  insert into shop_pre(product_id, email, member_id, name, phone, qty, price) values (pid, e, m.id, m.name, m.phone, q, p.price)
    on conflict (product_id, email) where status = 'wait' do update set qty = excluded.qty returning * into r;
  return jsonb_build_object('place', (select count(*) from shop_pre where product_id = pid and status = 'wait' and id <= r.id)); end $$;

create or replace function shop_mine(tk text) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare e text := shop_acc(tk); begin if e is null then return null; end if;
  return jsonb_build_object(
    'orders', (select coalesce(jsonb_agg(jsonb_build_object('no', o.id, 'kind', o.kind, 'items', o.items, 'total', o.total, 'status', o.status, 'at', o.created_at) order by o.id desc), '[]') from (select * from shop_orders where lower(email) = e order by id desc limit 40) o),
    'waits', (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'pid', w.product_id, 'name', p.name, 'name_en', p.name_en, 'qty', w.qty, 'price', w.price, 'place', (select count(*) from shop_pre z where z.product_id = w.product_id and z.status = 'wait' and z.id <= w.id)) order by w.id), '[]') from shop_pre w join shop_products p on p.id = w.product_id where w.email = e and w.status = 'wait'),
    'programs', (select coalesce(jsonb_object_agg(g.member_id, g.body), '{}') from member_programs g join members m on m.id = g.member_id where lower(m.email) = e),
    'rated', (select coalesce(jsonb_object_agg(product_id, jsonb_build_object('r', rating, 'c', comment)), '{}') from shop_reviews where email = e)); end $$;

create or replace function shop_drop(tk text, k text, i bigint) returns boolean language plpgsql security definer set search_path = public, extensions as $$
declare e text := shop_acc(tk); o shop_orders; begin if e is null then return false; end if;
  if k = 'wait' then update shop_pre set status = 'cancelled' where id = i and email = e and status = 'wait'; return found; end if;
  update shop_orders set status = 'cancelled', closed_at = now(), closed_by = 'buyer' where id = i and lower(email) = e and status = 'new' returning * into o;
  if o.id is null then return false; end if; perform shop_back(o); return true; end $$;

create or replace function shop_like(pid bigint, d text, up boolean) returns int language plpgsql security definer set search_path = public as $$
begin if length(coalesce(d, '')) between 8 and 60 and exists (select 1 from shop_products where id = pid and shown) then
    if up then insert into shop_likes(product_id, dev) values (pid, d) on conflict do nothing; else delete from shop_likes where product_id = pid and dev = d; end if; end if;
  return (select count(*) from shop_likes where product_id = pid); end $$;

create or replace function shop_rate(tk text, pid bigint, r int, c text) returns boolean language plpgsql security definer set search_path = public, extensions as $$
declare e text := shop_acc(tk); n text; begin
  if e is null or r is null or r not between 1 and 5 or not exists (select 1 from shop_products where id = pid and shown) or e = (select v from gate_settings where k = 'demo_email') then return false; end if;
  select split_part(trim(x.name), ' ', 1) into n from (select name, 1 z from members where lower(email) = e union all select name, 2 from requests where lower(email) = e union all select name, 3 from shop_orders where lower(email) = e) x order by z limit 1;
  insert into shop_reviews(product_id, email, name, rating, comment) values (pid, e, left(n, 30), r, nullif(left(trim(regexp_replace(coalesce(c, ''), '\s+', ' ', 'g')), 140), ''))
    on conflict (product_id, email) do update set rating = excluded.rating, comment = excluded.comment, created_at = now(); return true; end $$;

-- ===== لوحة الإدارة =====
create or replace function shop_admin() returns jsonb language plpgsql security definer set search_path = public as $$
begin if not is_admin() then raise exception 'not allowed'; end if; perform shop_sweep();
  return jsonb_build_object(
    'products', (select coalesce(jsonb_agg(to_jsonb(p) || jsonb_build_object('waits', (select coalesce(sum(qty), 0) from shop_pre w where w.product_id = p.id and w.status = 'wait'), 'likes', (select count(*) from shop_likes l where l.product_id = p.id),
      'n', (select count(*) from shop_reviews r where r.product_id = p.id and not hidden), 'avg', (select round(avg(rating), 1) from shop_reviews r where r.product_id = p.id and not hidden),
      'sold', (select coalesce(sum((i->>'qty')::int), 0) from shop_orders o, jsonb_array_elements(o.items) i where o.status = 'done' and (i->>'id')::bigint = p.id)) order by p.sort, p.id desc), '[]') from shop_products p),
    'orders', (select coalesce(jsonb_agg(to_jsonb(o) order by (o.status = 'new') desc, o.id desc), '[]') from (select * from shop_orders order by (status = 'new') desc, id desc limit 300) o),
    'waits', (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'pid', w.product_id, 'product', p.name, 'name', w.name, 'phone', w.phone, 'qty', w.qty, 'at', w.created_at, 'ok', (shop_member(w.email)).id is not null) order by w.product_id, w.id), '[]') from shop_pre w join shop_products p on p.id = w.product_id where w.status = 'wait'),
    'reviews', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'product', p.name, 'name', r.name, 'r', r.rating, 'c', r.comment, 'hidden', r.hidden) order by r.id desc), '[]') from (select * from shop_reviews order by id desc limit 60) r join shop_products p on p.id = r.product_id)); end $$;

create or replace function shop_save(p jsonb) returns bigint language plpgsql security definer set search_path = public as $$
declare i bigint := nullif(p->>'id', '')::bigint; im text[]; begin if not is_owner() then raise exception 'not allowed'; end if;
  select coalesce(array_agg(x), '{}') into im from jsonb_array_elements_text(coalesce(p->'images', '[]')) x where x like 'https://%';
  if i is null then insert into shop_products(name, name_en, category, about, about_en, price, images, stock, pre, shown) values (trim(p->>'name'), nullif(trim(p->>'name_en'), ''), trim(p->>'category'), nullif(trim(p->>'about'), ''), nullif(trim(p->>'about_en'), ''), (p->>'price')::numeric, im, greatest(0, coalesce((p->>'stock')::int, 0)), coalesce((p->>'pre')::boolean, true), coalesce((p->>'shown')::boolean, true)) returning id into i;
  else update shop_products set name = trim(p->>'name'), name_en = nullif(trim(p->>'name_en'), ''), category = trim(p->>'category'), about = nullif(trim(p->>'about'), ''), about_en = nullif(trim(p->>'about_en'), ''), price = (p->>'price')::numeric, images = im, pre = coalesce((p->>'pre')::boolean, true), shown = coalesce((p->>'shown')::boolean, true) where id = i; end if;
  return i; end $$;
-- الكمية تُزاد وتُنقص ولا تُكتب، حتى لا يضيع بيع تم أثناء التعديل
create or replace function shop_stock(pid bigint, d int) returns jsonb language plpgsql security definer set search_path = public as $$
declare f int := 0; begin if not is_owner() then raise exception 'not allowed'; end if; if d is null or abs(d) > 10000 then raise exception 'bad'; end if;
  update shop_products set stock = greatest(0, stock + d) where id = pid; if d > 0 then f := shop_fill(pid); end if;
  return jsonb_build_object('stock', (select stock from shop_products where id = pid), 'held', f); end $$;
create or replace function shop_close(oid bigint, act text) returns boolean language plpgsql security definer set search_path = public as $$
declare o shop_orders; begin if not is_admin() or (act <> 'done' and not is_owner()) then raise exception 'not allowed'; end if; if act not in ('done','cancelled') then return false; end if;
  update shop_orders set status = act, closed_at = now(), closed_by = lower(auth.jwt()->>'email') where id = oid and status = 'new' returning * into o; if o.id is null then return false; end if;
  if act = 'cancelled' then perform shop_back(o); end if; return true; end $$;
create or replace function shop_remove(pid bigint) returns boolean language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  if exists (select 1 from shop_orders o, jsonb_array_elements(o.items) i where o.status = 'new' and (i->>'id')::bigint = pid) then return false; end if; delete from shop_products where id = pid; return found; end $$;
create or replace function shop_review_hide(rid bigint, h boolean) returns boolean language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if; update shop_reviews set hidden = h where id = rid; return found; end $$;
create or replace function program_get(mid bigint) returns text language plpgsql stable security definer set search_path = public as $$
begin if not is_admin() then raise exception 'not allowed'; end if; return (select body from member_programs where member_id = mid); end $$;
create or replace function program_set(mid bigint, t text) returns boolean language plpgsql security definer set search_path = public as $$
begin if not is_admin() then raise exception 'not allowed'; end if;
  if coalesce(trim(t), '') = '' then delete from member_programs where member_id = mid; else insert into member_programs(member_id, body) values (mid, left(trim(t), 3000)) on conflict (member_id) do update set body = excluded.body, updated_at = now(); end if; return true; end $$;

do $$ declare f text; begin
  for f in select oid::regprocedure::text from pg_proc where pronamespace = 'public'::regnamespace and (proname like 'shop\_%' or proname in ('program_get','program_set')) loop execute 'revoke all on function ' || f || ' from public, anon, authenticated'; end loop;
  for f in select oid::regprocedure::text from pg_proc where pronamespace = 'public'::regnamespace and proname in ('shop_public','shop_buy','shop_reserve','shop_mine','shop_drop','shop_like','shop_rate') loop execute 'grant execute on function ' || f || ' to anon, authenticated'; end loop;
  for f in select oid::regprocedure::text from pg_proc where pronamespace = 'public'::regnamespace and proname in ('shop_admin','shop_save','shop_stock','shop_close','shop_remove','shop_review_hide','program_get','program_set') loop execute 'grant execute on function ' || f || ' to authenticated'; end loop;
  -- صور المنتجات: يراها الجميع، ولا ترفعها إلا المديرة. والصورة تُصغَّر قبل الرفع حتى تبقى المساحة ضمن المجاني
  if to_regclass('storage.buckets') is not null then
    insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types) values ('glow-shop', 'glow-shop', true, 600000, array['image/webp','image/jpeg']) on conflict (id) do nothing;
    drop policy if exists "glow shop images" on storage.objects;
    create policy "glow shop images" on storage.objects for all to authenticated using (bucket_id = 'glow-shop' and public.is_owner()) with check (bucket_id = 'glow-shop' and public.is_owner());
  end if; end $$;
notify pgrst, 'reload schema';
