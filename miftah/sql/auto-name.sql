-- «مفتاح الإعلانات»: اسم التطبيق بالعربية والإنجليزية، والتقاطهما مع الحزمة تلقائيًا
-- 1) عمودان جديدان يملؤهما البحث في Google Play من اللوحة، أو التطبيق نفسه عند أول فتح.
-- 2) mf_report: يرسلها تطبيق المشتري بمفتاحه؛ تملأ الفارغ فقط ولا تكتب فوق ما كتبه المشتري.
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
