-- Glow Fitness: إرسال الإيصال بالإيميل من الموقع نفسه عبر Resend (يُشغَّل بعد glow-receipts.sql)
-- المفتاح لا يُكتب هنا: يوضع في Supabase ← Vault باسم resend_key
create extension if not exists pg_net with schema extensions;
alter table receipts add column if not exists mail_to text;
alter table receipts add column if not exists mail_at timestamptz;
alter table receipts add column if not exists mail_req bigint;

create or replace function h(v text) returns text language sql immutable set search_path = '' as $$
  select replace(replace(replace(replace(coalesce(v,''),'&','&amp;'),'<','&lt;'),'>','&gt;'),'"','&quot;') $$;
revoke all on function h(text) from public, anon, authenticated;

create or replace function send_receipt(rid bigint) returns text language plpgsql security definer set search_path = public, extensions as $$
declare r receipts; em text; k text; u text; b text; q bigint;
begin
  if not is_admin() then raise exception 'not allowed'; end if;
  select * into r from receipts where id = rid for update;
  if not found or r.void then return 'no_receipt'; end if;
  select email into em from members where id = r.member_id;
  if em is null then return 'no_email'; end if;
  if r.mail_at > now() - interval '30 seconds' then return 'wait'; end if;
  select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'resend_key';
  if coalesce(k,'') = '' then return 'no_key'; end if;
  u := 'https://www.almaateeq.com/glow/r#' || r.token;
  b := '<div dir="rtl" lang="ar" style="background:#F6EFDC;padding:24px 12px;font-family:Tahoma,Arial,sans-serif;color:#2B1A10">'
    || '<table role="presentation" align="center" width="100%" style="max-width:520px;background:#FFFBEF;color:#2B1A10;border-radius:16px" cellpadding="0" cellspacing="0"><tr><td style="padding:26px;text-align:right" align="right">'
    || '<img src="https://www.almaateeq.com/apps/glow/icons/mail-logo.png" width="92" height="92" alt="Glow Fitness" style="display:block">'
    || '<h1 style="font-size:20px;margin:16px 0 4px">أهلًا ' || h(r.name) || '،</h1><p style="margin:0 0 16px;font-size:15px;line-height:1.8">سجّلنا اشتراككِ في Glow Fitness.</p>'
    || '<table role="presentation" width="100%" style="font-size:15px;line-height:2;color:#2B1A10" cellpadding="0" cellspacing="0">'
    || '<tr><td align="right" style="color:#6B5236;white-space:nowrap">الباقة</td><td align="left"><b>' || h(r.plan_name) || '</b></td></tr>'
    || '<tr><td align="right" style="color:#6B5236;white-space:nowrap">المبلغ</td><td align="left"><b>' || trim(to_char(r.price,'FM999,990.##'),'.') || ' ر.س</b><br><span style="font-size:13px;color:#6B5236">شامل الضريبة</span></td></tr>'
    || '<tr><td align="right" style="color:#6B5236;white-space:nowrap">يبدأ</td><td align="left"><b><span dir="ltr">' || r.start_date || '</span></b></td></tr>'
    || '<tr><td align="right" style="color:#6B5236;white-space:nowrap">ينتهي</td><td align="left"><b><span dir="ltr">' || r.end_date || '</span></b></td></tr>'
    || coalesce('<tr><td align="right" style="color:#6B5236;white-space:nowrap">رقم العضوية</td><td align="left"><b>' || r.member_id || '</b></td></tr>','') || '</table>'
    || '<p style="margin:22px 0;text-align:center"><a href="' || u || '" style="display:inline-block;background:#1F4A3A;color:#ffffff;text-decoration:none;font-weight:bold;padding:13px 28px;border-radius:12px">افتحي إيصالكِ رقم ' || r.id || '</a></p>'
    || '<p style="margin:0;font-size:13px;color:#6B5236;line-height:1.8">هذا إيصال اشتراك، وليس فاتورة ضريبية. هذه رسالة آلية، وللتواصل راسلي النادي على واتساب.</p></td></tr></table></div>';
  select net.http_post(url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object('from', 'Glow Fitness <glow@almaateeq.com>', 'to', jsonb_build_array(em),
      'subject', 'إيصال اشتراككِ في Glow Fitness رقم ' || r.id, 'html', b,
      'text', 'أهلًا ' || r.name || E'،\nسجّلنا اشتراككِ في Glow Fitness.\nالباقة: ' || r.plan_name || E'\nمن ' || r.start_date || ' إلى ' || r.end_date || E'\nإيصالكِ: ' || u)) into q;
  update receipts set mail_to = em, mail_at = now(), mail_req = q where id = rid;
  return 'sent';
end $$;

-- هل قبلت خدمة البريد الرسالة؟  wait | ok | error:<الرمز>
create or replace function receipt_mail(rid bigint) returns text language plpgsql stable security definer set search_path = public, extensions as $$
declare q bigint; c int; e text;
begin
  if not is_admin() then raise exception 'not allowed'; end if;
  select mail_req into q from receipts where id = rid;
  select status_code, error_msg into c, e from net._http_response where id = q;
  if not found then return 'wait'; end if;
  return case when c between 200 and 299 then 'ok' else 'error:' || coalesce(c::text, 'net') end;
end $$;
revoke all on function send_receipt(bigint), receipt_mail(bigint) from public, anon;
grant execute on function send_receipt(bigint), receipt_mail(bigint) to authenticated;

-- برنامج البوابة يحفظ الإيميل أيضًا. النسخة القديمة من البرنامج لا ترسله، فلا يُمسح الموجود
create or replace function gate_save_member(token text, m jsonb) returns bigint language plpgsql security definer set search_path = public, extensions as $$
declare nid bigint; em text := nullif(lower(trim(m->>'email')),'');
begin
  if not gate_ok(token) then raise exception 'bad gate token'; end if;
  if (m->>'id') is not null and exists(select 1 from members where id = (m->>'id')::bigint) then
    update members set name = m->>'name', phone = nullif(m->>'phone',''), plan = m->>'plan', start_date = (m->>'start')::date,
      end_date = (m->>'end')::date, status = m->>'status', card = nullif(m->>'card',''),
      email = case when m ? 'email' then em else email end where id = (m->>'id')::bigint returning id into nid;
  else
    insert into members(id, name, phone, plan, start_date, end_date, status, card, email)
      values (coalesce((m->>'id')::bigint, nextval('member_no')), m->>'name', nullif(m->>'phone',''), m->>'plan', (m->>'start')::date,
              (m->>'end')::date, coalesce(m->>'status','active'), nullif(m->>'card',''), em)
      returning id into nid;
  end if;
  return nid;
end $$;
