-- «مفتاح الإعلانات»: منع إضافة التطبيق نفسه مرتين في حساب واحد (ديسمبر 2026)
-- يُلصق مرة واحدة في SQL Editor لمشروع Supabase (ckounswwbsfbvtwczoqn)، بعد trial.sql وauto-name.sql.
-- التطبيق نفسه: الحزمة نفسها، أو رقم AdMob نفسه، أو الاسم نفسه حين تنقص الحزمة في أحدهما.
-- لا يحذف شيئًا من الموجود: المكرر القديم يظهر في اللوحة بعلامة «مكرر» لتحذف أنت ما لا تحتاجه.

create or replace function public.mf_no_dup_app() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_other text;
begin
  -- عند التعديل: لا يُفحص إلا إن تغيّرت الحزمة أو الاسم أو رقم AdMob (حتى لا تتعطل مفاتيح المكرر القديم)
  if tg_op = 'UPDATE'
     and new.package is not distinct from old.package
     and new.name is not distinct from old.name
     and new.admob_app_id is not distinct from old.admob_app_id then
    return new;
  end if;
  select a.name into v_other from mf_apps a
   where a.owner = new.owner and a.id <> new.id
     and (
       (nullif(btrim(coalesce(a.package, '')), '') is not null and nullif(btrim(coalesce(new.package, '')), '') is not null
          and lower(btrim(a.package)) = lower(btrim(new.package)))
       or (a.admob_app_id is not null and a.admob_app_id = new.admob_app_id)
       or ((nullif(btrim(coalesce(a.package, '')), '') is null or nullif(btrim(coalesce(new.package, '')), '') is null)
          and lower(regexp_replace(btrim(a.name), '\s+', ' ', 'g')) = lower(regexp_replace(btrim(new.name), '\s+', ' ', 'g')))
     )
   limit 1;
  if v_other is not null then
    raise exception 'mf_dup: «%» مضاف من قبل في لوحتك، فلا يُضاف مرتين', v_other using errcode = 'P0001';
  end if;
  return new;
end $$;

drop trigger if exists mf_no_dup_app on public.mf_apps;
create trigger mf_no_dup_app before insert or update on public.mf_apps
  for each row execute function public.mf_no_dup_app();
revoke all on function public.mf_no_dup_app() from public, anon, authenticated;

-- التطبيق حين يرسل حزمته بنفسه: لا يكتبها إن كانت مسجّلة في صف آخر للمالك نفسه
create or replace function public.mf_report(p_key text, p_package text, p_name_ar text, p_name_en text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_pkg text := btrim(coalesce(p_package, ''));
  v_ar  text := left(btrim(regexp_replace(coalesce(p_name_ar, ''), '[[:cntrl:]]', '', 'g')), 80);
  v_en  text := left(btrim(regexp_replace(coalesce(p_name_en, ''), '[[:cntrl:]]', '', 'g')), 80);
  v_owner uuid; v_id uuid;
begin
  if p_key is null or length(p_key) <> 32 then return; end if;
  if length(v_pkg) > 150 or v_pkg !~ '^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$' then v_pkg := ''; end if;
  select owner, id into v_owner, v_id from public.mf_apps where app_key = p_key;
  if v_owner is null then return; end if;
  if v_pkg <> '' and exists (select 1 from public.mf_apps
       where owner = v_owner and id <> v_id and lower(btrim(coalesce(package, ''))) = lower(v_pkg)) then
    v_pkg := '';
  end if;
  update public.mf_apps set
    package = coalesce(nullif(btrim(coalesce(package, '')), ''), nullif(v_pkg, '')),
    name_ar = coalesce(nullif(btrim(coalesce(name_ar, '')), ''), nullif(v_ar, '')),
    name_en = coalesce(nullif(btrim(coalesce(name_en, '')), ''), nullif(v_en, ''))
  where app_key = p_key
    and (nullif(btrim(coalesce(package, '')), '') is null and v_pkg <> ''
      or nullif(btrim(coalesce(name_ar, '')), '') is null and v_ar <> ''
      or nullif(btrim(coalesce(name_en, '')), '') is null and v_en <> '');
exception when others then
  return; -- لا يتعطل فتح تطبيق المشتري بسبب هذا التقرير أبدًا
end $$;

revoke all on function public.mf_report(text, text, text, text) from public;
grant execute on function public.mf_report(text, text, text, text) to anon, authenticated;
notify pgrst, 'reload schema';
