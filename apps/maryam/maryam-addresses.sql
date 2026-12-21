-- عناوين متعددة ودولة لكل زبون (يُشغَّل مرة واحدة في Supabase › SQL Editor)
alter table public.customers add column if not exists country text default 'الكويت';
alter table public.customers add column if not exists city text;
alter table public.customers add column if not exists line text;
alter table public.customers add column if not exists zip text;
alter table public.customers add column if not exists addrs jsonb default '[]'::jsonb;

create or replace function public.save_profile(c jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); em text := auth.jwt()->>'email';
  kw boolean := coalesce(nullif(c->>'country',''),'الكويت') = 'الكويت';
  ph text := regexp_replace(coalesce(c->>'phone',''),'\D','','g');
begin
  if uid is null then raise exception 'سجّل الدخول أولًا'; end if;
  ph := nullif(case when kw then right(ph,8) else left(ph,15) end,'');
  insert into customers(user_id, name, phone, email, country, gov, area, block, street, avenue, house, city, line, zip, addrs, source)
  values (uid, left(c->>'name',120), ph, coalesce(nullif(c->>'email',''), em), coalesce(nullif(c->>'country',''),'الكويت'),
          c->>'gov', left(c->>'area',80), left(c->>'block',20), left(c->>'street',80), left(c->>'avenue',40), left(c->>'house',40),
          left(c->>'city',80), left(c->>'line',200), left(c->>'zip',20),
          case when jsonb_typeof(c->'addrs')='array' then c->'addrs' else '[]'::jsonb end, 'حساب')
  on conflict (user_id) do update set
    name = coalesce(nullif(excluded.name,''), customers.name), phone = coalesce(excluded.phone, customers.phone),
    email = coalesce(excluded.email, customers.email), country = excluded.country, gov = excluded.gov, area = excluded.area,
    block = excluded.block, street = excluded.street, avenue = excluded.avenue, house = excluded.house,
    city = excluded.city, line = excluded.line, zip = excluded.zip,
    addrs = case when jsonb_typeof(c->'addrs')='array' then c->'addrs' else customers.addrs end, updated_at = now();
end $$;
revoke all on function public.save_profile(jsonb) from public;
grant execute on function public.save_profile(jsonb) to authenticated;
