-- Glow Fitness: غرفة التحكم. يُشغَّل آخر الملفات، وإعادة تشغيله لا تضر
-- يوم النادي (حصص وتدريب شخصي وفعاليات وحجز وانتظار وحضور)، وتغيير الاشتراك مع التراجع، والتنبيهات، والباقات، وترتيب المدربات
-- الصلاحيات: p:room ليوم النادي، وp:mem لما يخص المشتركة. والباقات والمدربات والجدول للمديرة وحدها

alter table classes add column if not exists kind text not null default 'g' check (kind in ('g','p','e','o'));
alter table classes add column if not exists team_id bigint references team(id) on delete set null;
alter table classes add column if not exists on_date date;
do $$ begin alter table classes add constraint classes_private check (kind in ('g','e') or not shown); exception when duplicate_object then null; end $$;

create table if not exists bookings (id bigint generated always as identity primary key, class_id bigint not null references classes(id) on delete cascade, day date not null, member_id bigint not null references members(id) on delete cascade,
  st text not null default 'in' check (st in ('in','wait')), came boolean, use_id bigint references usage_log(id) on delete set null, by_member boolean not null default false, created_at timestamptz not null default now(), unique (class_id, day, member_id));
create index if not exists bookings_day on bookings(day); create index if not exists bookings_member on bookings(member_id, day);
create table if not exists member_moves (id bigint generated always as identity primary key, member_id bigint not null references members(id) on delete cascade, kind text not null check (kind in ('freeze','extend','sessions')), n int not null, why text check (length(why) <= 120), prev jsonb not null, who text, at timestamptz not null default now(), undone boolean not null default false);
create index if not exists member_moves_m on member_moves(member_id, id desc);
create table if not exists member_alerts (id bigint generated always as identity primary key, member_id bigint not null references members(id) on delete cascade, kind text not null check (kind in ('near','ended','absent','sessions','ask','free')), body text not null, wa boolean not null default false, mail boolean not null default false, who text, at timestamptz not null default now());
create index if not exists member_alerts_m on member_alerts(member_id, id desc);
alter table bookings enable row level security; alter table member_moves enable row level security; alter table member_alerts enable row level security;
revoke all on bookings, member_moves, member_alerts from anon, authenticated;

create or replace function ksa_day() returns date language sql stable set search_path = '' as $$ select (now() at time zone 'Asia/Riyadh')::date $$;
create or replace function staff_name() returns text language sql stable security definer set search_path = public as $$ select coalesce((select a.name from my_admin() a), 'المديرة') $$;

-- ===== الحجز =====
create or replace function pt_left(mid bigint) returns int language sql stable security definer set search_path = public as $$
  select case when k.sessions is null then null else coalesce(m.sessions_total, k.sessions) - (select count(*) from usage_log u where u.member_id = m.id and u.cycle = m.cycle and u.kind = 'pt' and not u.undone)::int end from members m join packages k on k.id = m.plan where m.id = mid $$;
create or replace function book_put(cid bigint, d date, mid bigint, own boolean) returns text language plpgsql security definer set search_path = public as $$
declare c classes; m members; n int; l int; s text; begin
  select * into c from classes where id = cid for update; if not found or c.kind = 'o' or (case when c.on_date is null then c.day <> extract(dow from d) else c.on_date <> d end) then return 'gone'; end if;
  if d < ksa_day() - 30 or d > ksa_day() + 60 then return 'gone'; end if;
  select * into m from members where id = mid; if not found then return 'gone'; end if;
  if m.status <> 'active' or d < m.start_date or d > m.end_date then return 'not_active'; end if;
  if exists (select 1 from bookings where class_id = cid and day = d and member_id = mid) then return 'dup'; end if;
  if c.kind = 'p' then l := pt_left(mid); if l is null then return 'not_in_plan'; end if;
    if l - (select count(*) from bookings b join classes x on x.id = b.class_id where b.member_id = mid and x.kind = 'p' and b.st = 'in' and b.came is null and b.day >= ksa_day()) <= 0 then return 'none_left'; end if; end if;
  select count(*) into n from bookings where class_id = cid and day = d and st = 'in';
  s := case when n < coalesce(case when c.kind = 'p' then coalesce(c.cap, 1) else c.cap end, 100000) then 'in' else 'wait' end;
  insert into bookings(class_id, day, member_id, st, by_member) values (cid, d, mid, s, own); return s; end $$;
create or replace function book_drop(cid bigint, d date, mid bigint) returns jsonb language plpgsql security definer set search_path = public as $$
declare b bookings; w bookings; c classes; n int; begin
  select * into c from classes where id = cid for update;
  delete from bookings where class_id = cid and day = d and member_id = mid returning * into b; if not found then return '{"r":"gone"}'; end if;
  if b.use_id is not null then update usage_log set undone = true where id = b.use_id; end if;
  if b.st = 'in' and d >= ksa_day() then select count(*) into n from bookings where class_id = cid and day = d and st = 'in';
    if c.cap is null or n < c.cap then
      select x.* into w from bookings x join members m on m.id = x.member_id where x.class_id = cid and x.day = d and x.st = 'wait' and m.status = 'active' and d between m.start_date and m.end_date order by x.id limit 1;
      if found then update bookings set st = 'in' where id = w.id; end if; end if; end if;
  return jsonb_build_object('r', 'ok', 'up', (select name from members where id = w.member_id)); end $$;

create or replace function room_day(d date) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not staff_can('room') then raise exception 'not allowed'; end if;
  return jsonb_build_object('coaches', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'job', t.job) order by t.sort, t.id) from team t where t.kind = 'coach' and t.active), '[]'),
    'list', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'kind', c.kind, 'name', c.name, 'name_en', c.name_en, 'at', to_char(c.start_at, 'HH24:MI'), 'mins', c.mins, 'cap', c.cap, 'team', c.team_id, 'coach', c.coach, 'once', c.on_date is not null,
      'people', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'st', b.st, 'came', b.came, 'own', b.by_member) order by b.id) from bookings b join members m on m.id = b.member_id where b.class_id = c.id and b.day = d), '[]')) order by c.start_at, c.id)
      from classes c where c.on_date = d or (c.on_date is null and c.day = extract(dow from d) and (c.shown or c.kind in ('p','o') or is_owner()))), '[]')); end $$;
create or replace function room_find(q text) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not staff_can('room') then raise exception 'not allowed'; end if;
  return coalesce((select jsonb_agg(x) from (select m.id, m.name, right(m.phone, 4) as tail, pt_left(m.id) as pt from members m where m.status = 'active' and m.end_date >= ksa_day() and (coalesce(trim(q), '') = '' or m.name ilike '%' || replace(replace(trim(q), '%', ''), '_', '') || '%' or m.phone like '%' || regexp_replace(q, '\D', 'x', 'g') || '%') order by m.name limit 12) x), '[]'); end $$;
create or replace function room_book(cid bigint, d date, mid bigint) returns text language plpgsql security definer set search_path = public as $$
begin if not staff_can('room') then raise exception 'not allowed'; end if; return book_put(cid, d, mid, false); end $$;
create or replace function room_drop(cid bigint, d date, mid bigint) returns jsonb language plpgsql security definer set search_path = public as $$
begin if not staff_can('room') then raise exception 'not allowed'; end if; return book_drop(cid, d, mid); end $$;
-- الحضور. حصة التدريب الشخصي تُخصم عند الحضور، وترجع إن صُحّح إلى غياب
create or replace function room_came(cid bigint, d date, mid bigint, v boolean) returns jsonb language plpgsql security definer set search_path = public as $$
declare b bookings; k text; u bigint; m members; begin if not staff_can('room') then raise exception 'not allowed'; end if;
  if d > ksa_day() then return '{"r":"early"}'; end if;
  select kind into k from classes where id = cid; select * into m from members where id = mid for update;
  select * into b from bookings where class_id = cid and day = d and member_id = mid and st = 'in' for update; if not found then return '{"r":"gone"}'; end if;
  if k = 'p' and v and b.use_id is null then
    if coalesce(pt_left(mid), 0) <= 0 then return '{"r":"none_left"}'; end if;
    insert into usage_log(member_id, cycle, kind) values (mid, m.cycle, 'pt') returning id into u;
  elsif k = 'p' and not v and b.use_id is not null then update usage_log set undone = true where id = b.use_id; u := null;
  else u := b.use_id; end if;
  update bookings set came = v, use_id = u where id = b.id; return jsonb_build_object('r', 'ok', 'left', case when k = 'p' then pt_left(mid) end); end $$;

-- ===== المشتركة تحجز من حسابها: سبعة أيام مقبلة، وقبل بدء الحصة =====
create or replace function class_mid(tk text) returns bigint language sql stable security definer set search_path = public, extensions as $$
  select m.id from member_sessions s join members m on lower(m.email) = s.email where s.hash = sha(tk) and s.seen_at > now() - interval '180 days' and m.status = 'active' and m.end_date >= ksa_day() order by m.start_date <= ksa_day() desc, m.id limit 1 $$;
create or replace function class_week(tk text) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare mid bigint := class_mid(tk); begin if mid is null then return null; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'day', g.d, 'kind', c.kind, 'name', c.name, 'name_en', c.name_en, 'at', to_char(c.start_at, 'HH24:MI'), 'mins', c.mins, 'coach', c.coach, 'cap', c.cap,
      'n', (select count(*) from bookings b where b.class_id = c.id and b.day = g.d and b.st = 'in'), 'me', (select b.st from bookings b where b.class_id = c.id and b.day = g.d and b.member_id = mid)) order by g.d, c.start_at)
    from (select ksa_day() + i as d from generate_series(0, 6) i) g join classes c on (c.on_date = g.d or (c.on_date is null and c.day = extract(dow from g.d))) join members m on m.id = mid
    where g.d between m.start_date and m.end_date and (g.d + c.start_at) at time zone 'Asia/Riyadh' > now() and ((c.kind in ('g','e') and c.shown) or exists (select 1 from bookings b where b.class_id = c.id and b.day = g.d and b.member_id = mid))), '[]'); end $$;
create or replace function class_set(tk text, cid bigint, d date, want boolean) returns text language plpgsql security definer set search_path = public as $$
declare mid bigint := class_mid(tk); c classes; begin if mid is null then return 'login'; end if;
  select * into c from classes where id = cid; if not found or c.kind not in ('g','e') or not c.shown or d not between ksa_day() and ksa_day() + 6 then return 'gone'; end if;
  if (d + c.start_at) at time zone 'Asia/Riyadh' <= now() then return 'late'; end if;
  if not want then return book_drop(cid, d, mid)->>'r'; end if;
  if (select count(*) from bookings where member_id = mid and day >= ksa_day()) >= 14 then return 'many'; end if;
  return book_put(cid, d, mid, true); end $$;

-- ===== تغيير الاشتراك: تجميد وتمديد وتصحيح الحصص، والتراجع خلال عشر دقائق =====
create or replace function room_move(mid bigint, k text, n int, why text default null) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare m members; r text; p jsonb; u bigint; i bigint; l int; begin
  if not staff_can('mem') then raise exception 'not allowed'; end if;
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
create or replace function room_undo(i bigint) returns boolean language plpgsql security definer set search_path = public as $$
declare v member_moves; begin if not staff_can('mem') then raise exception 'not allowed'; end if;
  select * into v from member_moves where id = i and not undone and at > now() - interval '10 minutes' for update; if not found then return false; end if;
  if exists (select 1 from member_moves where member_id = v.member_id and id > i and not undone) then return false; end if;
  if v.kind = 'extend' then update members set end_date = end_date - v.n where id = v.member_id;
  elsif v.kind = 'sessions' then update members set sessions_total = (v.prev->>'sessions_total')::int where id = v.member_id;
  else update members set status = v.prev->>'status', end_date = end_date - v.n, freeze_used = (v.prev->>'freeze_used')::int where id = v.member_id and status = 'frozen'; if not found then return false; end if;
    update usage_log set undone = true where id = (v.prev->>'use')::bigint; end if;
  update member_moves set undone = true where id = i; return true; end $$;
create or replace function room_member(mid bigint) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not staff_can('mem') then raise exception 'not allowed'; end if;
  return jsonb_build_object('left', pt_left(mid), 'visits', coalesce((select jsonb_agg(distinct (e.at at time zone 'Asia/Riyadh')::date) from entries e where e.member_id = mid and e.allowed and e.at > now() - interval '15 days'), '[]'),
    'last', (select max(at) from entries e where e.member_id = mid and e.allowed),
    'moves', coalesce((select jsonb_agg(x) from (select kind, n, why, who, at, undone from member_moves where member_id = mid order by id desc limit 12) x), '[]'),
    'alerts', coalesce((select jsonb_agg(x) from (select kind, body, wa, mail, who, at from member_alerts where member_id = mid order by id desc limit 6) x), '[]'),
    'books', coalesce((select jsonb_agg(jsonb_build_object('day', b.day, 'name', c.name, 'at', to_char(c.start_at, 'HH24:MI'), 'st', b.st) order by b.day, c.start_at) from bookings b join classes c on c.id = b.class_id where b.member_id = mid and b.day >= ksa_day()), '[]')); end $$;
-- من تحتاج إلى تواصل الآن: قرب الانتهاء، أو انتهى منذ أقل من شهر، أو لم تحضر عشرة أيام، أو بقي لها حصتان
create or replace function room_care() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not staff_can('mem') then raise exception 'not allowed'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'k', q.k, 'n', q.n, 'said', (select max(at) from member_alerts a where a.member_id = q.id)) order by q.o, q.n) from (
    select m.id, m.o, case when m.end_date < ksa_day() then 'ended' when m.end_date <= ksa_day() + 7 then 'near' when m.pt between 0 and 2 then 'sessions' when m.lst is not null and m.lst < ksa_day() - 10 or m.lst is null and m.start_date < ksa_day() - 10 then 'absent' end k,
      case when m.end_date < ksa_day() then ksa_day() - m.end_date when m.end_date <= ksa_day() + 7 then m.end_date - ksa_day() + 1 when m.pt between 0 and 2 then m.pt else ksa_day() - coalesce(m.lst, m.start_date) end n
    from (select x.*, pt_left(x.id) pt, (select max((e.at at time zone 'Asia/Riyadh')::date) from entries e where e.member_id = x.id and e.allowed) lst, case when x.end_date < ksa_day() then 2 when x.end_date <= ksa_day() + 7 then 1 else 3 end o from members x where x.status = 'active' and x.end_date > ksa_day() - 30 and x.start_date <= ksa_day()) m) q where q.k is not null), '[]'); end $$;

-- ===== تنبيه المشتركة: نص تكتبه الإدارة أو تختاره. الإيميل يُرسل من هنا، والواتساب يفتح والرسالة جاهزة =====
create or replace function member_alert(mid bigint, k text, body text, wa boolean, mail boolean) returns text language plpgsql security definer set search_path = public, extensions as $$
declare m members; key text; st text := 'ok'; t text := trim(body); sb text; begin
  if not staff_can('mem') then raise exception 'not allowed'; end if;
  select * into m from members where id = mid; if not found then return 'gone'; end if;
  if length(t) not between 5 and 900 or k not in ('near','ended','absent','sessions','ask','free') then return 'bad'; end if;
  if mail then
    if m.email is null then return 'no_email'; end if;
    if exists (select 1 from member_alerts a where a.member_id = mid and a.mail and a.at > now() - interval '40 seconds') then return 'wait'; end if;
    if (select count(*) from member_alerts a where a.mail and a.at > now() - interval '1 day') >= 30 then return 'busy'; end if;
    select trim(decrypted_secret) into key from vault.decrypted_secrets where name = 'resend_key'; if coalesce(key, '') = '' then return 'no_key'; end if;
    sb := case k when 'near' then 'اشتراككِ يقترب من نهايته' when 'ended' then 'انتهى اشتراككِ' when 'absent' then 'اشتقنا إليكِ في النادي' when 'sessions' then 'حصصكِ الباقية' when 'ask' then 'رأيكِ يهمنا' else 'رسالة من إدارة النادي' end || ' | Glow Fitness';
    perform net.http_post(url := 'https://api.resend.com/emails', headers := jsonb_build_object('Authorization', 'Bearer ' || key, 'Content-Type', 'application/json'),
      body := jsonb_build_object('from', 'Glow Fitness <glow@glowfitness.app>', 'reply_to', public.glow_reply(), 'to', jsonb_build_array(m.email), 'subject', sb,
        'html', glow_card(split_part(sb, ' | ', 1), '<p style="margin:12px 0 0;font-size:17px;line-height:2;text-align:right">' || replace(h(t), E'\n', '<br>') || '</p><p style="margin:22px 0 0"><a href="https://glowfitness.app/#account" style="display:block;text-align:center;background:#1F4A3A;color:#ffffff;text-decoration:none;font-weight:bold;font-size:17px;padding:14px 28px;border-radius:12px">فتح حسابي</a></p>'),
        'text', t || E'\n\nhttps://glowfitness.app/#account'));
    st := 'sent'; end if;
  insert into member_alerts(member_id, kind, body, wa, mail, who) values (mid, k, t, coalesce(wa, false), coalesce(mail, false), staff_name());
  if random() < 0.02 then delete from member_alerts where at < now() - interval '1 year'; end if;
  return st; end $$;

-- ===== الباقات: ما تراه الزائرة يأتي من القاعدة =====
alter table packages add column if not exists months int check (months between 1 and 24);
alter table packages add column if not exists cat text check (length(cat) <= 40);
alter table packages add column if not exists shown boolean not null default true;
alter table packages add column if not exists sort int not null default 100;
update packages set months = v.m, cat = v.c, sort = v.s from (values ('e1',1,'أجهزة فقط',0),('g1',1,'اشتراك جماعي',1),('g3',3,'اشتراك جماعي',2),('g6',6,'اشتراك جماعي',3),('g12',12,'اشتراك جماعي',4),('pt12',3,'تدريب شخصي',5),('pt16',3,'تدريب شخصي',6),('pt20',3,'تدريب شخصي',7)) v(i,m,c,s) where id = v.i and months is null;
create or replace function packs() returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(case when not shown and not is_owner() then jsonb_build_object('id', id, 'shown', false) else jsonb_build_object('id', id, 'name', name, 'price', price, 'offer', case when offer_until > now() then offer_price end, 'until', case when offer_until > now() then offer_until end, 'months', months, 'cat', cat, 'sessions', sessions, 'inbody', inbody, 'fd', freeze_days, 'ft', freeze_times, 'shown', shown) end order by sort, id), '[]') from packages $$;
create or replace function pack_save(i text, d jsonb) returns text language plpgsql security definer set search_path = public as $$
declare k text := i; nm text := trim(d->>'name'); pr numeric := (d->>'price')::numeric; op numeric := (d->>'offer')::numeric; ou timestamptz := (d->>'until')::timestamptz; s int := nullif((d->>'sessions')::int, 0); mo int := (d->>'months')::int; fd int := coalesce((d->>'fd')::int, 0); ft int := coalesce((d->>'ft')::int, 0); ib int := nullif((d->>'inbody')::int, 0); begin
  if not is_owner() then raise exception 'not allowed'; end if;
  if nm is null or length(nm) not between 2 and 40 then return 'name'; end if;
  if pr is null or pr not between 1 and 99999 or mo is null or mo not between 1 and 24 or fd not between 0 and 120 or ft not between 0 and 20 or coalesce(s, 1) not between 1 and 200 or coalesce(ib, 1) not between 1 and 50 or (fd > 0) <> (ft > 0) then return 'bad'; end if;
  if op is not null and (op < 1 or op >= pr or ou is null or ou < now()) then return 'offer'; end if;
  if k is null then select 'x' || (coalesce(max(substr(id, 2)::int), 0) + 1) into k from packages where id ~ '^x[0-9]+$'; if (select count(*) from packages) >= 40 then return 'many'; end if;
    insert into packages(id, name, price, freeze_days, freeze_times, sessions, inbody, offer_price, offer_until, months, cat, shown, sort) values (k, nm, pr, fd, ft, s, ib, op, case when op is null then null else ou end, mo, case when s is null then 'اشتراك جماعي' else 'تدريب شخصي' end, coalesce((d->>'shown')::boolean, true), 100 + substr(k, 2)::int);
  else update packages set name = nm, price = pr, freeze_days = fd, freeze_times = ft, sessions = s, inbody = ib, offer_price = op, offer_until = case when op is null then null else ou end, months = mo, shown = coalesce((d->>'shown')::boolean, shown) where id = k; if not found then return 'gone'; end if; end if;
  insert into staff_log(who, act, name, detail) values (staff_name(), 'packages:' || case when i is null then 'insert' else 'update' end, nm, jsonb_build_object('price', coalesce(op, pr))); return 'ok'; end $$;
-- لا تُطلب باقة مخفية من خارج الصفحة
create or replace function request_price_guard() returns trigger language plpgsql security definer set search_path = public as $$
declare k packages; begin select * into k from packages where id = new.package_id; if not found or not k.shown then raise exception 'الباقة غير متاحة'; end if;
  new.package_name := k.name; new.price := package_price(k); return new; end $$;

-- ===== المدربات في المنصة: الاسم والتخصص فقط =====
alter table team add column if not exists shown boolean not null default false;
alter table team add column if not exists sort int not null default 100;
create or replace function coaches() returns jsonb language sql stable security definer set search_path = public as $$ select coalesce(jsonb_agg(jsonb_build_object('name', name, 'job', job) order by sort, id), '[]') from team where kind = 'coach' and active and shown $$;
create or replace function coach_sort(ids bigint[]) returns boolean language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if; update team t set sort = x.o from unnest(ids) with ordinality x(i, o) where t.id = x.i and t.kind = 'coach'; return true; end $$;

-- ===== الصلاحيات: غرفة التحكم في اللوحة p:room، ودروسها في الكتالوج t:room. مغلقتان حتى تفتحهما المديرة =====
create or replace function staff_secs(usr text, s text[]) returns boolean language plpgsql security definer set search_path = public as $$
declare ok text[] := array['p:req','p:mem','p:ent','p:shop','p:ads','p:room','t:start','t:req','t:mem','t:cls','t:rcp','t:door','t:ads','t:st','t:gate','t:team','t:perm','t:app','t:room'];
begin if not is_owner() then raise exception 'not allowed'; end if;
  if s is null or not s <@ ok then raise exception 'bad section'; end if;
  update admins set secs = (select coalesce(array_agg(distinct x order by x), '{}') from unnest(s) x), panel = exists (select 1 from unnest(s) x where x like 'p:%') where role = 'staff' and lower(email) = lower(usr) || '@staff.almaateeq.com'; return found; end $$;

revoke all on function ksa_day(), staff_name(), pt_left(bigint), book_put(bigint, date, bigint, boolean), book_drop(bigint, date, bigint), class_mid(text), room_day(date), room_find(text), room_book(bigint, date, bigint), room_drop(bigint, date, bigint), room_came(bigint, date, bigint, boolean), class_week(text), class_set(text, bigint, date, boolean),
  room_move(bigint, text, int, text), room_undo(bigint), room_member(bigint), room_care(), member_alert(bigint, text, text, boolean, boolean), packs(), pack_save(text, jsonb), coaches(), coach_sort(bigint[]) from public, anon, authenticated;
grant execute on function room_day(date), room_find(text), room_book(bigint, date, bigint), room_drop(bigint, date, bigint), room_came(bigint, date, bigint, boolean), room_move(bigint, text, int, text), room_undo(bigint), room_member(bigint), room_care(), member_alert(bigint, text, text, boolean, boolean), pack_save(text, jsonb), coach_sort(bigint[]) to authenticated;
grant execute on function packs(), coaches(), class_week(text), class_set(text, bigint, date, boolean) to anon, authenticated;
notify pgrst, 'reload schema';
