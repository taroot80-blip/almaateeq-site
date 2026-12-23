-- Glow Fitness: حساب المشتركة في الموقع والتطبيق (يُشغَّل بعد glow-access.sql، وإعادة تشغيله لا تضر)
-- الدخول برمز من ٦ أرقام يصل إلى الإيميل المسجّل لها في النادي. لا كلمات سر.
-- الرمز وجلسة الدخول يُحفظان بصمةً لا تُقرأ (sha256)، ولا يُقرأ أي جدول هنا من خارج الدوال.
create table if not exists member_accounts (email text primary key, created_at timestamptz not null default now());
create table if not exists member_codes (who text primary key, hash text, exp timestamptz, tries int not null default 0, sent_at timestamptz, day date, n int not null default 0);
create table if not exists member_sessions (hash text primary key, email text not null references member_accounts(email) on delete cascade, seen_at timestamptz not null default now());
create index if not exists member_sessions_email on member_sessions(email);
create index if not exists members_email on members(lower(email));
alter table member_accounts enable row level security;
alter table member_codes enable row level security;
alter table member_sessions enable row level security;
revoke all on member_accounts, member_codes, member_sessions from anon, authenticated;

create or replace function sha(v text) returns text language sql immutable set search_path = '' as $$ select encode(extensions.digest(coalesce(v,''), 'sha256'), 'hex') $$;
revoke all on function sha(text) from public, anon, authenticated;

-- يرسل الرمز إن كان الإيميل مسجّلًا في النادي. والجواب واحد في الحالتين، حتى لا يعرف أحد من المشتركات ومن غيرهن
create or replace function member_code(em text) returns text language plpgsql security definer set search_path = public, extensions as $$
declare e text := lower(trim(em)); c member_codes; k text; code text; b text; today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  if e is null or length(e) > 120 or e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then return 'bad'; end if;
  if e = (select v from gate_settings where gate_settings.k = 'demo_email') then return 'sent'; end if;
  select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'resend_key';
  if coalesce(k,'') = '' then return 'no_key'; end if;
  if (select coalesce(sum(n),0) from member_codes where day = today) >= 60 then return 'busy'; end if;   -- يبقى من حصة البريد اليومية ما يكفي الإيصالات
  if not exists (select 1 from members where lower(email) = e) then return 'sent'; end if;
  delete from member_codes where day < today;
  insert into member_codes(who) values (sha(e)) on conflict do nothing;
  select * into c from member_codes where who = sha(e) for update;
  if c.sent_at > now() - interval '50 seconds' or (c.day = today and c.n >= 6) then return 'sent'; end if;
  code := lpad(((('x' || encode(extensions.gen_random_bytes(6), 'hex'))::bit(48)::bigint) % 1000000)::text, 6, '0');
  update member_codes set hash = sha(e || code), exp = now() + interval '10 minutes', tries = 0, sent_at = now(),
    n = case when day = today then n + 1 else 1 end, day = today where who = sha(e);
  b := '<div dir="rtl" lang="ar" style="background:#F6EFDC;padding:24px 12px;font-family:Tahoma,Arial,sans-serif;color:#2B1A10">'
    || '<table role="presentation" align="center" width="100%" style="max-width:520px;background:#FFFBEF;color:#2B1A10;border-radius:16px" cellpadding="0" cellspacing="0"><tr><td style="padding:26px;text-align:right" align="right">'
    || '<img src="https://www.almaateeq.com/apps/glow/icons/mail-logo.png" width="92" height="92" alt="Glow Fitness" style="display:block">'
    || '<h1 style="font-size:20px;margin:16px 0 4px">رمز الدخول إلى حسابكِ</h1><p style="margin:0 0 16px;font-size:15px;line-height:1.8">اكتبي هذا الرمز في الموقع أو التطبيق:</p>'
    || '<p style="margin:0 0 16px;text-align:center"><span dir="ltr" style="display:inline-block;background:#1F4A3A;color:#ffffff;font-size:30px;font-weight:bold;letter-spacing:8px;padding:14px 26px;border-radius:12px">' || code || '</span></p>'
    || '<p style="margin:0;font-size:13px;color:#6B5236;line-height:1.8">ينتهي الرمز بعد ١٠ دقائق. لا تعطيه لأحد، ولن يطلبه النادي منكِ. وإن لم تطلبيه، فتجاهلي هذه الرسالة.</p></td></tr></table></div>';
  perform net.http_post(url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization', 'Bearer ' || k, 'Content-Type', 'application/json'),
    body := jsonb_build_object('from', 'Glow Fitness <glow@almaateeq.com>', 'to', jsonb_build_array(e),
      'subject', code || ' رمز الدخول إلى Glow Fitness', 'html', b,
      'text', 'رمز الدخول إلى حسابكِ في Glow Fitness: ' || code || E'\nينتهي بعد ١٠ دقائق. لا تعطيه لأحد.'));
  return 'sent';
end $$;

-- الرمز الصحيح يعطي مفتاح جلسة، والخطأ يعطي فراغًا. خمس محاولات لكل رمز
create or replace function member_login(em text, code text) returns text language plpgsql security definer set search_path = public, extensions as $$
declare e text := lower(trim(em)); c member_codes; t text := encode(extensions.gen_random_bytes(32), 'hex'); ok boolean;
begin
  if e = (select v from gate_settings where k = 'demo_email') then
    ok := sha(code) = (select v from gate_settings where k = 'demo_hash');
  else
    select * into c from member_codes where who = sha(e) for update;
    if not found or c.hash is null or c.exp < now() or c.tries >= 5 then return null; end if;
    ok := c.hash = sha(e || code);
    update member_codes set tries = tries + 1, hash = case when ok then null else hash end where who = sha(e);
  end if;
  if ok is not true then return null; end if;
  insert into member_accounts(email) values (e) on conflict do nothing;
  delete from member_sessions where seen_at < now() - interval '180 days';
  insert into member_sessions(hash, email) values (sha(t), e);
  return t;
end $$;

-- ما تراه المشتركة: اشتراكها وإيصالاتها وآخر زياراتها، ولا شيء من بيانات غيرها ولا ملاحظات الإدارة
create or replace function member_me(tk text) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare e text; r jsonb;
begin
  update member_sessions set seen_at = now() where hash = sha(tk) and seen_at > now() - interval '180 days' returning email into e;
  if e is null then return null; end if;
  if e = (select v from gate_settings where k = 'demo_email') then
    return jsonb_build_object('email', e, 'members', jsonb_build_array(jsonb_build_object('id', 1000, 'name', 'حساب تجريبي', 'plan', 'g3',
      'start', current_date - 20, 'end', current_date + 70, 'status', 'active', 'receipts', '[]'::jsonb, 'visits', jsonb_build_array(now() - interval '1 day'))));
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'plan', m.plan, 'start', m.start_date, 'end', m.end_date, 'status', m.status,
      'receipts', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'token', x.token, 'plan', x.plan_name, 'price', x.price, 'start', x.start_date, 'end', x.end_date) order by x.id desc), '[]') from receipts x where x.member_id = m.id and not x.void),
      'visits', (select coalesce(jsonb_agg(v.at order by v.at desc), '[]') from (select at from entries where member_id = m.id and allowed order by at desc limit 10) v)) order by m.id), '[]')
    into r from members m where lower(m.email) = e;
  return jsonb_build_object('email', e, 'members', r);
end $$;

create or replace function member_logout(tk text) returns void language sql security definer set search_path = public, extensions as $$ delete from member_sessions where hash = sha(tk) $$;

-- حذف الحساب: يُحذف الحساب والرموز وكل جلسات الدخول. الاشتراك وإيصالاته من سجلات النادي، فتبقى ولا يُلغى الاشتراك
create or replace function member_delete(tk text) returns boolean language plpgsql security definer set search_path = public, extensions as $$
declare e text;
begin
  select email into e from member_sessions where hash = sha(tk);
  if e is null then return false; end if;
  delete from member_accounts where email = e;
  update member_codes set hash = null, exp = null where who = sha(e);
  return true;
end $$;
revoke all on function member_code(text), member_login(text, text), member_me(text), member_logout(text), member_delete(text) from public;
grant execute on function member_code(text), member_login(text, text), member_me(text), member_logout(text), member_delete(text) to anon, authenticated;
notify pgrst, 'reload schema';
