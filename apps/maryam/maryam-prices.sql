-- =====================================================================
-- متجر مريم المعاتيق: حماية الأسعار (يُشغَّل مرة واحدة، وإعادة تشغيله لا تضر)
-- Supabase ← SQL Editor ← New query ← الصق الملف كله ← Run
--
-- قبل هذا الملف كان الطلب يُحفظ بالسعر الذي يرسله متصفح الزبون.
-- بعده تقارن القاعدة سعر كل قطعة بجدول المنتجات قبل الحفظ، وترفض أي طلب يخالفه.
-- الحماية على جدول الطلبات نفسه، فتبقى ولو أُعيد تشغيل ملف أقدم يعرّف place_order.
-- =====================================================================
create or replace function public.order_price_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  i jsonb; p products; clean jsonb := '[]'::jsonb;
  opt text; unit numeric; qty int; gift boolean; rest text;
begin
  if public.is_admin() then return new; end if;      -- مريم وحدها تستطيع إدخال سعر خاص
  if new.items is null or jsonb_typeof(new.items) <> 'array' or jsonb_array_length(new.items) = 0 then
    raise exception 'السلة غير صالحة'; end if;

  for i in select e from jsonb_array_elements(new.items) e loop
    select * into p from products where id::text = i->>'id' and active;
    if not found then
      raise exception 'المنتج «%» غير متاح الآن', left(coalesce(i->>'name',''), 80); end if;

    begin
      unit := round((i->>'unit')::numeric, 3);
      qty  := (i->>'qty')::int;
    exception when others then raise exception 'السلة غير صالحة'; end;
    if unit is null or qty is null or qty < 1 or qty > 999 then raise exception 'السلة غير صالحة'; end if;

    opt  := coalesce(i->>'option', '');
    gift := p.name ~* 'بطاقة\s*(ال)?هدايا|gift\s*card' or coalesce(p.category,'') ~ 'بطاقة\s*(ال)?هدايا';

    if gift then
      -- بطاقة الهدايا: الزبون يختار المبلغ، فنتحقق من حدوده ونكتب المبلغ نفسه في وصف البطاقة
      if not (unit >= 3 and unit <= 500) then raise exception 'مبلغ بطاقة الهدايا من 3 إلى 500 د.ك'; end if;
      rest := case when position(' · ' in opt) > 0 then substr(opt, position(' · ' in opt)) else '' end;
      opt  := unit::text || ' د.ك' || left(rest, 500);
    elsif jsonb_typeof(p.options) = 'array' and jsonb_array_length(p.options) > 0 then
      -- منتج له تصاميم: السعر الأساسي + سعر التصميم المختار
      if not exists (select 1 from jsonb_array_elements(p.options) o where o->>'name' = opt) then
        raise exception 'المنتج «%» غير متاح الآن بهذا التصميم', p.name; end if;
      if not exists (select 1 from jsonb_array_elements(p.options) o
                     where o->>'name' = opt
                       and round(p.price + coalesce(nullif(o->>'price','')::numeric, 0), 3) = unit) then
        raise exception 'تغيّر سعر «%»', p.name; end if;
    else
      if round(p.price, 3) <> unit then raise exception 'تغيّر سعر «%»', p.name; end if;
      opt := '';
    end if;

    clean := clean || jsonb_build_array(jsonb_build_object(
      'id', p.id, 'name', p.name, 'option', opt, 'unit', unit, 'qty', qty));
  end loop;

  new.items := clean;                                 -- الأسماء والأسعار من القاعدة، لا من المتصفح
  return new;
end $$;
revoke all on function public.order_price_guard() from public;

drop trigger if exists orders_price_guard on public.orders;
create trigger orders_price_guard before insert on public.orders
  for each row execute function public.order_price_guard();

-- إصلاح ثانٍ: كان حفظ أي طلب فيه كود خصم يفشل بسبب اسم خاطئ في دالة الحفظ. يُصحَّح في النسخة الموجودة أيًّا كانت.
do $fix$
declare d text;
begin
  select pg_get_functiondef('public.place_order(jsonb)'::regprocedure) into d;
  if position('discount_codes.code = place_order.code' in d) > 0 then
    execute replace(d, 'discount_codes.code = place_order.code', 'discount_codes.code = upper(trim(payload->>''code''))');
  end if;
end $fix$;
notify pgrst, 'reload schema';

-- إن ظهر في النتيجة «الحماية تعمل» فقد نجح التشغيل
select case when exists (select 1 from pg_trigger where tgname = 'orders_price_guard' and tgenabled = 'O')
  then 'الحماية تعمل ✓' else 'لم تُفعَّل الحماية' end as "النتيجة";
