-- مفتاح الإعلانات (لوحتك الخاصة almaateeq.com/ads): تعديل صف التطبيق وحذفه
-- يُشغَّل مرة واحدة في Supabase ← SQL Editor ← Run.
-- لا يغيّر شيئًا في الجدول نفسه، بل يضيف دالتين تتحققان من رمز اللوحة نفسه (ad_admin_check).

create or replace function public.ad_update_app(
  p_pass text, p_app text, p_name text, p_package text, p_admob text
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_pkg   text := nullif(btrim(coalesce(p_package, '')), '');
  v_admob text := nullif(btrim(coalesce(p_admob, '')), '');
begin
  if coalesce(public.ad_admin_check(p_pass)::text, '') not in ('true', 't') then
    raise exception 'الرمز غير صحيح.';
  end if;
  if p_app is null or p_app = 'all' then
    raise exception 'لا يُعدَّل المفتاح العام من هنا.';
  end if;
  if nullif(btrim(coalesce(p_name, '')), '') is null then
    raise exception 'اكتب اسم التطبيق.';
  end if;
  if v_pkg is not null and v_pkg !~ '^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$' then
    raise exception 'اسم الحزمة غير صحيح. مثال صحيح: org.daralemaam.almisbar';
  end if;
  if v_admob is not null and v_admob !~ '^ca-app-pub-[0-9]+~[0-9]+$' then
    raise exception 'رقم تطبيق AdMob غير صحيح. يبدأ بـ ca-app-pub- وفيه ~';
  end if;

  update public.ad_switches
     set name = btrim(p_name), package = v_pkg, admob_app_id = v_admob, updated_at = now()
   where app_id = p_app;
  if not found then
    raise exception 'لم أجد هذا التطبيق. حدّث الصفحة وحاول مرة أخرى.';
  end if;
end $$;

create or replace function public.ad_delete_app(p_pass text, p_app text)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(public.ad_admin_check(p_pass)::text, '') not in ('true', 't') then
    raise exception 'الرمز غير صحيح.';
  end if;
  if p_app is null or p_app = 'all' then
    raise exception 'لا يُحذف المفتاح العام.';
  end if;
  delete from public.ad_switches where app_id = p_app;
  if not found then
    raise exception 'لم أجد هذا التطبيق. حدّث الصفحة وحاول مرة أخرى.';
  end if;
end $$;

revoke all on function public.ad_update_app(text, text, text, text, text) from public;
revoke all on function public.ad_delete_app(text, text) from public;
grant execute on function public.ad_update_app(text, text, text, text, text) to anon, authenticated;
grant execute on function public.ad_delete_app(text, text) to anon, authenticated;

notify pgrst, 'reload schema';
