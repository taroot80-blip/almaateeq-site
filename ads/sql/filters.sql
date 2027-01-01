-- «مفتاح الإعلانات»: أنواع الإعلانات المسموحة والمحظورة، وتقييم المحتوى (ديسمبر 2026)
-- يُشغَّل مرة واحدة في Supabase (ckounswwbsfbvtwczoqn) ← SQL Editor ← Run، ولا ضرر من تشغيله مرة أخرى.
-- يخدم اللوحتين: /ads/ (لوحتك) و/miftah/ (لوحة المشتركين). لا يغيّر حال أي مفتاح.
--   rating        تقييم المحتوى الأقصى: G ثم PG ثم T ثم MA. فارغ في التطبيق = مثل الافتراضي. يقرؤه التطبيق مباشرة.
--   blocked       الفئات المختارة للحظر (في التطبيق: زيادة على الافتراضي). تُطبَّق في صفحة AdMob.
--   blocked_done  ما أكّد صاحب اللوحة أنه طبّقه في AdMob، فيظهر له ما بقي.

create or replace function public.ad_filter_ok(p_rating text, p_blocked text[], p_done text[]) returns boolean
language sql immutable as $$
  select (p_rating is null or p_rating in ('G','PG','T','MA'))
     and coalesce(cardinality(p_blocked), 0) <= 80 and coalesce(cardinality(p_done), 0) <= 80
     and coalesce(array_to_string(p_blocked, ',', '?'), '') ~ '^[a-z_,]*$'
     and coalesce(array_to_string(p_done, ',', '?'), '') ~ '^[A-Za-z_:,]*$'
$$;

-- ========== 1) لوحتك /ads/ ==========
alter table public.ad_switches add column if not exists rating text;
alter table public.ad_switches add column if not exists blocked text[];
alter table public.ad_switches add column if not exists blocked_done text[];
do $$ begin
  alter table public.ad_switches add constraint ad_switches_filter_ok check (public.ad_filter_ok(rating, blocked, blocked_done));
exception when duplicate_object then null; end $$;

-- الوضع الافتراضي: فلاترك المعتمدة (لا يُكتب فوق اختيار حفظته من قبل)
update public.ad_switches
   set rating = coalesce(rating, 'G'),
       blocked = array['sex','sexual_health','birth_control','dating','cosmetic','weight_loss','sensational','religion',
                       'gambling','alcohol','g_swimwear','g_underwear']
 where app_id = 'all' and blocked is null;

create or replace function public.ad_filter_save(p_pass text, p_app text, p_rating text, p_blocked text[], p_done text[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(public.ad_admin_check(p_pass)::text, '') not in ('true', 't') then
    raise exception 'الرمز غير صحيح.';
  end if;
  if not public.ad_filter_ok(p_rating, p_blocked, p_done) or (p_app = 'all' and p_rating is null) then
    raise exception 'الاختيار غير صحيح.';
  end if;
  update public.ad_switches set rating = p_rating, blocked = coalesce(p_blocked, '{}'), blocked_done = p_done where app_id = p_app;
  if not found then
    raise exception 'لم أجد هذا التطبيق. حدّث الصفحة وحاول مرة أخرى.';
  end if;
end $$;
revoke all on function public.ad_filter_save(text, text, text, text[], text[]) from public;
grant execute on function public.ad_filter_save(text, text, text, text[], text[]) to anon, authenticated;

-- ========== 2) لوحة المشتركين /miftah/ ==========
alter table public.mf_accounts add column if not exists rating text not null default 'G';
alter table public.mf_accounts add column if not exists blocked text[];
alter table public.mf_accounts add column if not exists blocked_done text[];
alter table public.mf_apps add column if not exists rating text;
alter table public.mf_apps add column if not exists blocked text[];
alter table public.mf_apps add column if not exists blocked_done text[];
do $$ begin
  alter table public.mf_accounts add constraint mf_accounts_filter_ok check (public.ad_filter_ok(rating, blocked, blocked_done));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.mf_apps add constraint mf_apps_filter_ok check (public.ad_filter_ok(rating, blocked, blocked_done));
exception when duplicate_object then null; end $$;
grant update (rating, blocked, blocked_done) on public.mf_accounts to authenticated;
grant update (rating, blocked, blocked_done) on public.mf_apps to authenticated;

-- بعد انتهاء التجربة لا يتغير المفتاح العام ولا الفلاتر إلا بالاشتراك
create or replace function public.mf_before_account() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (new.master_enabled, new.rating, new.blocked, new.blocked_done)
       is distinct from (old.master_enabled, old.rating, old.blocked, old.blocked_done)
     and not ((old.plan = 'pro' and (old.plan_until is null or old.plan_until > now()))
              or (old.trial_until is not null and old.trial_until > now())) then
    raise exception 'انتهت التجربة المجانية. اشترك شهريًا لتشغيل الإعلانات أو إيقافها' using errcode = 'P0001';
  end if;
  return new;
end $$;

-- ما يقرؤه تطبيق المشترك: كما كان، ومعه التقييم
create or replace function public.mf_config(p_key text) returns json
language sql security definer stable set search_path = public as $$
  select json_build_object(
    'on',           a.enabled and coalesce(c.master_enabled, true),
    'banner',       a.banner,
    'interstitial', a.interstitial,
    'rewarded',     a.rewarded,
    'app_open',     a.app_open,
    'gap',          a.gap_sec,
    'rating',       coalesce(a.rating, c.rating, 'G'))
  from mf_apps a left join mf_accounts c on c.owner = a.owner
  where a.app_key = p_key and length(p_key) = 32
$$;

notify pgrst, 'reload schema';
