-- Glow Fitness: إدارة النادي الكاملة. يُشغَّل آخر الملفات (بعد glow-day.sql)، وإعادة تشغيله لا تضر، ولا يمس بيانات موجودة
-- التجميد والتمديد بتاريخين وبمقابل، والخصومات والأكواد، وبيع الباقة بدفعات، ونقل الباقة برسم، والخدمات والفعاليات، ومواعيد التدريب الشخصي،
-- وحجز الضيفة، وصلاحية لكل إجراء، والعرض الجماعي، وملف المشتركة
-- المنع كله هنا. ومن يعيد تشغيل ملف أقدم يعيد تشغيل هذا بعده

-- إن تغيّرت دالة حية عما بُني عليه هذا الملف يتوقف كل شيء هنا، ولا يُحفظ منه شيء
do $$ declare x record; m text; begin
  for x in select * from (values ('book_put', '033a98e40b71f7fc653e64a2bbf1b250'), ('book_drop', 'e567c40111beecac9cb2ce9ecc504bcf'), ('class_week', '9a7f6541c84e68d0042a6edbd074e44b'), ('class_set', 'bd9c6e91872a7558297c59f676c5f1dc'),
      ('room_day', '19618f11b26d8b85b15c151f3174ffed'), ('room_move', '459e5a8744576f4a6a5f948f821cf7d7'), ('room_undo', 'e8570a10db68e4a4b63cb58209009045'), ('use_member', 'c1bebf81d456b3e73c4c20d9f0014c43'), ('packs', '5532b025de8a92cba3cd89f3dd644bfd'),
      ('pack_save', '7627c08d102db58c0e9c6dbf253bac08'), ('request_price_guard', '0455ef0ab49f068e981c3c91fa3e25dc'), ('coaches', '381f81f3fab5b6ea359c2425643de962'), ('receipt', 'b79bd9642aebc9eaeb8c754df98ee941'), ('day_due', 'f80a7d55f3892d4fb8158b9372b321ac'),
      ('day_money', '12428d7839d50826c7a3bd4dacbfb912'), ('send_receipt', '7adfeb6f5924fd852b234d4521a0796b'), ('consent_admin', '71f7cc2f47c4b08453ba9b0e7cde48fd'), ('log_change', 'feb8a36d670cd7bdb344acbdaf1cc927')) v(f, h) loop
    select p.prosrc into m from pg_proc p where p.proname = x.f and p.pronamespace = 'public'::regnamespace;
    if m is null or (md5(m) <> x.h and position('/*club*/' in m) = 0) then raise exception 'glow-club: % changed since', x.f; end if;
  end loop; end $$;

-- ===== الجداول =====
create table if not exists club_set (id int primary key default 1 check (id = 1), transfer_on boolean not null default false, transfer_fee numeric(10,2) check (transfer_fee between 0 and 10000),
  pt_self boolean not null default false, mail_book boolean not null default false, who text, updated_at timestamptz not null default now());
insert into club_set(id) values (1) on conflict do nothing;
create table if not exists staff_acts (email text primary key references admins(email) on update cascade on delete cascade, acts text[] not null default '{}', target numeric(10,2) check (target >= 0));

alter table packages add column if not exists about text check (length(about) <= 300), add column if not exists color text check (color ~ '^#[0-9a-f]{6}$'), add column if not exists img text check (img ~ '^https://' and length(img) <= 300),
  add column if not exists days int check (days between 1 and 730), add column if not exists start_max int check (start_max between 0 and 365), add column if not exists bk_day int check (bk_day between 1 and 20), add column if not exists bk_week int check (bk_week between 1 and 100),
  add column if not exists bk_month int check (bk_month between 1 and 300), add column if not exists scans_day int check (scans_day between 1 and 20), add column if not exists cap int check (cap between 1 and 100000),
  add column if not exists from_d date, add column if not exists to_d date, add column if not exists aud text not null default 'all' check (aud in ('all','new','now','back'));

create table if not exists discounts (id bigint generated always as identity primary key, name text not null check (length(name) between 2 and 60), k text not null check (k in ('pct','fix')), v numeric(10,2) not null check (v > 0), code text check (code ~ '^[A-Z0-9]{3,20}$'),
  max_n int check (max_n between 1 and 100000), max_one int check (max_one between 1 and 100), from_d date, to_d date, dows int[] check (dows <@ '{0,1,2,3,4,5,6}'), packs text[], note text check (length(note) <= 200), active boolean not null default true, who text, created_at timestamptz not null default now(), check (k = 'fix' or v <= 100));
create unique index if not exists discounts_code on discounts(code) where code is not null and active;
-- أي شرط للنقل كان معروضًا حين اشتركت؟ true: مسموح بشرط. false أو فارغ: ممنوع. يُكتب مرة عند التسجيل ولا يغيّره فتح النقل أو إغلاقه بعد ذلك
alter table receipts add column if not exists terms_tr boolean; alter table requests add column if not exists terms_tr boolean;
alter table requests add column if not exists code text check (length(code) <= 20), add column if not exists disc_id bigint, add column if not exists list_price numeric;

alter table receipts add column if not exists kind text not null default 'plan' check (kind in ('plan','alter','transfer','guest','event')), add column if not exists split boolean not null default false, add column if not exists list_price numeric, add column if not exists disc numeric not null default 0,
  add column if not exists disc_id bigint, add column if not exists disc_name text, add column if not exists seller text, add column if not exists payer text check (length(payer) <= 60), add column if not exists note text check (length(note) <= 200);
create table if not exists receipt_pays (id bigint generated always as identity primary key, receipt_id bigint not null references receipts(id) on delete cascade, pay text not null check (length(pay) between 2 and 30), amount numeric(10,2) not null check (amount > 0), ref text check (length(ref) <= 40), who text, at timestamptz not null default now());
create index if not exists receipt_pays_r on receipt_pays(receipt_id); create index if not exists receipt_pays_at on receipt_pays(at);
create table if not exists discount_uses (id bigint generated always as identity primary key, disc_id bigint not null references discounts(id) on delete cascade, member_id bigint references members(id) on delete set null, receipt_id bigint references receipts(id) on delete cascade, request_id bigint references requests(id) on delete cascade, at timestamptz not null default now());
create index if not exists discount_uses_d on discount_uses(disc_id);

alter table member_moves add column if not exists from_d date, add column if not exists to_d date, add column if not exists extra boolean not null default false, add column if not exists receipt_id bigint references receipts(id) on delete set null, add column if not exists state text not null default 'done';
do $$ begin alter table member_moves drop constraint if exists member_moves_kind_check; alter table member_moves add constraint member_moves_kind_check check (kind in ('freeze','extend','sessions','resume'));
  alter table member_moves drop constraint if exists member_moves_state_check; alter table member_moves add constraint member_moves_state_check check (state in ('plan','on','done')); end $$;
create table if not exists transfers (id bigint generated always as identity primary key, from_id bigint references members(id) on delete set null, to_id bigint references members(id) on delete set null, from_cycle int not null, plan text not null, day date not null, end_date date not null, sessions int, fee numeric(10,2) not null, receipt_id bigint references receipts(id) on delete set null, why text check (length(why) <= 120), who text, at timestamptz not null default now());
create index if not exists transfers_f on transfers(from_id); create index if not exists transfers_t on transfers(to_id);

create table if not exists member_info (member_id bigint primary key references members(id) on delete cascade, birth date, job text check (length(job) <= 60), goal text check (length(goal) <= 200), area text check (length(area) <= 80), src text check (length(src) <= 40), tags text[] not null default '{}' check (tags <@ array['vip','first','beg','mid','adv']),
  note text check (length(note) <= 500), e_name text check (length(e_name) <= 60), e_phone text check (length(e_phone) <= 20), e_rel text check (length(e_rel) <= 30), who text, updated_at timestamptz not null default now());
-- ما يخص صحتها لا يكتبه إلا هي من حسابها، بعد موافقتها، وتحذفه متى شاءت
create table if not exists member_care (member_id bigint primary key references members(id) on delete cascade, items text[] not null default '{}' check (items <@ array['injury','pregnant','needs','other']), note text check (length(note) <= 300), at timestamptz not null default now());

create table if not exists services (id bigint generated always as identity primary key, kind text not null check (kind in ('g','p','e')), cat text check (length(cat) <= 40), name text not null check (length(name) between 2 and 60), name_en text check (length(name_en) <= 60), about text check (length(about) <= 200), about_en text check (length(about_en) <= 200),
  color text check (color ~ '^#[0-9a-f]{6}$'), img text check (img ~ '^https://' and length(img) <= 300), mins int not null default 60 check (mins between 10 and 300), cap int check (cap between 1 and 500), cap_on int check (cap_on between 0 and 500), price numeric(10,2) check (price >= 0), open_d int check (open_d between 1 and 60), close_m int check (close_m between 0 and 2880),
  cancel_h int check (cancel_h between 0 and 72), active boolean not null default true, sort int not null default 100, created_at timestamptz not null default now());
alter table classes add column if not exists service_id bigint references services(id) on delete set null, add column if not exists from_d date, add column if not exists to_d date, add column if not exists color text, add column if not exists img text, add column if not exists price numeric(10,2), add column if not exists place text check (length(place) <= 80),
  add column if not exists place_url text check (place_url ~ '^https://' and length(place_url) <= 300), add column if not exists cap_on int, add column if not exists open_d int, add column if not exists close_m int, add column if not exists cancel_h int, add column if not exists self boolean not null default false, add column if not exists batch text;
create table if not exists class_skips (class_id bigint not null references classes(id) on delete cascade, day date not null, who text, primary key (class_id, day));
create table if not exists class_guests (id bigint generated always as identity primary key, class_id bigint not null references classes(id) on delete cascade, day date not null, name text not null check (length(name) between 2 and 60), phone text check (phone ~ '^05[0-9]{8}$'), came boolean, receipt_id bigint references receipts(id) on delete set null, who text, at timestamptz not null default now());
create index if not exists class_guests_d on class_guests(class_id, day);
alter table bookings add column if not exists receipt_id bigint references receipts(id) on delete set null;
create table if not exists booking_log (id bigint generated always as identity primary key, member_id bigint not null references members(id) on delete cascade, class_id bigint, name text, kind text, day date not null, start_at time, st text, own boolean, by_ text, at timestamptz not null default now());
create index if not exists booking_log_m on booking_log(member_id); create index if not exists booking_log_c on booking_log(class_id, day);

alter table team add column if not exists photo text check (photo ~ '^https://' and length(photo) <= 300), add column if not exists bio text check (length(bio) <= 400), add column if not exists specs text[] not null default '{}';
create table if not exists team_private (team_id bigint primary key references team(id) on delete cascade, staff_no text check (length(staff_no) <= 20), birth date, address text check (length(address) <= 120), note text check (length(note) <= 300));

-- صريحة أيضًا، ليراها محرر Supabase فلا يحذّر من جداول بلا حماية
alter table club_set enable row level security; alter table staff_acts enable row level security; alter table discounts enable row level security; alter table discount_uses enable row level security; alter table receipt_pays enable row level security; alter table transfers enable row level security; alter table member_info enable row level security; alter table member_care enable row level security; alter table services enable row level security; alter table class_skips enable row level security; alter table class_guests enable row level security; alter table booking_log enable row level security; alter table team_private enable row level security;
do $$ declare t text; begin foreach t in array array['club_set','staff_acts','discounts','discount_uses','receipt_pays','transfers','member_info','member_care','services','class_skips','class_guests','booking_log','team_private'] loop
  execute format('alter table %I enable row level security', t); execute format('revoke all on %I from anon, authenticated', t); end loop; end $$;
grant select, insert, update, delete on team_private to authenticated; drop policy if exists "owner team private" on team_private; create policy "owner team private" on team_private for all to authenticated using (is_owner()) with check (is_owner());

-- ===== صلاحية لكل إجراء. من لم تُضبط لها صلاحيات الإجراءات يبقى لها ما كانت تعمله، والجديد مغلق حتى تفتحه المديرة =====
create or replace function staff_act(a text) returns boolean language sql stable security definer set search_path = public as $$
  select is_owner() or (staff_can('mem') and coalesce((select a = any(s.acts) from staff_acts s join my_admin() m on m.email = s.email), a in ('move','credit','sell','file','contact'))) $$;
create or replace function staff_acts_me() returns jsonb language sql stable security definer set search_path = public as $$
  select case when is_admin() then (select jsonb_object_agg(a, staff_act(a)) from unnest(array['move','credit','sell','file','contact','extra','disc','transfer']) a) end $$;
create or replace function staff_acts_set(usr text, a text[], tg numeric default null) returns boolean language plpgsql security definer set search_path = public as $$
declare e text; begin if not is_owner() then raise exception 'not allowed'; end if;
  if a is null or not a <@ array['move','credit','sell','file','contact','extra','disc','transfer'] or tg < 0 then raise exception 'bad act'; end if;
  select email into e from admins where role = 'staff' and lower(email) = lower(usr) || '@staff.almaateeq.com'; if not found then return false; end if;
  insert into staff_acts(email, acts, target) values (e, a, tg) on conflict (email) do update set acts = excluded.acts, target = excluded.target;
  insert into staff_log(who, act, name, detail) values (staff_name(), 'acts:update', (select name from admins where email = e), jsonb_build_object('acts', array_to_string(a, ' '))); return true; end $$;
-- ما فُتح لكل موظفة، وما باعته هذا الشهر من هدفها
create or replace function staff_acts_list() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('user', split_part(a.email, '@', 1), 'name', a.name, 'acts', coalesce(to_jsonb(s.acts), '["move","credit","sell","file","contact"]'), 'set', s.email is not null, 'target', s.target,
    'sold', (select coalesce(sum(r.price), 0) from receipts r where r.seller = a.name and not r.void and (r.created_at at time zone 'Asia/Riyadh')::date >= date_trunc('month', ksa_day())::date)))
    from admins a left join staff_acts s on s.email = a.email where a.role = 'staff'), '[]'); end $$;
drop policy if exists "staff members see" on members;
create policy "staff members see" on members for select to authenticated using ((select staff_can('mem') and staff_act('contact')));

create or replace function club_get() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not is_admin() then raise exception 'not allowed'; end if; return (select to_jsonb(s) - 'id' from club_set s) || jsonb_build_object('acts', staff_acts_me(), 'me', staff_name()); end $$;
create or replace function club_put(d jsonb) returns text language plpgsql security definer set search_path = public as $$
declare f numeric; o boolean; begin if not is_owner() then raise exception 'not allowed'; end if;
  select case when d ? 'transfer_fee' then nullif(d->>'transfer_fee', '')::numeric else transfer_fee end, coalesce((d->>'transfer_on')::boolean, transfer_on) into f, o from club_set;
  if f is not null and f not between 0 and 10000 then return 'bad'; end if; if o and f is null then return 'fee'; end if;
  update club_set set transfer_on = o, transfer_fee = f, pt_self = coalesce((d->>'pt_self')::boolean, pt_self), mail_book = coalesce((d->>'mail_book')::boolean, mail_book), who = staff_name(), updated_at = now();
  insert into staff_log(who, act, detail) values (staff_name(), 'club:update', d); return 'ok'; end $$;

-- شرط النقل الذي تقرؤه العضوات في المنصة: يتبع زر اللوحة وحده، ولا يكشف إلا «مسموح أو ممنوع»
create or replace function club_tr() returns boolean language sql stable security definer set search_path = public as $$ select coalesce((select transfer_on and transfer_fee is not null from club_set), false) $$;
create or replace function club_terms() returns jsonb language sql stable security definer set search_path = public as $$ select jsonb_build_object('tr', club_tr()) $$;
create or replace function terms_mark() returns trigger language plpgsql security definer set search_path = public as $$
begin if tg_op = 'UPDATE' then new.terms_tr := old.terms_tr; elsif tg_table_name = 'requests' or new.terms_tr is null then new.terms_tr := club_tr(); end if; return new; end $$;
drop trigger if exists terms_mark on requests; create trigger terms_mark before insert or update on requests for each row execute function terms_mark();
drop trigger if exists terms_mark on receipts; create trigger terms_mark before insert or update on receipts for each row execute function terms_mark();

-- ===== الإيصالات والدفعات. الإيصال القديم مدفوع كله، والجديد تُسجَّل دفعاته ويظهر الباقي =====
create or replace function rcp_paid(r receipts) returns numeric language sql stable security definer set search_path = public as $$
  select case when not r.split then r.price else coalesce((select sum(amount) from receipt_pays p where p.receipt_id = r.id), 0) end $$;
create or replace function rcp_pays(r bigint, tot numeric, ps jsonb) returns text language plpgsql security definer set search_path = public as $$
declare p jsonb; s numeric := 0; n int := 0; m text; a numeric; begin
  for p in select * from jsonb_array_elements(coalesce(ps, '[]')) loop a := round((p->>'amount')::numeric, 2); continue when coalesce(a, 0) = 0;
    if a < 0 or length(coalesce(p->>'pay', '')) < 2 then return 'pay'; end if; if regexp_replace(coalesce(p->>'ref', ''), '\D', '', 'g') ~ '^[0-9]{12,}$' then return 'ref'; end if;
    s := s + a; n := n + 1; m := p->>'pay'; if s > tot then return 'over'; end if;
    if r is not null then insert into receipt_pays(receipt_id, pay, amount, ref, who) values (r, p->>'pay', a, nullif(trim(p->>'ref'), ''), staff_name()); end if; end loop;
  if r is not null then update receipts set pay = case when n = 0 then null when n = 1 then m else 'عدة طرق' end where id = r; end if; return 'ok'; end $$;
create or replace function rcp_new(m members, kd text, tot numeric, ps jsonb, nm text, f date, e date, nt text default null) returns bigint language plpgsql security definer set search_path = public as $$
declare i bigint; begin insert into receipts(member_id, name, plan, plan_name, price, start_date, end_date, kind, split, seller, note) values (m.id, m.name, m.plan, nm, tot, f, greatest(e, f), kd, true, staff_name(), nt) returning id into i;
  perform rcp_pays(i, tot, ps); return i; end $$;
create or replace function receipt_pay(rid bigint, p jsonb) returns text language plpgsql security definer set search_path = public as $$
declare r receipts; o numeric; x text; begin if not staff_act('sell') then raise exception 'not allowed'; end if;
  select * into r from receipts where id = rid for update; if not found or r.void or not r.split then return 'gone'; end if; o := r.price - rcp_paid(r); if o <= 0 then return 'paid'; end if;
  x := rcp_pays(null, o, jsonb_build_array(p)); if x <> 'ok' then return x; end if; if coalesce((p->>'amount')::numeric, 0) <= 0 then return 'pay'; end if;
  insert into receipt_pays(receipt_id, pay, amount, ref, who) values (rid, p->>'pay', round((p->>'amount')::numeric, 2), nullif(trim(p->>'ref'), ''), staff_name());
  update receipts set pay = case when (select count(distinct pay) from receipt_pays where receipt_id = rid) = 1 then p->>'pay' else 'عدة طرق' end where id = rid; return 'ok'; end $$;
create or replace function receipt(t text) returns json language sql stable security definer set search_path = public as $$ /*club*/
  select json_build_object('no', id, 'name', name, 'plan', plan, 'plan_name', plan_name, 'price', price, 'pay', pay,
    'start', start_date, 'end', end_date, 'member', member_id, 'void', void, 'at', created_at, 'kind', kind, 'list', list_price, 'disc', disc, 'disc_name', disc_name, 'payer', payer, 'tr', coalesce(terms_tr, false),
    'owed', price - rcp_paid(r), 'pays', (select json_agg(json_build_object('pay', p.pay, 'amount', p.amount, 'at', p.at) order by p.id) from receipt_pays p where p.receipt_id = r.id))
  from receipts r where token = t and length(t) = 36 $$;
create or replace function day_due(d date) returns numeric language sql stable security definer set search_path = public as $$ /*club*/
  select coalesce((select sum(price) from receipts r where not void and not split and (created_at at time zone 'Asia/Riyadh')::date = d and not rcp_online(r)), 0) + coalesce((select sum(p.amount) from receipt_pays p join receipts r on r.id = p.receipt_id where not r.void and (p.at at time zone 'Asia/Riyadh')::date = d), 0)
    + coalesce((select sum(total) from shop_orders where status = 'done' and paid_at is null and (closed_at at time zone 'Asia/Riyadh')::date = d), 0) $$;
create or replace function day_money(d date) returns jsonb language plpgsql stable security definer set search_path = public as $$ /*club*/
begin if not staff_can('day') then raise exception 'not allowed'; end if;
  if not is_owner() and d not in (ksa_day(), ksa_day() - 1) then return '{"r":"old"}'; end if;
  return (with r as (select z.id, z.plan_name, z.pay, z.price, z.created_at, z.kind, rcp_online(z) o from receipts z where not z.void and not z.split and (z.created_at at time zone 'Asia/Riyadh')::date = d
        union all select z.id, z.plan_name, p.pay, p.amount, p.at, z.kind, false from receipt_pays p join receipts z on z.id = p.receipt_id where not z.void and (p.at at time zone 'Asia/Riyadh')::date = d),
      s as (select z.*, z.paid_at is not null o from shop_orders z where z.status = 'done' and (z.closed_at at time zone 'Asia/Riyadh')::date = d)
    select jsonb_build_object('today', ksa_day(), 'due', day_due(d),
    'subs', coalesce((select jsonb_agg(x) from (select coalesce(pay, '') pay, count(*) n, sum(price) s from r where not o group by 1 order by 3 desc) x), '[]'),
    'kinds', coalesce((select jsonb_agg(x) from (select kind, count(*) n, sum(price) s from r where not o and kind <> 'plan' group by 1 order by 3 desc) x), '[]'),
    'shop', (select jsonb_build_object('n', count(*), 's', coalesce(sum(total), 0)) from s where not o),
    'online', (select jsonb_build_object('n', count(*), 's', coalesce(sum(p), 0)) from (select price p from r where o union all select total from s where o) x),
    'void', (select count(*) from receipts z where z.void and (z.created_at at time zone 'Asia/Riyadh')::date = d),
    'owed', (select coalesce(sum(price - rcp_paid(z)), 0) from receipts z where not void and split and (created_at at time zone 'Asia/Riyadh')::date = d),
    'lines', coalesce((select jsonb_agg(x order by x.at) from (select id, plan_name t, pay, price s, to_char(created_at at time zone 'Asia/Riyadh', 'HH24:MI') at, 'r' k, o on_, kind from r
      union all select id, null, null, total, to_char(closed_at at time zone 'Asia/Riyadh', 'HH24:MI'), 's', o, null from s) x), '[]'),
    'close', (select to_jsonb(c) from day_close c where c.day = d))); end $$;

-- ===== الخصومات والأكواد =====
create or replace function disc_ok(x discounts, pk text, mid bigint) returns text language sql stable security definer set search_path = public as $$
  select case when not x.active then 'off' when x.from_d > ksa_day() then 'soon' when x.to_d < ksa_day() then 'ended' when x.dows is not null and not extract(dow from ksa_day())::int = any(x.dows) then 'day' when x.packs is not null and not pk = any(x.packs) then 'pack'
    when x.max_n is not null and (select count(*) from discount_uses where disc_id = x.id) >= x.max_n then 'used' when x.max_one is not null and mid is not null and (select count(*) from discount_uses where disc_id = x.id and member_id = mid) >= x.max_one then 'mine' else 'ok' end $$;
create or replace function disc_cut(x discounts, p numeric) returns numeric language sql immutable set search_path = public as $$ select least(p, round(case x.k when 'pct' then p * x.v / 100 else x.v end, 2)) $$;
create or replace function disc_list() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not staff_can('mem') then raise exception 'not allowed'; end if;
  return coalesce((select jsonb_agg((case when is_owner() then to_jsonb(x) else to_jsonb(x) - 'code' - 'who' - 'max_n' || jsonb_build_object('coded', x.code is not null) end) || jsonb_build_object('n', (select count(*) from discount_uses u where u.disc_id = x.id), 'cut', (select coalesce(sum(r.disc), 0) from receipts r where r.disc_id = x.id and not r.void)) order by x.active desc, x.id desc) from discounts x), '[]'); end $$;
create or replace function disc_save(i bigint, d jsonb) returns text language plpgsql security definer set search_path = public as $$
declare c text := nullif(upper(trim(d->>'code')), ''); kk text := d->>'k'; vv numeric := (d->>'v')::numeric; nm text := trim(d->>'name'); f date := nullif(d->>'from_d', '')::date; t date := nullif(d->>'to_d', '')::date; w int[]; ps text[]; a boolean := coalesce((d->>'active')::boolean, true); begin
  if not is_owner() then raise exception 'not allowed'; end if; if length(coalesce(nm, '')) not between 2 and 60 then return 'name'; end if;
  if kk not in ('pct','fix') or vv is null or vv <= 0 or (kk = 'pct' and vv > 100) then return 'value'; end if; if c is not null and c !~ '^[A-Z0-9]{3,20}$' then return 'code'; end if; if t < f then return 'dates'; end if;
  if c is not null and a and exists (select 1 from discounts where code = c and active and id is distinct from i) then return 'taken'; end if;
  select array_agg(x::int) into w from jsonb_array_elements_text(coalesce(nullif(d->'dows', 'null'), '[]')) x; select array_agg(x) into ps from jsonb_array_elements_text(coalesce(nullif(d->'packs', 'null'), '[]')) x where x in (select id from packages);
  if i is null then insert into discounts(name, k, v, code, max_n, max_one, from_d, to_d, dows, packs, note, active, who) values (nm, kk, vv, c, nullif(d->>'max_n', '')::int, nullif(d->>'max_one', '')::int, f, t, w, ps, nullif(trim(d->>'note'), ''), a, staff_name());
  else update discounts set name = nm, k = kk, v = vv, code = c, max_n = nullif(d->>'max_n', '')::int, max_one = nullif(d->>'max_one', '')::int, from_d = f, to_d = t, dows = w, packs = ps, note = nullif(trim(d->>'note'), ''), active = a where id = i; if not found then return 'gone'; end if; end if;
  insert into staff_log(who, act, name, detail) values (staff_name(), 'discounts:' || case when i is null then 'insert' else 'update' end, nm, jsonb_build_object('price', vv)); return 'ok'; end $$;
create or replace function disc_del(i bigint) returns text language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if; if exists (select 1 from discount_uses where disc_id = i) then update discounts set active = false where id = i; return 'off'; end if; delete from discounts where id = i; return 'ok'; end $$;
-- تكتب الزائرة الكود في نموذج الطلب، فترى السعر بعده. ولا تُعرض الأكواد لأحد
create or replace function disc_check(c text, pk text) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare x discounts; k packages; r text; p numeric; begin select * into x from discounts where code = upper(trim(c)) and active; if not found then return '{"r":"none"}'; end if; select * into k from packages where id = pk and shown; if not found then return '{"r":"pack"}'; end if;
  r := disc_ok(x, pk, null); if r <> 'ok' then return jsonb_build_object('r', r); end if; p := package_price(k); return jsonb_build_object('r', 'ok', 'name', x.name, 'cut', disc_cut(x, p), 'price', p - disc_cut(x, p)); end $$;

-- ===== الباقات =====
create or replace function pack_open(k packages) returns boolean language sql stable set search_path = public as $$ select k.shown and coalesce(k.from_d <= ksa_day(), true) and coalesce(k.to_d >= ksa_day(), true) $$;
create or replace function pack_end(k packages, s date) returns date language sql stable set search_path = public as $$ select case when k.days is not null then s + k.days - 1 else (s + make_interval(months => coalesce(k.months, 1)))::date - 1 end $$;
create or replace function packs() returns jsonb language sql stable security definer set search_path = public as $$ /*club*/
  select coalesce(jsonb_agg(case when not pack_open(p) and not is_owner() then jsonb_build_object('id', id, 'shown', false) else jsonb_build_object('id', id, 'name', name, 'price', price, 'offer', case when offer_until > now() then offer_price end, 'until', case when offer_until > now() then offer_until end, 'months', months, 'cat', cat, 'sessions', sessions, 'inbody', inbody, 'fd', freeze_days, 'ft', freeze_times, 'shown', shown,
    'about', about, 'color', color, 'img', img, 'days', days, 'start_max', start_max, 'bk_day', bk_day, 'bk_week', bk_week, 'bk_month', bk_month, 'scans_day', scans_day, 'from_d', from_d, 'to_d', to_d, 'aud', aud, 'open', pack_open(p))
    || case when is_admin() then jsonb_build_object('cap', cap, 'n', (select count(*) from members m where m.plan = p.id and m.status <> 'cancelled' and m.end_date >= ksa_day())) else '{}' end end order by sort, id), '[]') from packages p $$;
create or replace function pack_save(i text, d jsonb) returns text language plpgsql security definer set search_path = public as $$ /*club*/
declare k text := i; nm text := trim(d->>'name'); pr numeric := (d->>'price')::numeric; op numeric := (d->>'offer')::numeric; ou timestamptz := (d->>'until')::timestamptz; s int := nullif((d->>'sessions')::int, 0); mo int := (d->>'months')::int; fd int := coalesce((d->>'fd')::int, 0); ft int := coalesce((d->>'ft')::int, 0); ib int := nullif((d->>'inbody')::int, 0); begin
  if not is_owner() then raise exception 'not allowed'; end if;
  if nm is null or length(nm) not between 2 and 40 then return 'name'; end if;
  if pr is null or pr not between 1 and 99999 or mo is null or mo not between 1 and 24 or fd not between 0 and 120 or ft not between 0 and 20 or coalesce(s, 1) not between 1 and 200 or coalesce(ib, 1) not between 1 and 50 or (fd > 0) <> (ft > 0) then return 'bad'; end if;
  if op is not null and (op < 1 or op >= pr or ou is null or ou < now()) then return 'offer'; end if;
  if nullif(d->>'to_d', '')::date < nullif(d->>'from_d', '')::date then return 'dates'; end if;
  if k is null then select 'x' || (coalesce(max(substr(id, 2)::int), 0) + 1) into k from packages where id ~ '^x[0-9]+$'; if (select count(*) from packages) >= 40 then return 'many'; end if;
    insert into packages(id, name, price, freeze_days, freeze_times, sessions, inbody, offer_price, offer_until, months, cat, shown, sort) values (k, nm, pr, fd, ft, s, ib, op, case when op is null then null else ou end, mo, case when s is null then 'اشتراك جماعي' else 'تدريب شخصي' end, coalesce((d->>'shown')::boolean, true), 100 + substr(k, 2)::int);
  else update packages set name = nm, price = pr, freeze_days = fd, freeze_times = ft, sessions = s, inbody = ib, offer_price = op, offer_until = case when op is null then null else ou end, months = mo, shown = coalesce((d->>'shown')::boolean, shown) where id = k; if not found then return 'gone'; end if; end if;
  if d ? 'aud' then update packages set cat = coalesce(nullif(trim(d->>'cat'), ''), cat), about = nullif(trim(d->>'about'), ''), color = nullif(d->>'color', ''), img = nullif(d->>'img', ''), days = nullif(d->>'days', '')::int, start_max = nullif(d->>'start_max', '')::int, bk_day = nullif(d->>'bk_day', '')::int, bk_week = nullif(d->>'bk_week', '')::int,
    bk_month = nullif(d->>'bk_month', '')::int, scans_day = nullif(d->>'scans_day', '')::int, cap = nullif(d->>'cap', '')::int, from_d = nullif(d->>'from_d', '')::date, to_d = nullif(d->>'to_d', '')::date, aud = d->>'aud' where id = k; end if;
  insert into staff_log(who, act, name, detail) values (staff_name(), 'packages:' || case when i is null then 'insert' else 'update' end, nm, jsonb_build_object('price', coalesce(op, pr))); return 'ok'; end $$;
-- لمن هذه الباقة: الكل، أو الجديدة، أو صاحبة الاشتراك الساري، أو من انتهى اشتراكها
create or replace function pack_for(k packages, m members) returns boolean language sql stable set search_path = public as $$
  select case k.aud when 'new' then m.id is null when 'now' then m.id is not null and m.status <> 'cancelled' and m.end_date >= ksa_day() when 'back' then m.id is not null and (m.status = 'cancelled' or m.end_date < ksa_day()) else true end $$;
create or replace function pack_full(k packages, mid bigint) returns boolean language sql stable security definer set search_path = public as $$
  select k.cap is not null and (select count(*) from members m where m.plan = k.id and m.status <> 'cancelled' and m.end_date >= ksa_day() and m.id is distinct from mid) >= k.cap $$;
create or replace function request_price_guard() returns trigger language plpgsql security definer set search_path = public as $$ /*club*/
declare k packages; m members; x discounts; begin
  if new.paid_at is not null then return new; end if; select * into k from packages where id = new.package_id; if not found or not pack_open(k) then raise exception 'الباقة غير متاحة'; end if;
  select * into m from members where phone = new.phone or lower(email) = lower(new.email) order by phone = new.phone desc nulls last limit 1;
  if not pack_for(k, m) then raise exception 'audience'; end if; if pack_full(k, m.id) then raise exception 'full'; end if;
  new.package_name := k.name; new.price := package_price(k); new.list_price := null; new.disc_id := null;
  if nullif(trim(new.code), '') is not null then new.code := upper(trim(new.code)); select * into x from discounts where code = new.code and active;
    if found and disc_ok(x, k.id, m.id) = 'ok' then new.list_price := new.price; new.price := new.price - disc_cut(x, new.price); new.disc_id := x.id; else new.code := null; end if; else new.code := null; end if;
  return new; end $$;
create or replace function request_disc() returns trigger language plpgsql security definer set search_path = public as $$
begin if tg_op = 'INSERT' then if new.disc_id is not null then insert into discount_uses(disc_id, request_id) values (new.disc_id, new.id); end if; elsif new.status = 'rejected' then delete from discount_uses where request_id = new.id and receipt_id is null; end if; return null; end $$;
drop trigger if exists request_disc on requests; create trigger request_disc after insert or update of status on requests for each row execute function request_disc();

-- ===== بيع الباقة: مشتركة جديدة أو تجديد أو قبول طلب. go=false يحسب ولا يحفظ =====
create or replace function sale(d jsonb, go boolean default false) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare k packages; m members; x discounts; q requests; base numeric; cut numeric := 0; tot numeric; dn text; di bigint; s date; f date; e date; ren boolean; w text[] := '{}'; r text; lf int; v numeric; rid bigint; nm text; ph text; em text; st int; online boolean := false; begin
  if not staff_act('sell') then raise exception 'not allowed'; end if;
  select * into k from packages where id = d->>'plan'; if not found then return '{"r":"plan"}'; end if;
  if d->>'mid' is not null then select * into m from members where id = (d->>'mid')::bigint for update; if not found then return '{"r":"gone"}'; end if; end if;
  if d->>'req' is not null then select * into q from requests where id = (d->>'req')::bigint for update; if not found or q.status <> 'new' then return '{"r":"req"}'; end if; online := q.paid_at is not null and q.package_id = k.id; end if;
  ren := m.id is not null and m.status <> 'cancelled' and m.end_date >= ksa_day();
  f := case when ren then m.end_date + 1 else coalesce(nullif(d->>'start', '')::date, ksa_day()) end; s := case when ren then m.start_date else f end; e := pack_end(k, f);
  if not ren and (f < ksa_day() - 30 or f > ksa_day() + coalesce(k.start_max, 90)) then return jsonb_build_object('r', 'start', 'n', coalesce(k.start_max, 90)); end if;
  if not pack_open(k) then w := w || 'closed'::text; end if; if not pack_for(k, m) then w := w || ('aud_' || k.aud); end if; if pack_full(k, m.id) then if not is_owner() then return '{"r":"full"}'; end if; w := w || 'full'::text; end if;
  lf := case when m.id is not null then pt_left(m.id) end; base := package_price(k);
  if online then base := coalesce(q.list_price, q.price); cut := base - q.price; di := q.disc_id;
  elsif q.disc_id is not null and q.package_id = k.id then select * into x from discounts where id = q.disc_id; cut := disc_cut(x, base); dn := x.name; di := x.id;
  elsif d->>'disc' is not null or nullif(trim(d->>'code'), '') is not null then
    if d->>'disc' is not null then select * into x from discounts where id = (d->>'disc')::bigint; else select * into x from discounts where code = upper(trim(d->>'code')) and active; end if; if not found then return '{"r":"disc","why":"none"}'; end if;
    r := disc_ok(x, k.id, m.id); if r <> 'ok' then return jsonb_build_object('r', 'disc', 'why', r); end if; cut := disc_cut(x, base); dn := x.name; di := x.id;
  elsif coalesce(nullif(d->>'off', '')::numeric, 0) > 0 then if not staff_act('disc') then return '{"r":"no_disc"}'; end if; v := (d->>'off')::numeric;
    cut := least(base, round(case when d->>'off_k' = 'pct' then base * least(v, 100) / 100 else v end, 2)); dn := nullif(trim(d->>'off_why'), ''); if go and length(coalesce(dn, '')) < 2 then return '{"r":"why"}'; end if; end if;
  tot := base - cut; if not online then r := rcp_pays(null, tot, d->'pays'); if r <> 'ok' then return jsonb_build_object('r', r); end if; end if;
  if not go then return jsonb_build_object('r', 'ok', 'base', base, 'cut', cut, 'tot', tot, 'vat', round(tot * 15 / 115, 2), 'ren', ren, 'from', f, 'end', e, 'warn', to_jsonb(w), 'left', case when k.sessions is not null and lf > 0 then lf end, 'online', online, 'dn', dn); end if;
  nm := regexp_replace(trim(coalesce(d->>'name', m.name)), '\s+', ' ', 'g'); ph := nullif(trim(coalesce(d->>'phone', m.phone)), ''); em := nullif(lower(trim(coalesce(d->>'email', m.email))), '');
  if length(nm) not between 2 and 60 then return '{"r":"name"}'; end if; if ph !~ '^05[0-9]{8}$' then return '{"r":"phone"}'; end if; if em !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$' then return '{"r":"email"}'; end if; if ph is null and em is null then return '{"r":"contact"}'; end if;
  if m.id is null and exists (select 1 from members where phone = ph) then return jsonb_build_object('r', 'exists', 'id', (select id from members where phone = ph)); end if;
  st := case when k.sessions is not null and (d->>'carry')::boolean and lf > 0 then k.sessions + lf end;
  if m.id is null then insert into members(name, phone, email, plan, start_date, end_date, note, sessions_total) values (nm, ph, em, k.id, s, e, nullif(trim(d->>'note'), ''), st) returning * into m;
  else update members set name = nm, phone = ph, email = em, plan = k.id, start_date = s, end_date = e, status = case when ren then status else 'active' end, cycle = cycle + 1, freeze_used = 0, sessions_total = st where id = m.id returning * into m;
    if not ren then update member_moves set state = 'done' where member_id = m.id and state <> 'done'; end if; end if;
  insert into receipts(member_id, name, plan, plan_name, price, pay, start_date, end_date, split, list_price, disc, disc_id, disc_name, seller, payer, terms_tr, note) values (m.id, nm, k.id, k.name, tot, case when online then q.pay end, f, e, not online, base, cut, di, dn, staff_name(), nullif(trim(d->>'payer'), ''), case when q.id is not null then coalesce(q.terms_tr, false) end, nullif(left(trim(d->>'rnote'), 200), '')) returning id into rid;
  if not online then perform rcp_pays(rid, tot, d->'pays'); end if;
  if q.id is not null then update requests set status = 'approved', member_id = m.id where id = q.id; end if;
  if di is not null then update discount_uses set receipt_id = rid, member_id = m.id where request_id = q.id and disc_id = di; if not found then insert into discount_uses(disc_id, member_id, receipt_id) values (di, m.id, rid); end if; end if;
  return jsonb_build_object('r', 'ok', 'id', m.id, 'rid', rid, 'tot', tot); end $$;

-- ===== التجميد والتمديد بتاريخين، ضمن الباقة أو إضافيًا بمقابل =====
create or replace function freeze_tick() returns int language plpgsql security definer set search_path = public as $$
declare v record; n int := 0; begin
  if not exists (select 1 from member_moves where kind = 'freeze' and not undone and (state = 'plan' and from_d <= ksa_day() or state = 'on' and to_d < ksa_day())) then return 0; end if; perform set_config('glow.sys', '1', true);
  for v in select * from member_moves where kind = 'freeze' and not undone and state = 'plan' and from_d <= ksa_day() for update loop update members set status = 'frozen' where id = v.member_id and status = 'active'; update member_moves set state = 'on' where id = v.id; n := n + 1; end loop;
  for v in select * from member_moves where kind = 'freeze' and not undone and state = 'on' and to_d < ksa_day() for update loop update members set status = 'active' where id = v.member_id and status = 'frozen'; update member_moves set state = 'done' where id = v.id; n := n + 1; end loop;
  perform set_config('glow.sys', '', true); return n; end $$;
create or replace function alter_plan(d jsonb, go boolean default false) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare m members; k packages; kd text := d->>'k'; f date; t date; n int; x boolean := coalesce((d->>'extra')::boolean, false); am numeric := coalesce(nullif(d->>'amount', '')::numeric, 0); w text := nullif(trim(d->>'why'), ''); fn int; fs int; st text; u bigint; i bigint; rid bigint; r text; p jsonb; begin
  if not staff_act('move') then raise exception 'not allowed'; end if; if (x or am > 0) and not staff_act('extra') then return '{"r":"no_extra"}'; end if;
  perform freeze_tick(); select * into m from members where id = (d->>'mid')::bigint for update; if not found then return '{"r":"gone"}'; end if; select * into k from packages where id = m.plan;
  if m.status = 'cancelled' or m.end_date < ksa_day() - 30 then return '{"r":"not_active"}'; end if; if am < 0 or am > 100000 then return '{"r":"bad"}'; end if;
  select count(*), coalesce(sum(days), 0) into fn, fs from usage_log where member_id = m.id and cycle = m.cycle and kind = 'freeze' and not undone;
  if kd = 'freeze' then f := (d->>'from')::date; t := (d->>'to')::date; n := t - f + 1;
    if f is null or t is null or n < 1 or n > 120 or f < ksa_day() - 30 or f > m.end_date or f < m.start_date then return '{"r":"dates"}'; end if;
    if exists (select 1 from member_moves v where v.member_id = m.id and v.kind = 'freeze' and not v.undone and v.from_d <= t and v.to_d >= f) or (m.status = 'frozen' and t >= ksa_day()) then return '{"r":"overlap"}'; end if;
    if not x then if k.freeze_times = 0 then return '{"r":"no_freeze"}'; end if; if fn >= k.freeze_times then return '{"r":"times"}'; end if; if fs + n > k.freeze_days then return jsonb_build_object('r', 'days', 'left', k.freeze_days - fs); end if; end if;
    st := case when f > ksa_day() then 'plan' when t >= ksa_day() then 'on' else 'done' end;
  elsif kd = 'extend' then n := (d->>'n')::int; if n is null or n not between 1 and 365 then return '{"r":"bad"}'; end if; f := m.end_date + 1; t := m.end_date + n; st := 'done'; if go and length(coalesce(w, '')) < 2 then return '{"r":"why"}'; end if;
  else return '{"r":"bad"}'; end if;
  if not go then return jsonb_build_object('r', 'ok', 'n', n, 'was', m.end_date, 'end', m.end_date + n, 'st', st, 'left', k.freeze_days - fs - case when kd = 'freeze' and not x then n else 0 end, 'times', k.freeze_times - fn - case when kd = 'freeze' and not x then 1 else 0 end,
    'books', (select count(*) from bookings b where b.member_id = m.id and kd = 'freeze' and b.day between greatest(f, ksa_day()) and t)); end if;
  p := jsonb_build_object('status', m.status, 'end_date', m.end_date, 'freeze_used', m.freeze_used, 'sessions_total', m.sessions_total);
  if am > 0 then r := rcp_pays(null, am, d->'pays'); if r <> 'ok' then return jsonb_build_object('r', r); end if; rid := rcp_new(m, 'alter', am, d->'pays', case kd when 'freeze' then 'تجميد إضافي' else 'تمديد' end || ' ' || n || ' يومًا', f, t, w); end if;
  if kd = 'freeze' and not x then insert into usage_log(member_id, cycle, kind, days) values (m.id, m.cycle, 'freeze', n) returning id into u; p := p || jsonb_build_object('use', u); end if;
  if kd = 'freeze' then perform book_drop(b.class_id, b.day, b.member_id) from bookings b where b.member_id = m.id and b.day between greatest(f, ksa_day()) and t; end if;
  update members set end_date = end_date + n, status = case when st = 'on' then 'frozen' else status end, freeze_used = freeze_used + case when kd = 'freeze' and not x then n else 0 end where id = m.id;
  insert into member_moves(member_id, kind, n, why, prev, who, from_d, to_d, extra, receipt_id, state) values (m.id, kd, n, w, p, staff_name(), f, t, x, rid, st) returning id into i;
  return jsonb_build_object('r', 'ok', 'id', i, 'rid', rid); end $$;
-- إنهاء التجميد قبل موعده. back: ترجع الأيام التي لم تُستعمل إلى رصيدها وتُنقص من نهايتها
create or replace function freeze_end(mid bigint, back boolean default true) returns jsonb language plpgsql security definer set search_path = public as $$
declare m members; v member_moves; g int := 0; begin if not staff_act('move') then raise exception 'not allowed'; end if;
  select * into m from members where id = mid for update; if not found or m.status = 'cancelled' and not is_owner() then return '{"r":"gone"}'; end if;
  select * into v from member_moves where member_id = mid and kind = 'freeze' and not undone and state in ('on','plan') order by state = 'on' desc, from_d limit 1 for update;
  if v.id is not null then g := case when back then v.to_d - greatest(ksa_day(), v.from_d) + 1 else 0 end; g := greatest(0, least(g, v.n));
    update member_moves set state = 'done', to_d = case when g > 0 then to_d - g else to_d end, n = v.n - g where id = v.id; if v.n - g = 0 then update member_moves set undone = true where id = v.id; end if;
    if g > 0 and not v.extra then update usage_log set days = days - g, undone = (days - g <= 0) where id = (v.prev->>'use')::bigint; end if; end if;
  update members set status = 'active', end_date = end_date - g, freeze_used = greatest(0, freeze_used - case when v.extra then 0 else g end) where id = mid;
  if g > 0 then insert into member_moves(member_id, kind, n, prev, who) values (mid, 'resume', g, jsonb_build_object('end_date', m.end_date, 'status', m.status), staff_name()); end if;
  return jsonb_build_object('r', 'ok', 'n', g); end $$;
create or replace function use_member(mid bigint, what text, d int default null) returns text language plpgsql security definer set search_path = public, extensions as $$ /*club*/
declare m members; k packages; n int; s int; top int; today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  if not staff_can('mem') or (what = 'freeze' and not staff_act('move')) then raise exception 'not allowed'; end if;
  select * into m from members where id = mid for update;
  if not found then return 'gone'; end if;
  select * into k from packages where id = m.plan;
  if m.status <> 'active' or m.end_date < today then return 'not_active'; end if;
  select count(*), coalesce(sum(days), 0) into n, s from usage_log where member_id = mid and cycle = m.cycle and kind = what and not undone;
  if what = 'freeze' then
    if d is null or d < 1 then return 'bad'; end if;
    if k.freeze_times = 0 then return 'no_freeze'; end if;
    if n >= k.freeze_times then return 'times'; end if;
    if s + d > k.freeze_days then return 'days'; end if;
    update members set status = 'frozen', end_date = end_date + d, freeze_used = s + d where id = mid;
  elsif what in ('pt', 'inbody') then
    if m.start_date > today then return 'not_active'; end if;
    top := case what when 'pt' then case when k.sessions is null then null else coalesce(m.sessions_total, k.sessions) end else k.inbody end;
    if top is null then return 'not_in_plan'; end if;
    if n >= top then return 'none_left'; end if;
    d := null;
  else return 'bad'; end if;
  insert into usage_log(member_id, cycle, kind, days) values (mid, m.cycle, what, d);
  return 'ok';
end $$;
create or replace function room_move(mid bigint, k text, n int, why text default null) returns jsonb language plpgsql security definer set search_path = public, extensions as $$ /*club*/
declare m members; r text; p jsonb; u bigint; i bigint; l int; begin
  if not staff_act((case when k = 'sessions' then 'credit' else 'move' end)) then raise exception 'not allowed'; end if;
  select * into m from members where id = mid for update; if not found then return '{"r":"gone"}'; end if;
  p := jsonb_build_object('status', m.status, 'end_date', m.end_date, 'freeze_used', m.freeze_used, 'sessions_total', m.sessions_total);
  if k = 'freeze' then r := use_member(mid, 'freeze', n); if r <> 'ok' then return jsonb_build_object('r', r); end if;
    select max(id) into u from usage_log where member_id = mid and kind = 'freeze'; p := p || jsonb_build_object('use', u);
  elsif k = 'extend' then if n not between 1 and 60 then return '{"r":"bad"}'; end if; if coalesce(length(trim(why)), 0) < 2 then return '{"r":"why"}'; end if; if m.status = 'cancelled' then return '{"r":"not_active"}'; end if;
    update members set end_date = end_date + n where id = mid;
  elsif k = 'sessions' then l := pt_left(mid); if l is null then return '{"r":"not_in_plan"}'; end if; if n not between 0 and 100 then return '{"r":"bad"}'; end if;
    update members set sessions_total = coalesce(m.sessions_total, (select sessions from packages where id = m.plan)) + (n - l) where id = mid;
  else return '{"r":"bad"}'; end if;
  insert into member_moves(member_id, kind, n, why, prev, who) values (mid, k, n, nullif(trim(why), ''), p, staff_name()) returning id into i;
  return jsonb_build_object('r', 'ok', 'id', i); end $$;
create or replace function room_undo(i bigint) returns boolean language plpgsql security definer set search_path = public as $$ /*club*/
declare v member_moves; begin if not staff_can('mem') then raise exception 'not allowed'; end if;
  select * into v from member_moves where id = i and not undone and at > now() - interval '10 minutes' for update; if not found or v.kind = 'resume' then return false; end if;
  if exists (select 1 from member_moves where member_id = v.member_id and id > i and not undone) then return false; end if;
  if v.kind = 'extend' then update members set end_date = end_date - v.n where id = v.member_id;
  elsif v.kind = 'sessions' then update members set sessions_total = (v.prev->>'sessions_total')::int where id = v.member_id;
  else update members set status = case when v.state = 'on' or v.from_d is null then v.prev->>'status' else status end, end_date = end_date - v.n, freeze_used = (v.prev->>'freeze_used')::int where id = v.member_id and (status = 'frozen' or v.from_d is not null and v.state <> 'on'); if not found then return false; end if;
    update usage_log set undone = true where id = (v.prev->>'use')::bigint; end if;
  if v.receipt_id is not null then update receipts set void = true where id = v.receipt_id; end if;
  update member_moves set undone = true, state = 'done' where id = i; return true; end $$;

-- ===== نقل الباقة إلى مشتركة أخرى، برسم تحدده المديرة =====
create or replace function transfer_plan(d jsonb, go boolean default false) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare a members; b members; k packages; c club_set; dy date := coalesce(nullif(d->>'day', '')::date, ksa_day()); nm text; ph text; em text; lf int; r text; rid bigint; w text := nullif(trim(d->>'why'), ''); s date; begin
  if not staff_act('transfer') then raise exception 'not allowed'; end if; perform freeze_tick(); select * into c from club_set; if not c.transfer_on or c.transfer_fee is null then return '{"r":"off"}'; end if;
  select * into a from members where id = (d->>'from')::bigint for update; if not found then return '{"r":"gone"}'; end if; select * into k from packages where id = a.plan;
  if a.status <> 'active' then return jsonb_build_object('r', case when a.status = 'frozen' then 'frozen' else 'not_active' end); end if; if a.end_date < ksa_day() then return '{"r":"not_active"}'; end if;
  if exists (select 1 from member_moves where member_id = a.id and kind = 'freeze' and state = 'plan' and not undone) then return '{"r":"frozen"}'; end if;
  if exists (select 1 from transfers where from_id = a.id and from_cycle = a.cycle) then return '{"r":"done"}'; end if;
  if dy < ksa_day() or dy > a.end_date then return '{"r":"dates"}'; end if; lf := pt_left(a.id); if lf = 0 then return '{"r":"none_left"}'; end if; s := greatest(dy, a.start_date);
  if d->>'to' is not null then select * into b from members where id = (d->>'to')::bigint for update; if not found or b.id = a.id then return '{"r":"to"}'; end if;
    if b.status <> 'cancelled' and b.end_date >= ksa_day() then return '{"r":"has"}'; end if; end if;
  if not go then return jsonb_build_object('r', 'ok', 'fee', c.transfer_fee, 'days', a.end_date - s + 1, 'end', a.end_date, 'from', s, 'left', lf, 'books', (select count(*) from bookings x where x.member_id = a.id and x.day >= dy), 'owed', (select coalesce(sum(z.price - rcp_paid(z)), 0) from receipts z where z.member_id = a.id and z.split and not z.void),
      'fz', jsonb_build_object('d', k.freeze_days, 't', k.freeze_times)); end if;
  if length(coalesce(w, '')) < 2 then return '{"r":"why"}'; end if;
  if b.id is null then nm := regexp_replace(trim(coalesce(d->>'name', '')), '\s+', ' ', 'g'); ph := nullif(trim(d->>'phone'), ''); em := nullif(lower(trim(d->>'email')), '');
    if length(nm) not between 2 and 60 then return '{"r":"name"}'; end if; if ph !~ '^05[0-9]{8}$' then return '{"r":"phone"}'; end if; if em !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$' then return '{"r":"email"}'; end if; if ph is null and em is null then return '{"r":"contact"}'; end if;
    if exists (select 1 from members where phone = ph) then return jsonb_build_object('r', 'exists', 'id', (select id from members where phone = ph)); end if; end if;
  if c.transfer_fee > 0 then r := rcp_pays(null, c.transfer_fee, d->'pays'); if r <> 'ok' then return jsonb_build_object('r', r); end if;
    if (select coalesce(sum((p->>'amount')::numeric), 0) from jsonb_array_elements(coalesce(d->'pays', '[]')) p) <> c.transfer_fee then return '{"r":"unpaid"}'; end if; end if;
  if b.id is null then insert into members(name, phone, email, plan, start_date, end_date, sessions_total) values (nm, ph, em, a.plan, s, a.end_date, lf) returning * into b;
  else update members set plan = a.plan, start_date = s, end_date = a.end_date, status = 'active', cycle = cycle + 1, freeze_used = a.freeze_used, sessions_total = lf where id = b.id returning * into b; end if;
  -- ما استُعمل من التجميد والقياس ينتقل مع الباقة، فلا يبدأ من الصفر
  insert into usage_log(member_id, cycle, kind, days, at) select b.id, b.cycle, u.kind, u.days, u.at from usage_log u where u.member_id = a.id and u.cycle = a.cycle and u.kind in ('freeze','inbody') and not u.undone;
  perform book_drop(x.class_id, x.day, x.member_id) from bookings x where x.member_id = a.id and x.day >= dy;
  if c.transfer_fee > 0 then rid := rcp_new(b, 'transfer', c.transfer_fee, d->'pays', 'رسم نقل الباقة: ' || k.name, s, a.end_date); end if;
  insert into transfers(from_id, to_id, from_cycle, plan, day, end_date, sessions, fee, receipt_id, why, who) values (a.id, b.id, a.cycle, a.plan, dy, a.end_date, lf, c.transfer_fee, rid, w, staff_name());
  update members set status = case when dy <= ksa_day() then 'cancelled' else status end, end_date = greatest(start_date, dy - 1) where id = a.id;
  return jsonb_build_object('r', 'ok', 'id', b.id, 'rid', rid); end $$;

-- ===== الجدول: مدة للتكرار، وإلغاء يوم واحد، والضيفات، وحدود الحجز =====
create or replace function cls_on(c classes, d date) returns boolean language sql stable security definer set search_path = public as $$
  select (c.on_date = d or (c.on_date is null and c.day = extract(dow from d) and coalesce(c.from_d <= d, true) and coalesce(c.to_d >= d, true))) and not exists (select 1 from class_skips s where s.class_id = c.id and s.day = d) $$;
create or replace function cls_n(cid bigint, d date) returns int language sql stable security definer set search_path = public as $$
  select ((select count(*) from bookings where class_id = cid and day = d and st = 'in') + (select count(*) from class_guests where class_id = cid and day = d))::int $$;
create or replace function book_put(cid bigint, d date, mid bigint, own boolean) returns text language plpgsql security definer set search_path = public as $$ /*club*/
declare c classes; m members; k packages; n int; l int; s text; w date; begin
  select * into c from classes where id = cid for update; if not found or c.kind = 'o' or not cls_on(c, d) then return 'gone'; end if;
  if d < ksa_day() - 30 or d > ksa_day() + 60 then return 'gone'; end if;
  select * into m from members where id = mid; if not found then return 'gone'; end if;
  if m.status <> 'active' or d < m.start_date or d > m.end_date or exists (select 1 from member_moves v where v.member_id = mid and v.kind = 'freeze' and v.state <> 'done' and not v.undone and d between v.from_d and v.to_d) then return 'not_active'; end if;
  if exists (select 1 from bookings where class_id = cid and day = d and member_id = mid) then return 'dup'; end if;
  if c.kind = 'p' then l := pt_left(mid); if l is null then return 'not_in_plan'; end if;
    if l - (select count(*) from bookings b join classes x on x.id = b.class_id where b.member_id = mid and x.kind = 'p' and b.st = 'in' and b.came is null and b.day >= ksa_day()) <= 0 then return 'none_left'; end if; end if;
  if own and c.kind = 'g' then select * into k from packages where id = m.plan; w := d - extract(dow from d)::int;
    select count(*) filter (where b.day = d), count(*) filter (where b.day between w and w + 6), count(*) filter (where date_trunc('month', b.day) = date_trunc('month', d)) into n, l, k.sort from bookings b join classes x on x.id = b.class_id where b.member_id = mid and x.kind = 'g';
    if n >= k.bk_day then return 'lim_day'; end if; if l >= k.bk_week then return 'lim_week'; end if; if k.sort >= k.bk_month then return 'lim_month'; end if; end if;
  if own and c.cap_on is not null and (select count(*) from bookings where class_id = cid and day = d and st = 'in' and by_member) >= c.cap_on then return 'full_online'; end if;
  n := cls_n(cid, d);
  s := case when n < coalesce(case when c.kind = 'p' then coalesce(c.cap, 1) else c.cap end, 100000) then 'in' else 'wait' end; if own and c.kind = 'p' and s = 'wait' then return 'full'; end if;
  insert into bookings(class_id, day, member_id, st, by_member) values (cid, d, mid, s, own); return s; end $$;
create or replace function book_drop(cid bigint, d date, mid bigint) returns jsonb language plpgsql security definer set search_path = public as $$ /*club*/
declare b bookings; w bookings; c classes; n int; begin
  select * into c from classes where id = cid for update;
  delete from bookings where class_id = cid and day = d and member_id = mid returning * into b; if not found then return '{"r":"gone"}'; end if;
  if b.use_id is not null then update usage_log set undone = true where id = b.use_id; end if;
  if b.st = 'in' and d >= ksa_day() then n := cls_n(cid, d);
    if c.cap is null or n < c.cap then
      select x.* into w from bookings x join members m on m.id = x.member_id where x.class_id = cid and x.day = d and x.st = 'wait' and m.status = 'active' and d between m.start_date and m.end_date order by x.id limit 1;
      if found then update bookings set st = 'in' where id = w.id; end if; end if; end if;
  return jsonb_build_object('r', 'ok', 'up', (select name from members where id = w.member_id)); end $$;
-- كل حجز أُلغي يبقى أثره: من ألغته ومتى
create or replace function book_gone() returns trigger language plpgsql security definer set search_path = public as $$
declare c classes; begin if not exists (select 1 from members where id = old.member_id) then return null; end if; select * into c from classes where id = old.class_id;
  insert into booking_log(member_id, class_id, name, kind, day, start_at, st, own, by_) values (old.member_id, old.class_id, c.name, c.kind, old.day, c.start_at, old.st, old.by_member, case when current_setting('glow.self', true) = '1' then 'self' else staff_name() end); return null; end $$;
drop trigger if exists book_gone on bookings; create trigger book_gone after delete on bookings for each row execute function book_gone();
create or replace function cls_json(c classes, d date) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', c.id, 'kind', c.kind, 'name', c.name, 'name_en', c.name_en, 'at', to_char(c.start_at, 'HH24:MI'), 'mins', c.mins, 'cap', c.cap, 'team', c.team_id, 'coach', c.coach, 'once', c.on_date is not null, 'color', c.color, 'price', c.price, 'service', c.service_id, 'shown', c.shown, 'self', c.self, 'from_d', c.from_d, 'to_d', c.to_d, 'place', c.place, 'n', cls_n(c.id, d)) $$;
create or replace function room_day(d date) returns jsonb language plpgsql stable security definer set search_path = public as $$ /*club*/
begin if not staff_can('room') then raise exception 'not allowed'; end if;
  return jsonb_build_object('coaches', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'job', t.job) order by t.sort, t.id) from team t where t.kind = 'coach' and t.active), '[]'),
    'list', coalesce((select jsonb_agg(cls_json(c, d) || jsonb_build_object(
      'people', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'st', b.st, 'came', b.came, 'own', b.by_member, 'tags', i.tags, 'paid', b.receipt_id is not null) order by b.id) from bookings b join members m on m.id = b.member_id left join member_info i on i.member_id = m.id where b.class_id = c.id and b.day = d), '[]'),
      'guests', coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name, 'came', g.came, 'paid', (select price from receipts r where r.id = g.receipt_id)) order by g.id) from class_guests g where g.class_id = c.id and g.day = d), '[]'),
      'gone', coalesce((select jsonb_agg(jsonb_build_object('name', m.name, 'by', l.by_, 'at', l.at) order by l.id desc) from booking_log l join members m on m.id = l.member_id where l.class_id = c.id and l.day = d and not exists (select 1 from bookings b where b.class_id = c.id and b.day = d and b.member_id = m.id)), '[]')) order by c.start_at, c.id)
      from classes c where cls_on(c, d) and (c.on_date is not null or c.shown or c.kind in ('p','o') or is_owner())), '[]')); end $$;
create or replace function room_week(d date) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not staff_can('room') then raise exception 'not allowed'; end if;
  return jsonb_build_object('coaches', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name) order by t.sort, t.id) from team t where t.kind = 'coach' and t.active), '[]'),
    'list', coalesce((select jsonb_agg(cls_json(c, g.d) || jsonb_build_object('day', g.d, 'w', (select count(*) from bookings b where b.class_id = c.id and b.day = g.d and b.st = 'wait')) order by g.d, c.start_at, c.id)
      from (select d + i as d from generate_series(0, 6) i) g join classes c on cls_on(c, g.d) where c.shown or c.on_date is not null or c.kind in ('p','o') or is_owner()), '[]')); end $$;
create or replace function class_week(tk text) returns jsonb language plpgsql stable security definer set search_path = public as $$ /*club*/
declare mid bigint := class_mid(tk); begin if mid is null then return null; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'day', g.d, 'kind', c.kind, 'name', c.name, 'name_en', c.name_en, 'at', to_char(c.start_at, 'HH24:MI'), 'mins', c.mins, 'coach', coalesce(c.coach, (select t.name from team t where t.id = c.team_id)), 'team', c.team_id, 'cap', c.cap, 'color', c.color, 'img', c.img, 'price', c.price, 'place', c.place, 'about', c.about, 'about_en', c.about_en,
      'n', cls_n(c.id, g.d), 'opens', case when c.open_d is not null and g.d - c.open_d > ksa_day() then g.d - c.open_d end, 'closed', (g.d + c.start_at - make_interval(mins => coalesce(c.close_m, 0))) at time zone 'Asia/Riyadh' <= now(),
      'me', (select b.st from bookings b where b.class_id = c.id and b.day = g.d and b.member_id = mid)) order by g.d, c.start_at)
    from (select ksa_day() + i as d from generate_series(0, 60) i) g join classes c on cls_on(c, g.d) join members m on m.id = mid
    where (g.d <= ksa_day() + 6 or c.kind = 'e' or exists (select 1 from bookings b where b.class_id = c.id and b.day = g.d and b.member_id = mid)) and g.d between m.start_date and m.end_date and (g.d + c.start_at) at time zone 'Asia/Riyadh' > now()
      and ((c.kind in ('g','e') and c.shown) or (c.kind = 'p' and c.self and (select pt_self from club_set) and coalesce(pt_left(mid), 0) > 0) or exists (select 1 from bookings b where b.class_id = c.id and b.day = g.d and b.member_id = mid))), '[]'); end $$;
create or replace function class_set(tk text, cid bigint, d date, want boolean) returns text language plpgsql security definer set search_path = public as $$ /*club*/
declare mid bigint := class_mid(tk); c classes; t timestamptz; h int; r text; begin if mid is null then return 'login'; end if;
  select * into c from classes where id = cid; if not found or not cls_on(c, d) or not ((c.kind in ('g','e') and c.shown) or (c.kind = 'p' and c.self and (select pt_self from club_set))) or d not between ksa_day() and ksa_day() + (case when c.kind = 'e' then 60 else 6 end) then return 'gone'; end if;
  t := (d + c.start_at) at time zone 'Asia/Riyadh'; if t <= now() then return 'late'; end if;
  if not want then select coalesce(c.cancel_h, cancel_h) into h from club_rules;
    if t < now() + make_interval(hours => coalesce(h, 0)) and exists (select 1 from bookings where class_id = cid and day = d and member_id = mid and st = 'in') then return 'late_cancel'; end if;
    perform set_config('glow.self', '1', true); r := book_drop(cid, d, mid)->>'r'; perform set_config('glow.self', '', true); return r; end if;
  if c.open_d is not null and d - c.open_d > ksa_day() then return 'soon'; end if; if t - make_interval(mins => coalesce(c.close_m, 0)) <= now() then return 'closed'; end if;
  if c.kind = 'g' and not pack_classes(mid) then return 'no_classes'; end if;
  if miss_until(mid) is not null then return 'blocked'; end if;
  if (select count(*) from bookings where member_id = mid and day >= ksa_day()) >= 14 then return 'many'; end if;
  r := book_put(cid, d, mid, true); if r = 'in' and (select mail_book from club_set) then perform book_mail_to(cid, d, mid); end if; return r; end $$;
create or replace function book_mail_to(cid bigint, d date, mid bigint) returns boolean language plpgsql security definer set search_path = public as $$
declare b bookings; c classes; begin select * into b from bookings where class_id = cid and day = d and member_id = mid; if not found then return false; end if; select * into c from classes where id = cid;
  return club_mail(mid, 'book', b.id::text, case when b.st = 'in' then 'حجزكِ مؤكد' else 'أنتِ في قائمة الانتظار' end, 'أهلًا ' || (select name from members where id = mid) || E'،\n' || case when b.st = 'in' then 'حجزنا لكِ: ' else 'سجّلناكِ في الانتظار: ' end || c.name || E'.\n' || ar_day(d) || ' · ' || ar_time(c.start_at) || coalesce(' · ' || coalesce(c.coach, (select t.name from team t where t.id = c.team_id)), '') || coalesce(E'\n' || c.place, '') || E'\nإن تغيّر وقتكِ فألغي الحجز من حسابكِ.'); end $$;
create or replace function book_mail(cid bigint, d date, mid bigint) returns boolean language plpgsql security definer set search_path = public as $$
begin if not staff_can('room') then raise exception 'not allowed'; end if; return book_mail_to(cid, d, mid); end $$;
-- ضيفة تحضر حصة واحدة أو فعالية بلا اشتراك، ويصدر لها إيصال إن دفعت
create or replace function guest_add(cid bigint, d date, nm text, ph text, amount numeric, py text) returns jsonb language plpgsql security definer set search_path = public as $$
declare c classes; g bigint; rid bigint; tk text; begin if not staff_can('room') then raise exception 'not allowed'; end if; select * into c from classes where id = cid for update; if not found or c.kind = 'o' or not cls_on(c, d) then return '{"r":"gone"}'; end if;
  if length(trim(coalesce(nm, ''))) not between 2 and 60 then return '{"r":"name"}'; end if; if nullif(ph, '') is not null and ph !~ '^05[0-9]{8}$' then return '{"r":"phone"}'; end if; if cls_n(cid, d) >= coalesce(c.cap, 100000) then return '{"r":"full"}'; end if;
  if coalesce(amount, 0) > 0 then if length(coalesce(py, '')) < 2 then return '{"r":"pay"}'; end if;
    insert into receipts(name, plan, plan_name, price, start_date, end_date, kind, split, seller) values (trim(nm), 'guest', c.name, amount, d, d, case when c.kind = 'e' then 'event' else 'guest' end, true, staff_name()) returning id, token into rid, tk; perform rcp_pays(rid, amount, jsonb_build_array(jsonb_build_object('pay', py, 'amount', amount))); end if;
  insert into class_guests(class_id, day, name, phone, receipt_id, who) values (cid, d, trim(nm), nullif(ph, ''), rid, staff_name()) returning id into g; return jsonb_build_object('r', 'ok', 'id', g, 'token', tk); end $$;
create or replace function guest_set(i bigint, came_ boolean, del boolean default false) returns boolean language plpgsql security definer set search_path = public as $$
begin if not staff_can('room') then raise exception 'not allowed'; end if; if del then delete from class_guests where id = i; else update class_guests set came = came_ where id = i; end if; return found; end $$;
-- المشتركة تدفع ثمن فعالية ليست في باقتها
create or replace function book_pay(cid bigint, d date, mid bigint, amount numeric, py text) returns text language plpgsql security definer set search_path = public as $$
declare c classes; b bookings; m members; rid bigint; begin if not staff_can('room') then raise exception 'not allowed'; end if; select * into b from bookings where class_id = cid and day = d and member_id = mid for update; if not found then return 'gone'; end if; if b.receipt_id is not null then return 'paid'; end if;
  if coalesce(amount, 0) <= 0 or length(coalesce(py, '')) < 2 then return 'pay'; end if; select * into c from classes where id = cid; select * into m from members where id = mid;
  rid := rcp_new(m, 'event', amount, jsonb_build_array(jsonb_build_object('pay', py, 'amount', amount)), c.name, d, d); update bookings set receipt_id = rid where id = b.id; return 'ok'; end $$;

-- ===== الخدمات والمواعيد =====
create or replace function services_list() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not staff_can('room') then raise exception 'not allowed'; end if; return coalesce((select jsonb_agg(to_jsonb(s) || jsonb_build_object('n', (select count(*) from classes c where c.service_id = s.id and (c.on_date is null or c.on_date >= ksa_day()))) order by s.active desc, s.sort, s.id) from services s), '[]'); end $$;
create or replace function service_save(i bigint, d jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare s services; j bigint := i; begin if not is_owner() then raise exception 'not allowed'; end if; s := jsonb_populate_record(null::services, d); s.name := trim(s.name); if length(coalesce(s.name, '')) not between 2 and 60 then return '{"r":"name"}'; end if;
  if s.kind not in ('g','p','e') or s.mins not between 10 and 300 or s.cap_on > coalesce(s.cap, 500) then return '{"r":"bad"}'; end if;
  if i is null then insert into services(kind, cat, name, name_en, about, about_en, color, img, mins, cap, cap_on, price, open_d, close_m, cancel_h, active) values (s.kind, nullif(trim(s.cat), ''), s.name, nullif(trim(s.name_en), ''), nullif(trim(s.about), ''), nullif(trim(s.about_en), ''), s.color, nullif(s.img, ''), s.mins, s.cap, s.cap_on, s.price, s.open_d, s.close_m, s.cancel_h, coalesce(s.active, true)) returning id into j;
  else update services set cat = nullif(trim(s.cat), ''), name = s.name, name_en = nullif(trim(s.name_en), ''), about = nullif(trim(s.about), ''), about_en = nullif(trim(s.about_en), ''), color = s.color, img = nullif(s.img, ''), mins = s.mins, cap = s.cap, cap_on = s.cap_on, price = s.price, open_d = s.open_d, close_m = s.close_m, cancel_h = s.cancel_h, active = coalesce(s.active, active) where id = i; if not found then return '{"r":"gone"}'; end if;
    -- ما يخص شكل الخدمة وقواعدها يصل إلى مواعيدها القائمة. والوقت وعدد الأماكن في كل موعد يبقيان كما ضُبطا
    update classes set name = case when kind = 'p' then name else s.name end, name_en = nullif(trim(s.name_en), ''), about = nullif(trim(s.about), ''), about_en = nullif(trim(s.about_en), ''), color = s.color, img = nullif(s.img, ''), price = s.price, open_d = s.open_d, close_m = s.close_m, cancel_h = s.cancel_h, cap_on = s.cap_on where service_id = i; end if;
  return jsonb_build_object('r', 'ok', 'id', j); end $$;
create or replace function service_del(i bigint) returns text language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if; if exists (select 1 from classes where service_id = i) then update services set active = false where id = i; return 'off'; end if; delete from services where id = i; return 'ok'; end $$;
-- هل عند المدربة موعد آخر في هذا الوقت؟
create or replace function cls_clash(x classes) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('name', c.name, 'at', to_char(c.start_at, 'HH24:MI'), 'mins', c.mins, 'day', c.day) from classes c where x.team_id is not null and c.team_id = x.team_id and c.id is distinct from x.id and c.day = x.day
    and x.start_at < c.start_at + make_interval(mins => c.mins) and c.start_at < x.start_at + make_interval(mins => x.mins)
    and case when c.on_date is not null and x.on_date is not null then c.on_date = x.on_date when c.on_date is not null then cls_on(x, c.on_date) when x.on_date is not null then cls_on(c, x.on_date) else coalesce(c.from_d <= x.to_d, true) and coalesce(c.to_d >= x.from_d, true) end
    and coalesce(c.on_date, c.to_d, ksa_day()) >= ksa_day() limit 1 $$;
create or replace function class_save(d jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare x classes; o classes; dw int; ids bigint[] := '{}'; z jsonb; j bigint; dys int[]; begin if not is_owner() then raise exception 'not allowed'; end if; x := jsonb_populate_record(null::classes, d - 'days' - 'force');
  x.name := trim(coalesce(x.name, '')); if x.kind = 'p' and x.name = '' then x.name := 'تدريب شخصي'; elsif x.kind = 'o' and x.name = '' then x.name := 'غير متاحة'; end if; if length(x.name) not between 2 and 60 then return '{"r":"name"}'; end if;
  if x.kind not in ('g','p','e','o') or x.start_at is null or x.mins not between 10 and 300 or x.cap_on > coalesce(x.cap, 500) or x.price < 0 then return '{"r":"bad"}'; end if; if x.to_d < x.from_d then return '{"r":"dates"}'; end if; if x.kind = 'e' and x.on_date is null then return '{"r":"day"}'; end if;
  if x.kind in ('p','o') then x.shown := false; end if; if x.kind = 'o' and x.team_id is null then return '{"r":"team"}'; end if; x.shown := coalesce(x.shown, true); x.self := coalesce(x.self, false) and x.kind = 'p'; if x.kind = 'p' then x.cap := coalesce(x.cap, 1); end if;
  if x.coach is null and x.team_id is not null and x.kind in ('g','e') then select left(name, 40) into x.coach from team where id = x.team_id; end if;
  dys := case when x.on_date is not null then array[extract(dow from x.on_date)::int] else (select array_agg(v::int) from jsonb_array_elements_text(d->'days') v) end; if coalesce(array_length(dys, 1), 0) = 0 or (x.id is not null and array_length(dys, 1) > 1) then return '{"r":"day"}'; end if;
  foreach dw in array dys loop x.day := dw; z := cls_clash(x); if z is not null and not coalesce((d->>'force')::boolean, false) then return z || '{"r":"clash"}'; end if; end loop;
  if x.id is not null then select * into o from classes where id = x.id for update; if not found then return '{"r":"gone"}'; end if;
    update classes set kind = x.kind, day = dys[1], start_at = x.start_at, mins = x.mins, name = x.name, name_en = nullif(trim(x.name_en), ''), about = nullif(trim(x.about), ''), about_en = nullif(trim(x.about_en), ''), coach = x.coach, cap = x.cap, shown = x.shown, team_id = x.team_id, on_date = x.on_date, service_id = x.service_id, from_d = x.from_d, to_d = x.to_d, color = x.color, img = nullif(x.img, ''), price = x.price, place = nullif(trim(x.place), ''), place_url = nullif(trim(x.place_url), ''), cap_on = x.cap_on, open_d = x.open_d, close_m = x.close_m, cancel_h = x.cancel_h, self = x.self where id = x.id;
    return jsonb_build_object('r', 'ok', 'ids', array[x.id]); end if;
  foreach dw in array dys loop insert into classes(kind, day, start_at, mins, name, name_en, about, about_en, coach, cap, shown, team_id, on_date, service_id, from_d, to_d, color, img, price, place, place_url, cap_on, open_d, close_m, cancel_h, self)
    values (x.kind, dw, x.start_at, x.mins, x.name, nullif(trim(x.name_en), ''), nullif(trim(x.about), ''), nullif(trim(x.about_en), ''), x.coach, x.cap, x.shown, x.team_id, x.on_date, x.service_id, x.from_d, x.to_d, x.color, nullif(x.img, ''), x.price, nullif(trim(x.place), ''), nullif(trim(x.place_url), ''), x.cap_on, x.open_d, x.close_m, x.cancel_h, x.self) returning id into j; ids := ids || j; end loop;
  return jsonb_build_object('r', 'ok', 'ids', ids); end $$;
-- إلغاء يوم واحد من موعد أسبوعي، ويبقى باقي الأسابيع
create or replace function class_skip(cid bigint, d date, on_ boolean default true) returns jsonb language plpgsql security definer set search_path = public as $$
declare c classes; b record; n int := 0; begin if not is_owner() then raise exception 'not allowed'; end if; if not on_ then delete from class_skips where class_id = cid and day = d; return jsonb_build_object('r', case when found then 'ok' else 'gone' end); end if;
  select * into c from classes where id = cid; if not found or d < ksa_day() or not cls_on(c, d) then return '{"r":"gone"}'; end if;
  for b in select member_id, id from bookings where class_id = cid and day = d loop
    if (select mail_book from club_set) then perform club_mail(b.member_id, 'off', b.id::text, 'أُلغيت حصة ' || c.name, 'أهلًا ' || (select name from members where id = b.member_id) || E'،\nأُلغي موعد ' || c.name || ' يوم ' || ar_day(d) || ' · ' || ar_time(c.start_at) || E'.\nيمكنكِ حجز موعد آخر من حسابكِ.'); end if; n := n + 1; end loop;
  insert into class_skips(class_id, day, who) values (cid, d, staff_name()) on conflict do nothing; delete from bookings where class_id = cid and day = d; return jsonb_build_object('r', 'ok', 'n', n); end $$;
-- مواعيد التدريب الشخصي دفعة واحدة: أيام، ومن ساعة إلى ساعة، ومدة، وراحة بين موعدين. ويُترك ما يصادف موعدًا آخر للمدربة
create or replace function slots_make(d jsonb, go boolean default false) returns jsonb language plpgsql security definer set search_path = public as $$
declare x classes; t1 int := extract(epoch from (d->>'t1')::time)::int / 60; t2 int := extract(epoch from (d->>'t2')::time)::int / 60; g int := coalesce((d->>'gap')::int, 0); m int := (d->>'mins')::int; dw int; a int; n int := 0; k int := 0; bt text := to_char(now(), 'YYMMDDHH24MISSMS'); begin
  if not is_owner() then raise exception 'not allowed'; end if; x.team_id := (d->>'team')::bigint; x.from_d := (d->>'from')::date; x.to_d := (d->>'to')::date; x.kind := 'p'; x.mins := m; x.name := 'تدريب شخصي'; x.service_id := nullif(d->>'service', '')::bigint;
  if not exists (select 1 from team where id = x.team_id and kind = 'coach' and active) then return '{"r":"team"}'; end if; if m is null or m not between 15 and 240 or g not between 0 and 120 or t1 is null or t2 is null or t2 - t1 < m then return '{"r":"bad"}'; end if;
  if x.from_d is null or x.to_d is null or x.to_d < x.from_d or x.to_d < ksa_day() or x.to_d - x.from_d > 400 then return '{"r":"dates"}'; end if; if jsonb_array_length(coalesce(d->'days', '[]')) = 0 then return '{"r":"day"}'; end if;
  for dw in select distinct v::int from jsonb_array_elements_text(d->'days') v order by 1 loop a := t1; while a + m <= t2 loop x.day := dw; x.start_at := make_time(a / 60, a % 60, 0);
      if cls_clash(x) is not null then k := k + 1; else n := n + 1; if n > 200 then return '{"r":"many"}'; end if;
        if go then insert into classes(kind, day, start_at, mins, name, cap, shown, team_id, from_d, to_d, self, batch, service_id, color) values ('p', dw, x.start_at, m, x.name, 1, false, x.team_id, x.from_d, x.to_d, coalesce((d->>'self')::boolean, false), bt, x.service_id, (select color from services where id = x.service_id)); end if; end if;
      a := a + m + g; end loop; end loop;
  return jsonb_build_object('r', 'ok', 'n', n, 'skip', k, 'batch', bt); end $$;
create or replace function slots_drop(bt text) returns int language plpgsql security definer set search_path = public as $$
declare n int; begin if not is_owner() then raise exception 'not allowed'; end if; delete from classes c where c.batch = bt and not exists (select 1 from bookings b where b.class_id = c.id); get diagnostics n = row_count; return n; end $$;

-- ===== المدربات =====
create or replace function coaches() returns jsonb language sql stable security definer set search_path = public as $$ /*club*/
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'job', job, 'photo', photo, 'bio', bio, 'specs', specs) order by sort, id), '[]') from team where kind = 'coach' and active and shown $$;

-- ===== العرض الجماعي وملف المشتركة =====
create or replace function members_list() returns jsonb language plpgsql security definer set search_path = public as $$
declare c boolean; begin if not staff_can('mem') then raise exception 'not allowed'; end if; perform freeze_tick(); c := staff_act('contact');
  return coalesce((select jsonb_agg(to_jsonb(m) || case when c then '{}'::jsonb else jsonb_build_object('phone', null, 'email', null, 'card', null, 'mask', true, 'tail', right(m.phone, 3)) end || case when t.id is not null then jsonb_build_object('moved', t.day) else '{}' end order by m.id)
    from members m left join transfers t on t.from_id = m.id and t.from_cycle = m.cycle), '[]'); end $$;
create or replace function roster() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not staff_can('mem') then raise exception 'not allowed'; end if;
  return coalesce((with e as (select member_id, max(at) l, count(distinct (at at time zone 'Asia/Riyadh')::date) filter (where at > now() - interval '30 days') v30, count(distinct (at at time zone 'Asia/Riyadh')::date) v, count(*) filter (where (at at time zone 'Asia/Riyadh')::date = ksa_day()) td from entries where allowed and member_id is not null group by 1),
      u as (select l.member_id, l.cycle, count(*) filter (where kind = 'pt') pt, coalesce(sum(days) filter (where kind = 'freeze'), 0) fd, count(*) filter (where kind = 'freeze') fn from usage_log l where not undone group by 1, 2),
      r as (select member_id, sum(rcp_paid(z)) paid, sum(price - rcp_paid(z)) owed, max(created_at) l from receipts z where not void and member_id is not null group by 1),
      b as (select member_id, count(*) filter (where came) c, count(*) filter (where came = false) a, min(day) filter (where day >= ksa_day() and st = 'in') nx from bookings where day > ksa_day() - 90 group by 1)
    select jsonb_agg(jsonb_build_object('id', m.id, 'last', e.l, 'v30', coalesce(e.v30, 0), 'v', coalesce(e.v, 0), 'over', coalesce(e.td > k.scans_day, false), 'pt', case when k.sessions is not null then coalesce(m.sessions_total, k.sessions) - coalesce(u.pt, 0) end, 'pt_max', case when k.sessions is not null then coalesce(m.sessions_total, k.sessions) end,
      'fd', k.freeze_days - coalesce(u.fd, 0), 'ft', k.freeze_times - coalesce(u.fn, 0), 'paid', coalesce(r.paid, 0), 'owed', coalesce(r.owed, 0), 'came', coalesce(b.c, 0), 'miss', coalesce(b.a, 0), 'next', b.nx, 'tags', coalesce(i.tags, '{}'), 'care', x.member_id is not null, 'color', k.color,
      'fz', (select jsonb_build_object('f', v.from_d, 't', v.to_d, 'st', v.state) from member_moves v where v.member_id = m.id and v.kind = 'freeze' and not v.undone and v.state <> 'done' order by v.from_d limit 1)) order by m.id)
    from members m join packages k on k.id = m.plan left join e on e.member_id = m.id left join u on u.member_id = m.id and u.cycle = m.cycle left join r on r.member_id = m.id left join b on b.member_id = m.id left join member_info i on i.member_id = m.id left join member_care x on x.member_id = m.id), '[]'); end $$;
create or replace function member_file(mid bigint) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare m members; c boolean := staff_act('contact'); begin if not staff_act('file') then raise exception 'not allowed'; end if; select * into m from members where id = mid; if not found then return null; end if;
  return jsonb_build_object('m', to_jsonb(m) || case when c then '{}'::jsonb else jsonb_build_object('phone', null, 'email', null, 'card', null) end, 'left', pt_left(mid),
    'info', (select to_jsonb(i) - 'member_id' || case when c then '{}'::jsonb else jsonb_build_object('e_phone', null) end from member_info i where i.member_id = mid), 'care', (select jsonb_build_object('items', x.items, 'note', x.note, 'at', x.at) from member_care x where x.member_id = mid),
    'visits', coalesce((select jsonb_agg(to_char(e.at at time zone 'Asia/Riyadh', 'YYYY-MM-DD"T"HH24:MI') order by e.at) from (select at from entries where member_id = mid and allowed and at > now() - interval '400 days' order by at desc limit 1500) e), '[]'), 'visits_n', (select count(*) from entries where member_id = mid and allowed),
    'books', coalesce((select jsonb_agg(jsonb_build_object('day', b.day, 'at', to_char(z.start_at, 'HH24:MI'), 'name', z.name, 'name_en', z.name_en, 'kind', z.kind, 'st', b.st, 'came', b.came, 'own', b.by_member, 'coach', z.coach, 'color', z.color, 'cid', z.id) order by b.day desc, z.start_at desc) from bookings b join classes z on z.id = b.class_id where b.member_id = mid and b.day > ksa_day() - 400), '[]'),
    'gone', coalesce((select jsonb_agg(jsonb_build_object('day', l.day, 'at', to_char(l.start_at, 'HH24:MI'), 'name', l.name, 'kind', l.kind, 'by', l.by_, 'when', l.at) order by l.id desc) from booking_log l where l.member_id = mid and l.day > ksa_day() - 400), '[]'),
    'receipts', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'token', r.token, 'kind', r.kind, 'plan', r.plan, 'plan_name', r.plan_name, 'price', r.price, 'list', r.list_price, 'disc', r.disc, 'disc_name', r.disc_name, 'pay', r.pay, 'start', r.start_date, 'end', r.end_date, 'void', r.void, 'at', r.created_at, 'seller', r.seller, 'note', r.note, 'paid', rcp_paid(r), 'split', r.split,
      'pays', (select jsonb_agg(jsonb_build_object('pay', p.pay, 'amount', p.amount, 'ref', p.ref, 'who', p.who, 'at', p.at) order by p.id) from receipt_pays p where p.receipt_id = r.id)) order by r.id desc) from receipts r where r.member_id = mid), '[]'),
    'moves', coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'kind', v.kind, 'n', v.n, 'why', v.why, 'who', v.who, 'at', v.at, 'undone', v.undone, 'from', v.from_d, 'to', v.to_d, 'extra', v.extra, 'st', v.state, 'rid', v.receipt_id) order by v.id desc) from member_moves v where v.member_id = mid), '[]'),
    'alerts', coalesce((select jsonb_agg(jsonb_build_object('kind', a.kind, 'body', a.body, 'wa', a.wa, 'mail', a.mail, 'who', a.who, 'at', a.at) order by a.id desc) from (select * from member_alerts where member_id = mid order by id desc limit 40) a), '[]'),
    'moved', coalesce((select jsonb_agg(jsonb_build_object('out', t.from_id = mid, 'name', (select name from members where id = case when t.from_id = mid then t.to_id else t.from_id end), 'day', t.day, 'fee', t.fee, 'plan', t.plan, 'why', t.why, 'who', t.who, 'at', t.at) order by t.id desc) from transfers t where mid in (t.from_id, t.to_id)), '[]'),
    'uses', coalesce((select jsonb_agg(jsonb_build_object('kind', u.kind, 'days', u.days, 'at', u.at) order by u.id desc) from usage_log u where u.member_id = mid and u.cycle = m.cycle and not u.undone), '[]'),
    'body', case when exists (select 1 from member_health where member_id = mid) then (select jsonb_agg(jsonb_build_object('day', b.day, 'kg', b.kg, 'fat', b.fat, 'muscle', b.muscle) order by b.day) from body_checks b where b.member_id = mid) end,
    'rates', (select jsonb_build_object('n', count(*), 'a', round(avg(stars), 1)) from class_rates where member_id = mid and is_owner()), 'consent', (select agreed_at from consents where member_id = mid and agreed_at is not null limit 1), 'program', exists (select 1 from member_programs where member_id = mid),
    'avg', (select jsonb_build_object('v30', round(count(*)::numeric / greatest(1, (select count(*) from members where status = 'active' and end_date >= ksa_day() and start_date <= ksa_day())), 1)) from (select distinct member_id, (at at time zone 'Asia/Riyadh')::date from entries where allowed and member_id is not null and at > now() - interval '30 days') q),
    'avg_c', (select round(100.0 * count(*) filter (where came) / nullif(count(*) filter (where came is not null), 0)) from bookings where day > ksa_day() - 90)); end $$;
create or replace function info_put(mid bigint, d jsonb) returns text language plpgsql security definer set search_path = public as $$
declare i member_info; begin if not staff_act('file') then raise exception 'not allowed'; end if; if not exists (select 1 from members where id = mid) then return 'gone'; end if; i := jsonb_populate_record(null::member_info, d); if i.birth > ksa_day() or i.birth < '1920-01-01' then return 'birth'; end if; if nullif(i.e_phone, '') is not null and i.e_phone !~ '^\+?[0-9]{7,15}$' then return 'phone'; end if;
  insert into member_info(member_id, birth, job, goal, area, src, tags, note, e_name, e_phone, e_rel, who) values (mid, i.birth, nullif(trim(i.job), ''), nullif(trim(i.goal), ''), nullif(trim(i.area), ''), nullif(trim(i.src), ''), coalesce(i.tags, '{}'), nullif(trim(i.note), ''), nullif(trim(i.e_name), ''), nullif(i.e_phone, ''), nullif(trim(i.e_rel), ''), staff_name())
    on conflict (member_id) do update set birth = excluded.birth, job = excluded.job, goal = excluded.goal, area = excluded.area, src = excluded.src, tags = excluded.tags, note = excluded.note, e_name = excluded.e_name, e_phone = case when staff_act('contact') then excluded.e_phone else member_info.e_phone end, e_rel = excluded.e_rel, who = excluded.who, updated_at = now(); return 'ok'; end $$;

-- ===== حساب المشتركة: ما يهم مدربتها، وجهة الطوارئ، والمتبقي عليها، والتجميد القادم =====
create or replace function tk_mine(tk text, mid bigint) returns boolean language sql stable security definer set search_path = public, extensions as $$
  select exists (select 1 from member_sessions s join members m on lower(m.email) = s.email where s.hash = sha(tk) and s.seen_at > now() - interval '180 days' and m.id = mid) $$;
create or replace function club_mine(tk text) returns jsonb language plpgsql stable security definer set search_path = public, extensions as $$
declare e text; begin select email into e from member_sessions where hash = sha(tk) and seen_at > now() - interval '180 days'; if e is null then return null; end if;
  return jsonb_build_object('pt_self', (select pt_self from club_set), 'members', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'care', (select jsonb_build_object('items', c.items, 'note', c.note) from member_care c where c.member_id = m.id), 'e', (select jsonb_build_object('name', i.e_name, 'phone', i.e_phone, 'rel', i.e_rel) from member_info i where i.member_id = m.id),
    'owed', (select coalesce(sum(r.price - rcp_paid(r)), 0) from receipts r where r.member_id = m.id and r.split and not r.void), 'moved', (select t.day from transfers t where t.from_id = m.id and t.from_cycle = m.cycle),
    'fz', (select jsonb_build_object('f', v.from_d, 't', v.to_d, 'st', v.state) from member_moves v where v.member_id = m.id and v.kind = 'freeze' and not v.undone and v.state <> 'done' order by v.from_d limit 1)) order by m.id) from members m where lower(m.email) = e), '[]')); end $$;
create or replace function club_mine_set(tk text, mid bigint, d jsonb) returns text language plpgsql security definer set search_path = public as $$
declare a text[]; p text; begin if not tk_mine(tk, mid) then return 'login'; end if;
  if d ? 'care' then if d->'care' = 'null' then delete from member_care where member_id = mid; else select coalesce(array_agg(x), '{}') into a from jsonb_array_elements_text(d->'care'->'items') x; if not a <@ array['injury','pregnant','needs','other'] then return 'bad'; end if; if (d->'care'->>'ok')::boolean is not true then return 'ok_first'; end if;
    insert into member_care(member_id, items, note) values (mid, a, nullif(left(trim(d->'care'->>'note'), 300), '')) on conflict (member_id) do update set items = excluded.items, note = excluded.note, at = now(); end if; end if;
  if d ? 'e' then p := nullif(regexp_replace(coalesce(d->'e'->>'phone', ''), '[^0-9+]', '', 'g'), ''); if p !~ '^\+?[0-9]{7,15}$' then return 'phone'; end if;
    insert into member_info(member_id, e_name, e_phone, e_rel, who) values (mid, nullif(left(trim(d->'e'->>'name'), 60), ''), p, nullif(left(trim(d->'e'->>'rel'), 30), ''), 'المشتركة') on conflict (member_id) do update set e_name = excluded.e_name, e_phone = excluded.e_phone, e_rel = excluded.e_rel, updated_at = now(); end if; return 'ok'; end $$;

-- ===== الإيصال بالإيميل يذكر نوعه والمتبقي، والإقرار يخفي الجوال عمن لا تراه، والسجل يذكر ما عملته المنصة وحدها =====
do $$ declare f text; begin
  f := pg_get_functiondef('send_receipt(bigint)'::regprocedure); if position('/*club*/' in f) = 0 then
    f := replace(f, E'begin\n  if not staff_can(''mem'')', E'begin /*club*/\n  if not staff_can(''mem'')');
    f := replace(f, '>سجّلنا اشتراككِ في Glow Fitness.</p>', '>'' || case r.kind when ''transfer'' then ''انتقلت الباقة إليكِ في Glow Fitness.'' when ''alter'' then ''سجّلنا تعديل اشتراككِ في Glow Fitness.'' when ''plan'' then ''سجّلنا اشتراككِ في Glow Fitness.'' else ''سجّلنا دفعتكِ في Glow Fitness.'' end || ''</p>');
    f := replace(f, '">الباقة</td>', '">'' || case when r.kind = ''plan'' then ''الباقة'' else ''البيان'' end || ''</td>');
    f := replace(f, '''<tr><td align="right" style="color:#6B5236;white-space:nowrap">يبدأ</td>', 'case when r.price > rcp_paid(r) then ''<tr><td align="right" style="color:#6B5236;white-space:nowrap">المتبقي</td><td align="left"><b>'' || trim(to_char(r.price - rcp_paid(r),''FM999,990.##''),''.'') || '' ر.س</b></td></tr>'' else '''' end || ''<tr><td align="right" style="color:#6B5236;white-space:nowrap">يبدأ</td>'); execute f; end if;
  f := pg_get_functiondef('consent_admin(bigint,boolean)'::regprocedure); if position('/*club*/' in f) = 0 then
    f := replace(f, 'return bio_send(mid);', '/*club*/ return bio_send(mid) || case when staff_act(''contact'') then ''{}''::jsonb else ''{"phone":null,"email":null}''::jsonb end;');
    f := replace(f, 'return bio_state(mid);', 'return bio_state(mid) || case when staff_act(''contact'') then ''{}''::jsonb else ''{"phone":null,"email":null}''::jsonb end;'); execute f; end if;
  f := pg_get_functiondef('log_change()'::regprocedure); if position('/*club*/' in f) = 0 then
    f := replace(f, 'values (coalesce(w,', 'values (/*club*/ coalesce(case when current_setting(''glow.sys'', true) = ''1'' then ''المنصة'' end, w,'); execute f; end if; end $$;

do $$ begin if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
  execute 'create extension if not exists pg_cron'; execute $q$select cron.schedule('glow-freeze', '1 * * * *', 'select public.freeze_tick()')$q$; end if; end $$;

revoke all on function club_tr(), club_terms(), terms_mark(), staff_act(text), staff_acts_me(), staff_acts_set(text,text[],numeric), staff_acts_list(), club_get(), club_put(jsonb), rcp_paid(receipts), rcp_pays(bigint,numeric,jsonb), rcp_new(members,text,numeric,jsonb,text,date,date,text), receipt_pay(bigint,jsonb), receipt(text), day_due(date), day_money(date), disc_ok(discounts,text,bigint), disc_cut(discounts,numeric), disc_list(), disc_save(bigint,jsonb), disc_del(bigint), disc_check(text,text), pack_open(packages), pack_end(packages,date), packs(), pack_save(text,jsonb), pack_for(packages,members), pack_full(packages,bigint), request_price_guard(), request_disc(), sale(jsonb,boolean), freeze_tick(), alter_plan(jsonb,boolean), freeze_end(bigint,boolean), use_member(bigint,text,int), room_move(bigint,text,int,text), room_undo(bigint), transfer_plan(jsonb,boolean), cls_on(classes,date), cls_n(bigint,date), book_put(bigint,date,bigint,boolean), book_drop(bigint,date,bigint), book_gone(), cls_json(classes,date), room_day(date), room_week(date), class_week(text), class_set(text,bigint,date,boolean), book_mail_to(bigint,date,bigint), book_mail(bigint,date,bigint), guest_add(bigint,date,text,text,numeric,text), guest_set(bigint,boolean,boolean), book_pay(bigint,date,bigint,numeric,text), services_list(), service_save(bigint,jsonb), service_del(bigint), cls_clash(classes), class_save(jsonb), class_skip(bigint,date,boolean), slots_make(jsonb,boolean), slots_drop(text), coaches(), members_list(), roster(), member_file(bigint), info_put(bigint,jsonb), tk_mine(text,bigint), club_mine(text), club_mine_set(text,bigint,jsonb) from public, anon, authenticated;
grant execute on function club_terms(), receipt(text), disc_check(text,text), packs(), class_week(text), class_set(text,bigint,date,boolean), coaches(), club_mine(text), club_mine_set(text,bigint,jsonb) to anon, authenticated;
grant execute on function staff_act(text), staff_acts_me(), staff_acts_set(text,text[],numeric), staff_acts_list(), club_get(), club_put(jsonb), receipt_pay(bigint,jsonb), day_money(date), disc_list(), disc_save(bigint,jsonb), disc_del(bigint), pack_save(text,jsonb), sale(jsonb,boolean), alter_plan(jsonb,boolean), freeze_end(bigint,boolean), use_member(bigint,text,int), room_move(bigint,text,int,text), room_undo(bigint), transfer_plan(jsonb,boolean), room_day(date), room_week(date), book_mail(bigint,date,bigint), guest_add(bigint,date,text,text,numeric,text), guest_set(bigint,boolean,boolean), book_pay(bigint,date,bigint,numeric,text), services_list(), service_save(bigint,jsonb), service_del(bigint), class_save(jsonb), class_skip(bigint,date,boolean), slots_make(jsonb,boolean), slots_drop(text), members_list(), roster(), member_file(bigint), info_put(bigint,jsonb) to authenticated;
notify pgrst, 'reload schema';
