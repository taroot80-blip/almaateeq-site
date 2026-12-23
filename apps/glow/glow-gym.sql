-- Glow Fitness: قاعدة بيانات النادي (تُشغَّل مرة واحدة في SQL Editor في مشروع Supabase الخاص بالنادي)
-- الجداول: المديرون، طلبات الاشتراك من الموقع، المشتركات، سجل الدخول من جهاز البصمة، والإعدادات.
-- برنامج البوابة على حاسوب النادي لا يحمل مفتاحًا سريًا لقاعدة البيانات، بل «رمز بوابة» يُنشأ من لوحة الإدارة.

create extension if not exists pgcrypto with schema extensions;

create table if not exists admins (email text primary key);

create table if not exists requests (
  id bigint generated always as identity primary key,
  package_id text not null,
  package_name text not null,
  price numeric,
  name text not null check (length(name) between 2 and 60),
  phone text not null check (phone ~ '^05[0-9]{8}$'),
  start_date date,
  pay text,
  note text check (note is null or length(note) <= 300),
  status text not null default 'new' check (status in ('new','approved','rejected')),
  member_id bigint,
  created_at timestamptz not null default now()
);

create sequence if not exists member_no start 1001;
create table if not exists members (
  id bigint primary key default nextval('member_no'),   -- رقم المشتركة في جهاز البصمة (employeeNo)
  name text not null,
  phone text unique,
  plan text not null,
  start_date date not null,
  end_date date not null,
  status text not null default 'active' check (status in ('active','frozen','cancelled')),
  card text,
  note text,
  freeze_used int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists entries (
  id bigint generated always as identity primary key,
  member_id bigint,
  name text,
  at timestamptz not null,
  allowed boolean,
  method text,
  unique (member_id, at)
);

create table if not exists gate_settings (k text primary key, v text);

-- ===== الصلاحيات =====
-- صلاحية الوصول عبر الواجهة البرمجية (تلزم إن لم يُفعَّل «Grant API access to new tables automatically»)؛ والحماية الفعلية بسياسات RLS أدناه
grant usage on schema public to anon, authenticated;
grant insert on requests to anon, authenticated;
grant select, insert, update, delete on admins, requests, members, entries, gate_settings to authenticated;
grant usage, select on sequence member_no to authenticated;
alter table admins enable row level security;
alter table requests enable row level security;
alter table members enable row level security;
alter table entries enable row level security;
alter table gate_settings enable row level security;

create or replace function is_admin() returns boolean language sql stable security definer set search_path = public, extensions as
$$ select exists(select 1 from admins where lower(email) = lower(coalesce(auth.jwt()->>'email',''))) $$;

drop policy if exists "admins read self" on admins;
create policy "admins read self" on admins for select using (is_admin());

-- الزائرة ترسل طلب اشتراك فقط، ولا ترى الطلبات
drop policy if exists "anyone can request" on requests;
create policy "anyone can request" on requests for insert to anon, authenticated with check (status = 'new' and member_id is null);
drop policy if exists "admin requests" on requests;
create policy "admin requests" on requests for all using (is_admin()) with check (is_admin());

drop policy if exists "admin members" on members;
create policy "admin members" on members for all using (is_admin()) with check (is_admin());
drop policy if exists "admin entries" on entries;
create policy "admin entries" on entries for all using (is_admin()) with check (is_admin());
drop policy if exists "admin gate settings" on gate_settings;
create policy "admin gate settings" on gate_settings for all using (is_admin()) with check (is_admin());

create or replace function touch() returns trigger language plpgsql as $$ begin new.updated_at = now(); return new; end $$;
drop trigger if exists members_touch on members;
create trigger members_touch before update on members for each row execute function touch();

-- ===== رمز البوابة: تنشئه المديرة من اللوحة، ويُكتب في برنامج البوابة =====
create or replace function new_gate_token() returns text language plpgsql security definer set search_path = public, extensions as $$
declare t text := encode(extensions.gen_random_bytes(24), 'hex');
begin
  if not is_admin() then raise exception 'not allowed'; end if;
  insert into gate_settings(k, v) values ('token_hash', encode(extensions.digest(t, 'sha256'), 'hex'))
    on conflict (k) do update set v = excluded.v;
  return t;
end $$;

create or replace function gate_ok(token text) returns boolean language sql stable security definer set search_path = public, extensions as
$$ select exists(select 1 from gate_settings where k = 'token_hash' and v = encode(extensions.digest(coalesce(token,''), 'sha256'), 'hex')) $$;

-- البرنامج يقرأ المشتركات
create or replace function gate_members(token text) returns setof members language plpgsql stable security definer set search_path = public, extensions as $$
begin
  if not gate_ok(token) then raise exception 'bad gate token'; end if;
  return query select * from members order by id;
end $$;

-- البرنامج يحفظ مشتركة أضافتها الإدارة من حاسوب النادي
create or replace function gate_save_member(token text, m jsonb) returns bigint language plpgsql security definer set search_path = public, extensions as $$
declare nid bigint;
begin
  if not gate_ok(token) then raise exception 'bad gate token'; end if;
  if (m->>'id') is not null and exists(select 1 from members where id = (m->>'id')::bigint) then
    update members set name = m->>'name', phone = nullif(m->>'phone',''), plan = m->>'plan', start_date = (m->>'start')::date,
      end_date = (m->>'end')::date, status = m->>'status', card = nullif(m->>'card','') where id = (m->>'id')::bigint returning id into nid;
  else
    insert into members(id, name, phone, plan, start_date, end_date, status, card)
      values (coalesce((m->>'id')::bigint, nextval('member_no')), m->>'name', nullif(m->>'phone',''), m->>'plan', (m->>'start')::date,
              (m->>'end')::date, coalesce(m->>'status','active'), nullif(m->>'card',''))
      returning id into nid;
  end if;
  return nid;
end $$;

create or replace function gate_delete_member(token text, mid bigint) returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  if not gate_ok(token) then raise exception 'bad gate token'; end if;
  delete from members where id = mid;
end $$;

-- البرنامج يرفع سجل الدخول من الجهاز
create or replace function gate_entries(token text, rows jsonb) returns int language plpgsql security definer set search_path = public, extensions as $$
declare n int;
begin
  if not gate_ok(token) then raise exception 'bad gate token'; end if;
  insert into entries(member_id, name, at, allowed, method)
    select nullif(r->>'id','')::bigint, r->>'name', (r->>'time')::timestamptz, (r->>'allowed')::boolean, r->>'how'
    from jsonb_array_elements(rows) r
    where (r->>'time') is not null
  on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

revoke all on function gate_members(text), gate_save_member(text, jsonb), gate_delete_member(text, bigint), gate_entries(text, jsonb) from public;
grant execute on function gate_members(text), gate_save_member(text, jsonb), gate_delete_member(text, bigint), gate_entries(text, jsonb) to anon, authenticated;
grant execute on function new_gate_token() to authenticated;

-- بعد التشغيل: ضع بريد المديرة هنا، ثم أنشئ لها مستخدمًا بالبريد نفسه من Authentication ← Users
-- insert into admins(email) values ('بريد المديرة') on conflict do nothing;   ← اكتبه في SQL Editor فقط، ولا تحفظه في هذا الملف

-- إشعار فوري في لوحة الإدارة عند وصول طلب جديد
do $$ begin
  alter publication supabase_realtime add table requests;
exception when others then null; end $$;
