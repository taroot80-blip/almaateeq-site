-- المرحلة الثانية، بعد أن يحوّل العنوان القديم: لاحقة دخول الموظفات الداخلية. تُشغَّل مع نشر admin.html ودالة glow-staff باللاحقة الجديدة
do $$
declare f record;
begin
  perform set_config('check_function_bodies', 'off', true);
  for f in select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.prokind = 'f' and p.prosrc like '%@staff.almaateeq.com%' loop
    execute replace(pg_get_functiondef(f.oid), '@staff.almaateeq.com', '@staff.glowfitness.app');
  end loop;
  -- الموظفة تدخل باسم المستخدم وحده، فلا يتغير عليها شيء
  update auth.identities set identity_data = jsonb_set(identity_data, '{email}', to_jsonb(replace(identity_data->>'email', '@staff.almaateeq.com', '@staff.glowfitness.app')))
   where provider = 'email' and identity_data->>'email' like '%@staff.almaateeq.com';
  update auth.users set email = replace(email, '@staff.almaateeq.com', '@staff.glowfitness.app') where email like '%@staff.almaateeq.com';
  update admins set email = replace(email, '@staff.almaateeq.com', '@staff.glowfitness.app') where email like '%@staff.almaateeq.com';
end $$;
