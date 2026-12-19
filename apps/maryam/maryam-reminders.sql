-- =====================================================================
-- متجر مريم المعاتيق — تذكير السلة المتروكة بالإيميل بعد يوم، وتفريغها بعد 3 أيام
-- يُشغَّل بعد maryam-accounts.sql، وبعد فتح حساب Resend وتوثيق نطاق almaateeq.com فيه
-- قبل التشغيل: ضع مفتاح Resend مكان RESEND_API_KEY في السطر المعلَّم أدناه (لا يُحفظ في الملفات)
-- =====================================================================
create extension if not exists pg_cron;
create extension if not exists pg_net;

-- مفتاح Resend يُحفظ مشفّرًا في خزنة Supabase (Vault)، لا في الجداول
do $v$ begin
  if not exists (select 1 from vault.secrets where name = 'resend_key') then
    perform vault.create_secret('RESEND_API_KEY', 'resend_key');   -- ← ضع المفتاح هنا مكان RESEND_API_KEY
  end if;
end $v$;

create or replace function public.cart_reminders() returns void
language plpgsql security definer set search_path = public as $$
declare r record; k text;
begin
  -- تفريغ السلات المتروكة أكثر من 3 أيام
  delete from carts where updated_at < now() - interval '3 days';

  select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_key';
  if k is null or k = 'RESEND_API_KEY' then return; end if;

  for r in
    select c.user_id, coalesce(cu.email, u.email) as email, coalesce(split_part(cu.name,' ',1),'') as nm, jsonb_array_length(c.items) as n
    from carts c left join customers cu on cu.user_id = c.user_id left join auth.users u on u.id = c.user_id
    where c.reminded_at is null and jsonb_array_length(c.items) > 0
      and c.updated_at < now() - interval '1 day' and c.updated_at > now() - interval '3 days'
  loop
    if r.email is not null then
      perform net.http_post(
        url := 'https://api.resend.com/emails',
        headers := jsonb_build_object('Authorization','Bearer '||k,'Content-Type','application/json'),
        body := jsonb_build_object(
          'from','متجر مريم المعاتيق <store@almaateeq.com>',
          'to', jsonb_build_array(r.email),
          'subject','في سلّتكِ منتجات تنتظركِ',
          'html', '<div dir="rtl" style="font-family:Tahoma,Arial;font-size:16px;line-height:1.8">'
            ||'<p>أهلًا '||coalesce(nullif(r.nm,''),'بكِ')||'،</p>'
            ||'<p>تركتِ في سلّتكِ '||r.n||' منتجًا في متجر مريم المعاتيق. ستبقى محفوظة يومين آخرين، ثم تُفرَّغ السلة.</p>'
            ||'<p><a href="https://almaateeq.com/maryam" style="background:#111;color:#fff;padding:10px 18px;border-radius:8px;text-decoration:none">أكملي طلبكِ</a></p>'
            ||'<p style="color:#777;font-size:13px">صُنِع بحُبّ الحسين عليه السلام · صُنع في الكويت</p></div>'
        ));
    end if;
    update carts set reminded_at = now() where user_id = r.user_id;
  end loop;
end $$;
revoke all on function public.cart_reminders() from public;

-- يعمل كل ساعة
select cron.unschedule('maryam-cart-reminders') where exists (select 1 from cron.job where jobname = 'maryam-cart-reminders');
select cron.schedule('maryam-cart-reminders', '17 * * * *', 'select public.cart_reminders()');
