-- Glow Fitness: إقفال اليوم بعد الدفع في المنصة. يُشغَّل آخر الملفات (بعد glow-more.sql وglow-online.sql)، وإعادة تشغيله لا تضر
-- ما دُفع بالبطاقة في المنصة لا يدخل الصندوق ولا جهاز البطاقة، فلا يُحسب في «المفروض أن يكون معكِ»، ويظهر وحده

-- هل هذا الإيصال لاشتراك دُفع في المنصة؟ أول إيصال ساري بعد الدفع، بالباقة والمبلغ نفسيهما
create or replace function rcp_online(r receipts) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from requests q join pay_orders o on o.request_id = q.id and o.status = 'paid'
    where q.member_id = r.member_id and q.package_id = r.plan and q.price = r.price and q.paid_at <= r.created_at
      and not exists (select 1 from receipts e where e.member_id = r.member_id and e.plan = r.plan and e.price = r.price and not e.void and e.created_at >= q.paid_at and e.id < r.id)) $$;

create or replace function day_due(d date) returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((select sum(price) from receipts r where not void and (created_at at time zone 'Asia/Riyadh')::date = d and not rcp_online(r)), 0) + coalesce((select sum(total) from shop_orders where status = 'done' and paid_at is null and (closed_at at time zone 'Asia/Riyadh')::date = d), 0) $$;

create or replace function day_money(d date) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not staff_can('day') then raise exception 'not allowed'; end if;
  if not is_owner() and d not in (ksa_day(), ksa_day() - 1) then return '{"r":"old"}'; end if;
  return (with r as (select z.*, rcp_online(z) o from receipts z where (z.created_at at time zone 'Asia/Riyadh')::date = d),
      s as (select z.*, z.paid_at is not null o from shop_orders z where z.status = 'done' and (z.closed_at at time zone 'Asia/Riyadh')::date = d)
    select jsonb_build_object('today', ksa_day(), 'due', day_due(d),
    'subs', coalesce((select jsonb_agg(x) from (select coalesce(pay, '') pay, count(*) n, sum(price) s from r where not void and not o group by 1 order by 3 desc) x), '[]'),
    'shop', (select jsonb_build_object('n', count(*), 's', coalesce(sum(total), 0)) from s where not o),
    'online', (select jsonb_build_object('n', count(*), 's', coalesce(sum(p), 0)) from (select price p from r where not void and o union all select total from s where o) x),
    'void', (select count(*) from r where void),
    'lines', coalesce((select jsonb_agg(x order by x.at) from (select id, plan_name t, pay, price s, to_char(created_at at time zone 'Asia/Riyadh', 'HH24:MI') at, 'r' k, o on_ from r where not void
      union all select id, null, null, total, to_char(closed_at at time zone 'Asia/Riyadh', 'HH24:MI'), 's', o from s) x), '[]'),
    'close', (select to_jsonb(c) from day_close c where c.day = d))); end $$;

revoke all on function rcp_online(receipts), day_due(date), day_money(date) from public, anon, authenticated;
grant execute on function day_money(date) to authenticated;
notify pgrst, 'reload schema';
