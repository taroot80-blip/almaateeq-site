-- Glow Fitness: إقرار السمات الحيوية في أول التسجيل، برابط في الإيميل بلا رمز. يُشغَّل بعد glow-store.sql، وإعادة تشغيله لا تضر
-- الموافقة تثبت شيئين معًا: أنها قرأت الإقرار، وأن الإيميل لها. فتصير مسجلة، وتظهر العلامة في صفحتها المفتوحة وحدها
create table if not exists early_consents (
  id bigint generated always as identity primary key,
  token text not null unique default encode(extensions.gen_random_bytes(18), 'hex'),   -- في الإيميل وحده
  watch text not null unique,                                                          -- بصمة سر الصفحة التي طلبت
  email text not null, name text not null, body text not null, fresh boolean not null,
  created_at timestamptz not null default now(), agreed_at timestamptz, used_at timestamptz);
create index if not exists early_consents_email on early_consents(email);
alter table early_consents enable row level security; revoke all on early_consents from anon, authenticated;

create or replace function agree_start(nm text, em text) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare e text := lower(trim(em)); n text := trim(regexp_replace(coalesce(nm, ''), '\s+', ' ', 'g')); k text; w text := encode(extensions.gen_random_bytes(24), 'hex'); c early_consents; b text; u text; today timestamptz := date_trunc('day', now() at time zone 'Asia/Riyadh') at time zone 'Asia/Riyadh'; fr boolean;
begin
  if e is null or length(e) > 120 or e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(n) not between 2 and 60 then return '{"st":"bad"}'; end if;
  select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'resend_key'; if coalesce(k, '') = '' then return '{"st":"no_key"}'; end if;
  perform pg_advisory_xact_lock(7312);
  delete from early_consents where agreed_at is null and created_at < now() - interval '7 days';
  if exists (select 1 from early_consents where email = e and created_at > now() - interval '40 seconds') then return '{"st":"wait"}'; end if;
  if (select count(*) from early_consents where email = e and created_at > today) >= 5 then return '{"st":"many"}'; end if;
  -- حصة البريد اليومية مشتركة بين الإقرارات ورموز الجديدات، ليبقى ما يكفي الإيصالات وحسابات المشتركات
  if (select count(*) from early_consents where created_at > today) + (select coalesce(sum(m.n), 0) from member_codes m where m.fresh and m.day = (now() at time zone 'Asia/Riyadh')::date) >= 30 then return '{"st":"busy"}'; end if;
  fr := not exists (select 1 from members where lower(email) = e) and not exists (select 1 from member_accounts where email = e) and not exists (select 1 from admins where lower(email) = e);
  insert into early_consents(watch, email, name, body, fresh) values (sha(w), e, n, bio_text(), fr) returning * into c;
  u := 'https://www.almaateeq.com/glow/c#' || c.token;
  b := '<div dir="rtl" lang="ar" style="background:#F6EFDC;padding:24px 12px;font-family:Tahoma,Arial,sans-serif;color:#2B1A10">'
    || '<table role="presentation" align="center" width="100%" style="max-width:520px;background:#FFFBEF;color:#2B1A10;border-radius:16px" cellpadding="0" cellspacing="0"><tr><td style="padding:26px;text-align:right" align="right">'
    || '<img src="https://www.almaateeq.com/apps/glow/icons/mail-logo.png" width="92" height="92" alt="Glow Fitness" style="display:block">'
    || '<h1 style="font-size:20px;margin:16px 0 4px">إقرار السمات الحيوية</h1><p style="margin:0 0 14px;font-size:15px;line-height:1.8">أهلًا ' || h(n) || '، بقيت موافقتكِ لتكملي التسجيل في نادي Glow Fitness. اقرئي هذا الإقرار:</p>'
    || '<p style="margin:0;padding:16px;background:#F6EFDC;border:1px solid #D9C48F;border-radius:12px;font-size:17px;line-height:2;font-weight:bold">' || h(c.body) || '</p>'
    || '<p style="margin:22px 0;text-align:center"><a href="' || u || '" style="display:inline-block;background:#1F4A3A;color:#ffffff;text-decoration:none;font-weight:bold;padding:13px 28px;border-radius:12px">فتح الإقرار والموافقة</a></p>'
    || '<p style="margin:0;font-size:13px;color:#6B5236;line-height:1.8">بعد الموافقة ارجعي إلى صفحة النادي، وتظهر العلامة وحدها. وإن لم تطلبي التسجيل، فلا توافقي وتجاهلي هذه الرسالة.</p></td></tr></table></div>';
  perform net.http_post(url := 'https://api.resend.com/emails', headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object('from', 'Glow Fitness <glow@almaateeq.com>', 'to', jsonb_build_array(e), 'subject', 'إقرار السمات الحيوية | Glow Fitness', 'html', b,
      'text', 'أهلًا ' || n || E'،\nإقرار السمات الحيوية في نادي Glow Fitness:\n\n' || c.body || E'\n\nافتحي الإقرار ووافقي: ' || u || E'\n\nإن لم تطلبي التسجيل فتجاهلي هذه الرسالة.'));
  return jsonb_build_object('st', 'sent', 'w', w);
end $$;

-- الصفحة تسأل بسرها. الدخول مرة واحدة، خلال ساعة، ولإيميل جديد فقط: من لها حساب أو اشتراك تدخل بالرمز كالعادة، حتى لا يفتح أحد حسابها بطلب باسمها
create or replace function agree_watch(w text) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare c early_consents; t text; begin
  if w !~ '^[0-9a-f]{48}$' then return null; end if;
  select * into c from early_consents where watch = sha(w) for update; if not found then return null; end if;
  if c.agreed_at is null then return '{"agreed":false}'; end if;
  if c.fresh and c.used_at is null and c.created_at > now() - interval '1 hour' and not exists (select 1 from members where lower(email) = c.email) and not exists (select 1 from member_accounts where email = c.email) then
    t := encode(extensions.gen_random_bytes(32), 'hex'); insert into member_accounts(email) values (c.email) on conflict do nothing;
    insert into member_sessions(hash, email) values (sha(t), c.email); update early_consents set used_at = now() where id = c.id; end if;
  return jsonb_build_object('agreed', true, 'tk', t); end $$;

create or replace function consent(t text) returns jsonb language sql stable security definer set search_path = public as $$
  select x from (select jsonb_build_object('name', name, 'member', member_id, 'body', body, 'agreed', agreed_at) x from consents where token = t and length(t) = 36
    union all select jsonb_build_object('name', name, 'member', null, 'body', body, 'agreed', agreed_at) from early_consents where token = t and length(t) = 36) q limit 1 $$;
create or replace function consent_agree(t text) returns jsonb language plpgsql security definer set search_path = public as $$
begin update consents set agreed_at = now() where token = t and length(t) = 36 and agreed_at is null;
  update early_consents set agreed_at = now() where token = t and length(t) = 36 and agreed_at is null; return consent(t); end $$;

-- حين تُعتمد مشتركةً ينتقل إقرارها إلى سجلها، فلا يُطلب منها مرة أخرى عند جهاز الباب
create or replace function early_to_member() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.email is not null and not exists (select 1 from consents where member_id = new.id and agreed_at is not null) then
    insert into consents(member_id, name, body, sent_at, mail_to, mail_at, agreed_at) select new.id, new.name, body, created_at, email, created_at, agreed_at from early_consents where email = lower(new.email) and agreed_at is not null order by id desc limit 1; end if;
  return new; end $$;
drop trigger if exists early_to_member on members;
create trigger early_to_member after insert or update of email on members for each row execute function early_to_member();

revoke all on function agree_start(text, text), agree_watch(text), early_to_member(), consent(text), consent_agree(text) from public, anon, authenticated;
grant execute on function agree_start(text, text), agree_watch(text), consent(text), consent_agree(text) to anon, authenticated;
notify pgrst, 'reload schema';
