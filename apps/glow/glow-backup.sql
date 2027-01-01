-- Glow Fitness: نسخة JSON من بيانات المنصة، واستعادتها. يُشغَّل آخر الملفات (بعد glow-club.sql)، وإعادة تشغيله لا تضر. لا يغيّر أي جدول موجود
-- للمديرة وحدها، والمنع هنا في القاعدة لا في إخفاء الزر.
-- لا يدخل الملف أبدًا: حسابات الإدارة والموظفات وصلاحياتها، والرموز السرية وبصماتها، وجلسات الدخول، وروابط الإيصالات والإقرارات السرية، والحساب البنكي ومفتاح الدفع.
-- والاستعادة لا تعرف هذه الجداول أصلًا، فلا يمنح ملفٌ معدّل صلاحية لأحد، ولا يغيّر إلى أين تُدفع الأموال.

-- الجداول التي تدخل النسخة، بترتيب الاستعادة (الأصل قبل ما يتبعه). الجدول الذي لم يُنشأ بعد يُتجاوز وحده
-- born: عمود وقت الإنشاء. رقم واحد بوقتين مختلفين سجلان مختلفان، فلا يُكتب أحدهما على الآخر
-- strip: لا يخرج في الملف. keep: لا يُرجع إلى قيمة قديمة في سجل موجود
-- refs: عمود يتبع سجلًا آخر. بلا علامة: يُترك السطر إن صار الرقم لغير صاحبه. !: لا يعيش السطر بدون صاحبه. ?: يُفرَّغ العمود ويبقى السطر
--       *: لا يرجع السطر إلا مع صاحبته إن رجعت هي من الملف في الاستعادة نفسها (ما يخص الصحة)
create or replace function bk_map() returns table(ord int, sec text, t text, pk text[], born text, nm text, strip text[], keep text[], refs text[], only_ text, gen jsonb, seq text)
language sql immutable set search_path = '' as $$ values
 (1,  'plans', 'packages',        '{id}'::text[], null::text,   'name'::text, '{}'::text[], '{}'::text[], '{}'::text[], null::text, '{}'::jsonb, null::text),
 (2,  'plans', 'discounts',       '{id}', 'created_at', 'name', '{}', '{}', '{}', null, '{}', 'discounts_id_seq'),
 (3,  'plans', 'club_set',        '{id}', null,         'id', '{}', '{updated_at}', '{}', null, '{}', null),
 (4,  'mem',   'members',         '{id}', 'created_at', 'name', '{}', '{updated_at,face_n,fp_n,card_n,access_at}', '{}', null, '{}', 'member_no'),
 (5,  'team',  'team',            '{id}', 'created_at', 'name', '{}', '{face_n,fp_n,card_n,access_at}', '{}', null, '{}', 'team_no'),
 (6,  'team',  'team_private',    '{team_id}', null,    'team_id', '{}', '{}', '{team_id:people!}', null, '{}', null),
 (7,  'mem',   'member_accounts', '{email}', null,      'email', '{}', '{created_at,no}', '{}', null, '{}', null),
 (8,  'mem',   'member_info',     '{member_id}', null,  'member_id', '{}', '{updated_at}', '{member_id:people!}', null, '{}', null),
 (9,  'mem',   'member_programs', '{member_id}', null,  'member_id', '{}', '{updated_at}', '{member_id:people!}', null, '{}', null),
 (10, 'mem',   'usage_log',       '{id}', 'at',         'kind', '{}', '{}', '{member_id:people!}', null, '{}', 'usage_log_id_seq'),
 (11, 'mem',   'entries',         '{id}', 'at',         'name', '{}', '{}', '{member_id:people}', null, '{}', 'entries_id_seq'),
 (12, 'mem',   'consents',        '{id}', 'created_at', 'name', '{token,mail_req}', '{}', '{member_id:people!}', null, '{}', 'consents_id_seq'),
 (13, 'mem',   'early_consents',  '{id}', 'created_at', 'name', '{token,watch,wa_token}', '{}', '{}', null, '{"watch":"encode(extensions.gen_random_bytes(18), ''hex'')"}', 'early_consents_id_seq'),
 (14, 'req',   'requests',        '{id}', 'created_at', 'name', '{}', '{}', '{member_id:people,disc_id:discounts?}', null, '{}', 'requests_id_seq'),
 (15, 'req',   'receipts',        '{id}', 'created_at', 'name', '{token,mail_req}', '{}', '{member_id:people,disc_id:discounts?}', null, '{}', 'receipts_id_seq'),
 (16, 'req',   'receipt_pays',    '{id}', 'at',         'pay', '{}', '{}', '{receipt_id:receipts!}', null, '{}', 'receipt_pays_id_seq'),
 (17, 'req',   'discount_uses',   '{id}', 'at',         'disc_id', '{}', '{}', '{disc_id:discounts!,member_id:people?,receipt_id:receipts!,request_id:requests!}', null, '{}', 'discount_uses_id_seq'),
 (18, 'mem',   'member_moves',    '{id}', 'at',         'kind', '{}', '{}', '{member_id:people!,receipt_id:receipts?}', null, '{}', 'member_moves_id_seq'),
 (19, 'mem',   'member_alerts',   '{id}', 'at',         'kind', '{}', '{}', '{member_id:people!}', null, '{}', 'member_alerts_id_seq'),
 (20, 'mem',   'club_mails',      '{id}', 'at',         'kind', '{}', '{}', '{member_id:people!}', null, '{}', 'club_mails_id_seq'),
 (21, 'mem',   'transfers',       '{id}', 'at',         'plan', '{}', '{}', '{from_id:people?,to_id:people?,receipt_id:receipts?}', null, '{}', 'transfers_id_seq'),
 (22, 'cls',   'services',        '{id}', 'created_at', 'name', '{}', '{}', '{}', null, '{}', 'services_id_seq'),
 (23, 'cls',   'classes',         '{id}', 'created_at', 'name', '{}', '{}', '{team_id:people?,service_id:services?}', null, '{}', 'classes_id_seq'),
 (24, 'cls',   'class_skips',     '{class_id,day}', null, 'day', '{}', '{}', '{class_id:classes!}', null, '{}', null),
 (25, 'cls',   'bookings',        '{id}', 'created_at', 'day', '{}', '{}', '{class_id:classes!,member_id:people!,use_id:usage_log?,receipt_id:receipts?}', null, '{}', 'bookings_id_seq'),
 (26, 'cls',   'booking_log',     '{id}', 'at',         'name', '{}', '{}', '{member_id:people!,class_id:classes}', null, '{}', 'booking_log_id_seq'),
 (27, 'cls',   'class_guests',    '{id}', 'at',         'name', '{}', '{}', '{class_id:classes!,receipt_id:receipts?}', null, '{}', 'class_guests_id_seq'),
 (28, 'cls',   'class_rates',     '{id}', 'at',         'class_name', '{}', '{}', '{booking_id:bookings?,member_id:people?}', null, '{}', 'class_rates_id_seq'),
 (29, 'cls',   'club_rules',      '{id}', null,         'id', '{}', '{updated_at}', '{}', null, '{}', null),
 (30, 'shop',  'shop_products',   '{id}', 'created_at', 'name', '{}', '{}', '{}', null, '{}', 'shop_products_id_seq'),
 (31, 'shop',  'shop_orders',     '{id}', 'created_at', 'name', '{}', '{}', '{member_id:people}', null, '{}', 'shop_orders_id_seq'),
 (32, 'shop',  'shop_pre',        '{id}', 'created_at', 'name', '{}', '{}', '{product_id:shop_products!,member_id:people!,order_id:shop_orders}', null, '{}', 'shop_pre_id_seq'),
 (33, 'shop',  'shop_likes',      '{product_id,dev}', null, 'product_id', '{}', '{created_at}', '{product_id:shop_products!}', null, '{}', null),
 (34, 'shop',  'shop_reviews',    '{id}', 'created_at', 'name', '{}', '{}', '{product_id:shop_products!}', null, '{}', 'shop_reviews_id_seq'),
 (35, 'shop',  'shop_wishes',     '{id}', 'created_at', 'body', '{}', '{}', '{}', null, '{}', 'shop_wishes_id_seq'),
 -- عملية البطاقة تتبع الطلب أو السلة، فتأتي بعدهما
 (36, 'req',   'pay_orders',      '{id}', 'created_at', 'name', '{token}', '{}', '{request_id:requests?,shop_id:shop_orders?}', null, '{}', 'pay_orders_id_seq'),
 (37, 'req',   'pay_events',      '{id}', 'at',         'st', '{}', '{}', '{order_id:pay_orders!}', null, '{}', 'pay_events_id_seq'),
 (38, 'req',   'pay_refunds',     '{pay_id}', 'created_at', 'why', '{}', '{}', '{order_id:pay_orders!}', null, '{}', null),
 (39, 'req',   'day_close',       '{day}', null,        'day', '{}', '{}', '{}', null, '{}', null),
 (40, 'team',  'team_log',        '{id}', 'created_at', 'at', '{}', '{}', '{team_id:people!}', null, '{}', 'team_log_id_seq'),
 (41, 'team',  'team_off',        '{id}', 'created_at', 'day', '{}', '{}', '{team_id:people!}', null, '{}', 'team_off_id_seq'),
 (42, 'ads',   'site_ads',        '{id}', 'created_at', 'title', '{}', '{}', '{}', null, '{}', 'site_ads_id_seq'),
 (43, 'ads',   'site_layout',     '{k}', null,          'k', '{}', '{updated_at}', '{}', null, '{}', null),
 (44, 'ads',   'staff_settings',  '{k}', null,          'k', '{}', '{updated_at}', '{}', 'k = ''wa_group''', '{}', null),
 (45, 'ads',   'site_notes',      '{id}', 'created_at', 'body', '{}', '{}', '{}', null, '{}', 'site_notes_id_seq'),
 (46, 'lic',   'licences',        '{id}', 'created_at', 'title', '{}', '{}', '{}', null, '{}', 'licences_id_seq'),
 (47, 'lic',   'licence_rules',   '{one}', null,        'one', '{}', '{updated_at}', '{}', null, '{}', null),
 -- ما يخص صحة المشتركة: موافقتها على حفظ القياسات، والقياسات نفسها، وما كتبته هي عن حالتها
 -- لا يخرج في الملف إلا إن طلبته المديرة، ولا يرجع إلى مشتركة موجودة أبدًا: قد تكون سحبت موافقتها أو حذفت ما كتبت
 (48, 'hlth',  'member_health',   '{member_id}', null,  'member_id', '{}', '{}', '{member_id:people*}', null, '{}', null),
 (49, 'hlth',  'body_checks',     '{id}', 'created_at', 'day', '{}', '{}', '{member_id:people*}', null, '{}', 'body_checks_id_seq'),
 (50, 'hlth',  'member_care',     '{member_id}', null,  'member_id', '{}', '{}', '{member_id:people*}', null, '{}', null),
 -- سجل التغييرات يخرج للاطلاع ولا يُستعاد، حتى لا يُكتب فيه ما لم يحدث
 (51, 'log',   'staff_log',       '{id}', 'at',         'name', '{}', '{}', '{}', null, '{}', null)
$$;

-- ما في القاعدة ولا يعرفه الملف: جدول أُضيف بعد هذا الملف ولم يُذكر أعلاه. تقوله اللوحة للمديرة بدل أن تظن النسخة كاملة
-- والمستثنى عمدًا: حسابات الإدارة والموظفات وصلاحية كل إجراء، ورمز البوابة، ورموز الدخول وجلساته، وطرق الدفع والحساب البنكي، وروابط الدفع
create or replace function bk_new() returns text[] language sql stable security definer set search_path = public as
$$ select coalesce(array_agg(c.relname::text order by c.relname), '{}') from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p')
   and c.relname::text not in (select t from bk_map()) and c.relname::text not in ('admins', 'staff_acts', 'gate_settings', 'member_codes', 'member_sessions', 'pay_ways', 'pay_links') $$;

-- نسخة أقدم من هذا الملف كانت بلا خانة «ما يخص الصحة»
drop function if exists bk_all(); drop function if exists backup_take();

-- stable: كل الجداول من لحظة واحدة، فلا يخرج طلب بلا صاحبته. health = false: لا يخرج ما يخص الصحة
create or replace function bk_all(health boolean) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare m record; o jsonb := '{}'; r jsonb;
begin
  for m in select * from bk_map() order by ord loop
    continue when to_regclass('public.' || m.t) is null or (m.sec = 'hlth' and health is not true);
    execute format('select coalesce(jsonb_agg(to_jsonb(x) - $1 order by %s), ''[]'') from public.%I x where %s', (select string_agg(format('x.%I', k), ',') from unnest(m.pk) k), m.t, coalesce(m.only_, 'true')) into r using m.strip;
    o := o || jsonb_build_object(m.t, r);
  end loop; return o; end $$;

-- ما تعرضه اللوحة قبل التنزيل: عدد كل قسم، والصور وحجمها، وآخر نسخة
create or replace function backup_info() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare m record; n bigint; s jsonb := '{}'; p jsonb := null;
begin
  if not is_owner() then raise exception 'not allowed'; end if;
  for m in select * from bk_map() order by ord loop
    continue when to_regclass('public.' || m.t) is null;
    execute format('select count(*) from public.%I where %s', m.t, coalesce(m.only_, 'true')) into n;
    s := s || jsonb_build_object(m.sec, coalesce((s->>m.sec)::bigint, 0) + n);
  end loop;
  begin execute $q$ select jsonb_build_object('n', count(*), 'b', coalesce(sum((metadata->>'size')::bigint), 0)) from storage.objects where bucket_id = 'glow-shop' $q$ into p; exception when others then p := null; end;
  return jsonb_build_object('secs', s, 'pics', p, 'new', to_jsonb(bk_new()), 'last', (select jsonb_build_object('at', at, 'who', who) from staff_log where act = 'backup:export' order by id desc limit 1));
end $$;

-- health: تطلبه المديرة بخانة لا تُعلَّم وحدها، ويُكتب في سجل التغييرات أنها أخذته
create or replace function backup_take(health boolean default false) returns jsonb language plpgsql security definer set search_path = public set statement_timeout = '60s' as $$
declare o jsonb;
begin
  if not is_owner() then raise exception 'not allowed'; end if;
  o := bk_all(health is true);
  insert into staff_log(who, act, detail) values (coalesce((select name from my_admin()), 'المديرة'), 'backup:export', case when health is true then '{"health":true}'::jsonb else '{}'::jsonb end);
  return jsonb_build_object('at', now(), 'health', health is true, 'tables', o, 'new', to_jsonb(bk_new()));
end $$;

/* الاستعادة. d: جداول الملف. secs: الأقسام المختارة.
   fix = false: يضيف الناقص فقط ولا يلمس سجلًا موجودًا. true: يُرجع أيضًا السجل المختلف إلى ما في الملف. ولا يحذف شيئًا في الحالين
   go = false: يعمل كل شيء ثم يتراجع عنه، فالأعداد المعروضة هي ما سيحدث فعلًا. want: مفتاح المعاينة، فإن تغيّر شيء بينهما توقّف ولم يحفظ
   كلها أو لا شيء: أي خطأ في أي سطر يُلغي الاستعادة كلها */
create or replace function backup_run(d jsonb, secs text[], fix boolean default false, go boolean default false, want text default null) returns jsonb
language plpgsql security definer set search_path = public, extensions set statement_timeout = '110s' as $$
declare m record; res jsonb := '[]'; cur text := ''; cols text[]; cmp text[]; lost text[]; has boolean; on_ boolean; tgt boolean; f text; j text; b text; x text; rf text; par text; kd text; c jsonb; L jsonb; A jsonb; k text; q record; tg text[] := '{}'; w text; mx bigint; mine text; pars text[];
begin
  if not is_owner() then raise exception 'not allowed'; end if;
  if jsonb_typeof(d) is distinct from 'object' then return jsonb_build_object('err', 'file'); end if;
  select name into mine from my_admin();
  -- الجداول التي يتبعها غيرها: تُفحص دائمًا ولو لم يُختر قسمها، ليُعرف هل صاحب الرقم هو نفسه
  select array_agg(distinct rtrim(split_part(r, ':', 2), '!?*')) into pars from bk_map() y, unnest(y.refs) r;
  perform pg_advisory_xact_lock(7790);
  begin
    -- المشغّلات ترسل رسائل ترحيب وتكتب في سجل التغييرات وتعيد حساب الأسعار. الاستعادة ترجع ما كان، فلا ترسل ولا تحسب
    for q in select g.tgrelid::regclass::text t, g.tgname::text n from pg_trigger g join bk_map() y on g.tgrelid = to_regclass('public.' || y.t) where not g.tgisinternal and g.tgenabled = 'O' and y.sec = any(secs) loop
      execute format('alter table %s disable trigger %I', q.t, q.n); tg := tg || format('alter table %s enable trigger %I', q.t, q.n); end loop;
    -- ok: صاحب الرقم في المنصة الآن هو نفسه الذي في الملف. fresh: أضافته هذه الاستعادة نفسها
    create temp table bk_ids(t text, id bigint, ok boolean, fresh boolean, primary key (t, id)) on commit drop;

    for m in select * from bk_map() where sec <> 'log' order by ord loop
      cur := m.t; has := jsonb_typeof(d->m.t) = 'array'; on_ := m.sec = any(secs);
      tgt := m.t = any(pars) or (m.t in ('members', 'team') and 'people' = any(pars));
      continue when not has or to_regclass('public.' || m.t) is null or (not on_ and not tgt);
      if exists (select 1 from jsonb_array_elements(d->m.t) e where jsonb_typeof(e) <> 'object') then raise exception 'row'; end if;
      select array_agg(a.attname::text order by a.attnum) into cols from pg_attribute a where a.attrelid = to_regclass('public.' || m.t) and a.attnum > 0 and not a.attisdropped and a.attgenerated = '' and a.attname::text <> all(m.strip)
        and a.attname::text in (select distinct jsonb_object_keys(e) from jsonb_array_elements(d->m.t) e);
      select coalesce(array_agg(distinct z), '{}') into lost from jsonb_array_elements(d->m.t) e, jsonb_object_keys(e) z where z <> all(coalesce(cols, '{}')) and z <> all(m.strip);
      if jsonb_array_length(d->m.t) > 0 and not (coalesce(cols, '{}') @> m.pk and (m.born is null or m.born = any(cols))) then raise exception 'columns'; end if;
      cols := coalesce(cols, m.pk);
      f := 'pg_temp.' || quote_ident('bk_' || m.t);
      execute format('create temp table %I on commit drop as select r, null::text st, null::text why from jsonb_populate_recordset(null::public.%I, $1) r', 'bk_' || m.t, m.t) using d->m.t;
      if m.only_ is not null then execute format('delete from %s where not (((r).%I) = any(select %I from (select ''wa_group'' %I) z))', f, m.pk[1], m.pk[1], m.pk[1]); end if;
      execute format('select 1 from %s group by %s having count(*) > 1 or bool_or(%s) limit 1', f, (select string_agg(format('(r).%I', z), ',') from unnest(m.pk) z), (select string_agg(format('(r).%I is null', z), ' or ') from unnest(m.pk) z)) into x;
      if x is not null then raise exception 'keys'; end if;
      -- كل صورة رابط https بلا فراغ ولا علامة تنصيص، حتى لا يدخل الصفحات ما ليس رابطًا
      if m.t = 'shop_products' then
        if exists (select 1 from pg_temp.bk_shop_products y, unnest((y.r).images) u where u !~ '^https://[^[:space:]"''<>]+$') then raise exception 'images'; end if; end if;
      foreach k in array array['img', 'photo', 'place_url'] loop
        if m.t in ('packages', 'services', 'classes', 'team', 'site_ads') and k = any(cols) then execute format('select 1 from %s y where (y.r).%I is not null and (y.r).%I !~ ''^https://[^[:space:]"''''<>]+$'' limit 1', f, k, k) into x; if x is not null then raise exception 'images'; end if; end if;
      end loop;

      j := (select string_agg(format('o.%I = (f.r).%I', z, z), ' and ') from unnest(m.pk) z);
      b := case when m.born is null then 'true' else format('o.%I = (f.r).%I', m.born, m.born) end;
      -- ?: صاحب الرقم لم يرجع أو صار لغيره، فيبقى السطر ويُفرَّغ العمود. وإن كان السطر موجودًا بقي على ما هو عليه الآن
      foreach rf in array m.refs loop
        k := split_part(rf, ':', 1); par := rtrim(split_part(rf, ':', 2), '!?*'); continue when right(rf, 1) <> '?' or k <> all(cols);
        execute format('update %s f set r.%I = (select o.%I from public.%I o where %s) where (f.r).%I is not null and not coalesce((select i.ok from pg_temp.bk_ids i where i.t = %L and i.id = (f.r).%I), false)', f, k, k, m.t, j, k, par, k);
      end loop;
      select array_agg(z order by i) into cmp from unnest(cols) with ordinality u(z, i) where z <> all(m.pk) and z <> all(m.keep) and z is distinct from m.born;
      execute format('update %s f set st = ''skip'', why = ''other'' from public.%I o where f.st is null and %s and not (%s)', f, m.t, j, b);
      execute format('update %s f set st = case when %s then ''diff'' else ''same'' end from public.%I o where f.st is null and %s', f,
        case when cmp is null then 'false' else format('(%s) is distinct from (%s)', (select string_agg(format('(f.r).%I', z), ',') from unnest(cmp) z) || ', 1', (select string_agg(format('o.%I', z), ',') from unnest(cmp) z) || ', 1') end, m.t, j);
      execute format('update %s set st = ''add'' where st is null', f);

      -- ما يتبع سجلًا لم يرجع، أو صار رقمه لغيره، لا يُلصق بمن ليس له
      foreach rf in array m.refs loop
        k := split_part(rf, ':', 1); par := rtrim(split_part(rf, ':', 2), '!?*'); kd := right(rf, 1); continue when kd = '?' or k <> all(cols);
        if kd = '*' then
          execute format('update %s f set st = ''skip'', why = ''ref'' where f.st in (''add'', ''diff'') and (f.r).%I is not null and not coalesce((select i.ok and i.fresh from pg_temp.bk_ids i where i.t = %L and i.id = (f.r).%I), false)', f, k, par, k);
        else
          execute format('update %s f set st = ''skip'', why = ''ref'' where (f.st = ''add'' or f.st = ''diff'' and not exists (select 1 from public.%I o where %s and o.%I is not distinct from (f.r).%I)) and (f.r).%I is not null and not coalesce((select i.ok from pg_temp.bk_ids i where i.t = %L and i.id = (f.r).%I), %s)', f, m.t, j, k, k, k, par, k,
            case when kd = '!' then 'false' when par = 'people' then format('not exists (select 1 from members y where y.id = (f.r).%I) and not exists (select 1 from team y where y.id = (f.r).%I)', k, k) else format('not exists (select 1 from public.%I y where y.id = (f.r).%I)', par, k) end);
        end if;
      end loop;
      -- طلب لم يُسلَّم بعد يُرجع قطعه إلى منتجاته إن أُلغي، فلا يدخل إن كان رقم المنتج لغيره
      if m.t = 'shop_orders' then update pg_temp.bk_shop_orders f set st = 'skip', why = 'ref' where f.st = 'add' and (f.r).status = 'new' and exists (select 1 from jsonb_array_elements((f.r).items) i join pg_temp.bk_ids y on y.t = 'shop_products' and y.id = (i->>'id')::bigint and not y.ok); end if;
      -- ما تراه المديرة قبل أن توافق: ما الذي سيتغير، من أي قيمة إلى أي قيمة. وما يخص الصحة لا تُعرض قيمه
      L := '[]';
      if cmp is not null and m.sec <> 'hlth' then execute format($q$ select coalesce(jsonb_agg(jsonb_build_object('id', id, 'n', n, 'ch', ch)), '[]') from (select (f.r).%I::text id, left((f.r).%I::text, 60) n,
          (select jsonb_object_agg(z, jsonb_build_array(case when length(a->>z) > 80 then to_jsonb(left(a->>z, 80) || '…') else a->z end, case when length(c->>z) > 80 then to_jsonb(left(c->>z, 80) || '…') else c->z end)) from unnest($1) z where a->z is distinct from c->z) ch
          from %s f join public.%I o on %s cross join lateral (select to_jsonb(o) a, to_jsonb(f.r) c) v where f.st = 'diff' order by %s limit 40) y $q$, m.pk[1], m.nm, f, m.t, j, (select string_agg(format('(f.r).%I', z), ',') from unnest(m.pk) z)) into L using cmp; end if;

      if on_ then
        execute format('insert into public.%I(%s) overriding system value select %s from %s where st = ''add'' order by %s on conflict do nothing', m.t,
          (select string_agg(quote_ident(z), ',' order by i) from unnest(cols) with ordinality u(z, i)) || coalesce((select ',' || string_agg(quote_ident(key), ',' order by key) from jsonb_each_text(m.gen)), ''),
          (select string_agg(format('(r).%I', z), ',' order by i) from unnest(cols) with ordinality u(z, i)) || coalesce((select ',' || string_agg(value, ',' order by key) from jsonb_each_text(m.gen)), ''), f, (select string_agg(format('(r).%I', z), ',') from unnest(m.pk) z));
        -- بقي خارجًا لأن جواله أو ما يشبهه مسجّل لسجل آخر
        execute format('update %s f set st = ''skip'', why = ''dup'' where st = ''add'' and not exists (select 1 from public.%I o where %s)', f, m.t, j);
        if fix and cmp is not null then
          for q in execute format('select ctid c from %s where st = ''diff''', f) loop
            begin
              execute format('update public.%I o set %s%s from %s f where f.ctid = $1 and %s', m.t, (select string_agg(format('%I = (f.r).%I', z, z), ', ') from unnest(cmp) z),
                case when 'updated_at' = any(m.keep) then ', updated_at = now()' else '' end, f, j) using q.c;
            exception when unique_violation then execute format('update %s set st = ''skip'', why = ''dup'' where ctid = $1', f) using q.c; end;
          end loop; end if;
        -- رقم تسجيل صار لغيرها: تأخذ رقمًا جديدًا
        if go and m.t = 'member_accounts' then update member_accounts a set no = nextval('account_no') from pg_temp.bk_member_accounts f where f.st = 'add' and a.email = (f.r).email and (a.no is null or exists (select 1 from member_accounts z where z.no = a.no and z.email <> a.email)); end if;
      end if;
      if tgt then
        execute format('insert into pg_temp.bk_ids select %L, (f.r).id, exists (select 1 from public.%I o where %s and %s), %s from %s f on conflict do nothing', case when m.t in ('members', 'team') then 'people' else m.t end, m.t, j, b, case when on_ then 'f.st = ''add''' else 'false' end, f); end if;
      if on_ then
        execute format('select coalesce(jsonb_agg(z), ''[]'') from (select left((r).%I::text, 60) z from %s where st = ''add'' order by %s limit 40) y', m.nm, f, (select string_agg(format('(r).%I', z), ',') from unnest(m.pk) z)) into A;
        execute format($q$ select jsonb_build_object('t', %L, 'sec', %L, 'n', count(*), 'add', count(*) filter (where st = 'add'), 'diff', count(*) filter (where st = 'diff'), 'same', count(*) filter (where st = 'same'),
          'other', count(*) filter (where why = 'other'), 'dup', count(*) filter (where why = 'dup'), 'ref', count(*) filter (where why = 'ref'),
          'out', coalesce((select jsonb_agg(z) from (select left((r).%I::text, 60) z from %s where why in ('other', 'dup') limit 40) y), '[]')) from %s $q$, m.t, m.sec, m.nm, f, f) into c;
        res := res || (c || jsonb_build_object('names', A, 'list', L, 'lost', to_jsonb(lost)));
        -- الأرقام القادمة تبدأ بعد أكبر رقم رجع
        if go and m.seq is not null then execute format('select max(id) from public.%I', m.t) into mx;
          x := coalesce(pg_get_serial_sequence('public.' || m.t, 'id'), 'public.' || m.seq);
          if mx is not null then execute format('select setval(%L, greatest($1, (select last_value from %s)))', x, x) using mx; end if; end if;
        if go and m.t = 'member_accounts' then select max(no) into mx from member_accounts; if mx is not null then perform setval('account_no', greatest(mx, (select last_value from account_no))); end if; end if;
      end if;
    end loop;
    cur := '';
    w := md5(fix::text || (select coalesce(string_agg((e - 'names' - 'list' - 'out')::text, '' order by i), '') from jsonb_array_elements(res) with ordinality u(e, i)));
    if not go then raise exception using errcode = 'GB101'; end if;
    if want is distinct from w then raise exception using errcode = 'GB102'; end if;
    foreach x in array tg loop execute x; end loop;
    insert into staff_log(who, act, detail) values (coalesce(mine, 'المديرة'), 'backup:import', jsonb_build_object('added', (select coalesce(sum((e->>'add')::int), 0) from jsonb_array_elements(res) e), 'changed', case when fix then (select coalesce(sum((e->>'diff')::int), 0) from jsonb_array_elements(res) e) else 0 end));
    drop table if exists pg_temp.bk_ids;
    return jsonb_build_object('ok', true, 'rows', res);
  exception
    when sqlstate 'GB101' then return jsonb_build_object('key', w, 'rows', res);
    when sqlstate 'GB102' then return jsonb_build_object('err', 'moved');
    when others then return jsonb_build_object('err', 'bad', 't', cur, 'why', left(sqlerrm, 200));
  end;
end $$;

revoke all on function bk_map(), bk_new(), bk_all(boolean), backup_info(), backup_take(boolean), backup_run(jsonb, text[], boolean, boolean, text) from public, anon, authenticated;
grant execute on function backup_info(), backup_take(boolean), backup_run(jsonb, text[], boolean, boolean, text) to authenticated;
notify pgrst, 'reload schema';
