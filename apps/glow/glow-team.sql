-- Glow Fitness: دوام الموظفات والمدربات من جهاز الباب نفسه. يُشغَّل بعد glow-consent.sql، وإعادة تشغيله لا تضر
-- أرقامهن تبدأ من 900001 حتى لا تلتقي بأرقام المشتركات. ولا تصل بصمة ولا صورة وجه إلى هنا
create sequence if not exists team_no start 900001;
create table if not exists team (
  id bigint primary key default nextval('team_no') check (id > 900000),
  kind text not null check (kind in ('staff','coach')),
  name text not null check (length(name) between 2 and 60),
  job text check (length(job) <= 60),
  phone text check (phone ~ '^05[0-9]{8}$'), email text check (length(email) <= 120),
  start_date date not null default current_date,
  shift_start time, shift_end time,                  -- بلا موعد: تُحسب الأيام والساعات وحدها
  days int[] not null default '{0,1,2,3,4}' check (days <@ '{0,1,2,3,4,5,6}'),   -- 0 = الأحد
  grace int not null default 10 check (grace between 0 and 120),
  active boolean not null default true, card text,
  face_n int, fp_n int, card_n int, access_at timestamptz,
  created_at timestamptz not null default now(),
  check ((shift_start is null) = (shift_end is null))
);
create table if not exists team_log (
  id bigint generated always as identity primary key,
  team_id bigint not null references team(id) on delete cascade,
  at timestamptz not null, method text, by_email text,     -- by_email: من أضافتها يدويًا
  created_at timestamptz not null default now(),
  unique (team_id, at)
);
create index if not exists team_log_at on team_log(at);
create table if not exists team_off (                      -- إجازة لواحدة، أو عطلة للنادي كله حين يكون team_id فارغًا
  id bigint generated always as identity primary key,
  team_id bigint references team(id) on delete cascade,
  day date not null, by_email text, created_at timestamptz not null default now()
);
create unique index if not exists team_off_one on team_off(coalesce(team_id, 0), day);
do $$ declare t text; begin foreach t in array array['team','team_log','team_off'] loop
  execute format('alter table %I enable row level security', t); execute format('revoke all on %I from anon, authenticated', t);
  execute format('drop policy if exists "admin %s" on %I', t, t);
  execute format('create policy "admin %s" on %I for all to authenticated using (is_admin()) with check (is_admin())', t, t);
end loop; end $$;
grant select, insert, update, delete on team to authenticated;
grant usage on sequence team_no to authenticated;
grant select on team_log, team_off to authenticated;

-- الحضور أول بصمة في اليوم، والانصراف آخر بصمة. ينتهي اليوم الرابعة فجرًا، لمن تتأخر بعد منتصف الليل
create or replace function team_rows(d1 date, d2 date) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'now', to_char(now() at time zone 'Asia/Riyadh', 'YYYY-MM-DD"T"HH24:MI'),
    'team', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'kind', t.kind, 'name', t.name, 'job', t.job, 'phone', t.phone, 'email', t.email, 'start', t.start_date,
        's', to_char(t.shift_start, 'HH24:MI'), 'e', to_char(t.shift_end, 'HH24:MI'), 'days', to_jsonb(t.days), 'grace', t.grace, 'active', t.active, 'card', t.card,
        'face', t.face_n, 'fp', t.fp_n, 'cards', t.card_n) order by t.active desc, t.name) from team t), '[]'),
    'days', coalesce((select jsonb_agg(x) from (select team_id as id, (at at time zone 'Asia/Riyadh' - interval '4 hours')::date as d,
        to_char(min(at) at time zone 'Asia/Riyadh', 'YYYY-MM-DD"T"HH24:MI') as i, to_char(max(at) at time zone 'Asia/Riyadh', 'YYYY-MM-DD"T"HH24:MI') as o,
        count(*) as n, count(by_email) as m
      from team_log where at >= (d1 + time '04:00') at time zone 'Asia/Riyadh' and at < (d2 + 1 + time '04:00') at time zone 'Asia/Riyadh' group by 1, 2) x), '[]'),
    'off', coalesce((select jsonb_agg(jsonb_build_object('id', team_id, 'd', day)) from team_off where day between d1 and d2), '[]')) $$;
revoke all on function team_rows(date, date) from public, anon, authenticated;

drop trigger if exists bio_forget on team;
create trigger bio_forget after delete on team for each row execute function bio_forget();

create or replace function team_admin(d1 date, d2 date) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not is_admin() then raise exception 'not allowed'; end if; if d2 - d1 > 62 then raise exception 'too long'; end if; return team_rows(d1, d2); end $$;
-- إضافة بصمة نسيتها، أو إزالة ما أُضيف يدويًا. بصمات الجهاز لا تُعدَّل ولا تُحذف
create or replace function team_punch(tid bigint, ts timestamp, del boolean default false) returns boolean language plpgsql security definer set search_path = public as $$
declare a timestamptz := ts at time zone 'Asia/Riyadh';
begin
  if not is_admin() then raise exception 'not allowed'; end if;
  if del then delete from team_log where team_id = tid and by_email is not null and at >= a and at < a + interval '1 minute'; return found; end if;
  if a > now() then raise exception 'future'; end if;
  insert into team_log(team_id, at, method, by_email) values (tid, a, 'manual', coalesce(auth.jwt()->>'email', '?')) on conflict do nothing; return found;
end $$;
create or replace function team_day(tid bigint, d date) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not is_admin() then raise exception 'not allowed'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('t', to_char(at at time zone 'Asia/Riyadh', 'YYYY-MM-DD"T"HH24:MI'), 'how', method, 'by', by_email) order by at) from team_log
    where team_id = tid and at >= (d + time '04:00') at time zone 'Asia/Riyadh' and at < (d + 1 + time '04:00') at time zone 'Asia/Riyadh'), '[]'); end $$;
create or replace function team_leave(tid bigint, d date, on_ boolean) returns void language plpgsql security definer set search_path = public as $$
begin if not is_admin() then raise exception 'not allowed'; end if;
  delete from team_off where day = d and team_id is not distinct from tid;
  if on_ then insert into team_off(team_id, day, by_email) values (tid, d, coalesce(auth.jwt()->>'email', '?')); end if; end $$;

-- لبرنامج البوابة: عرض وتسجيل بطاقة فقط. لا إضافة ولا تعديل دوام من كمبيوتر الاستقبال
create or replace function gate_team(token text, d1 date, d2 date) returns jsonb language plpgsql stable security definer set search_path = public, extensions as $$
begin if not gate_ok(token) then raise exception 'bad gate token'; end if; if d2 - d1 > 62 then raise exception 'too long'; end if; return team_rows(d1, d2); end $$;
create or replace function gate_team_card(token text, tid bigint, card text) returns boolean language plpgsql security definer set search_path = public, extensions as $$
begin if not gate_ok(token) then raise exception 'bad gate token'; end if;
  update team t set card = nullif(trim(gate_team_card.card), '') where t.id = tid; return found; end $$;
revoke all on function team_admin(date, date), team_punch(bigint, timestamp, boolean), team_day(bigint, date), team_leave(bigint, date, boolean), gate_team(text, date, date), gate_team_card(text, bigint, text) from public, anon, authenticated;
grant execute on function team_admin(date, date), team_punch(bigint, timestamp, boolean), team_day(bigint, date), team_leave(bigint, date, boolean) to authenticated;
grant execute on function gate_team(text, date, date), gate_team_card(text, bigint, text) to anon, authenticated;

-- سجل الباب: بصمات الفريق إلى دوامهن، والباقي إلى سجل دخول المشتركات
create or replace function gate_entries(token text, rows jsonb) returns int language plpgsql security definer set search_path = public, extensions as $$
declare n int;
begin
  if not gate_ok(token) then raise exception 'bad gate token'; end if;
  insert into team_log(team_id, at, method)
    select t.id, (r->>'time')::timestamptz, r->>'how' from jsonb_array_elements(rows) r join team t on t.id = nullif(r->>'id','')::bigint
    where (r->>'time') is not null and (r->>'allowed')::boolean
  on conflict do nothing;
  insert into entries(member_id, name, at, allowed, method)
    select nullif(r->>'id','')::bigint, r->>'name', (r->>'time')::timestamptz, (r->>'allowed')::boolean, r->>'how'
    from jsonb_array_elements(rows) r
    where (r->>'time') is not null and coalesce(nullif(r->>'id','')::bigint, 0) <= 900000
      and (nullif(r->>'id','') is not null or not exists (select 1 from entries e where e.member_id is null and e.at = (r->>'time')::timestamptz))   -- محاولة مجهولة سُجّلت من قبل
  on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end $$;
create or replace function gate_access(token text, rows jsonb) returns int language plpgsql security definer set search_path = public, extensions as $$
declare n int;
begin
  if not gate_ok(token) then raise exception 'bad gate token'; end if;
  update members m set face_n = r.face, fp_n = r.fp, card_n = r.card, access_at = now()
    from jsonb_to_recordset(rows) as r(id bigint, face int, fp int, card int)
    where m.id = r.id and (m.face_n, m.fp_n, m.card_n) is distinct from (r.face, r.fp, r.card);
  get diagnostics n = row_count;
  update team m set face_n = r.face, fp_n = r.fp, card_n = r.card, access_at = now()
    from jsonb_to_recordset(rows) as r(id bigint, face int, fp int, card int)
    where m.id = r.id and (m.face_n, m.fp_n, m.card_n) is distinct from (r.face, r.fp, r.card);
  return n;
end $$;
notify pgrst, 'reload schema';
