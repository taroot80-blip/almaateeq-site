-- Glow Fitness: الدفع بالبطاقة عبر بوابة ميسر. يُشغَّل بعد glow-roles.sql، وإعادة تشغيله لا تضر
-- لا يمر رقم البطاقة ولا رمز الأمان بموقعنا ولا بهذه القاعدة أبدًا: يكتبهما الدافع في نموذج البوابة، ويذهبان إليها مباشرة
alter table staff_settings drop constraint if exists staff_settings_k_check;
alter table staff_settings add constraint staff_settings_k_check check (k in ('wa_group','pay_key'));

create table if not exists pay_orders (
  id bigint generated always as identity primary key,
  token text not null unique default encode(extensions.gen_random_bytes(18), 'hex'),
  mode text not null check (mode in ('test','live')),
  package_id text not null, package_name text not null, price numeric not null check (price > 0),
  name text not null check (length(name) between 2 and 60),
  phone text check (phone ~ '^05[0-9]{8}$'), email text check (length(email) <= 120), start_date date,
  status text not null default 'new' check (status in ('new','paid','failed')),
  pay_id text unique, source text, paid_at timestamptz,
  created_at timestamptz not null default now(),
  check (phone is not null or email is not null)
);
alter table pay_orders enable row level security;
revoke all on pay_orders from anon, authenticated;
grant select on pay_orders to authenticated;
drop policy if exists "owner pay orders" on pay_orders;
create policy "owner pay orders" on pay_orders for select to authenticated using (is_owner());

-- علامة «مدفوع» في الطلب لا تأتي إلا من هنا، ولا تستطيع زائرة أن تكتبها
alter table requests add column if not exists paid_at timestamptz;
alter table requests add column if not exists paid_mode text;
drop policy if exists "anyone can request" on requests;
create policy "anyone can request" on requests for insert to anon, authenticated with check (status = 'new' and member_id is null and paid_at is null and paid_mode is null);

-- off: لا مفتاح. test: تجربة، ولا يراها إلا المديرة. live: يظهر الدفع للجميع
create or replace function pay_mode() returns text language sql stable security definer set search_path = public as
$$ select coalesce((select case when v like 'pk_live_%' then 'live' when v like 'pk_test_%' then 'test' end from staff_settings where k = 'pay_key'), 'off') $$;
create or replace function pay_key_set(v text) returns text language plpgsql security definer set search_path = public as $$
declare x text := trim(coalesce(v, ''));
begin
  if not is_owner() then raise exception 'not allowed'; end if;
  if x = '' then delete from staff_settings where k = 'pay_key'; return 'off'; end if;
  if x !~ '^pk_(test|live)_[A-Za-z0-9]{20,80}$' then raise exception 'bad key'; end if;
  insert into staff_settings(k, v) values ('pay_key', x) on conflict (k) do update set v = excluded.v, updated_at = now();
  return pay_mode(); end $$;

create or replace function pay_new(pkg text, nm text, ph text, em text, sd date default null) returns text language plpgsql security definer set search_path = public as $$
declare k packages; m text := pay_mode(); t text;
begin
  if m = 'off' or (m = 'test' and not is_owner()) then raise exception 'pay off'; end if;
  if (select count(*) from pay_orders where created_at > now() - interval '1 hour') > 200 then raise exception 'busy'; end if;
  select * into k from packages where id = pkg; if not found then raise exception 'no package'; end if;
  insert into pay_orders(mode, package_id, package_name, price, name, phone, email, start_date) values (m, k.id, k.name, k.price, trim(nm), nullif(ph, ''), nullif(lower(em), ''), sd) returning token into t;
  return t; end $$;
-- من معها الرابط السري ترى طلبها وحده
create or replace function pay_info(t text) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('no', id, 'plan', package_name, 'price', price, 'name', name, 'status', status, 'mode', mode, 'paid', paid_at,
    'key', case when status <> 'paid' and pay_mode() = mode then (select v from staff_settings where k = 'pay_key') end) from pay_orders where token = t and length(t) = 36 $$;

-- يستدعيها الخادم وحده، بعد أن يسأل البوابة عن العملية نفسها ويطابق المبلغ
create or replace function pay_finish(t text, pid text, ok boolean, src text) returns text language plpgsql security definer set search_path = public as $$
declare o pay_orders;
begin
  select * into o from pay_orders where token = t for update; if not found then return 'none'; end if;
  if o.status = 'paid' then return 'paid'; end if;
  if not ok then update pay_orders set status = 'failed' where id = o.id; return 'failed'; end if;
  update pay_orders set status = 'paid', pay_id = pid, source = left(src, 20), paid_at = now() where id = o.id;
  insert into requests(package_id, package_name, price, name, phone, email, start_date, pay, note, paid_at, paid_mode)
    values (o.package_id, o.package_name, o.price, o.name, o.phone, o.email, o.start_date, case when src = 'mada' then 'مدى' else 'بطاقة ائتمان' end,
      case when o.mode = 'test' then 'تجربة دفع، وليست اشتراكًا' end, now(), o.mode);
  return 'paid'; end $$;
create or replace function pay_check(t text) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('price', price, 'mode', mode, 'status', status) from pay_orders where token = t $$;
revoke all on function pay_mode(), pay_key_set(text), pay_new(text, text, text, text, date), pay_info(text), pay_finish(text, text, boolean, text), pay_check(text) from public, anon, authenticated;
grant execute on function pay_mode(), pay_new(text, text, text, text, date), pay_info(text) to anon, authenticated;
grant execute on function pay_key_set(text) to authenticated;
do $$ begin if exists (select 1 from pg_roles where rolname = 'service_role') then
  grant usage on schema public to service_role; grant execute on function pay_finish(text, text, boolean, text), pay_check(text) to service_role; end if; end $$;
notify pgrst, 'reload schema';
