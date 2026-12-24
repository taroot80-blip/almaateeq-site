-- =====================================================================
-- متجر مريم المعاتيق: الدفع بالبطاقة عبر بوابة ميسر (إعادة تشغيله لا تضر)
-- Supabase ← SQL Editor ← New query ← الصق الملف كله ← Run
--
-- رقم البطاقة ورمز الأمان لا يمرّان بموقعنا ولا بهذه القاعدة: يكتبهما الزبون في نموذج البوابة ويذهبان إليها مباشرة.
-- بعد الدفع تسأل القاعدة ميسر نفسها عن العملية وتطابق المبلغ، ثم تعلّم الطلب «مدفوع».
-- المفتاح السري لا يُكتب هنا. يوضع في Vault باسم moyasar_secret
-- =====================================================================
create extension if not exists pg_net;
create extension if not exists pg_cron;

alter table public.orders add column if not exists card_state text;   -- test: تجربة. paid: مدفوع
alter table public.orders add column if not exists card_id text;      -- رقم العملية في ميسر

create table if not exists public.card_pays (
  id bigint generated always as identity primary key,
  token text not null unique default replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
  order_id bigint not null references public.orders(id) on delete cascade,
  mode text not null check (mode in ('test','live')),
  currency text not null check (currency in ('SAR','KWD')),
  minor bigint not null check (minor > 0),        -- المبلغ بالهللة أو بالفلس
  kwd numeric(10,3) not null,
  status text not null default 'new' check (status in ('new','paid','failed')),
  pay_id text, source text, paid_at timestamptz,
  req_id bigint, asked_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists card_pays_order on public.card_pays(order_id);
alter table public.card_pays enable row level security;
revoke all on public.card_pays from anon, authenticated;
grant select on public.card_pays to authenticated;
drop policy if exists "card pays admin" on public.card_pays;
create policy "card pays admin" on public.card_pays for select to authenticated using (public.is_admin());

-- إعداد البطاقة في store_settings باسم card_pay: المفتاح العام، والعملة، وسعر الدينار بالريال
create or replace function public.card_cfg() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare m jsonb; k text;
begin
  select value into m from store_settings where key = 'card_pay';
  k := trim(coalesce(m->>'key', ''));
  if m is null or not coalesce((m->>'on')::boolean, false) or k !~ '^pk_(test|live)_[A-Za-z0-9]{20,80}$' then return null; end if;
  return jsonb_build_object('key', k, 'mode', case when k like 'pk_live_%' then 'live' else 'test' end,
    'currency', case when m->>'currency' = 'KWD' then 'KWD' else 'SAR' end,
    'rate', case when coalesce(nullif(m->>'rate', '')::numeric, 0) between 5 and 30 then (m->>'rate')::numeric else 12.25 end);
exception when others then return null;
end $$;
revoke all on function public.card_cfg() from public, anon, authenticated;

-- رابط دفع لطلب: لصاحبه (بجواله المكتوب في الطلب)، أو لمريم من لوحتها
create or replace function public.card_new(p_order bigint, p_phone text default null) returns text
language plpgsql security definer set search_path = public as $$
declare c jsonb := card_cfg(); o record; t text; amt bigint; ph text := right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 7);
begin
  if c is null then raise exception 'الدفع بالبطاقة متوقف الآن'; end if;
  select r.*, right(regexp_replace(coalesce(u.phone, ''), '\D', '', 'g'), 7) as cph into o from orders r left join customers u on u.id = r.customer_id where r.id = p_order;
  if not found or not (is_admin() or (length(ph) = 7 and ph = o.cph and o.created_at > now() - interval '14 days')) then raise exception 'لم نجد هذا الطلب'; end if;
  if o.paid_at is not null then raise exception 'هذا الطلب مدفوع'; end if;
  if o.status = 'ملغي' then raise exception 'هذا الطلب ملغي'; end if;
  if coalesce(o.total, 0) <= 0 then raise exception 'لا مبلغ على هذا الطلب'; end if;
  amt := case when c->>'currency' = 'KWD' then round(o.total * 100) * 10 else round(o.total * (c->>'rate')::numeric * 100) end;
  select token into t from card_pays where order_id = p_order and status = 'new' and pay_id is null and mode = c->>'mode' and currency = c->>'currency' and minor = amt and created_at > now() - interval '7 days' order by id desc limit 1;
  if t is null then
    insert into card_pays(order_id, mode, currency, minor, kwd) values (p_order, c->>'mode', c->>'currency', amt, o.total) returning token into t;
  end if;
  return t;
end $$;

create or replace function public.card_info(t text) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('no', p.order_id, 'kwd', p.kwd, 'minor', p.minor, 'currency', p.currency, 'mode', p.mode,
    'status', case when p.status <> 'paid' and o.paid_at is not null then 'done' else p.status end,
    'key', case when p.status <> 'paid' and o.paid_at is null and o.status <> 'ملغي' and card_cfg()->>'mode' = p.mode then card_cfg()->>'key' end)
  from card_pays p join orders o on o.id = p.order_id where p.token = t and length(t) = 64 $$;

-- تُسأل ميسر عن العملية نفسها. الجواب يصل بعد لحظة، فتُستدعى مرتين: wait ثم النتيجة
create or replace function public.card_verify(t text, pid text) returns text
language plpgsql security definer set search_path = public as $$
declare p card_pays; k text; s int; b text; j jsonb; ok boolean;
begin
  if pid !~* '^[0-9a-f-]{36}$' or length(t) <> 64 then return 'bad'; end if;
  select * into p from card_pays where token = t for update;
  if not found then return 'bad'; end if;
  if p.status = 'paid' then return 'paid'; end if;
  begin select trim(decrypted_secret) into k from vault.decrypted_secrets where name = 'moyasar_secret'; exception when others then k := null; end;
  if coalesce(k, '') = '' then return 'nokey'; end if;
  if left(k, 8) <> 'sk_' || p.mode || '_' then return 'mode'; end if;

  if p.req_id is not null and p.pay_id = lower(pid) then
    select status_code, content into s, b from net._http_response where id = p.req_id;
    if not found then
      if p.asked_at > now() - interval '12 seconds' then return 'wait'; end if;
    else
      update card_pays set req_id = null where id = p.id;
      if s = 401 then return 'nokey'; end if;
      if s = 200 then
        begin j := b::jsonb; exception when others then return 'pending'; end;
        if lower(j->>'id') <> lower(pid) or coalesce(j->'metadata'->>'order', '') <> t then return 'bad'; end if;
        if j->>'status' = 'initiated' then return 'pending'; end if;
        -- المبلغ والعملة كما في الطلب تمامًا، وإلا لم يُحسب مدفوعًا
        ok := j->>'status' = 'paid' and j->>'currency' = p.currency and (j->>'amount')::numeric = p.minor;
        if not ok then update card_pays set status = 'failed' where id = p.id; return 'failed'; end if;
        update card_pays set status = 'paid', source = left(lower(j->'source'->>'company'), 20), paid_at = now() where id = p.id;
        if p.mode = 'live' then
          update orders set paid_at = coalesce(paid_at, now()), card_state = 'paid', card_id = lower(pid) where id = p.order_id;   -- وتُرسل الفاتورة بالإيميل كالعادة
        else
          update orders set card_state = 'test', card_id = lower(pid) where id = p.order_id and paid_at is null;
        end if;
        return 'paid';
      end if;
      return 'pending';
    end if;
  end if;
  update card_pays set pay_id = lower(pid), status = 'new', asked_at = now(),
    req_id = net.http_get(url := 'https://api.moyasar.com/v1/payments/' || lower(pid),
      headers := jsonb_build_object('Authorization', 'Basic ' || replace(encode(convert_to(k || ':', 'utf8'), 'base64'), E'\n', '')))
    where id = p.id;
  return 'wait';
end $$;

-- من دفع وأغلق الصفحة قبل الرجوع: تُراجع عمليته كل خمس دقائق
create or replace function public.card_sweep() returns void language plpgsql security definer set search_path = public as $$
declare r record;
begin
  for r in select token, pay_id from card_pays where status = 'new' and pay_id is not null and created_at > now() - interval '2 days' order by id desc limit 50 loop
    perform card_verify(r.token, r.pay_id);
  end loop;
end $$;

revoke all on function public.card_new(bigint, text), public.card_info(text), public.card_verify(text, text), public.card_sweep() from public, anon, authenticated;
grant execute on function public.card_new(bigint, text), public.card_info(text), public.card_verify(text, text) to anon, authenticated;

select cron.unschedule('maryam-card-sweep') where exists (select 1 from cron.job where jobname = 'maryam-card-sweep');
select cron.schedule('maryam-card-sweep', '*/5 * * * *', 'select public.card_sweep()');
notify pgrst, 'reload schema';

-- إن ظهر في النتيجة «جاهز» فقد نجح التشغيل
select case when to_regprocedure('public.card_verify(text,text)') is not null and to_regclass('public.card_pays') is not null
  then 'الدفع بالبطاقة جاهز ✓' else 'لم يكتمل' end as "النتيجة";
