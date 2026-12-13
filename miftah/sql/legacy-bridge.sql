-- «مفتاح الإعلانات»: ربط صفّ في لوحة المشترين بتطبيق قديم يقرأ جدول ad_switches (لوحة /ads/ الخاصة)
-- التطبيقات المنشورة قبل المنتج (مرشد النسك، كيبوردي، المسبار…) فيها كود AdsManager يقرأ ad_switches لا mf_apps.
-- فإذا رُبط الصفّ (legacy_id) صار تبديل مفاتيحه في اللوحة يصل إلى ad_switches فيطيعه التطبيق القديم.
-- legacy_id لا يكتبه المشتري (لا صلاحية عليه)؛ يُضبط من محرر SQL وحده.
alter table public.mf_apps add column if not exists legacy_id text;

create or replace function public.mf_sync_legacy() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.legacy_id is not null and new.legacy_id <> 'all' then
    update public.ad_switches
       set enabled = new.enabled, banner = new.banner, interstitial = new.interstitial, updated_at = now()
     where app_id = new.legacy_id;
  end if;
  return null;
end $$;
drop trigger if exists mf_sync_legacy on public.mf_apps;
-- WHEN: صفوف المشترين غير المربوطة لا تمرّ بالدالة أصلًا، فلا يتأخر تبديلها بشيء
create trigger mf_sync_legacy after insert or update of enabled, banner, interstitial, legacy_id on public.mf_apps
  for each row when (new.legacy_id is not null) execute function public.mf_sync_legacy();

-- المفتاح العام للمالك يصل إلى صفّ 'all' إن كان له تطبيق مربوط
create or replace function public.mf_sync_legacy_master() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.master_enabled is distinct from old.master_enabled
     and exists (select 1 from public.mf_apps where owner = new.owner and legacy_id is not null) then
    update public.ad_switches set enabled = new.master_enabled, updated_at = now() where app_id = 'all';
  end if;
  return null;
end $$;
drop trigger if exists mf_sync_legacy_master on public.mf_accounts;
create trigger mf_sync_legacy_master after update of master_enabled on public.mf_accounts
  for each row execute function public.mf_sync_legacy_master();

revoke all on function public.mf_sync_legacy(), public.mf_sync_legacy_master() from public, anon, authenticated;
