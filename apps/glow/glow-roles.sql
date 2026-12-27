-- Glow Fitness: صلاحيات الموظفات، وسجل التغييرات، ورقما برنامج البوابة. يُشغَّل بعد glow-team.sql، وإعادة تشغيله لا تضر
-- owner: المديرة، وصلاحيتها كاملة. staff: الموظفة، تعمل على المشتركات والطلبات والإيصالات فقط. والمنع هنا في القاعدة، لا في الصفحة وحدها
alter table admins add column if not exists role text not null default 'owner' check (role in ('owner','staff'));
alter table admins add column if not exists name text;
alter table admins add column if not exists active boolean not null default true;

create or replace function my_role() returns text language sql stable security definer set search_path = public, extensions as
$$ select role from admins where active and lower(email) = lower(coalesce(auth.jwt()->>'email','')) $$;
create or replace function is_admin() returns boolean language sql stable security definer set search_path = public, extensions as $$ select my_role() is not null $$;
create or replace function is_owner() returns boolean language sql stable security definer set search_path = public, extensions as $$ select coalesce(my_role() = 'owner', false) $$;

-- قائمة المديرات لا تُكتب من أي صفحة. والموظفات تُدار بالدوال أدناه، وهي لا تلمس صف مديرة أبدًا
revoke all on admins from anon, authenticated;
grant select on admins to authenticated;
drop policy if exists "admins read self" on admins;
create policy "admins read self" on admins for select to authenticated using (is_owner() or (is_admin() and lower(email) = lower(coalesce(auth.jwt()->>'email',''))));

drop policy if exists "admin requests" on requests;
drop policy if exists "staff requests see" on requests;  create policy "staff requests see" on requests for select to authenticated using (is_admin());
drop policy if exists "staff requests edit" on requests; create policy "staff requests edit" on requests for update to authenticated using (is_admin()) with check (is_admin());
drop policy if exists "owner requests" on requests;      create policy "owner requests" on requests for all to authenticated using (is_owner()) with check (is_owner());

drop policy if exists "admin members" on members;
drop policy if exists "staff members see" on members;    create policy "staff members see" on members for select to authenticated using (is_admin());
drop policy if exists "staff members add" on members;    create policy "staff members add" on members for insert to authenticated with check (is_admin() and status <> 'cancelled');
drop policy if exists "staff members edit" on members;   create policy "staff members edit" on members for update to authenticated using (is_admin()) with check (is_owner() or (is_admin() and status <> 'cancelled'));
drop policy if exists "owner members" on members;        create policy "owner members" on members for delete to authenticated using (is_owner());

drop policy if exists "admin entries" on entries;
drop policy if exists "staff entries" on entries;        create policy "staff entries" on entries for select to authenticated using (is_admin());
revoke insert, update, delete on entries from anon, authenticated;

drop policy if exists "admin gate settings" on gate_settings;
revoke all on gate_settings from anon, authenticated;

-- الإيصالات: الموظفة تصدر، وترى ما صدر قبل دقائق، وترى إيصالات مشتركة بعينها بدالة. لا ترى الجدول كله، ولا تلغي
drop policy if exists "admin receipts" on receipts;
drop policy if exists "owner receipts" on receipts;      create policy "owner receipts" on receipts for all to authenticated using (is_owner()) with check (is_owner());
drop policy if exists "staff receipts add" on receipts;  create policy "staff receipts add" on receipts for insert to authenticated with check (is_admin() and not void and created_at > now() - interval '1 minute');
drop policy if exists "staff receipts new" on receipts;  create policy "staff receipts new" on receipts for select to authenticated using (is_admin() and created_at > now() - interval '5 minutes');
create or replace function receipts_of(mid bigint) returns setof receipts language plpgsql stable security definer set search_path = public as $$
begin if not is_admin() then raise exception 'not allowed'; end if; return query select * from receipts r where r.member_id = mid order by r.id desc limit 5; end $$;

drop policy if exists "admin packages" on packages;      drop policy if exists "owner packages" on packages;
create policy "owner packages" on packages for all to authenticated using (is_owner()) with check (is_owner());
drop policy if exists "staff packages" on packages;      create policy "staff packages" on packages for select to authenticated using (is_admin());
drop policy if exists "layout add" on site_layout;       create policy "layout add" on site_layout for insert to authenticated with check (is_owner());
drop policy if exists "layout edit" on site_layout;      create policy "layout edit" on site_layout for update to authenticated using (is_owner()) with check (is_owner());
drop policy if exists "classes write" on classes;        create policy "classes write" on classes for all to authenticated using (is_owner()) with check (is_owner());
drop policy if exists "staff settings" on staff_settings;     drop policy if exists "owner settings" on staff_settings;
create policy "owner settings" on staff_settings for all to authenticated using (is_owner()) with check (is_owner());
drop policy if exists "staff settings see" on staff_settings; create policy "staff settings see" on staff_settings for select to authenticated using (is_admin());
do $$ declare t text; begin foreach t in array array['team','team_log','team_off'] loop
  execute format('drop policy if exists "admin %s" on %I', t, t); execute format('drop policy if exists "owner %s" on %I', t, t);
  execute format('create policy "owner %s" on %I for all to authenticated using (is_owner()) with check (is_owner())', t, t);
end loop; end $$;

-- الدوام ورمز البوابة للمديرة وحدها: الدوال نفسها، وشرطها is_owner
do $$ declare f record; begin
  for f in select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname in ('team_admin','team_punch','team_day','team_leave','new_gate_token') loop
    execute replace(pg_get_functiondef(f.oid), 'if not is_admin()', 'if not is_owner()');
  end loop; end $$;

-- ===== الموظفات =====
-- اسم الدخول للموظفة بريد داخلي لا صندوق له، فلا تُستعاد كلمة سرها إلا من المديرة
create or replace function staff_list() returns jsonb language plpgsql stable security definer set search_path = public, auth as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  return jsonb_build_object('owners', (select count(*) from admins where role = 'owner' and active),
    'staff', coalesce((select jsonb_agg(jsonb_build_object('user', split_part(a.email, '@', 1), 'name', a.name, 'active', a.active, 'seen', u.last_sign_in_at) order by a.name) from admins a left join auth.users u on lower(u.email::text) = lower(a.email) where a.role = 'staff'), '[]'),
    'pins', jsonb_build_object('owner', exists(select 1 from gate_settings where k = 'pin_owner'), 'staff', exists(select 1 from gate_settings where k = 'pin_staff'))); end $$;
create or replace function staff_put(usr text, nm text, on_ boolean) returns boolean language plpgsql security definer set search_path = public as $$
declare e text := lower(usr) || '@staff.glowfitness.app';
begin
  if not is_owner() then raise exception 'not allowed'; end if;
  if usr !~ '^[a-z0-9][a-z0-9._-]{2,29}$' or length(trim(coalesce(nm,''))) not between 2 and 40 then raise exception 'bad name'; end if;
  insert into admins(email, role, name, active) values (e, 'staff', trim(nm), on_) on conflict (email) do update set name = excluded.name, active = excluded.active where admins.role = 'staff';
  return found; end $$;
create or replace function staff_uid(usr text) returns uuid language plpgsql stable security definer set search_path = public, auth as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  return (select u.id from auth.users u join admins a on lower(a.email) = lower(u.email::text) and a.role = 'staff' where lower(u.email::text) = lower(usr) || '@staff.glowfitness.app'); end $$;
create or replace function staff_del(usr text) returns boolean language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  delete from admins where role = 'staff' and lower(email) = lower(usr) || '@staff.glowfitness.app'; return found; end $$;

-- ===== رقما برنامج البوابة: يُحفظ أثر الرقم فقط (PBKDF2)، لا الرقم نفسه =====
create or replace function gate_pin_set(which text, h text) returns void language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  if which not in ('owner','staff') or h !~ '^[0-9]{6}\$[A-Za-z0-9+/=]{20,30}\$[A-Za-z0-9+/=]{40,50}$' then raise exception 'bad pin'; end if;
  insert into gate_settings(k, v) values ('pin_' || which, h) on conflict (k) do update set v = excluded.v; end $$;
create or replace function gate_pins(token text) returns jsonb language plpgsql stable security definer set search_path = public, extensions as $$
begin if not gate_ok(token) then raise exception 'bad gate token'; end if;
  return jsonb_build_object('owner', (select v from gate_settings where k = 'pin_owner'), 'staff', (select v from gate_settings where k = 'pin_staff')); end $$;

-- ===== سجل التغييرات: من غيّر ماذا ومتى =====
create table if not exists staff_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  who text not null, act text not null, mid bigint, name text, detail jsonb
);
create index if not exists staff_log_at on staff_log(at);
alter table staff_log enable row level security;
revoke all on staff_log from anon, authenticated;
grant select on staff_log to authenticated;
drop policy if exists "owner log" on staff_log;
create policy "owner log" on staff_log for select to authenticated using (is_owner());
create or replace function log_change() returns trigger language plpgsql security definer set search_path = public as $$
declare n jsonb := '{}'; o jsonb := '{}'; d jsonb := '{}'; k text; w text; r jsonb;
begin
  if tg_op <> 'DELETE' then n := to_jsonb(new); end if; if tg_op <> 'INSERT' then o := to_jsonb(old); end if; r := case when tg_op = 'DELETE' then o else n end;
  foreach k in array case when tg_table_name = 'members' then array['plan','start_date','end_date','status','card','phone','email','name'] else array['price','pay','plan_name','void'] end loop
    if tg_op = 'INSERT' then if k in ('plan','end_date','price','pay') then d := d || jsonb_build_object(k, n->k); end if;
    elsif tg_op = 'UPDATE' and n->k is distinct from o->k then d := d || jsonb_build_object(k, jsonb_build_array(o->k, n->k)); end if;
  end loop;
  if tg_op = 'UPDATE' and d = '{}' then return null; end if;
  select coalesce(a.name, case when a.role = 'owner' then 'المديرة' end) into w from admins a where lower(a.email) = lower(coalesce(auth.jwt()->>'email',''));
  insert into staff_log(who, act, mid, name, detail) values (coalesce(w, case when auth.jwt()->>'email' is null then 'برنامج البوابة' else '؟' end), tg_table_name || ':' || lower(tg_op),
    case when tg_table_name = 'members' then (r->>'id')::bigint else (r->>'member_id')::bigint end, r->>'name', d);
  if random() < 0.01 then delete from staff_log where at < now() - interval '1 year'; end if;
  return null;
end $$;
drop trigger if exists log_members on members;   create trigger log_members after insert or update or delete on members for each row execute function log_change();
drop trigger if exists log_receipts on receipts; create trigger log_receipts after insert or update or delete on receipts for each row execute function log_change();

revoke all on function my_role(), is_owner(), receipts_of(bigint), staff_list(), staff_put(text, text, boolean), staff_uid(text), staff_del(text), gate_pin_set(text, text), gate_pins(text), log_change() from public, anon, authenticated;
grant execute on function my_role(), is_owner() to anon, authenticated;
grant execute on function receipts_of(bigint), staff_list(), staff_put(text, text, boolean), staff_uid(text), staff_del(text), gate_pin_set(text, text) to authenticated;
grant execute on function gate_pins(text) to anon, authenticated;
notify pgrst, 'reload schema';
