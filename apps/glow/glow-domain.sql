-- النقل إلى glowfitness.app: يبدّل العنوان القديم في دوال الرسائل وصور السلع. يُشغَّل مرة بعد glow-mail-en، ولا يضر تكراره.
-- ردود المشتركات على رسائل النادي: العنوان هنا وحده، ومنه تأخذه كل الرسائل. لتغييره يكفي تعديل هذه الدالة.
create or replace function public.glow_reply() returns jsonb language sql immutable set search_path = '' as $$ select '["Albadr_22@hotmail.com"]'::jsonb $$;
revoke all on function public.glow_reply() from public;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then revoke all on function public.glow_reply() from anon, authenticated; end if;
end $$;
do $$
declare f record; d text;
begin
  perform set_config('check_function_bodies', 'off', true);
  for f in select p.oid, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.prokind = 'f' and replace(p.prosrc, '@staff.almaateeq.com', '') like '%almaateeq.com%' loop
    d := pg_get_functiondef(f.oid);
    d := replace(d, 'https://www.almaateeq.com/apps/glow/', 'https://glowfitness.app/');
    d := replace(d, 'https://www.almaateeq.com/glow/', 'https://glowfitness.app/');
    d := replace(d, 'https://www.almaateeq.com/glow', 'https://glowfitness.app');
    d := replace(d, 'glow@almaateeq.com', 'glow@glowfitness.app');
    d := replace(d, '''Glow Fitness <glow@glowfitness.app>'', ''to'', ', '''Glow Fitness <glow@glowfitness.app>'', ''reply_to'', public.glow_reply(), ''to'', ');
    -- كل عنوان رسالة يحمل اسم النادي، ليعرفه بريد الردود
    d := replace(d, '''وصل ما حجزتِه: '' || p.name,', '''وصل ما حجزتِه: '' || p.name || '' | Glow Fitness'',');
    if d like '%api.resend.com%' and d not like '%glow_reply()%' then raise exception 'no reply in %', f.proname; end if;
    if replace(d, '@staff.almaateeq.com', '') like '%almaateeq%' then raise exception 'left in %', f.proname; end if;
    execute d;
  end loop;
  update shop_products set images = array(select replace(x, 'https://www.almaateeq.com/apps/glow/', 'https://glowfitness.app/') from unnest(images) with ordinality u(x, i) order by i)
   where images::text like '%almaateeq.com%';
end $$;
