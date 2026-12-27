-- Glow Fitness: صلاحية لكل قسم، ودخول الإدارة باسم مستخدم، ورابط الدفع، وإعلانات الموقع. يُشغَّل آخر الملفات، وإعادة تشغيله لا تضر
-- p:… أقسام لوحة الإدارة، وt:… أقسام كتالوج التدريب. المنع في القاعدة لأقسام اللوحة. والكتالوج شرح لا بيانات فيه، فيُقفل في صفحته
alter table admins add column if not exists secs text[] not null default array['t:start','t:req','t:mem','t:cls','t:rcp','t:door','t:ads','t:gate','t:app'];
-- صف باسم مستخدم تملكه مديرة مسجلة بإيميلها. يتوقف بتوقفها ويُحذف بحذفها
alter table admins add column if not exists boss_of text references admins(email) on update cascade on delete cascade;
create unique index if not exists admins_boss_one on admins(boss_of) where boss_of is not null;

create or replace function my_admin() returns admins language sql stable security definer set search_path = public as
$$ select a from admins a where a.active and lower(a.email) = lower(coalesce(auth.jwt()->>'email','')) and (a.boss_of is null or exists (select 1 from admins b where b.email = a.boss_of and b.active and b.role = 'owner')) $$;
create or replace function my_role() returns text language sql stable security definer set search_path = public, extensions as
$$ select (a).role from my_admin() a where (a).role = 'owner' or (a).panel $$;
create or replace function staff_can(s text) returns boolean language sql stable security definer set search_path = public as
$$ select coalesce((select a.role = 'owner' or (a.panel and ('p:' || s) = any(a.secs)) from my_admin() a), false) $$;
create or replace function staff_me() returns jsonb language sql stable security definer set search_path = public as
$$ select jsonb_build_object('role', a.role, 'name', a.name, 'panel', a.role = 'owner' or a.panel, 'gate', a.role = 'owner' or a.gate, 'secs', case when a.role = 'owner' then null else to_jsonb(a.secs) end) from my_admin() a where a.email is not null $$;

create or replace function staff_secs(usr text, s text[]) returns boolean language plpgsql security definer set search_path = public as $$
declare ok text[] := array['p:req','p:mem','p:ent','p:shop','p:ads','t:start','t:req','t:mem','t:cls','t:rcp','t:door','t:ads','t:st','t:gate','t:team','t:perm','t:app'];
begin if not is_owner() then raise exception 'not allowed'; end if;
  if s is null or not s <@ ok then raise exception 'bad section'; end if;
  update admins set secs = (select coalesce(array_agg(distinct x order by x), '{}') from unnest(s) x), panel = exists (select 1 from unnest(s) x where x like 'p:%') where role = 'staff' and lower(email) = lower(usr) || '@staff.glowfitness.app'; return found; end $$;
-- المفتاح القديم للوحة: يفتح أقسامها كلها أو يغلقها كلها
create or replace function staff_perm(usr text, p boolean, g boolean) returns boolean language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  update admins set panel = coalesce(p, panel), gate = coalesce(g, gate),
    secs = case when p is null then secs else (select coalesce(array_agg(x), '{}') from unnest(secs) x where x not like 'p:%') || case when p then array['p:req','p:mem','p:ent','p:shop','p:ads'] else '{}'::text[] end end
    where role = 'staff' and lower(email) = lower(usr) || '@staff.glowfitness.app'; return found; end $$;
update admins set secs = secs || array['p:req','p:mem','p:ent','p:shop','p:ads'] where role = 'staff' and panel and not exists (select 1 from unnest(secs) x where x like 'p:%');
create or replace function staff_list() returns jsonb language plpgsql stable security definer set search_path = public, auth as $$
declare me admins := my_admin();
begin if not is_owner() then raise exception 'not allowed'; end if;
  return jsonb_build_object('owners', (select count(*) from admins where role = 'owner' and active and boss_of is null),
    'boss', (select split_part(email, '@', 1) from admins where boss_of = coalesce(me.boss_of, me.email)),
    'staff', coalesce((select jsonb_agg(jsonb_build_object('user', split_part(a.email, '@', 1), 'name', a.name, 'active', a.active, 'panel', a.panel, 'gate', a.gate, 'secs', a.secs, 'seen', u.last_sign_in_at) order by a.name) from admins a left join auth.users u on lower(u.email::text) = lower(a.email) where a.role = 'staff'), '[]'),
    'pins', jsonb_build_object('owner', exists(select 1 from gate_settings where k = 'pin_owner'), 'staff', exists(select 1 from gate_settings where k = 'pin_staff'))); end $$;
-- اسم الدخول للمديرة نفسها، لا لغيرها. boss_id: معرّف حسابها الحالي. boss_put: يربط الاسم الجديد ويفك القديم
create or replace function boss_id() returns jsonb language plpgsql stable security definer set search_path = public, auth as $$
declare me admins := my_admin(); begin if not is_owner() then raise exception 'not allowed'; end if;
  return (select jsonb_build_object('user', split_part(a.email, '@', 1), 'id', u.id) from admins a left join auth.users u on lower(u.email::text) = lower(a.email) where a.boss_of = coalesce(me.boss_of, me.email)); end $$;
create or replace function boss_put(usr text) returns boolean language plpgsql security definer set search_path = public as $$
declare me admins := my_admin(); root text := coalesce(me.boss_of, me.email); e text := lower(usr) || '@staff.glowfitness.app'; begin if not is_owner() then raise exception 'not allowed'; end if;
  if usr !~ '^[a-z0-9][a-z0-9._-]{2,29}$' or exists (select 1 from admins where lower(email) = e and boss_of is distinct from root) then raise exception 'bad name'; end if;
  delete from admins where boss_of = root;
  insert into admins(email, role, name, active, boss_of) select e, 'owner', b.name, true, root from admins b where b.email = root; return found; end $$;

-- كل قسم وبياناته. القبول يضيف مشتركة، فيحتاج قسم المشتركات أيضًا
drop policy if exists "admins read self" on admins; create policy "admins read self" on admins for select to authenticated using (is_owner() or lower(email) = lower(coalesce(auth.jwt()->>'email','')));
drop policy if exists "staff requests see" on requests;  create policy "staff requests see" on requests for select to authenticated using (staff_can('req'));
drop policy if exists "staff requests edit" on requests; create policy "staff requests edit" on requests for update to authenticated using (staff_can('req')) with check (staff_can('req'));
drop policy if exists "staff members see" on members;    create policy "staff members see" on members for select to authenticated using (staff_can('mem'));
drop policy if exists "staff members add" on members;    create policy "staff members add" on members for insert to authenticated with check (staff_can('mem') and status <> 'cancelled');
drop policy if exists "staff members edit" on members;   create policy "staff members edit" on members for update to authenticated using (staff_can('mem')) with check (is_owner() or (staff_can('mem') and status <> 'cancelled'));
drop policy if exists "staff entries" on entries;        create policy "staff entries" on entries for select to authenticated using (staff_can('ent'));
drop policy if exists "staff receipts add" on receipts;  create policy "staff receipts add" on receipts for insert to authenticated with check (staff_can('mem') and not void and created_at > now() - interval '1 minute');
drop policy if exists "staff receipts new" on receipts;  create policy "staff receipts new" on receipts for select to authenticated using (staff_can('mem') and created_at > now() - interval '5 minutes');
drop policy if exists "admin usage" on usage_log;        create policy "admin usage" on usage_log for select to authenticated using (staff_can('mem'));
drop policy if exists "admin consents" on consents;      create policy "admin consents" on consents for select to authenticated using (staff_can('mem'));
drop policy if exists "staff settings see" on staff_settings; create policy "staff settings see" on staff_settings for select to authenticated using (staff_can('ads'));
-- الدوال التي كانت تكتفي بفتح اللوحة: يُستبدل شرطها وحده، ويبقى ما عداه كما هو
do $$ declare f record; d text; begin
  for f in select p.oid, case when p.proname like 'shop%' then 'shop' else 'mem' end s from pg_proc p where p.pronamespace = 'public'::regnamespace
    and p.proname in ('consent_admin','receipts_of','send_receipt','receipt_mail','use_member','usage_now','undo_use','program_get','program_set','shop_admin','shop_close') loop
    d := pg_get_functiondef(f.oid);
    if d ~ 'is_admin\(\)' then execute replace(d, 'is_admin()', 'staff_can(''' || f.s || ''')'); end if;
  end loop; end $$;

-- ===== رابط الدفع: مبلغه من الطلب نفسه، وطرقه: حساب بنكي وتمارا وتابي =====
create table if not exists pay_ways (k text primary key check (k in ('bank','tamara','tabby')), on_ boolean not null default false, data jsonb not null default '{}', updated_at timestamptz not null default now());
insert into pay_ways(k) values ('bank'), ('tamara'), ('tabby') on conflict do nothing;
create table if not exists pay_links (id bigint generated always as identity primary key, token text not null unique default encode(extensions.gen_random_bytes(18), 'hex'), request_id bigint not null unique references requests(id) on delete cascade,
  tamara text, tabby text, until timestamptz not null default now() + interval '7 days', claimed_at timestamptz, mail_at timestamptz, created_at timestamptz not null default now());
alter table pay_ways enable row level security; alter table pay_links enable row level security;
revoke all on pay_ways, pay_links from anon, authenticated; grant select on pay_ways, pay_links to authenticated;
drop policy if exists "owner ways" on pay_ways;  create policy "owner ways" on pay_ways for select to authenticated using (is_owner() or staff_can('req'));
drop policy if exists "req links" on pay_links;  create policy "req links" on pay_links for select to authenticated using (staff_can('req'));

create or replace function pay_way_set(w text, o boolean, d jsonb) returns text language plpgsql security definer set search_path = public as $$
declare i text; n text := ''; c text; m int := 0; x jsonb := '{}'; begin if not is_owner() then raise exception 'not allowed'; end if;
  if w = 'bank' then
    i := upper(regexp_replace(coalesce(d->>'iban', ''), '\s', '', 'g'));
    if o or i <> '' then
      if i !~ '^SA[0-9]{2}[0-9A-Z]{20}$' then return 'iban'; end if;
      foreach c in array regexp_split_to_array(substr(i, 5) || left(i, 4), '') loop n := n || case when c ~ '[A-Z]' then (ascii(c) - 55)::text else c end; end loop;
      foreach c in array regexp_split_to_array(n, '') loop m := (m * 10 + c::int) % 97; end loop;
      if m <> 1 then return 'iban'; end if;
      if length(trim(coalesce(d->>'name', ''))) not between 3 and 80 or length(trim(coalesce(d->>'bank', ''))) not between 2 and 60 then return 'name'; end if;
      x := jsonb_build_object('iban', i, 'name', trim(d->>'name'), 'bank', trim(d->>'bank'));
    end if;
  end if;
  update pay_ways set on_ = o, data = x, updated_at = now() where k = w; if not found then return 'bad'; end if;
  insert into staff_log(who, act, name, detail) values (coalesce((select a.name from my_admin() a), 'المديرة'), 'pay_ways:update', w, jsonb_build_object('status', case when o then 'on' else 'off' end)); return 'ok'; end $$;

create or replace function pay_link(rid bigint, tm text default null, tb text default null, mail boolean default false) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare r requests; l pay_links; k text; u text; st text := 'none'; a text; begin
  if not staff_can('req') then raise exception 'not allowed'; end if;
  select * into r from requests where id = rid; if not found or r.status = 'rejected' then return '{"err":"gone"}'; end if;
  if r.paid_at is not null then return '{"err":"paid"}'; end if;
  tm := nullif(trim(tm), ''); tb := nullif(trim(tb), '');
  if length(tm) > 500 or length(tb) > 500 then return '{"err":"tamara"}'; end if;
  if tm !~ '^https://([a-z0-9-]+\.)*tamara\.co/[^\s"<>]+$' then return '{"err":"tamara"}'; end if;
  if tb !~ '^https://([a-z0-9-]+\.)*tabby\.(ai|sa)/[^\s"<>]+$' then return '{"err":"tabby"}'; end if;
  if not exists (select 1 from pay_ways w where w.k = 'bank' and w.on_) and tm is null and tb is null and not exists (select 1 from pay_links where request_id = rid and (tamara is not null or tabby is not null)) then return '{"err":"no_way"}'; end if;
  insert into pay_links(request_id, tamara, tabby) values (rid, tm, tb) on conflict (request_id) do update set tamara = coalesce(excluded.tamara, pay_links.tamara), tabby = coalesce(excluded.tabby, pay_links.tabby), until = now() + interval '7 days' returning * into l;
  u := 'https://glowfitness.app/p#' || l.token; a := trim(to_char(r.price, 'FM999,990.##'), '.');
  if mail then
    if r.email is null then st := 'no_email'; elsif l.mail_at > now() - interval '40 seconds' then st := 'wait';
    elsif (select count(*) from pay_links where mail_at > now() - interval '1 day') >= 30 then st := 'busy';
    else select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'resend_key';
      if coalesce(k, '') = '' then st := 'no_key'; else
        perform net.http_post(url := 'https://api.resend.com/emails', headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
          body := jsonb_build_object('from', 'Glow Fitness <glow@glowfitness.app>', 'to', jsonb_build_array(r.email), 'subject', 'رابط الدفع: ' || a || ' ر.س | Glow Fitness',
            'html', glow_card('أهلًا ' || r.name, '<p style="margin:0;font-size:15px;line-height:1.9;color:#6B5236;text-align:center">' || h(r.package_name) || '</p><p style="margin:14px 0;padding:16px;background:#F6EFDC;border:1px solid #D9C48F;border-radius:12px;font-size:26px;font-weight:bold;text-align:center">' || a || ' ر.س<br><span style="font-size:13px;font-weight:normal;color:#6B5236">شامل الضريبة</span></p>'
              || '<p style="margin:20px 0"><a href="' || u || '" style="display:block;text-align:center;background:#1F4A3A;color:#ffffff;text-decoration:none;font-weight:bold;font-size:18px;padding:15px 28px;border-radius:12px">افتحي صفحة الدفع</a></p><p style="margin:0;font-size:13px;color:#6B5236;text-align:center;line-height:1.8">الرابط صالح ٧ أيام. لا يطلب النادي رقم بطاقتكِ ولا رمز التحقق في أي رسالة.</p>'),
            'text', 'أهلًا ' || r.name || E'\n' || r.package_name || E'\nالمبلغ: ' || a || E' ر.س شامل الضريبة\n\nصفحة الدفع: ' || u || E'\nالرابط صالح ٧ أيام.'));
        update pay_links set mail_at = now() where id = l.id; st := 'sent'; end if; end if; end if;
  return jsonb_build_object('url', u, 'amount', a, 'name', r.name, 'pkg', r.package_name, 'phone', r.phone, 'email', r.email, 'mail', st); end $$;

create or replace function pay_page(tk text) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('no', r.id, 'name', split_part(r.name, ' ', 1), 'pkg', r.package_name, 'amount', r.price, 'until', l.until, 'claimed', l.claimed_at is not null,
    'st', case when r.paid_at is not null then 'paid' when r.status <> 'new' or l.until < now() then 'end' else 'open' end,
    'bank', case when r.paid_at is null and r.status = 'new' and l.until > now() then (select data from pay_ways where k = 'bank' and on_) end,
    'tamara', case when r.paid_at is null and r.status = 'new' and l.until > now() then l.tamara end, 'tabby', case when r.paid_at is null and r.status = 'new' and l.until > now() then l.tabby end)
  from pay_links l join requests r on r.id = l.request_id where l.token = tk $$;
create or replace function pay_claim(tk text) returns boolean language plpgsql security definer set search_path = public as $$
begin update pay_links l set claimed_at = now() from requests r where l.token = tk and r.id = l.request_id and l.claimed_at is null and l.until > now() and r.status = 'new' and r.paid_at is null; return exists (select 1 from pay_links where token = tk and claimed_at is not null); end $$;
create or replace function pay_got(rid bigint) returns boolean language plpgsql security definer set search_path = public as $$
begin if not staff_can('req') then raise exception 'not allowed'; end if; update requests set paid_at = now(), paid_mode = 'link' where id = rid and status = 'new' and paid_at is null; return found; end $$;

-- ===== إعلانات الموقع: تضيفها المديرة من اللوحة =====
create table if not exists site_ads (id bigint generated always as identity primary key, title text not null check (length(title) between 2 and 80), body text not null default '' check (length(body) <= 600), img text check (img ~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/glow-shop/[A-Za-z0-9._/-]+$'), until date, created_at timestamptz not null default now());
alter table site_ads enable row level security; revoke all on site_ads from anon, authenticated; grant select on site_ads to anon, authenticated; grant insert, update, delete on site_ads to authenticated;
drop policy if exists "ads read" on site_ads;  create policy "ads read" on site_ads for select to anon, authenticated using (until is null or until >= (now() at time zone 'Asia/Riyadh')::date or is_owner());
drop policy if exists "ads owner" on site_ads; create policy "ads owner" on site_ads for all to authenticated using (is_owner()) with check (is_owner());

revoke all on function my_admin(), staff_can(text), staff_secs(text, text[]), boss_id(), boss_put(text), pay_way_set(text, boolean, jsonb), pay_link(bigint, text, text, boolean), pay_page(text), pay_claim(text), pay_got(bigint) from public, anon, authenticated;
grant execute on function staff_can(text), staff_secs(text, text[]), boss_id(), boss_put(text), pay_way_set(text, boolean, jsonb), pay_link(bigint, text, text, boolean), pay_got(bigint) to authenticated;
grant execute on function pay_page(text), pay_claim(text) to anon, authenticated;
notify pgrst, 'reload schema';
