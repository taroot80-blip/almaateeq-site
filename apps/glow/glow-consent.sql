-- Glow Fitness: إقرار السمات الحيوية (الوجه وبصمة الإصبع). يُشغَّل بعد glow-plans.sql، وإعادة تشغيله لا تضر
-- يصل الإقرار إلى المشتركة برابط سري، وتضغط «أوافق»، فيُحفظ النص الذي وافقت عليه ووقت موافقتها. لا تُحفظ هنا صورة وجه ولا بصمة
create table if not exists consents (
  id bigint generated always as identity primary key,
  token text not null unique default encode(extensions.gen_random_bytes(18), 'hex'),
  member_id bigint not null,               -- رقم المشتركة، أو رقم الموظفة أو المدربة (فوق 900000)
  name text not null,
  body text not null,                      -- النص كما عُرض عليها
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  mail_to text, mail_at timestamptz, mail_req bigint,
  agreed_at timestamptz
);
create index if not exists consents_member on consents(member_id);
alter table consents enable row level security;
revoke all on consents from anon, authenticated;
grant select on consents to authenticated;
drop policy if exists "admin consents" on consents;
create policy "admin consents" on consents for select to authenticated using (is_admin());

-- نص الإقرار في مكان واحد. إن تغيّر، بقي لكل مشتركة النص الذي وافقت عليه
create or replace function bio_text() returns text language sql immutable set search_path = '' as $$
  select 'لقد وافقتُ على أخذ السمات الحيوية، وهي بيانات خصوصية لا يمكن تسليمها لأي أحد إلا للجهات المختصة وبصفة قانونية، ويُمنع منعًا باتًا طلب الأفراد لهذه البيانات.'::text $$;

create or replace function bio_person(mid bigint) returns table (id bigint, name text, phone text, email text) language plpgsql stable set search_path = public as $$
begin
  if mid <= 900000 then return query select x.id, x.name, x.phone, x.email from members x where x.id = mid;
  elsif to_regclass('public.team') is not null then return query select x.id, x.name, x.phone, x.email from team x where x.id = mid; end if;
end $$;
-- حُذفت المشتركة أو الموظفة: يُحذف إقرارها معها
create or replace function bio_forget() returns trigger language plpgsql security definer set search_path = public as $$ begin delete from consents where member_id = old.id; return old; end $$;
drop trigger if exists bio_forget on members;
create trigger bio_forget after delete on members for each row execute function bio_forget();

-- الحال الآن: هل أُرسل؟ هل وافقت؟ هل قبلت خدمة البريد الرسالة؟
create or replace function bio_state(mid bigint) returns jsonb language plpgsql stable security definer set search_path = public, extensions as $$
declare c consents; m record; ml text := ''; s int; e text;
begin
  select * into m from bio_person(mid);
  if not found then return jsonb_build_object('gone', true); end if;
  select * into c from consents where member_id = mid order by (agreed_at is not null) desc, id desc limit 1;
  if c.mail_req is not null then
    select status_code, error_msg into s, e from net._http_response where id = c.mail_req;
    ml := case when not found then 'wait' when s between 200 and 299 then 'ok' else 'error:' || coalesce(s::text, 'net') end;
  end if;
  return jsonb_build_object('id', m.id, 'name', m.name, 'phone', m.phone, 'email', m.email, 'token', c.token, 'body', coalesce(c.body, bio_text()),
    'sent', c.sent_at, 'mail_to', c.mail_to, 'mail', ml, 'agreed', c.agreed_at);
end $$;

-- يجهّز الرابط، ويرسل الإيميل إن كان لها إيميل. الواتساب يُفتح من جهاز الموظفة
-- الترجمة الإنجليزية المختصرة لنص الإقرار، بنصها في صفحة الإقرار consent.html. والأصل هو العربي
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
revoke all on function bio_text(), bio_text_en(), bio_person(bigint), bio_forget(), bio_state(bigint), bio_send(bigint) from public, anon, authenticated;

-- من لوحة الإدارة
create or replace function consent_admin(mid bigint, send boolean default false) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin if not is_admin() then raise exception 'not allowed'; end if; if send then return bio_send(mid); end if; return bio_state(mid); end $$;
-- من برنامج البوابة
create or replace function gate_consent(token text, mid bigint, send boolean default false) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
begin if not gate_ok(token) then raise exception 'bad gate token'; end if; if send then return bio_send(mid); end if; return bio_state(mid); end $$;

-- من معها الرابط السري ترى إقرارها وحده، ولا يظهر فيه جوالها ولا بريدها
create or replace function consent(t text) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('name', name, 'member', member_id, 'body', body, 'agreed', agreed_at) from consents where token = t and length(t) = 36 $$;
create or replace function consent_agree(t text) returns jsonb language plpgsql security definer set search_path = public as $$
begin update consents set agreed_at = now() where token = t and length(t) = 36 and agreed_at is null; return consent(t); end $$;
revoke all on function consent_admin(bigint, boolean), gate_consent(text, bigint, boolean), consent(text), consent_agree(text) from public, anon, authenticated;
grant execute on function consent_admin(bigint, boolean) to authenticated;
grant execute on function gate_consent(text, bigint, boolean), consent(text), consent_agree(text) to anon, authenticated;
notify pgrst, 'reload schema';
