-- مفتاح الإعلانات (لوحتك الخاصة almaateeq.com/ads): هوية كل تطبيق
-- أين أُنشئ (الإيميل والمستودع وقاعدة البيانات)، والخدمات التي أخذها من مواقع أخرى ووظيفة كل منها.
-- يُشغَّل مرة واحدة في Supabase ← SQL Editor ← Run، ولا ضرر من تشغيله مرة أخرى.
-- لا يمسّ المفاتيح ولا ما تقرؤه التطبيقات. البيانات نفسها لا تُكتب في هذا الملف لأن المستودع عام.

create table if not exists public.ad_origins (
  app_id      text primary key check (app_id ~ '^[a-z0-9_-]{2,30}$'),
  name        text,
  package     text,
  email       text,
  repo        text check (repo is null or repo ~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'),
  place       text,
  is_private  boolean,
  db_email    text,
  db_project  text,
  db_note     text,
  services    jsonb not null default '[]'::jsonb check (jsonb_typeof(services) = 'array'),
  checked_on  date,
  updated_at  timestamptz not null default now()
);
-- مقفل تمامًا: لا يُقرأ ولا يُكتب إلا بالدالتين أدناه، وكلتاهما تطلب رمز اللوحة
alter table public.ad_origins enable row level security;
revoke all on public.ad_origins from public, anon, authenticated;

create or replace function public.ad_origins_list(p_pass text) returns setof public.ad_origins
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(public.ad_admin_check(p_pass)::text, '') not in ('true', 't') then
    raise exception 'الرمز غير صحيح.';
  end if;
  return query select * from public.ad_origins order by app_id;
end $$;

create or replace function public.ad_origin_save(p_pass text, p_app text, p_data jsonb) returns public.ad_origins
language plpgsql security definer set search_path = public as $$
declare
  r public.ad_origins;
begin
  if coalesce(public.ad_admin_check(p_pass)::text, '') not in ('true', 't') then
    raise exception 'الرمز غير صحيح.';
  end if;
  if p_app is null or p_app !~ '^[a-z0-9_-]{2,30}$' or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text) > 20000 then
    raise exception 'البيانات غير صحيحة.';
  end if;
  if nullif(trim(p_data->>'repo'), '') !~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' then
    raise exception 'اكتب المستودع هكذا: الحساب/المستودع';
  end if;
  insert into public.ad_origins as o (app_id, name, email, repo, place, db_email, db_project, services, updated_at)
  values (p_app, nullif(trim(p_data->>'name'), ''), nullif(trim(p_data->>'email'), ''), nullif(trim(p_data->>'repo'), ''),
          nullif(trim(p_data->>'place'), ''), nullif(trim(p_data->>'db_email'), ''), nullif(trim(p_data->>'db_project'), ''),
          case when jsonb_typeof(p_data->'services') = 'array' then p_data->'services' else '[]'::jsonb end, now())
  on conflict (app_id) do update set
    email = excluded.email, place = excluded.place,
    is_private = case when o.repo is not distinct from excluded.repo then o.is_private end,
    repo = excluded.repo, db_email = excluded.db_email, db_project = excluded.db_project,
    db_note = case when o.db_project is not distinct from excluded.db_project then o.db_note end,
    services = excluded.services, updated_at = now()
  returning * into r;
  return r;
end $$;

revoke all on function public.ad_origins_list(text), public.ad_origin_save(text, text, jsonb) from public;
grant execute on function public.ad_origins_list(text), public.ad_origin_save(text, text, jsonb) to anon, authenticated;

notify pgrst, 'reload schema';
