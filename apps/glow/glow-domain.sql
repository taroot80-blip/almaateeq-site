-- النقل إلى glowfitness.app: يبدّل العنوان القديم في دوال الرسائل وصور السلع. يُشغَّل مرة بعد glow-mail-en، ولا يضر تكراره.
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
    if replace(d, '@staff.almaateeq.com', '') like '%almaateeq%' then raise exception 'left in %', f.proname; end if;
    execute d;
  end loop;
  update shop_products set images = array(select replace(x, 'https://www.almaateeq.com/apps/glow/', 'https://glowfitness.app/') from unnest(images) with ordinality u(x, i) order by i)
   where images::text like '%almaateeq.com%';
end $$;
