-- النقل إلى glowfitness.app: يبدّل العنوان القديم في دوال الرسائل وصور السلع وأسماء دخول الموظفات. يُشغَّل مرة بعد glow-mail-en، ولا يضر تكراره.
do $$
declare f record; d text;
begin
  perform set_config('check_function_bodies', 'off', true);
  for f in select p.oid, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.prokind = 'f' and p.prosrc like '%almaateeq.com%' loop
    d := pg_get_functiondef(f.oid);
    d := replace(d, 'https://www.almaateeq.com/apps/glow/', 'https://glowfitness.app/');
    d := replace(d, 'https://www.almaateeq.com/glow/', 'https://glowfitness.app/');
    d := replace(d, 'https://www.almaateeq.com/glow', 'https://glowfitness.app');
    d := replace(d, 'glow@almaateeq.com', 'glow@glowfitness.app');
    d := replace(d, '@staff.almaateeq.com', '@staff.glowfitness.app');
    if d like '%almaateeq%' then raise exception 'left in %', f.proname; end if;
    execute d;
  end loop;
  update shop_products set images = array(select replace(x, 'https://www.almaateeq.com/apps/glow/', 'https://glowfitness.app/') from unnest(images) with ordinality u(x, i) order by i)
   where images::text like '%almaateeq.com%';
  -- الموظفة تدخل باسم المستخدم وحده، فلا يتغير عليها شيء
  update auth.identities set identity_data = jsonb_set(identity_data, '{email}', to_jsonb(replace(identity_data->>'email', '@staff.almaateeq.com', '@staff.glowfitness.app')))
   where provider = 'email' and identity_data->>'email' like '%@staff.almaateeq.com';
  update auth.users set email = replace(email, '@staff.almaateeq.com', '@staff.glowfitness.app') where email like '%@staff.almaateeq.com';
  update admins set email = replace(email, '@staff.almaateeq.com', '@staff.glowfitness.app') where email like '%@staff.almaateeq.com';
end $$;
