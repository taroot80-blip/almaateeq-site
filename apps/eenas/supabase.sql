-- «إيناس» — قاعدة بيانات الدليل العام ولوحة التحكم
-- الصق هذا الملف كاملًا في Supabase › SQL Editor ثم اضغط Run مرة واحدة.
-- المشرف: البريد المكتوب في الدالة is_admin أدناه.

create extension if not exists pgcrypto;

-- ========== المشرف ==========
create or replace function public.is_admin() returns boolean
language sql stable as $$
  select coalesce(auth.jwt() ->> 'email', '') in ('taroot80@gmail.com')
$$;

-- ========== المستخدمون ==========
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  display_name text,
  terms_accepted_at timestamptz,
  blocked boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
drop policy if exists p_sel on public.profiles;
create policy p_sel on public.profiles for select using (id = auth.uid() or public.is_admin());
drop policy if exists p_ins on public.profiles;
create policy p_ins on public.profiles for insert with check (id = auth.uid() and blocked = false);
drop policy if exists p_upd_own on public.profiles;
create policy p_upd_own on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());
-- المستخدم لا يغيّر حالة حظره بنفسه
create or replace function public.keep_blocked() returns trigger language plpgsql as $$
begin
  if not public.is_admin() then new.blocked := old.blocked; end if;
  return new;
end $$;
drop trigger if exists profiles_keep_blocked on public.profiles;
create trigger profiles_keep_blocked before update on public.profiles for each row execute function public.keep_blocked();
drop policy if exists p_admin on public.profiles;
create policy p_admin on public.profiles for all using (public.is_admin()) with check (public.is_admin());

create or replace function public.not_blocked() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from public.profiles where id = auth.uid() and blocked = false and terms_accepted_at is not null)
$$;

-- ========== طلبات النشر والمنشور ==========
create table if not exists public.submissions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('grave','place')),
  name text not null,
  data jsonb not null default '{}'::jsonb,
  lat double precision,
  lng double precision,
  consent boolean not null default false,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  admin_note text,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);
create index if not exists submissions_status_created on public.submissions(status, created_at desc);
alter table public.submissions enable row level security;
drop policy if exists s_public on public.submissions;
create policy s_public on public.submissions for select using (status = 'approved' or user_id = auth.uid() or public.is_admin());
drop policy if exists s_insert on public.submissions;
create policy s_insert on public.submissions for insert with check (user_id = auth.uid() and status = 'pending' and consent = true and public.not_blocked());
drop policy if exists s_del_own on public.submissions;
create policy s_del_own on public.submissions for delete using (user_id = auth.uid());
drop policy if exists s_admin on public.submissions;
create policy s_admin on public.submissions for all using (public.is_admin()) with check (public.is_admin());

-- ========== الرسائل بين المشرف والمستخدم ==========
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  submission_id uuid references public.submissions(id) on delete set null,
  from_admin boolean not null default false,
  body text not null check (length(body) between 1 and 4000),
  read_by_user boolean not null default false,
  read_by_admin boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists messages_user_created on public.messages(user_id, created_at);
alter table public.messages enable row level security;
drop policy if exists m_sel on public.messages;
create policy m_sel on public.messages for select using (user_id = auth.uid() or public.is_admin());
drop policy if exists m_ins_user on public.messages;
create policy m_ins_user on public.messages for insert with check (user_id = auth.uid() and from_admin = false and public.not_blocked());
drop policy if exists m_upd_user on public.messages;
create policy m_upd_user on public.messages for update using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists m_admin on public.messages;
create policy m_admin on public.messages for all using (public.is_admin()) with check (public.is_admin());

-- ========== البلاغات وطلبات الحذف من أهل المتوفى ==========
create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  submission_id uuid references public.submissions(id) on delete cascade,
  reporter_id uuid references auth.users(id) on delete set null,
  kind text not null check (kind in ('report','removal')),
  reason text,
  contact text,
  status text not null default 'open' check (status in ('open','done')),
  created_at timestamptz not null default now()
);
alter table public.reports enable row level security;
drop policy if exists r_ins on public.reports;
create policy r_ins on public.reports for insert with check (reporter_id = auth.uid());
drop policy if exists r_admin on public.reports;
create policy r_admin on public.reports for all using (public.is_admin()) with check (public.is_admin());

-- ========== حظر مستخدم لمستخدم (إخفاء منشوراته عنه) ==========
create table if not exists public.user_blocks (
  blocker uuid not null references auth.users(id) on delete cascade,
  blocked uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker, blocked)
);
alter table public.user_blocks enable row level security;
drop policy if exists b_own on public.user_blocks;
create policy b_own on public.user_blocks for all using (blocker = auth.uid()) with check (blocker = auth.uid());
drop policy if exists b_admin on public.user_blocks;
create policy b_admin on public.user_blocks for select using (public.is_admin());

-- ========== حذف الحساب (يطلبه Google Play) ==========
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  delete from auth.users where id = auth.uid();
end $$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- ========== المشرف: قائمة المستخدمين مع عدد طلباتهم ==========
create or replace view public.admin_users with (security_invoker = true) as
  select p.id, p.email, p.display_name, p.blocked, p.created_at, p.terms_accepted_at,
         (select count(*) from public.submissions s where s.user_id = p.id) as submissions,
         (select count(*) from public.messages m where m.user_id = p.id and m.from_admin = false and m.read_by_admin = false) as unread
  from public.profiles p;
