-- «مفتاح الإعلانات» — تجربة مجانية 7 أيام ثم الاشتراك الشهري
-- تُلصق مرة واحدة في SQL Editor لمشروع Supabase (ckounswwbsfbvtwczoqn)، بعد install.sql.
-- كانت المدة 30 يومًا أثناء الاختبار المغلق، وأُعيدت إلى 7 أيام في 29 ديسمبر 2026 قبل النشر العام؛ من بدأ قبلها يكمل مدته.
-- كل حساب جديد: 7 أيام بكل الخدمات. بعدها تُقفل التعديلات حتى يشترك شهريًا عبر Google Play.
-- الحسابات الموجودة قبل هذا التحديث تأخذ مدة التجربة كاملة تبدأ من لحظة تشغيله.
-- إعلانات تطبيقات المشتري تبقى على آخر حال ضبطه، فلا تنقطع أرباحه فجأة.

alter table public.mf_accounts add column if not exists trial_until timestamptz;
update public.mf_accounts set trial_until = now() + interval '7 days' where trial_until is null;
alter table public.mf_accounts alter column trial_until set default (now() + interval '7 days');

-- هل الحساب في التجربة أو مشترك؟ (حساب لم يُنشأ بعد يبدأ تجربته الآن)
create or replace function public.mf_active(p_owner uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(
    (select (plan = 'pro' and (plan_until is null or plan_until > now()))
         or (trial_until is not null and trial_until > now())
       from mf_accounts where owner = p_owner),
    true)
$$;

create or replace function public.mf_app_limit(p_plan text) returns int
language sql immutable as $$ select 100 $$;

-- إضافة التطبيقات وتعديل مفاتيحها للمشترك أو من في التجربة فقط (الحذف مسموح دائمًا)
create or replace function public.mf_before_app() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_n int;
begin
  insert into mf_accounts(owner) values (new.owner) on conflict do nothing;
  if not mf_active(new.owner) then
    raise exception 'انتهت التجربة المجانية. اشترك شهريًا لتعديل تطبيقاتك' using errcode = 'P0001';
  end if;
  if tg_op = 'INSERT' then
    select count(*) into v_n from mf_apps where owner = new.owner;
    if v_n >= mf_app_limit('pro') then
      raise exception 'وصلت إلى حدّ التطبيقات (%)', mf_app_limit('pro') using errcode = 'P0001';
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;

-- المفتاح العام لكل التطبيقات: لا يتغيّر بعد انتهاء التجربة إلا بالاشتراك
create or replace function public.mf_before_account() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.master_enabled is distinct from old.master_enabled
     and not ((old.plan = 'pro' and (old.plan_until is null or old.plan_until > now()))
              or (old.trial_until is not null and old.trial_until > now())) then
    raise exception 'انتهت التجربة المجانية. اشترك شهريًا لتشغيل الإعلانات أو إيقافها' using errcode = 'P0001';
  end if;
  return new;
end $$;
drop trigger if exists mf_before_account on public.mf_accounts;
create trigger mf_before_account before update on public.mf_accounts
  for each row execute function public.mf_before_account();

revoke all on function public.mf_active(uuid), public.mf_before_account() from public, anon, authenticated;

-- حساب صاحب التطبيق (taroot80@gmail.com) مفتوح دائمًا بلا اشتراك
insert into public.mf_accounts(owner, plan, plan_until)
  select id, 'pro', null from auth.users where email = 'taroot80@gmail.com'
on conflict (owner) do update set plan = 'pro', plan_until = null;
