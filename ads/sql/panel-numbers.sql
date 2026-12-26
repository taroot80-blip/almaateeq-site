-- مفتاح الإعلانات (لوحتك الخاصة almaateeq.com/ads): كل التطبيقات ولو كانت مطفأة، وأرقام AdMob، وترتيب البطاقات
-- يُشغَّل مرة واحدة في Supabase ← SQL Editor ← Run، ولا ضرر من تشغيله مرة أخرى.
-- لا يمسّ المفاتيح ولا ما تقرؤه التطبيقات.

-- ========== 1) ترتيب البطاقات في اللوحة ==========
alter table public.ad_switches add column if not exists sort int;

create or replace function public.ad_set_order(p_pass text, p_apps text[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(public.ad_admin_check(p_pass)::text, '') not in ('true', 't') then
    raise exception 'الرمز غير صحيح.';
  end if;
  if p_apps is null or cardinality(p_apps) = 0 or cardinality(p_apps) > 500 then
    raise exception 'الترتيب غير صحيح.';
  end if;
  update public.ad_switches s set sort = o.n
    from unnest(p_apps) with ordinality as o(app, n)
   where s.app_id = o.app and s.app_id <> 'all' and s.sort is distinct from o.n::int;
end $$;

-- كل صفوف اللوحة، المشغّل منها والمطفأ، لصاحب الرمز وحده
create or replace function public.ad_panel_rows(p_pass text) returns setof public.ad_switches
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(public.ad_admin_check(p_pass)::text, '') not in ('true', 't') then
    raise exception 'الرمز غير صحيح.';
  end if;
  return query select * from public.ad_switches order by app_id;
end $$;

-- ========== 2) قراءة أرقام AdMob برمز اللوحة ==========
-- رمز Google المحفوظ لا يخرج إلا لخادم الموقع: يلزم رمز اللوحة وبصمة الخادم معًا.
-- البصمة مشتقة في Vercel من سرّ لا يعرفه المتصفح، وتُسجَّل تجزئتها هنا عند أول استعمال صحيح.
create table if not exists public.ad_server_proof (
  id         int primary key default 1 check (id = 1),
  proof_hash text not null,
  created_at timestamptz not null default now()
);
alter table public.ad_server_proof enable row level security;
revoke all on public.ad_server_proof from public, anon, authenticated;

create or replace function public.ad_admob_token(p_pass text, p_proof text) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_hash text;
  v_in   text;
begin
  if coalesce(public.ad_admin_check(p_pass)::text, '') not in ('true', 't') then
    raise exception 'الرمز غير صحيح.' using errcode = '28000';
  end if;
  if p_proof is null or p_proof !~ '^[0-9a-f]{64}$' then
    raise exception 'bad_proof';
  end if;
  v_in := encode(sha256(convert_to(p_proof, 'UTF8')), 'hex');
  insert into public.ad_server_proof(proof_hash) values (v_in) on conflict (id) do nothing;
  select proof_hash into v_hash from public.ad_server_proof where id = 1;
  if v_hash is distinct from v_in then
    raise exception 'bad_proof';
  end if;
  return (select g.refresh_token
            from public.mf_google g join auth.users u on u.id = g.owner
           where u.email = 'taroot80@gmail.com');
end $$;

revoke all on function public.ad_panel_rows(text), public.ad_set_order(text, text[]), public.ad_admob_token(text, text) from public;
grant execute on function public.ad_panel_rows(text), public.ad_set_order(text, text[]), public.ad_admob_token(text, text) to anon, authenticated;

notify pgrst, 'reload schema';
