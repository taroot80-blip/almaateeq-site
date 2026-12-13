-- «مفتاح الإعلانات» للمطوّرين — قاعدة بيانات المشترين
-- تُلصق مرة واحدة في SQL Editor لمشروع Supabase (ckounswwbsfbvtwczoqn).
-- جداول جديدة كلها تبدأ بـ mf_، ولا تمسّ جدول ad_switches ولا دوال لوحتك الحالية.
-- كل مشترٍ لا يرى ولا يغيّر إلا صفوفه (RLS)، وتطبيقاته لا تقرأ إلا مفاتيحها بمفتاح التطبيق.

-- ========== الجداول ==========
create table if not exists public.mf_accounts (
  owner          uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  master_enabled boolean not null default true,       -- المفتاح العام لكل تطبيقات المشتري
  plan           text    not null default 'free',     -- لا يغيّره المشتري (يُضبط بعد التحقق من الاشتراك)
  plan_until     timestamptz,
  created_at     timestamptz not null default now()
);

create table if not exists public.mf_apps (
  id            uuid primary key default gen_random_uuid(),
  owner         uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name          text not null check (char_length(btrim(name)) between 1 and 80),
  package       text check (package is null or package ~ '^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$'),
  admob_app_id  text check (admob_app_id is null or admob_app_id ~ '^ca-app-pub-[0-9]{16}~[0-9]{10}$'),
  app_key       text not null unique default replace(gen_random_uuid()::text, '-', ''),
  enabled       boolean not null default false,       -- المفتاح الرئيسي للتطبيق: مطفأ حتى يشغّله المشتري
  banner        boolean not null default true,
  interstitial  boolean not null default true,
  rewarded      boolean not null default true,
  app_open      boolean not null default false,
  gap_sec       int     not null default 180 check (gap_sec between 30 and 3600),
  updated_at    timestamptz not null default now(),
  created_at    timestamptz not null default now()
);
create index if not exists mf_apps_owner on public.mf_apps(owner);

-- رمز Google لقراءة AdMob: لا يُقرأ مباشرة، بل عبر دالتين للمالك وحده
create table if not exists public.mf_google (
  owner         uuid primary key references auth.users(id) on delete cascade,
  refresh_token text not null,
  updated_at    timestamptz not null default now()
);

-- ========== الصلاحيات ==========
alter table public.mf_accounts enable row level security;
alter table public.mf_apps     enable row level security;
alter table public.mf_google   enable row level security;

revoke all on public.mf_accounts, public.mf_apps, public.mf_google from anon, authenticated;
grant select on public.mf_accounts to authenticated;
grant insert (owner, master_enabled) on public.mf_accounts to authenticated;
grant update (master_enabled)        on public.mf_accounts to authenticated;
grant select, delete on public.mf_apps to authenticated;
grant insert (name, package, admob_app_id, enabled, banner, interstitial, rewarded, app_open, gap_sec) on public.mf_apps to authenticated;
grant update (name, package, admob_app_id, enabled, banner, interstitial, rewarded, app_open, gap_sec) on public.mf_apps to authenticated;
-- mf_google: لا صلاحية مباشرة لأحد

drop policy if exists mf_accounts_own on public.mf_accounts;
create policy mf_accounts_own on public.mf_accounts for all to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());
drop policy if exists mf_apps_own on public.mf_apps;
create policy mf_apps_own on public.mf_apps for all to authenticated
  using (owner = auth.uid()) with check (owner = auth.uid());

-- ========== الحدود والتواريخ ==========
create or replace function public.mf_app_limit(p_plan text) returns int
language sql immutable as $$ select case when p_plan = 'pro' then 100 else 3 end $$;

create or replace function public.mf_before_app() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_plan text; v_n int;
begin
  if tg_op = 'INSERT' then
    insert into mf_accounts(owner) values (new.owner) on conflict do nothing;
    select case when plan = 'pro' and (plan_until is null or plan_until > now()) then 'pro' else 'free' end
      into v_plan from mf_accounts where owner = new.owner;
    select count(*) into v_n from mf_apps where owner = new.owner;
    if v_n >= mf_app_limit(v_plan) then
      raise exception 'وصلت إلى حدّ التطبيقات في خطتك (%)', mf_app_limit(v_plan) using errcode = 'P0001';
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists mf_before_app on public.mf_apps;
create trigger mf_before_app before insert or update on public.mf_apps
  for each row execute function public.mf_before_app();

-- ========== دوال المشتري ==========
-- يُنشئ حساب المشتري عند أول دخول ويعيده
create or replace function public.mf_me() returns public.mf_accounts
language plpgsql security definer set search_path = public as $$
declare r mf_accounts;
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  insert into mf_accounts(owner) values (auth.uid()) on conflict do nothing;
  select * into r from mf_accounts where owner = auth.uid();
  return r;
end $$;

create or replace function public.mf_save_google(p_token text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or coalesce(length(p_token), 0) not between 10 and 2000 then raise exception 'bad_request'; end if;
  insert into mf_google(owner, refresh_token) values (auth.uid(), p_token)
  on conflict (owner) do update set refresh_token = excluded.refresh_token, updated_at = now();
end $$;

create or replace function public.mf_google_token() returns text
language sql security definer stable set search_path = public as $$
  select refresh_token from mf_google where owner = auth.uid()
$$;

create or replace function public.mf_forget_google() returns void
language sql security definer set search_path = public as $$
  delete from mf_google where owner = auth.uid()
$$;

-- حذف الحساب وكل بياناته (مطلوب في Google Play)
create or replace function public.mf_delete_me() returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  delete from public.mf_apps where owner = auth.uid();
  delete from public.mf_google where owner = auth.uid();
  delete from public.mf_accounts where owner = auth.uid();
  delete from auth.users where id = auth.uid();
end $$;

-- ========== ما يقرؤه تطبيق المشتري (بمفتاح التطبيق وحده) ==========
create or replace function public.mf_config(p_key text) returns json
language sql security definer stable set search_path = public as $$
  select json_build_object(
    'on',           a.enabled and coalesce(c.master_enabled, true),
    'banner',       a.banner,
    'interstitial', a.interstitial,
    'rewarded',     a.rewarded,
    'app_open',     a.app_open,
    'gap',          a.gap_sec)
  from mf_apps a left join mf_accounts c on c.owner = a.owner
  where a.app_key = p_key and length(p_key) = 32
$$;

revoke all on function public.mf_me(), public.mf_save_google(text), public.mf_google_token(),
  public.mf_forget_google(), public.mf_delete_me(), public.mf_config(text), public.mf_before_app() from public, anon;
grant execute on function public.mf_me(), public.mf_save_google(text), public.mf_google_token(),
  public.mf_forget_google(), public.mf_delete_me() to authenticated;
grant execute on function public.mf_config(text) to anon, authenticated;

-- ========== الاسم باللغتين والتقاطه تلقائيًا ==========
alter table public.mf_apps add column if not exists name_ar text;
alter table public.mf_apps add column if not exists name_en text;
do $$ begin
  alter table public.mf_apps add constraint mf_apps_names_len
    check (coalesce(char_length(name_ar), 0) <= 80 and coalesce(char_length(name_en), 0) <= 80);
exception when duplicate_object then null; end $$;

grant insert (name_ar, name_en) on public.mf_apps to authenticated;
grant update (name_ar, name_en) on public.mf_apps to authenticated;

create or replace function public.mf_report(p_key text, p_package text, p_name_ar text, p_name_en text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_pkg text := btrim(coalesce(p_package, ''));
  v_ar  text := left(btrim(regexp_replace(coalesce(p_name_ar, ''), '[[:cntrl:]]', '', 'g')), 80);
  v_en  text := left(btrim(regexp_replace(coalesce(p_name_en, ''), '[[:cntrl:]]', '', 'g')), 80);
begin
  if p_key is null or length(p_key) <> 32 then return; end if;
  if length(v_pkg) > 150 or v_pkg !~ '^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$' then v_pkg := ''; end if;
  update public.mf_apps set
    package = coalesce(nullif(btrim(coalesce(package, '')), ''), nullif(v_pkg, '')),
    name_ar = coalesce(nullif(btrim(coalesce(name_ar, '')), ''), nullif(v_ar, '')),
    name_en = coalesce(nullif(btrim(coalesce(name_en, '')), ''), nullif(v_en, ''))
  where app_key = p_key
    and (nullif(btrim(coalesce(package, '')), '') is null and v_pkg <> ''
      or nullif(btrim(coalesce(name_ar, '')), '') is null and v_ar <> ''
      or nullif(btrim(coalesce(name_en, '')), '') is null and v_en <> '');
end $$;

revoke all on function public.mf_report(text, text, text, text) from public;
grant execute on function public.mf_report(text, text, text, text) to anon, authenticated;
notify pgrst, 'reload schema';
