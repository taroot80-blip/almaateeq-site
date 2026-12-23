-- Glow Fitness: إيصالات الاشتراك (تُشغَّل مرة واحدة). إضافة فقط: لا تمس بيانات موجودة.
alter table requests add column if not exists email text check (email is null or (length(email) <= 120 and email ~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$'));
alter table members  add column if not exists email text check (email is null or (length(email) <= 120 and email ~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$'));

-- الجوال أو الإيميل: أحدهما لازم في الطلب، ويُقبل الاثنان
alter table requests alter column phone drop not null;
do $$ begin
  alter table requests add constraint requests_contact check (phone is not null or email is not null);
exception when duplicate_object then null; end $$;

create table if not exists receipts (
  id bigint generated always as identity (start with 1001) primary key,   -- رقم الإيصال
  token text not null unique default encode(extensions.gen_random_bytes(18), 'hex'),  -- الرابط السري
  member_id bigint,
  name text not null,
  plan text not null,
  plan_name text not null,
  price numeric not null check (price >= 0 and price <= 100000),
  pay text,
  start_date date not null,
  end_date date not null check (end_date >= start_date),
  void boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists receipts_member on receipts(member_id);
alter table receipts enable row level security;
revoke all on receipts from anon;
grant select, insert, update on receipts to authenticated;
drop policy if exists "admin receipts" on receipts;
create policy "admin receipts" on receipts for all to authenticated using (is_admin()) with check (is_admin());

-- من معها الرابط السري ترى إيصالها وحده، ولا يظهر فيه جوالها ولا بريدها
create or replace function receipt(t text) returns json language sql stable security definer set search_path = public as $$
  select json_build_object('no', id, 'name', name, 'plan', plan, 'plan_name', plan_name, 'price', price, 'pay', pay,
    'start', start_date, 'end', end_date, 'member', member_id, 'void', void, 'at', created_at)
  from receipts where token = t and length(t) = 36 $$;
revoke all on function receipt(text) from public;
grant execute on function receipt(text) to anon, authenticated;
