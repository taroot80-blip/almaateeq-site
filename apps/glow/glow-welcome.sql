-- Glow Fitness: تأكيد التسجيل للمسجلة الجديدة. يُشغَّل بعد glow-perms.sql، وإعادة تشغيله لا تضر
-- الإيميل يُرسل وحده. والواتساب يفتحه النادي من بطاقة الطلب والرسالة مكتوبة، فالإرسال الآلي فيه خدمة مدفوعة
alter table requests add column if not exists wa_at timestamptz;   -- متى فُتح واتساب بتأكيد تسجيلها
drop policy if exists "anyone can request" on requests;
create policy "anyone can request" on requests for insert to anon, authenticated with check (status = 'new' and member_id is null and paid_at is null and paid_mode is null and wa_at is null);

create or replace function reg_msg(rid bigint) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare r requests; c early_consents; no_ bigint; begin
  if not staff_can('req') then raise exception 'not allowed'; end if;
  update requests set wa_at = now() where id = rid and phone is not null and status <> 'rejected' returning * into r; if not found then return null; end if;
  select a.no into no_ from member_accounts a where a.email = lower(r.email);
  select * into c from early_consents e where e.email = lower(r.email) and e.agreed_at is not null order by e.id desc limit 1;
  return jsonb_build_object('phone', r.phone, 'wa_at', r.wa_at, 'text', '*Glow Fitness*' || E'\nحيّاكِ الله يا ' || r.name || E'،\nاكتمل تسجيلكِ، ووصل طلب اشتراككِ إلى إدارة النادي.' || coalesce(E'\nرقم التسجيل: ' || no_, '') || E'\nالباقة: ' || r.package_name
    || case when c.id is null then '' else E'\n\nوافقتِ على أخذ السمات الحيوية لاستعمال النادي، وهذا نص إقراركِ:\n«' || c.body || E'»\nوقت الموافقة: ' || to_char(c.agreed_at at time zone 'Asia/Riyadh', 'YYYY-MM-DD HH24:MI') end || E'\n\nhttps://www.almaateeq.com/glow'); end $$;
revoke all on function reg_msg(bigint) from public, anon, authenticated; grant execute on function reg_msg(bigint) to authenticated;

-- من اختارت الدخول ببطاقة لا إقرار لها، فلم تكن تصلها رسالة ترحيب. تصلها الآن حين تؤكد إيميلها بالرمز، مرة واحدة
create or replace function reg_welcome() returns trigger language plpgsql security definer set search_path = public, extensions as $$
declare r requests; k text; begin
  if exists (select 1 from early_consents where email = new.email and welcomed_at is not null) or exists (select 1 from members where lower(email) = new.email) then return new; end if;
  select * into r from requests where lower(email) = new.email and status = 'new' order by id desc limit 1; if not found then return new; end if;
  if (select count(*) from member_accounts where created_at > now() - interval '1 day') > 30 then return new; end if;
  select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'resend_key'; if coalesce(k, '') = '' then return new; end if;
  perform net.http_post(url := 'https://api.resend.com/emails', headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object('from', 'Glow Fitness <glow@almaateeq.com>', 'to', jsonb_build_array(new.email), 'subject', 'حيّاكِ الله في Glow Fitness', 'html',
      glow_card('حيّاكِ الله يا ' || r.name, '<p style="margin:0 0 12px;font-size:16px;line-height:1.9;text-align:center">أهلًا بكِ في نادي Glow Fitness. اكتمل تسجيلكِ، ووصل طلب اشتراككِ إلى الإدارة.</p>'
        || '<p style="margin:0;font-size:15px;line-height:2;color:#6B5236;text-align:center">رقم التسجيل: <b>' || new.no || '</b><br>الباقة: <b>' || h(r.package_name) || '</b><br>' || coalesce('الجوال: <span dir="ltr">' || h(r.phone) || '</span><br>', '') || 'الإيميل: <span dir="ltr">' || h(new.email) || '</span></p>'
        || '<p style="margin:20px 0 0"><a href="https://www.almaateeq.com/glow" style="display:block;text-align:center;background:#1F4A3A;color:#ffffff;text-decoration:none;font-weight:bold;font-size:17px;padding:14px 28px;border-radius:12px">فتح حسابي</a></p>'),
      'text', 'حيّاكِ الله يا ' || r.name || E'\nأهلًا بكِ في نادي Glow Fitness. اكتمل تسجيلكِ، ووصل طلب اشتراككِ إلى الإدارة.\nرقم التسجيل: ' || new.no || E'\nالباقة: ' || r.package_name || E'\n\nhttps://www.almaateeq.com/glow'));
  return new;
exception when others then return new; end $$;
revoke all on function reg_welcome() from public, anon, authenticated;
drop trigger if exists reg_welcome on member_accounts;
create trigger reg_welcome after insert on member_accounts for each row execute function reg_welcome();

-- من أجّلت تأكيد إيميلها تستطيع طلب الرمز خلال ٣٠ يومًا من طلبها، لا يومًا واحدًا
do $$ declare d text := pg_get_functiondef('public.member_code(text)'::regprocedure); begin
  d := replace(d, 'from requests where lower(email) = e and created_at > now() - interval ''1 day''', 'from requests where lower(email) = e and created_at > now() - interval ''30 days''');
  d := replace(d, 'اكتبي هذا الرمز في الموقع أو التطبيق', 'اكتبي هذا الرمز في المنصة أو التطبيق'); execute d; end $$;
notify pgrst, 'reload schema';
