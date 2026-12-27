-- Glow Fitness: الترجمة الإنجليزية المختصرة بعد العربي في رسالتي الموافقة. الدوال نفسها في glow-agree.sql وglow-consent.sql، ولا يتغير فيها غير نص الرسالة
begin;
create or replace function bio_text_en() returns text language sql immutable set search_path = '' as $$
  select 'I have agreed to my biometric data being taken. It is private data that cannot be handed to anyone except the competent authorities, and only by lawful means. Individuals are strictly forbidden to request this data.' $$;
create or replace function bio_send(mid bigint) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare c consents; m record; k text; u text; b text; q bigint; st text := 'sent'; en text := ''; ent text := '';
begin
  perform pg_advisory_xact_lock(7311, mid::int);
  select * into m from bio_person(mid);
  if not found then return jsonb_build_object('gone', true); end if;
  select * into c from consents where member_id = mid order by (agreed_at is not null) desc, id desc limit 1;
  if not found or (c.agreed_at is null and c.body <> bio_text()) then
    insert into consents(member_id, name, body) values (mid, m.name, bio_text()) returning * into c;
  end if;
  if m.phone is null and m.email is null then return bio_state(mid) || '{"st":"no_contact"}'; end if;
  if m.email is null then st := 'no_email';
  elsif c.mail_at > now() - interval '30 seconds' then st := 'wait';
  else
    select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'resend_key';
    if coalesce(k, '') = '' then st := 'no_key';
    else
      u := 'https://www.almaateeq.com/glow/c#' || c.token;
      -- الإنجليزي بعد العربي، ولا يُضاف إلى إقرار قديم بنص آخر، حتى لا تخالف الترجمة نصه
      if c.body = bio_text() then
        en := '<div dir="ltr" lang="en" style="margin:16px 0 0;text-align:left;font-size:14px;line-height:1.7"><p style="margin:0 0 10px">Hello <span dir="auto">' || h(m.name) || '</span>, your ' || case when mid > 900000 then 'gym' else 'membership' end || ' number is ' || m.id || '. Before your face or fingerprint is registered for entry to Glow Fitness, read this declaration:</p>'
          || '<p style="margin:0;padding:14px;background:#F6EFDC;border:1px solid #D9C48F;border-radius:12px">' || h(bio_text_en()) || '<br><span style="font-size:13px;color:#6B5236">The Arabic text is the original.</span></p></div>';
        ent := E'\n\nEnglish\nHello ' || m.name || E',\nBiometric data declaration at Glow Fitness:\n\n' || bio_text_en() || E'\nThe Arabic text is the original.\n\nOpen the declaration: ' || u;
      end if;
      b := '<div dir="rtl" lang="ar" style="background:#F6EFDC;padding:24px 12px;font-family:Tahoma,Arial,sans-serif;color:#2B1A10">'
        || '<table role="presentation" align="center" width="100%" style="max-width:520px;background:#FFFBEF;color:#2B1A10;border-radius:16px" cellpadding="0" cellspacing="0"><tr><td style="padding:26px;text-align:right" align="right">'
        || '<img src="https://www.almaateeq.com/apps/glow/icons/mail-logo.png" width="92" height="92" alt="Glow Fitness" style="display:block">'
        || '<h1 style="font-size:20px;margin:16px 0 4px">إقرار السمات الحيوية</h1><p style="margin:0 0 4px;font-size:15px;line-height:1.8">أهلًا ' || h(m.name) || '، ' || case when mid > 900000 then 'رقمكِ في النادي ' else 'رقم عضويتكِ ' end || m.id || '.</p>'
        || '<p style="margin:0 0 14px;font-size:15px;line-height:1.8">قبل تسجيل وجهكِ أو بصمة إصبعكِ لدخول نادي Glow Fitness، اقرئي هذا الإقرار:</p>'
        || '<p style="margin:0;padding:16px;background:#F6EFDC;border:1px solid #D9C48F;border-radius:12px;font-size:17px;line-height:2;font-weight:bold">' || h(c.body) || '</p>'
        || en
        || '<p style="margin:22px 0;text-align:center"><a href="' || u || '" style="display:inline-block;background:#1F4A3A;color:#ffffff;text-decoration:none;font-weight:bold;padding:13px 28px;border-radius:12px">'
        || case when c.agreed_at is null then 'فتح الإقرار والموافقة' else 'فتح إقراركِ' end
        || '<span dir="ltr" lang="en" style="display:block;font-size:14px;font-weight:normal;line-height:1.4">' || case when c.agreed_at is null then 'Open the declaration and agree' else 'Open your declaration' end || '</span></a></p>'
        || '<p style="margin:0;font-size:13px;color:#6B5236;line-height:1.8">إن لم توافقي، فيمكنكِ الدخول ببطاقة. هذه رسالة آلية، وللتواصل راسلي النادي على واتساب.</p><p dir="ltr" lang="en" style="margin:8px 0 0;text-align:left;font-size:13px;color:#6B5236;line-height:1.7">If you do not agree, you can enter with a card. This is an automated message. To contact the gym, message it on WhatsApp.</p></td></tr></table></div>';
      select net.http_post(url := 'https://api.resend.com/emails',
        headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
        body := jsonb_build_object('from', 'Glow Fitness <glow@almaateeq.com>', 'to', jsonb_build_array(m.email), 'subject', 'إقرار السمات الحيوية | Biometric data declaration | Glow Fitness', 'html', b,
          'text', 'أهلًا ' || m.name || E'،\nإقرار السمات الحيوية في نادي Glow Fitness:\n\n' || c.body || E'\n\nافتحي الإقرار: ' || u || ent)) into q;
      update consents set mail_to = m.email, mail_at = now(), mail_req = q where id = c.id;
    end if;
  end if;
  update consents set sent_at = now() where id = c.id;
  return bio_state(mid) || jsonb_build_object('st', st);
end $$;
create or replace function agree_start(nm text, em text, ph text default null) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare e text := lower(trim(em)); n text := trim(regexp_replace(coalesce(nm, ''), '\s+', ' ', 'g')); k text; w text := encode(extensions.gen_random_bytes(24), 'hex'); c early_consents; b text; u text; p text := nullif(trim(ph), ''); wt text; today timestamptz := date_trunc('day', now() at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh'; fr boolean;
begin
  if e is null or length(e) > 120 or e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(n) not between 2 and 60 or (p is not null and p !~ '^05\d{8}$') then return '{"st":"bad"}'; end if;
  select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'resend_key'; if coalesce(k, '') = '' then return '{"st":"no_key"}'; end if;
  perform pg_advisory_xact_lock(7312);
  delete from early_consents where agreed_at is null and created_at < now() - interval '7 days';
  if exists (select 1 from early_consents where email = e and created_at > now() - interval '40 seconds') then return '{"st":"wait"}'; end if;
  if (select count(*) from early_consents where email = e and created_at > today) >= 5 then return '{"st":"many"}'; end if;
  -- حصة البريد اليومية مشتركة بين الإقرارات ورموز الجديدات، ليبقى ما يكفي الإيصالات وحسابات المشتركات
  if (select count(*) from early_consents where created_at > today) + (select coalesce(sum(m.n), 0) from member_codes m where m.fresh and m.day = (now() at time zone 'Asia/Riyadh')::date)
    + (select count(*) from early_consents where welcomed_at > today) >= 40 then return '{"st":"busy"}'; end if;
  fr := not exists (select 1 from members where lower(email) = e) and not exists (select 1 from member_accounts where email = e) and not exists (select 1 from admins where lower(email) = e);
  if p is not null then wt := encode(extensions.gen_random_bytes(18), 'hex'); end if;
  insert into early_consents(watch, email, name, body, fresh, phone, wa_token) values (sha(w), e, n, bio_text(), fr, p, wt) returning * into c;
  u := 'https://www.almaateeq.com/glow/c#' || c.token;
  b := glow_card('أهلًا ' || n, '<p style="margin:0;font-size:15px;line-height:1.9;color:#6B5236;text-align:center">' || case when p is null then '' else 'الجوال: <span dir="ltr">' || p || '</span><br>' end || 'الإيميل: <span dir="ltr">' || h(e) || '</span></p>'
    || '<p style="margin:18px 0 0;padding:16px;background:#F6EFDC;border:1px solid #D9C48F;border-radius:12px;font-size:19px;line-height:1.9;font-weight:bold;text-align:center">أوافق على أخذ سماتي الحيوية للدخول للنادي.<span dir="ltr" lang="en" style="display:block;margin-top:10px;padding-top:10px;border-top:1px solid #D9C48F;font-size:16px;line-height:1.6;font-weight:normal">I agree to my biometric data being taken for entry to the gym.</span></p>'
    || '<p style="margin:20px 0"><a href="' || u || '" style="display:block;text-align:center;background:#1F4A3A;color:#ffffff;text-decoration:none;font-weight:bold;font-size:18px;padding:15px 28px;border-radius:12px">أوافق<span dir="ltr" lang="en" style="display:block;font-size:15px;font-weight:normal;line-height:1.4">I agree</span></a></p>'
    || '<p style="margin:0;font-size:13px;color:#6B5236;text-align:center">لم تطلبي هذا؟ تجاهلي الرسالة.<br><span dir="ltr" lang="en">Didn''t request this? Ignore this message.</span></p>');
  perform net.http_post(url := 'https://api.resend.com/emails', headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object('from', 'Glow Fitness <glow@almaateeq.com>', 'to', jsonb_build_array(e), 'subject', 'موافقة السمات الحيوية | Biometric consent | Glow Fitness', 'html', b,
      'text', 'أهلًا ' || n || coalesce(E'\nالجوال: ' || p, '') || E'\nالإيميل: ' || e || E'\n\nأوافق على أخذ سماتي الحيوية للدخول للنادي.\n\nللموافقة: ' || u || E'\n\nلم تطلبي هذا؟ تجاهلي الرسالة.'
        || E'\n\nEnglish\nI agree to my biometric data being taken for entry to the gym.\nTo agree, open the link above.\nDidn''t request this? Ignore this message.'));
  return jsonb_build_object('st', 'sent', 'w', w, 'wa', wt);
end $$;
revoke all on function bio_text_en(), bio_send(bigint) from public, anon, authenticated;
commit;
notify pgrst, 'reload schema';
