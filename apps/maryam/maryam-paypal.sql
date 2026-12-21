-- متجر مريم المعاتيق: تسجيل دفع PayPal على الطلب (يُشغَّل مرة واحدة)
-- الزبون يدفع في المتصفح، ثم يُسجَّل رقم العملية هنا. لا يُعلَّم الطلب «مدفوعًا» تلقائيًا:
-- مريم تتحقق من العملية في حساب PayPal ثم تضغط «تم الدفع؟» في لوحتها.
alter table public.orders add column if not exists paypal_id text;
alter table public.orders add column if not exists paypal_usd numeric;

create or replace function public.paypal_mark(p_order bigint, p_capture text, p_usd numeric)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_capture is null or length(p_capture) < 6 or length(p_capture) > 64 then return; end if;
  update public.orders
     set paypal_id = p_capture, paypal_usd = p_usd
   where id = p_order and paypal_id is null and created_at > now() - interval '2 days';
end $$;
grant execute on function public.paypal_mark(bigint, text, numeric) to anon, authenticated;
notify pgrst, 'reload schema';
