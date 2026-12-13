-- مفتاح الإعلانات: التطبيق يرسل حزمته بنفسه حين يكون حقلها فارغًا في اللوحة.
-- يُشغَّل مرة واحدة في Supabase ← SQL Editor ← Run.
-- لا يكتب فوق حزمة موجودة، ولا يمس المفاتيح ولا المفتاح العام.

create or replace function public.ad_report_package(p_app text, p_package text)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_pkg text := btrim(coalesce(p_package, ''));
begin
  if p_app is null or p_app = 'all' then return; end if;
  if length(v_pkg) > 150 or v_pkg !~ '^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$' then return; end if;
  update public.ad_switches
     set package = v_pkg
   where app_id = p_app and nullif(btrim(coalesce(package, '')), '') is null;
end $$;

revoke all on function public.ad_report_package(text, text) from public;
grant execute on function public.ad_report_package(text, text) to anon, authenticated;

notify pgrst, 'reload schema';
