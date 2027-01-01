-- Glow Fitness: قواعد الحجز، ونتائج InBody، والتذكير بالإيميل، وتقييم الحصص، وإقفال اليوم
-- يُشغَّل بعد غرفة التحكم (glow-room.sql). إضافة فقط، وإعادة تشغيله لا تضر
-- التذكير بالإيميل يبدأ مطفأً، وتشغّله المديرة من «جدول الحصص» ← «القواعد والتذكير»

-- ===== القواعد: سطر واحد =====
create table if not exists club_rules (
  id int primary key default 1 check (id = 1),
  cancel_h int not null default 3 check (cancel_h between 0 and 48),        -- آخر إلغاء قبل الحصة بكم ساعة. صفر: حتى بدايتها
  miss_n int not null default 0 check (miss_n between 0 and 10),            -- عدد الغيابات الذي يوقف الحجز. صفر: لا إيقاف
  miss_days int not null default 30 check (miss_days between 7 and 90),
  block_days int not null default 7 check (block_days between 1 and 30),
  mail_end boolean not null default false, end_a int not null default 7 check (end_a between 3 and 30), end_b int not null default 2 check (end_b between 1 and 14),
  mail_class boolean not null default false, mail_up boolean not null default false,
  who text, updated_at timestamptz not null default now());
insert into club_rules(id) values (1) on conflict do nothing;
-- أي الباقات تشمل الحصص الجماعية؟ «أجهزة فقط» والتدريب الشخصي لا تشملها حتى تغيّر المديرة ذلك
alter table packages add column if not exists classes boolean;
update packages set classes = (sessions is null and id <> 'e1') where classes is null;

create table if not exists club_mails (id bigint generated always as identity primary key, member_id bigint references members(id) on delete cascade, kind text not null, ref text not null, at timestamptz not null default now(), unique (member_id, kind, ref));
create index if not exists club_mails_at on club_mails(at);

-- ===== نتائج InBody: بيانات صحية، فلا تُحفظ قبل موافقة صاحبتها من حسابها، وتُحذف إن سحبتها =====
create table if not exists member_health (member_id bigint primary key references members(id) on delete cascade, at timestamptz not null default now());
create table if not exists body_checks (id bigint generated always as identity primary key, member_id bigint not null references members(id) on delete cascade, day date not null,
  kg numeric(5,1) not null check (kg between 25 and 300), fat numeric(4,1) check (fat between 2 and 75), muscle numeric(4,1) check (muscle between 5 and 120),
  who text, created_at timestamptz not null default now(), unique (member_id, day));

create table if not exists class_rates (id bigint generated always as identity primary key, booking_id bigint unique references bookings(id) on delete set null, member_id bigint references members(id) on delete set null,
  class_name text not null, coach text, day date not null, stars int not null check (stars between 1 and 5), note text check (length(note) <= 200), at timestamptz not null default now());

create table if not exists day_close (day date primary key, due numeric(10,2) not null, cash numeric(10,2) not null check (cash >= 0), card numeric(10,2) not null check (card >= 0), bank numeric(10,2) not null check (bank >= 0),
  note text check (length(note) <= 300), who text not null, at timestamptz not null default now());

do $$ declare t text; begin foreach t in array array['club_rules','club_mails','member_health','body_checks','class_rates','day_close'] loop
  execute format('alter table %I enable row level security', t); execute format('revoke all on %I from anon, authenticated', t); end loop; end $$;

create or replace function pack_classes(mid bigint) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select coalesce(k.classes, k.sessions is null) from members m join packages k on k.id = m.plan where m.id = mid), false) $$;
-- إلى أي يوم يتوقف حجزها من حسابها بسبب الغياب؟ فارغ: لا إيقاف
create or replace function miss_until(mid bigint) returns date language sql stable security definer set search_path = public as $$
  select case when r.miss_n > 0 and x.n >= r.miss_n and x.d + r.block_days > ksa_day() then x.d + r.block_days end from club_rules r,
    lateral (select count(*) n, max(b.day) d from bookings b join classes c on c.id = b.class_id where b.member_id = mid and b.st = 'in' and b.came = false and c.kind in ('g','e') and b.day > ksa_day() - r.miss_days) x $$;

-- ===== الحجز بعد القواعد (كانت الدالتان في غرفة التحكم) =====
create or replace function room_book(cid bigint, d date, mid bigint) returns text language plpgsql security definer set search_path = public as $$
begin if not staff_can('room') then raise exception 'not allowed'; end if;
  if (select kind from classes where id = cid) = 'g' and not pack_classes(mid) then return 'no_classes'; end if;
  return book_put(cid, d, mid, false); end $$;
create or replace function class_set(tk text, cid bigint, d date, want boolean) returns text language plpgsql security definer set search_path = public as $$
declare mid bigint := class_mid(tk); c classes; t timestamptz; h int; begin if mid is null then return 'login'; end if;
  select * into c from classes where id = cid; if not found or c.kind not in ('g','e') or not c.shown or d not between ksa_day() and ksa_day() + 6 then return 'gone'; end if;
  t := (d + c.start_at) at time zone 'Asia/Riyadh'; if t <= now() then return 'late'; end if;
  if not want then select cancel_h into h from club_rules;
    if t < now() + make_interval(hours => coalesce(h, 0)) and exists (select 1 from bookings where class_id = cid and day = d and member_id = mid and st = 'in') then return 'late_cancel'; end if;
    return book_drop(cid, d, mid)->>'r'; end if;
  if c.kind = 'g' and not pack_classes(mid) then return 'no_classes'; end if;
  if miss_until(mid) is not null then return 'blocked'; end if;
  if (select count(*) from bookings where member_id = mid and day >= ksa_day()) >= 14 then return 'many'; end if;
  return book_put(cid, d, mid, true); end $$;
-- ما تحتاج المشتركة إلى معرفته قبل الحجز
create or replace function class_rules(tk text) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare mid bigint := class_mid(tk); begin if mid is null then return null; end if;
  return (select jsonb_build_object('can', pack_classes(mid), 'until', miss_until(mid), 'cancel_h', cancel_h, 'miss_n', miss_n, 'miss_days', miss_days, 'block_days', block_days) from club_rules); end $$;

-- ===== التذكير بالإيميل =====
create or replace function ar_day(d date) returns text language sql immutable set search_path = '' as $$
  select (array['الأحد','الاثنين','الثلاثاء','الأربعاء','الخميس','الجمعة','السبت'])[extract(dow from d)::int + 1] || ' ' || extract(day from d)::int || ' ' || (array['يناير','فبراير','مارس','أبريل','مايو','يونيو','يوليو','أغسطس','سبتمبر','أكتوبر','نوفمبر','ديسمبر'])[extract(month from d)::int] $$;
create or replace function ar_time(t time) returns text language sql immutable set search_path = '' as $$ select to_char(t, 'FMHH12:MI') || case when t < '12:00' then ' ص' else ' م' end $$;
-- لا تُرسل الرسالة نفسها مرتين، ولا أكثر من 60 في اليوم حتى تبقى حصة البريد المجانية للإيصالات
create or replace function club_mail(mid bigint, k text, rf text, title text, body text) returns boolean language plpgsql security definer set search_path = public, extensions as $$
declare m members; key text; begin
  select * into m from members where id = mid; if not found or m.email is null then return false; end if;
  if (select count(*) from club_mails where at > now() - interval '1 day') >= 60 then return false; end if;
  select trim(decrypted_secret) into key from vault.decrypted_secrets where name = 'resend_key'; if coalesce(key, '') = '' then return false; end if;
  insert into club_mails(member_id, kind, ref) values (mid, k, rf) on conflict do nothing; if not found then return false; end if;
  perform net.http_post(url := 'https://api.resend.com/emails', headers := jsonb_build_object('Authorization', 'Bearer ' || key, 'Content-Type', 'application/json'),
    body := jsonb_build_object('from', 'Glow Fitness <glow@glowfitness.app>', 'reply_to', public.glow_reply(), 'to', jsonb_build_array(m.email), 'subject', title || ' | Glow Fitness',
      'html', glow_card(title, '<p style="margin:12px 0 0;font-size:17px;line-height:2;text-align:right">' || replace(h(body), E'\n', '<br>') || '</p><p style="margin:22px 0 0"><a href="https://glowfitness.app/#account" style="display:block;text-align:center;background:#1F4A3A;color:#ffffff;text-decoration:none;font-weight:bold;font-size:17px;padding:14px 28px;border-radius:12px">فتح حسابي</a></p>'),
      'text', body || E'\n\nhttps://glowfitness.app/#account'));
  return true; end $$;
-- يعمل مرة كل يوم الساعة 10 صباحًا بتوقيت السعودية
create or replace function remind_run() returns int language plpgsql security definer set search_path = public as $$
declare r club_rules; x record; n int := 0; t date := ksa_day(); begin
  select * into r from club_rules;
  if r.mail_end then for x in select m.id, m.name, m.end_date, m.end_date - t dd from members m where m.status = 'active' and m.email is not null and m.start_date <= t and m.end_date - t in (r.end_a, r.end_b) order by m.end_date, m.id loop
    if club_mail(x.id, 'end', x.end_date || ':' || x.dd, 'اشتراككِ يقترب من نهايته', 'أهلًا ' || x.name || E'،\nينتهي اشتراككِ في النادي يوم ' || ar_day(x.end_date) || E'.\nجدّديه من حسابكِ أو من الاستقبال، فلا يتوقف دخولكِ.') then n := n + 1; end if; end loop; end if;
  if r.mail_class then for x in select m.id, m.name, string_agg(c.name || ' · ' || ar_time(c.start_at) || coalesce(' · ' || c.coach, ''), E'\n' order by c.start_at) s from bookings b join classes c on c.id = b.class_id join members m on m.id = b.member_id
      where b.day = t + 1 and b.st = 'in' and m.status = 'active' and m.email is not null and c.kind <> 'o' group by m.id order by m.id loop
    if club_mail(x.id, 'class', (t + 1)::text, 'موعدكِ غدًا في النادي', 'أهلًا ' || x.name || E'،\nغدًا ' || ar_day(t + 1) || E':\n' || x.s || E'\nإن تغيّر وقتكِ فألغي الحجز من حسابكِ، ليصل المكان إلى غيركِ.') then n := n + 1; end if; end loop; end if;
  delete from club_mails where at < now() - interval '6 months';
  return n; end $$;
-- دخلت من قائمة الانتظار: يصلها الخبر في وقته
create or replace function book_up() returns trigger language plpgsql security definer set search_path = public as $$
declare c classes; begin
  if (select mail_up from club_rules) then select * into c from classes where id = new.class_id;
    if (new.day + c.start_at) at time zone 'Asia/Riyadh' > now() then
      begin perform club_mail(new.member_id, 'up', new.id::text, 'صار لكِ مكان في الحصة', 'أهلًا ' || (select name from members where id = new.member_id) || E'،\nدخلتِ من قائمة الانتظار إلى حصة ' || c.name || E'.\n' || ar_day(new.day) || ' · ' || ar_time(c.start_at) || E'\nإن لم تستطيعي الحضور فألغي الحجز من حسابكِ.'); exception when others then null; end; end if; end if;
  return null; end $$;
drop trigger if exists book_up on bookings;
create trigger book_up after update of st on bookings for each row when (old.st = 'wait' and new.st = 'in') execute function book_up();
do $$ begin if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
  execute 'create extension if not exists pg_cron'; execute $q$select cron.schedule('glow-remind', '0 7 * * *', 'select public.remind_run()')$q$; end if; end $$;

create or replace function rules_admin() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  return (select to_jsonb(r) - 'id' from club_rules r) || jsonb_build_object('packs', (select jsonb_agg(jsonb_build_object('id', id, 'name', name, 'on', coalesce(classes, sessions is null)) order by sort, id) from packages),
    'sent', (select count(*) from club_mails where at > now() - interval '30 days')); end $$;
create or replace function rules_set(d jsonb) returns text language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  begin
    update club_rules r set cancel_h = coalesce((d->>'cancel_h')::int, r.cancel_h), miss_n = coalesce((d->>'miss_n')::int, r.miss_n), miss_days = coalesce((d->>'miss_days')::int, r.miss_days), block_days = coalesce((d->>'block_days')::int, r.block_days),
      mail_end = coalesce((d->>'mail_end')::boolean, r.mail_end), end_a = coalesce((d->>'end_a')::int, r.end_a), end_b = coalesce((d->>'end_b')::int, r.end_b), mail_class = coalesce((d->>'mail_class')::boolean, r.mail_class), mail_up = coalesce((d->>'mail_up')::boolean, r.mail_up), who = staff_name(), updated_at = now();
  exception when check_violation or invalid_text_representation then return 'bad'; end;
  if d ? 'packs' then update packages p set classes = (x.value)::boolean from jsonb_each_text(d->'packs') x where p.id = x.key; end if;
  insert into staff_log(who, act, name, detail) values (staff_name(), 'rules:update', 'قواعد الحجز والتذكير', d);
  return 'ok'; end $$;

-- ===== InBody =====
create or replace function body_list(mid bigint) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'day', day, 'kg', kg, 'fat', fat, 'muscle', muscle) order by day desc), '[]') from (select * from body_checks where member_id = mid order by day desc limit 24) b $$;
create or replace function body_admin(mid bigint) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not staff_can('mem') then raise exception 'not allowed'; end if;
  return jsonb_build_object('ok', exists (select 1 from member_health where member_id = mid), 'list', body_list(mid)); end $$;
-- cnt: يُحسب القياس من رصيد باقتها. ولا يُحسب مرتين إن صُحّحت نتيجة اليوم نفسه
create or replace function body_put(mid bigint, d date, w numeric, f numeric, u numeric, cnt boolean) returns text language plpgsql security definer set search_path = public as $$
declare r text; begin if not staff_can('mem') then raise exception 'not allowed'; end if;
  perform 1 from members where id = mid for update; if not found then return 'gone'; end if;
  if not exists (select 1 from member_health where member_id = mid) then return 'no_ok'; end if;
  if d is null or d > ksa_day() or d < ksa_day() - 60 or w is null or w not between 25 and 300 or f not between 2 and 75 or u not between 5 and 120 or u >= w then return 'bad'; end if;
  if coalesce(cnt, false) and not exists (select 1 from body_checks where member_id = mid and day = d) then r := use_member(mid, 'inbody'); if r <> 'ok' then return r; end if; end if;
  insert into body_checks(member_id, day, kg, fat, muscle, who) values (mid, d, w, f, u, staff_name()) on conflict (member_id, day) do update set kg = excluded.kg, fat = excluded.fat, muscle = excluded.muscle, who = excluded.who; return 'ok'; end $$;
create or replace function body_del(i bigint) returns boolean language plpgsql security definer set search_path = public as $$
begin if not staff_can('mem') then raise exception 'not allowed'; end if; delete from body_checks where id = i; return found; end $$;
create or replace function body_mine(tk text) returns jsonb language sql stable security definer set search_path = public as $$
  select case when shop_acc(tk) is null then null else coalesce((select jsonb_object_agg(m.id, jsonb_build_object('ok', h.member_id is not null, 'list', body_list(m.id))) from members m left join member_health h on h.member_id = m.id where lower(m.email) = shop_acc(tk)), '{}') end $$;
create or replace function body_agree(tk text, mid bigint, yes boolean) returns boolean language plpgsql security definer set search_path = public as $$
begin if not exists (select 1 from members where id = mid and lower(email) = shop_acc(tk)) then return false; end if;
  if yes then insert into member_health(member_id) values (mid) on conflict do nothing; else delete from body_checks where member_id = mid; delete from member_health where member_id = mid; end if; return true; end $$;
-- من حذفت حسابها تُحذف قياساتها وموافقتها معه
create or replace function body_forget() returns trigger language plpgsql security definer set search_path = public as $$
begin delete from body_checks b using members m where m.id = b.member_id and lower(m.email) = lower(old.email); delete from member_health b using members m where m.id = b.member_id and lower(m.email) = lower(old.email); return null; end $$;
drop trigger if exists body_forget on member_accounts;
create trigger body_forget after delete on member_accounts for each row execute function body_forget();

-- ===== تقييم الحصة: لمن سُجّل حضورها، خلال 14 يومًا =====
create or replace function class_past(tk text) returns jsonb language sql stable security definer set search_path = public as $$
  select case when shop_acc(tk) is null then null else coalesce((select jsonb_agg(x) from (select b.id, b.day, c.name, c.name_en, coalesce((select t.name from team t where t.id = c.team_id), c.coach) coach, r.stars, r.note
    from bookings b join members m on m.id = b.member_id join classes c on c.id = b.class_id left join class_rates r on r.booking_id = b.id where lower(m.email) = shop_acc(tk) and b.came and c.kind <> 'o' and b.day >= ksa_day() - 14 order by b.day desc, c.start_at desc limit 8) x), '[]') end $$;
create or replace function class_rate(tk text, bid bigint, s int, t text default null) returns text language plpgsql security definer set search_path = public as $$
declare b record; begin if s is null or s not between 1 and 5 or length(coalesce(t, '')) > 200 then return 'bad'; end if;
  select x.id, x.member_id, x.day, c.name, coalesce((select q.name from team q where q.id = c.team_id), c.coach) coach into b from bookings x join members m on m.id = x.member_id join classes c on c.id = x.class_id
    where x.id = bid and x.came and x.day >= ksa_day() - 14 and lower(m.email) = shop_acc(tk); if not found then return 'gone'; end if;
  insert into class_rates(booking_id, member_id, class_name, coach, day, stars, note) values (b.id, b.member_id, b.name, b.coach, b.day, s, nullif(trim(t), '')) on conflict (booking_id) do update set stars = excluded.stars, note = excluded.note, at = now(); return 'ok'; end $$;
-- للمديرة وحدها، وبلا اسم صاحبة التقييم
create or replace function rates_admin() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  return jsonb_build_object('n', (select count(*) from class_rates where day > ksa_day() - 90),
    'classes', coalesce((select jsonb_agg(x) from (select class_name name, count(*) n, round(avg(stars), 1) a from class_rates where day > ksa_day() - 90 group by 1 order by 3 desc, 2 desc) x), '[]'),
    'coaches', coalesce((select jsonb_agg(x) from (select coach name, count(*) n, round(avg(stars), 1) a from class_rates where day > ksa_day() - 90 and coach is not null group by 1 order by 3 desc, 2 desc) x), '[]'),
    'notes', coalesce((select jsonb_agg(x) from (select stars, note, class_name name, coach, day from class_rates where note is not null order by at desc limit 20) x), '[]')); end $$;

-- ===== إقفال اليوم =====
create or replace function day_due(d date) returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((select sum(price) from receipts where not void and (created_at at time zone 'Asia/Riyadh')::date = d), 0) + coalesce((select sum(total) from shop_orders where status = 'done' and (closed_at at time zone 'Asia/Riyadh')::date = d), 0) $$;
create or replace function day_money(d date) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not staff_can('day') then raise exception 'not allowed'; end if;
  if not is_owner() and d not in (ksa_day(), ksa_day() - 1) then return '{"r":"old"}'; end if;
  return jsonb_build_object('today', ksa_day(), 'due', day_due(d),
    'subs', coalesce((select jsonb_agg(x) from (select coalesce(pay, '') pay, count(*) n, sum(price) s from receipts where not void and (created_at at time zone 'Asia/Riyadh')::date = d group by 1 order by 3 desc) x), '[]'),
    'shop', (select jsonb_build_object('n', count(*), 's', coalesce(sum(total), 0)) from shop_orders where status = 'done' and (closed_at at time zone 'Asia/Riyadh')::date = d),
    'void', (select count(*) from receipts where void and (created_at at time zone 'Asia/Riyadh')::date = d),
    'lines', coalesce((select jsonb_agg(x order by x.at) from (select id, plan_name t, pay, price s, to_char(created_at at time zone 'Asia/Riyadh', 'HH24:MI') at, 'r' k from receipts where not void and (created_at at time zone 'Asia/Riyadh')::date = d
      union all select id, null, null, total, to_char(closed_at at time zone 'Asia/Riyadh', 'HH24:MI'), 's' from shop_orders where status = 'done' and (closed_at at time zone 'Asia/Riyadh')::date = d) x), '[]'),
    'close', (select to_jsonb(c) from day_close c where c.day = d)); end $$;
create or replace function day_save(d date, a numeric, b numeric, c numeric, t text default null) returns text language plpgsql security definer set search_path = public as $$
declare o boolean := is_owner(); u numeric; begin if not staff_can('day') then raise exception 'not allowed'; end if;
  if d is null or d > ksa_day() or d < ksa_day() - (case when o then 60 else 1 end) then return 'old'; end if;
  if a is null or b is null or c is null or least(a, b, c) < 0 or greatest(a, b, c) > 9999999 or length(coalesce(t, '')) > 300 then return 'bad'; end if;
  if not o and exists (select 1 from day_close where day = d) then return 'closed'; end if;
  u := day_due(d); insert into day_close(day, due, cash, card, bank, note, who) values (d, u, a, b, c, nullif(trim(t), ''), staff_name())
    on conflict (day) do update set due = excluded.due, cash = excluded.cash, card = excluded.card, bank = excluded.bank, note = excluded.note, who = excluded.who, at = now();
  insert into staff_log(who, act, name, detail) values (staff_name(), 'day:close', d::text, jsonb_build_object('due', u, 'got', a + b + c)); return 'ok'; end $$;
create or replace function day_list() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if; return coalesce((select jsonb_agg(to_jsonb(x) || jsonb_build_object('now', day_due(x.day)) order by x.day desc) from (select * from day_close order by day desc limit 31) x), '[]'); end $$;

-- ===== الصلاحيات: إقفال اليوم p:day، مغلق حتى تفتحه المديرة =====
create or replace function staff_secs(usr text, s text[]) returns boolean language plpgsql security definer set search_path = public as $$
declare ok text[] := array['p:req','p:mem','p:ent','p:shop','p:ads','p:room','p:day','t:start','t:req','t:mem','t:cls','t:rcp','t:door','t:ads','t:st','t:gate','t:team','t:perm','t:app','t:room'];
begin if not is_owner() then raise exception 'not allowed'; end if;
  if s is null or not s <@ ok then raise exception 'bad section'; end if;
  update admins set secs = (select coalesce(array_agg(distinct x order by x), '{}') from unnest(s) x), panel = exists (select 1 from unnest(s) x where x like 'p:%') where role = 'staff' and lower(email) = lower(usr) || '@staff.almaateeq.com'; return found; end $$;

revoke all on function pack_classes(bigint), miss_until(bigint), room_book(bigint, date, bigint), class_set(text, bigint, date, boolean), class_rules(text), ar_day(date), ar_time(time), club_mail(bigint, text, text, text, text), remind_run(), book_up(), rules_admin(), rules_set(jsonb),
  body_list(bigint), body_admin(bigint), body_put(bigint, date, numeric, numeric, numeric, boolean), body_del(bigint), body_mine(text), body_agree(text, bigint, boolean), body_forget(), class_past(text), class_rate(text, bigint, int, text), rates_admin(), day_due(date), day_money(date), day_save(date, numeric, numeric, numeric, text), day_list() from public, anon, authenticated;
grant execute on function room_book(bigint, date, bigint), rules_admin(), rules_set(jsonb), body_admin(bigint), body_put(bigint, date, numeric, numeric, numeric, boolean), body_del(bigint), rates_admin(), day_money(date), day_save(date, numeric, numeric, numeric, text), day_list() to authenticated;
grant execute on function class_set(text, bigint, date, boolean), class_rules(text), body_mine(text), body_agree(text, bigint, boolean), class_past(text), class_rate(text, bigint, int, text) to anon, authenticated;
notify pgrst, 'reload schema';
