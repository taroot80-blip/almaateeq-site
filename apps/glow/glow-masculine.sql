-- متجر مريم المعاتيق: تحويل ما في القاعدة من خطاب المؤنث إلى المذكر (أوصاف المنتجات ورسائل الدوال)

-- 1) أوصاف المنتجات وأسماء خياراتها
update public.products set description =
  replace(replace(replace(replace(replace(replace(replace(description,
    'اخترتِ','اخترتَ'),'أضيفي','أضف'),'اختاري','اختر'),'اطلبي','اطلب'),'تواصلي','تواصل'),'راسلينا','راسلنا'),'عزيزتي','عزيزي')
where description ~ '(اخترتِ|أضيفي|اختاري|اطلبي|تواصلي|راسلينا|عزيزتي)';

-- 2) نصوص الإعدادات (الشحن الدولي ونص الدفع)
update public.store_settings set value = to_jsonb(replace(replace(replace(value #>> '{}','راسلينا','راسلنا'),'اكتبي','اكتب'),'تواصلي','تواصل'))
where jsonb_typeof(value) = 'string' and (value #>> '{}') ~ '(راسلينا|اكتبي|تواصلي)';

-- 3) رسائل الدوال (مثل «سجّلي الدخول أولًا» و«التقييم للمسجّلات فقط» و«تركتِ في سلّتك»)
do $$
declare f record; d text; n text;
begin
  for f in select p.oid from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.prokind = 'f' loop
    d := pg_get_functiondef(f.oid);
    if d ~ '(سجّلي الدخول|للمسجّلات|تركتِ|اخترتِ|الزبونة|الزبونات)' then
      n := replace(replace(replace(replace(replace(replace(d,
        'سجّلي الدخول','سجّل الدخول'),'للمسجّلات','للمسجّلين'),'تركتِ','تركتَ'),'اخترتِ','اخترتَ'),'الزبونات','الزبائن'),'الزبونة','الزبون');
      execute n;
    end if;
  end loop;
end $$;
