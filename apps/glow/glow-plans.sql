-- Glow Fitness: حدود الباقات (التجميد، وحصص التدريب الشخصي، وقياس InBody) وجدول الحصص الجماعية
-- يُشغَّل بعد glow-layout.sql. إضافة فقط: لا يمس بيانات موجودة، وإعادة تشغيله لا تضر
alter table packages add column if not exists freeze_days int not null default 0;   -- مجموع أيام التجميد في الاشتراك
alter table packages add column if not exists freeze_times int not null default 0;  -- أقصى عدد لمرات التجميد
alter table packages add column if not exists sessions int;                         -- حصص التدريب الشخصي
alter table packages add column if not exists inbody int;
update packages p set freeze_days = r.d, freeze_times = r.t, sessions = r.s, inbody = r.i
  from (values ('g1',0,0,null::int,null::int), ('g3',10,1,null,null), ('g6',20,2,null,null), ('g12',30,5,null,null),
               ('pt12',3,1,12,2), ('pt16',3,1,16,2), ('pt20',7,1,20,2)) r(id,d,t,s,i)
  where p.id = r.id and p.freeze_days = 0 and p.freeze_times = 0 and p.sessions is null;

alter table members add column if not exists cycle int not null default 1;   -- يزيد مع كل تجديد، فتبدأ العدّادات من جديد
alter table members add column if not exists sessions_total int;             -- يُكتب فقط إن رُحّلت حصص باقية من الاشتراك السابق

create table if not exists usage_log (
  id bigint generated always as identity primary key,
  member_id bigint not null references members(id) on delete cascade,
  cycle int not null,
  kind text not null check (kind in ('pt', 'inbody', 'freeze')),
  days int,
  at timestamptz not null default now(),
  undone boolean not null default false
);
create index if not exists usage_log_member on usage_log(member_id, cycle);
alter table usage_log enable row level security;
revoke all on usage_log from anon, authenticated;
grant select on usage_log to authenticated;
drop policy if exists "admin usage" on usage_log;
create policy "admin usage" on usage_log for select to authenticated using (is_admin());

-- ما استعملته كل مشتركة في اشتراكها الحالي، وحدود باقتها
create or replace function usage_now() returns table(member_id bigint, pt bigint, inbody bigint, freeze_n bigint, freeze_d bigint, pt_max int, inbody_max int, freeze_times int, freeze_days int)
language plpgsql stable security definer set search_path = public, extensions as $$
begin
  if not is_admin() then raise exception 'not allowed'; end if;
  return query select m.id, count(*) filter (where u.kind = 'pt'), count(*) filter (where u.kind = 'inbody'), count(*) filter (where u.kind = 'freeze'),
      coalesce(sum(u.days) filter (where u.kind = 'freeze'), 0), case when k.sessions is null then null else coalesce(m.sessions_total, k.sessions) end, k.inbody, k.freeze_times, k.freeze_days
    from members m join packages k on k.id = m.plan left join usage_log u on u.member_id = m.id and u.cycle = m.cycle and not u.undone
    group by m.id, k.id;
end $$;

-- تسجيل حصة أو قياس أو تجميد. الحد تطبّقه القاعدة نفسها، فلا يُتجاوز من أي جهاز. الجواب: ok أو سبب الرفض
create or replace function use_member(mid bigint, what text, d int default null) returns text language plpgsql security definer set search_path = public, extensions as $$
declare m members; k packages; n int; s int; top int; today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  if not is_admin() then raise exception 'not allowed'; end if;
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

-- تراجع عن حصة أو قياس سُجّل بالخطأ. يبقى السطر في السجل معلَّمًا، ولا يُحسب
create or replace function undo_use(uid bigint) returns boolean language plpgsql security definer set search_path = public, extensions as $$
begin
  if not is_admin() then raise exception 'not allowed'; end if;
  update usage_log set undone = true where id = uid and kind in ('pt', 'inbody') and not undone;
  return found;
end $$;
revoke all on function usage_now(), use_member(bigint, text, int), undo_use(bigint) from public, anon;
grant execute on function usage_now(), use_member(bigint, text, int), undo_use(bigint) to authenticated;

-- ===== جدول الحصص الجماعية: تكتبه الإدارة، ويظهر في الموقع والتطبيق =====
create table if not exists classes (
  id bigint generated always as identity primary key,
  day smallint not null check (day between 0 and 6),           -- ٠ الأحد … ٦ السبت
  start_at time not null,
  mins int not null default 60 check (mins between 10 and 300),
  name text not null check (length(name) between 2 and 60),
  name_en text check (length(name_en) <= 60),
  about text check (length(about) <= 200),
  about_en text check (length(about_en) <= 200),
  coach text check (length(coach) <= 40),
  cap int check (cap between 1 and 500),
  shown boolean not null default true,
  created_at timestamptz not null default now()
);
alter table classes enable row level security;
revoke all on classes from anon, authenticated;
grant select on classes to anon;
grant select, insert, update, delete on classes to authenticated;
drop policy if exists "classes read" on classes;
create policy "classes read" on classes for select to anon, authenticated using (shown or is_admin());
drop policy if exists "classes write" on classes;
create policy "classes write" on classes for all to authenticated using (is_admin()) with check (is_admin());

-- ما تراه المشتركة في حسابها، ومعه حصصها وقياساتها وتجميدها الباقي (كانت الدالة في glow-accounts.sql)
create or replace function member_me(tk text) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare e text; r jsonb;
begin
  update member_sessions set seen_at = now() where hash = sha(tk) and seen_at > now() - interval '180 days' returning email into e;
  if e is null then return null; end if;
  if e = (select v from gate_settings where k = 'demo_email') then
    return jsonb_build_object('email', e, 'members', jsonb_build_array(jsonb_build_object('id', 1000, 'name', 'حساب تجريبي', 'plan', 'g3',
      'start', current_date - 20, 'end', current_date + 70, 'status', 'active', 'receipts', '[]'::jsonb, 'visits', jsonb_build_array(now() - interval '1 day'))));
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'plan', m.plan, 'start', m.start_date, 'end', m.end_date, 'status', m.status,
      'use', (select jsonb_build_object('pt', count(*) filter (where u.kind = 'pt'), 'pt_max', max(case when k.sessions is null then null else coalesce(m.sessions_total, k.sessions) end),
          'inbody', count(*) filter (where u.kind = 'inbody'), 'inbody_max', max(k.inbody), 'freeze_n', count(*) filter (where u.kind = 'freeze'), 'freeze_times', max(k.freeze_times),
          'freeze_d', coalesce(sum(u.days) filter (where u.kind = 'freeze'), 0), 'freeze_days', max(k.freeze_days))
        from packages k left join usage_log u on u.member_id = m.id and u.cycle = m.cycle and not u.undone where k.id = m.plan),
      'receipts', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'token', x.token, 'plan', x.plan_name, 'price', x.price, 'start', x.start_date, 'end', x.end_date) order by x.id desc), '[]') from receipts x where x.member_id = m.id and not x.void),
      'visits', (select coalesce(jsonb_agg(v.at order by v.at desc), '[]') from (select at from entries where member_id = m.id and allowed order by at desc limit 10) v)) order by m.id), '[]')
    into r from members m where lower(m.email) = e;
  return jsonb_build_object('email', e, 'members', r);
end $$;
notify pgrst, 'reload schema';
