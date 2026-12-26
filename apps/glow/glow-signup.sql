-- Glow Fitness: الضيفة تصير مسجلة بتأكيد إيميلها، وصلاحيات الموظفة مغلقة حتى تفتحها المديرة
-- يُشغَّل بعد كل الملفات السابقة، وإعادة تشغيله لا تضر

-- ===== الموظفة: الموقع وحده هو الأصل، وتُفتح لها اللوحة أو البوابة بمفتاحين =====
alter table admins add column if not exists panel boolean not null default false;
alter table admins add column if not exists gate boolean not null default false;

-- صفة من يدخل لوحة الإدارة. الموظفة بلا مفتاح اللوحة لا صفة لها هنا، فتمنعها القاعدة من كل جدول ودالة
create or replace function my_role() returns text language sql stable security definer set search_path = public, extensions as
$$ select role from admins where active and (role = 'owner' or panel) and lower(email) = lower(coalesce(auth.jwt()->>'email','')) $$;

-- ما يعرفه الموقع عمن دخلت: اسمها وما فُتح لها
create or replace function staff_me() returns jsonb language sql stable security definer set search_path = public as
$$ select jsonb_build_object('role', role, 'name', name, 'panel', role = 'owner' or panel, 'gate', role = 'owner' or gate) from admins where active and lower(email) = lower(coalesce(auth.jwt()->>'email','')) $$;

create or replace function staff_perm(usr text, p boolean, g boolean) returns boolean language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  update admins set panel = coalesce(p, panel), gate = coalesce(g, gate) where role = 'staff' and lower(email) = lower(usr) || '@staff.almaateeq.com'; return found; end $$;

create or replace function staff_list() returns jsonb language plpgsql stable security definer set search_path = public, auth as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  return jsonb_build_object('owners', (select count(*) from admins where role = 'owner' and active),
    'staff', coalesce((select jsonb_agg(jsonb_build_object('user', split_part(a.email, '@', 1), 'name', a.name, 'active', a.active, 'panel', a.panel, 'gate', a.gate, 'seen', u.last_sign_in_at) order by a.name) from admins a left join auth.users u on lower(u.email::text) = lower(a.email) where a.role = 'staff'), '[]'),
    'pins', jsonb_build_object('owner', exists(select 1 from gate_settings where k = 'pin_owner'), 'staff', exists(select 1 from gate_settings where k = 'pin_staff'))); end $$;

-- ===== من ضيفة إلى مسجلة =====
create sequence if not exists account_no start 1;
alter table member_accounts add column if not exists no bigint;
alter table member_accounts alter column no set default nextval('account_no');
update member_accounts set no = nextval('account_no') where no is null;
create unique index if not exists member_accounts_no on member_accounts(no);
alter table member_codes add column if not exists fresh boolean not null default false;
create index if not exists requests_email on requests(lower(email));
revoke all on sequence account_no from public, anon, authenticated;

create or replace function member_code(em text) returns text language plpgsql security definer set search_path = public, extensions as $$
declare e text := lower(trim(em)); c member_codes; k text; code text; b text; mem boolean; today date := (now() at time zone 'Asia/Riyadh')::date;
begin
  if e is null or length(e) > 120 or e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then return 'bad'; end if;
  if e = (select v from gate_settings where gate_settings.k = 'demo_email') then return 'sent'; end if;
  select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'resend_key';
  if coalesce(k,'') = '' then return 'no_key'; end if;
  mem := exists (select 1 from members where lower(email) = e) or exists (select 1 from member_accounts where email = e);
  -- من طلبت باقة اليوم بإيميلها تؤكده وتصير مسجلة. ومن لم تطلب لا يصلها شيء، والجواب واحد
  if not mem and not exists (select 1 from requests where lower(email) = e and created_at > now() - interval '1 day') then return 'sent'; end if;
  -- يبقى من حصة البريد اليومية ما يكفي الإيصالات. وللجديدات حصة وحدهن، حتى لا تحجب كثرة الطلبات المشتركات عن حساباتهن
  if (select coalesce(sum(n),0) from member_codes where day = today and fresh = (not mem)) >= (case when mem then 45 else 25 end) then return 'busy'; end if;
  delete from member_codes where day < today;
  insert into member_codes(who) values (sha(e)) on conflict do nothing;
  select * into c from member_codes where who = sha(e) for update;
  if c.sent_at > now() - interval '50 seconds' or (c.day = today and c.n >= 6) then return 'sent'; end if;
  code := lpad(((('x' || encode(extensions.gen_random_bytes(6), 'hex'))::bit(48)::bigint) % 1000000)::text, 6, '0');
  update member_codes set hash = sha(e || code), exp = now() + interval '10 minutes', tries = 0, sent_at = now(), fresh = (not mem),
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

create or replace function member_me(tk text) returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare e text; r jsonb; q jsonb; a member_accounts;
begin
  update member_sessions set seen_at = now() where hash = sha(tk) and seen_at > now() - interval '180 days' returning email into e;
  if e is null then return null; end if;
  if e = (select v from gate_settings where k = 'demo_email') then
    return jsonb_build_object('email', e, 'members', jsonb_build_array(jsonb_build_object('id', 1000, 'name', 'حساب تجريبي', 'plan', 'g3',
      'start', current_date - 20, 'end', current_date + 70, 'status', 'active', 'receipts', '[]'::jsonb, 'visits', jsonb_build_array(now() - interval '1 day'))));
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'plan', m.plan, 'start', m.start_date, 'end', m.end_date, 'status', m.status,
      'use', (select jsonb_build_object('pt', count(*) filter (where u.kind = 'pt'), 'pt_max', max(case when k.sessions is null then null else coalesce(m.sessions_total, k.sessions) end),
          'inbody', count(*) filter (where u.kind = 'inbody'), 'inbody_max', max(k.inbody), 'freeze_n', count(*) filter (where u.kind = 'freeze'), 'freeze_times', max(k.freeze_times),
          'freeze_d', coalesce(sum(u.days) filter (where u.kind = 'freeze'), 0), 'freeze_days', max(k.freeze_days))
        from packages k left join usage_log u on u.member_id = m.id and u.cycle = m.cycle and not u.undone where k.id = m.plan),
      'receipts', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'token', x.token, 'plan', x.plan_name, 'price', x.price, 'start', x.start_date, 'end', x.end_date) order by x.id desc), '[]') from receipts x where x.member_id = m.id and not x.void),
      'visits', (select coalesce(jsonb_agg(v.at order by v.at desc), '[]') from (select at from entries where member_id = m.id and allowed order by at desc limit 10) v)) order by m.id), '[]')
    into r from members m where lower(m.email) = e;
  select * into a from member_accounts where email = e;
  -- طلباتها التي لم تُعتمد بعد. وما اعتُمد يظهر اشتراكًا
  select coalesce(jsonb_agg(jsonb_build_object('plan', x.package_name, 'price', x.price, 'status', x.status, 'at', x.created_at) order by x.id desc), '[]') into q
    from (select * from requests where lower(email) = e and status <> 'approved' and created_at > now() - interval '60 days' order by id desc limit 5) x;
  return jsonb_build_object('email', e, 'members', r, 'no', a.no, 'reqs', q,
    'name', coalesce((select name from members where lower(email) = e order by id limit 1), (select name from requests where lower(email) = e order by id desc limit 1)));
end $$;

revoke all on function staff_me(), staff_perm(text, boolean, boolean) from public, anon, authenticated;
grant execute on function staff_me(), staff_perm(text, boolean, boolean) to authenticated;
notify pgrst, 'reload schema';
