-- Glow Fitness: إقرار السمات الحيوية في أول التسجيل، برابط في الإيميل بلا رمز. يُشغَّل بعد glow-store.sql، وإعادة تشغيله لا تضر
-- الموافقة تثبت شيئين معًا: أنها قرأت الإقرار، وأن الإيميل لها. فتصير مسجلة، وتظهر العلامة في صفحتها المفتوحة وحدها
create table if not exists early_consents (
  id bigint generated always as identity primary key,
  token text not null unique default encode(extensions.gen_random_bytes(18), 'hex'),   -- في الإيميل وحده
  watch text not null unique,                                                          -- بصمة سر الصفحة التي طلبت
  email text not null, name text not null, body text not null, fresh boolean not null,
  created_at timestamptz not null default now(), agreed_at timestamptz, used_at timestamptz);
create index if not exists early_consents_email on early_consents(email);
alter table early_consents add column if not exists phone text, add column if not exists wa_token text unique, add column if not exists via text, add column if not exists welcomed_at timestamptz;
alter table early_consents enable row level security; revoke all on early_consents from anon, authenticated;

-- شكل الرسالة الواحد: الشعار، ثم الترحيب باسمها كما كتبته
create or replace function glow_card(title text, inner_html text) returns text language sql immutable set search_path = public as $$
  select '<div dir="rtl" lang="ar" style="background:#F6EFDC;padding:24px 12px;font-family:Tahoma,Arial,sans-serif;color:#2B1A10">'
    || '<table role="presentation" align="center" width="100%" style="max-width:520px;background:#FFFBEF;color:#2B1A10;border-radius:16px" cellpadding="0" cellspacing="0"><tr><td style="padding:26px;text-align:right" align="right">'
    || '<img src="https://www.almaateeq.com/apps/glow/icons/mail-logo.png" width="92" height="92" alt="Glow Fitness" style="display:block;margin:0 auto">'
    || '<h1 style="font-size:22px;margin:16px 0 6px;text-align:center">' || h(title) || '</h1>' || inner_html || '</td></tr></table></div>' $$;

drop function if exists agree_start(text, text);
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

-- الصفحة تسأل بسرها. الدخول مرة واحدة، خلال ساعة، ولإيميل جديد فقط: من لها حساب أو اشتراك تدخل بالرمز كالعادة، حتى لا يفتح أحد حسابها بطلب باسمها
create or replace function agree_watch(w text) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare c early_consents; t text; begin
  if w !~ '^[0-9a-f]{48}$' then return null; end if;
  select * into c from early_consents where watch = sha(w) for update; if not found then return null; end if;
  if c.agreed_at is null then return '{"agreed":false}'; end if;
  -- رابط الواتساب يخرج من الصفحة نفسها، فهو موافقة صحيحة ولا يثبت أن الإيميل لها. فلا دخول به، ويُطلب الرمز بعد إرسال الطلب
  if c.via = 'mail' and c.fresh and c.used_at is null and c.created_at > now() - interval '1 hour' and not exists (select 1 from members where lower(email) = c.email) and not exists (select 1 from member_accounts where email = c.email) then
    t := encode(extensions.gen_random_bytes(32), 'hex'); insert into member_accounts(email) values (c.email) on conflict do nothing;
    insert into member_sessions(hash, email) values (sha(t), c.email); update early_consents set used_at = now() where id = c.id; end if;
  return jsonb_build_object('agreed', true, 'tk', t); end $$;

create or replace function consent(t text) returns jsonb language sql stable security definer set search_path = public as $$
  select x from (select jsonb_build_object('name', name, 'member', member_id, 'body', body, 'agreed', agreed_at) x from consents where token = t and length(t) = 36
    union all select jsonb_build_object('name', name, 'member', null, 'body', body, 'agreed', agreed_at) from early_consents where (token = t or wa_token = t) and length(t) = 36) q limit 1 $$;
create or replace function consent_agree(t text) returns jsonb language plpgsql security definer set search_path = public as $$
begin update consents set agreed_at = now() where token = t and length(t) = 36 and agreed_at is null;
  update early_consents set via = case when token = t then 'mail' else 'wa' end, agreed_at = now() where (token = t or wa_token = t) and length(t) = 36 and agreed_at is null; return consent(t); end $$;

-- حين تُعتمد مشتركةً ينتقل إقرارها إلى سجلها، فلا يُطلب منها مرة أخرى عند جهاز الباب
create or replace function early_to_member() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.email is not null and not exists (select 1 from consents where member_id = new.id and agreed_at is not null) then
    insert into consents(member_id, name, body, sent_at, mail_to, mail_at, agreed_at) select new.id, new.name, body, created_at, email, created_at, agreed_at from early_consents where email = lower(new.email) and agreed_at is not null order by id desc limit 1; end if;
  return new; end $$;
drop trigger if exists early_to_member on members;
create trigger early_to_member after insert or update of email on members for each row execute function early_to_member();

-- أكملت التسجيل: رسالة الترحيب، ومعها نص الإقرار الذي وافقت عليه. مرة واحدة، ولا تعطّل حفظ الطلب إن تعذّر البريد
create or replace function early_welcome() returns trigger language plpgsql security definer set search_path = public, extensions as $$
declare c early_consents; k text; b text; no_ bigint; dt text;
begin
  if new.email is null then return new; end if;
  select * into c from early_consents where email = lower(new.email) and agreed_at > now() - interval '2 days' and not exists (select 1 from early_consents x where x.email = lower(new.email) and x.welcomed_at is not null) order by id desc limit 1 for update;
  if not found then return new; end if;
  select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'resend_key'; if coalesce(k, '') = '' then return new; end if;
  select a.no into no_ from member_accounts a where a.email = c.email; dt := to_char(c.agreed_at at time zone 'Asia/Riyadh', 'YYYY-MM-DD HH24:MI');
  b := glow_card('حيّاكِ الله يا ' || c.name, '<p style="margin:0 0 12px;font-size:16px;line-height:1.9;text-align:center">أهلًا بكِ في نادي Glow Fitness. اكتمل تسجيلكِ، ووصل طلب اشتراككِ إلى الإدارة.</p>'
    || '<p style="margin:0;font-size:15px;line-height:2;color:#6B5236;text-align:center">' || coalesce('رقم التسجيل: <b>' || no_ || '</b><br>', '') || 'الباقة: <b>' || h(new.package_name) || '</b><br>' || coalesce('الجوال: <span dir="ltr">' || h(coalesce(new.phone, c.phone)) || '</span><br>', '') || 'الإيميل: <span dir="ltr">' || h(c.email) || '</span></p>'
    || '<p style="margin:18px 0 8px;font-size:16px;font-weight:bold">وافقتِ على أخذ السمات الحيوية لاستعمال النادي، وهذا نص إقراركِ:</p>'
    || '<p style="margin:0;padding:16px;background:#F6EFDC;border:1px solid #D9C48F;border-radius:12px;font-size:17px;line-height:2;font-weight:bold">' || h(c.body) || '</p>'
    || '<p style="margin:8px 0 0;font-size:13px;color:#6B5236">وقت الموافقة: <span dir="ltr">' || dt || '</span></p>'
    || '<p style="margin:20px 0 0"><a href="https://www.almaateeq.com/glow" style="display:block;text-align:center;background:#1F4A3A;color:#ffffff;text-decoration:none;font-weight:bold;font-size:17px;padding:14px 28px;border-radius:12px">فتح حسابي</a></p>');
  perform net.http_post(url := 'https://api.resend.com/emails', headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object('from', 'Glow Fitness <glow@almaateeq.com>', 'to', jsonb_build_array(c.email), 'subject', 'حيّاكِ الله في Glow Fitness', 'html', b,
      'text', 'حيّاكِ الله يا ' || c.name || E'\nأهلًا بكِ في نادي Glow Fitness. اكتمل تسجيلكِ، ووصل طلب اشتراككِ إلى الإدارة.' || coalesce(E'\nرقم التسجيل: ' || no_, '') || E'\nالباقة: ' || new.package_name || E'\n\nوافقتِ على أخذ السمات الحيوية لاستعمال النادي، وهذا نص إقراركِ:\n' || c.body || E'\nوقت الموافقة: ' || dt));
  update early_consents set welcomed_at = now() where id = c.id; return new;
exception when others then return new; end $$;
drop trigger if exists early_welcome on requests;
create trigger early_welcome after insert on requests for each row execute function early_welcome();

revoke all on function glow_card(text, text), early_welcome() from public, anon, authenticated;
revoke all on function agree_start(text, text, text), agree_watch(text), early_to_member(), consent(text), consent_agree(text) from public, anon, authenticated;
grant execute on function agree_start(text, text, text), agree_watch(text), consent(text), consent_agree(text) to anon, authenticated;
notify pgrst, 'reload schema';
