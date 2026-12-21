-- متجر مريم: إضافات (تاريخ بداية كود الخصم، وعلامة المنتج)
alter table public.discount_codes add column if not exists starts date;

create or replace function public.discount_for(p_code text, p_subtotal numeric) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare d discount_codes; td date := (now() at time zone 'Asia/Kuwait')::date;
begin
  select * into d from discount_codes where code = upper(trim(coalesce(p_code,'')));
  if not found or not d.active then return null; end if;
  if d.starts is not null and d.starts > td then return null; end if;
  if d.expires is not null and d.expires < td then return null; end if;
  if d.max_uses is not null and d.used >= d.max_uses then return null; end if;
  if p_subtotal < d.min_total then return -d.min_total; end if;
  return round(least(p_subtotal, case when d.kind = 'percent' then p_subtotal * least(d.value,100) / 100 else d.value end), 3);
end $$;
revoke all on function public.discount_for(text, numeric) from public;

create or replace function public.check_discount(p_code text, p_subtotal numeric) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare off numeric := public.discount_for(p_code, coalesce(p_subtotal,0)); st date;
begin
  if off is null then
    select starts into st from discount_codes where code = upper(trim(coalesce(p_code,''))) and active;
    if st is not null and st > (now() at time zone 'Asia/Kuwait')::date then
      return jsonb_build_object('ok', false, 'msg', 'هذا الكود يبدأ العمل به في ' || to_char(st,'YYYY-MM-DD'));
    end if;
    return jsonb_build_object('ok', false, 'msg', 'الكود غير صالح أو انتهت صلاحيته');
  end if;
  if off < 0 then return jsonb_build_object('ok', false, 'msg', 'هذا الكود لطلب مجموعه ' || (-off)::text || ' د.ك فأكثر'); end if;
  return jsonb_build_object('ok', true, 'off', off);
end $$;
revoke all on function public.check_discount(text, numeric) from public;
grant execute on function public.check_discount(text, numeric) to anon, authenticated;

-- علامة المنتج التي تكتبها مريم (طلب مسبق، جاهز للاستلام، أو نص خاص)
alter table public.products add column if not exists badge text;
