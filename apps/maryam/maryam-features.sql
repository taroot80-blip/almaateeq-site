-- متجر مريم: الفاتورة بالإيميل بعد الدفع، و«اقترح منتجًا» و«بلّغ عن مشكلة»
-- شغّله مرة واحدة في محرّر SQL في Supabase (لا يضر تكراره)

-- 1) الاقتراحات والبلاغات
create table if not exists public.feedback (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('suggest','report')),   -- اقتراح منتج أو بلاغ عن مشكلة
  name text,
  contact text,
  body text not null check (length(body) between 2 and 2000),
  images jsonb not null default '[]',
  page text,
  device text,
  user_id uuid references auth.users(id) on delete set null,
  status text not null default 'جديد',                        -- جديد / تمت المراجعة
  created_at timestamptz not null default now()
);
alter table public.feedback enable row level security;
drop policy if exists "feedback insert" on public.feedback;
create policy "feedback insert" on public.feedback for insert to anon, authenticated
  with check (jsonb_array_length(images) <= 4 and (user_id is null or user_id = auth.uid()));
drop policy if exists "feedback admin" on public.feedback;
create policy "feedback admin" on public.feedback for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- مكان صور الاقتراحات والبلاغات: يرفع إليه الزوار صورًا فقط (حتى 5 ميغا)، ويراها الجميع
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('maryam-feedback', 'maryam-feedback', true, 5242880, array['image/jpeg','image/png','image/webp','image/heic','image/gif'])
on conflict (id) do update set public = true, file_size_limit = 5242880, allowed_mime_types = excluded.allowed_mime_types;
drop policy if exists "feedback upload" on storage.objects;
create policy "feedback upload" on storage.objects for insert to anon, authenticated with check (bucket_id = 'maryam-feedback');
drop policy if exists "feedback read" on storage.objects;
create policy "feedback read" on storage.objects for select using (bucket_id = 'maryam-feedback');
drop policy if exists "feedback admin delete" on storage.objects;
create policy "feedback admin delete" on storage.objects for delete to authenticated using (bucket_id = 'maryam-feedback' and public.is_admin());

-- إيميل إلى مريم عند كل اقتراح أو بلاغ (يعمل بعد إضافة مفتاح Resend، ولا يعطل الحفظ أبدًا)
create or replace function public.feedback_mail() returns trigger
language plpgsql security definer set search_path = public as $$
declare k text; owner text; imgs text;
begin
  begin select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_key'; exception when others then k := null; end;
  if k is null or k = 'RESEND_API_KEY' then return new; end if;
  select coalesce(nullif(value #>> '{}',''),'maryamamaateeq@gmail.com') into owner from store_settings where key = 'site_email';
  owner := coalesce(owner, 'maryamamaateeq@gmail.com');
  select string_agg('<p><img src="'||(i #>> '{}')||'" style="max-width:100%;border-radius:10px"></p>','') into imgs from jsonb_array_elements(new.images) i;
  perform net.http_post(url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization','Bearer '||k,'Content-Type','application/json'),
    body := jsonb_build_object('from','متجر مريم المعاتيق <store@almaateeq.com>','to',jsonb_build_array(owner),
      'subject', case when new.kind = 'suggest' then 'اقتراح منتج جديد' else 'بلاغ عن مشكلة في المتجر' end,
      'html','<div dir="rtl" style="font-family:Tahoma,Arial;font-size:16px;line-height:1.8"><p><b>'||case when new.kind='suggest' then 'اقتراح منتج' else 'بلاغ عن مشكلة' end||'</b>'||coalesce(' من '||nullif(new.name,''),'')||coalesce(' · '||nullif(new.contact,''),'')||'</p><p>'||replace(new.body, chr(10), '<br>')||'</p>'||coalesce(imgs,'')||'<p><a href="https://www.almaateeq.com/apps/maryam/admin.html">افتح اللوحة</a></p></div>'));
  return new;
exception when others then return new;
end $$;
drop trigger if exists feedback_mail_trg on public.feedback;
create trigger feedback_mail_trg after insert on public.feedback for each row execute function public.feedback_mail();

-- 2) الفاتورة إلى إيميل الزبون حين تضغط مريم «تم الدفع؟»
alter table public.orders add column if not exists paid_at timestamptz;

create or replace function public.order_paid_mail() returns trigger
language plpgsql security definer set search_path = public as $$
declare k text; em text; nm text; rows text; sub numeric; fee numeric; dis numeric;
begin
  if not (old.paid_at is null and new.paid_at is not null) then return new; end if;
  begin select decrypted_secret into k from vault.decrypted_secrets where name = 'resend_key'; exception when others then k := null; end;
  if k is null or k = 'RESEND_API_KEY' then return new; end if;
  select email, coalesce(split_part(name,' ',1),'') into em, nm from customers where id = new.customer_id;
  if em is null or em = '' then return new; end if;
  select string_agg('<tr><td style="padding:8px;border-bottom:1px solid #eee">'||(i->>'name')||coalesce('<br><small style="color:#888">'||nullif(i->>'option','')||'</small>','')||'</td>'
      ||'<td style="padding:8px;border-bottom:1px solid #eee;text-align:center">'||coalesce(i->>'qty','1')||'</td>'
      ||'<td style="padding:8px;border-bottom:1px solid #eee;text-align:left;white-space:nowrap">'||to_char(coalesce((i->>'unit')::numeric,0)*coalesce((i->>'qty')::numeric,1),'FM999990.000')||' د.ك</td></tr>','')
    into rows from jsonb_array_elements(new.items) i;
  sub := coalesce(new.subtotal, new.total); fee := coalesce(new.delivery_fee,0); dis := coalesce(new.discount,0);
  perform net.http_post(url := 'https://api.resend.com/emails',
    headers := jsonb_build_object('Authorization','Bearer '||k,'Content-Type','application/json'),
    body := jsonb_build_object('from','متجر مريم المعاتيق <store@almaateeq.com>','to',jsonb_build_array(em),
      'subject','فاتورة طلبك رقم '||new.id||' · تم الدفع ✓',
      'html','<div dir="rtl" style="font-family:Tahoma,Arial;font-size:15px;line-height:1.8;max-width:560px;margin:auto">'
        ||'<h2 style="color:#a8781c;margin:0">متجر مريم المعاتيق</h2><p style="color:#888;margin:0 0 14px">فاتورة · طلب رقم <b>'||new.id||'</b> · '||to_char(new.created_at at time zone 'Asia/Kuwait','YYYY-MM-DD')||'</p>'
        ||'<p>أهلًا '||coalesce(nullif(nm,''),'بك')||'، وصلنا دفعك، شكرًا لك. هذه فاتورة طلبك:</p>'
        ||'<table style="width:100%;border-collapse:collapse"><tr style="background:#f6efe0"><th style="padding:8px;text-align:right">المنتج</th><th style="padding:8px">الكمية</th><th style="padding:8px;text-align:left">السعر</th></tr>'||coalesce(rows,'')||'</table>'
        ||'<table style="width:100%;margin-top:10px"><tr><td>المنتجات</td><td style="text-align:left">'||to_char(sub,'FM999990.000')||' د.ك</td></tr>'
        ||case when dis > 0 then '<tr><td>الخصم'||coalesce(' ('||new.discount_code||')','')||'</td><td style="text-align:left">− '||to_char(dis,'FM999990.000')||' د.ك</td></tr>' else '' end
        ||'<tr><td>'||coalesce(new.ship_method,'التوصيل')||'</td><td style="text-align:left">'||case when fee > 0 then to_char(fee,'FM999990.000')||' د.ك' else 'مجانًا' end||'</td></tr>'
        ||'<tr><td><b>المجموع المدفوع</b></td><td style="text-align:left"><b>'||to_char(new.total,'FM999990.000')||' د.ك</b></td></tr></table>'
        ||coalesce('<p>طريقة الدفع: '||nullif(new.pay_method,'')||'</p>','')
        ||'<p>سنبدأ تجهيز طلبك الآن، ويصلك إيميل عند كل تغيّر في حالته.</p><p style="color:#777;font-size:13px">صُنِع بحُبّ الحسين عليه السلام · almaateeq.com/maryam</p></div>'));
  return new;
exception when others then return new;
end $$;
drop trigger if exists order_paid_mail_trg on public.orders;
create trigger order_paid_mail_trg after update of paid_at on public.orders for each row execute function public.order_paid_mail();

-- 3) إزالة «صُنع في الكويت» من الشريط العلوي ومن رسائل البريد
update public.store_settings set value = to_jsonb(trim(both ' ·' from replace(value #>> '{}', ' · صُنع في الكويت', '')))
 where key = 'site_ann' and value #>> '{}' like '%صُنع في الكويت%';
do $$
declare f record; def text;
begin
  for f in select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname in ('order_mail','send_cart_reminders','cart_reminders') loop
    def := pg_get_functiondef(f.oid);
    if position('صُنع في الكويت' in def) > 0 then
      execute replace(def, ' · صُنع في الكويت', '');
    end if;
  end loop;
end $$;

-- 4) بطاقة الهدايا رقمية: لا تحتاج شحنًا، ولا حدًّا للكمية
update public.products set needs_shipping = false, stock = null where name ~ 'بطاقة\s*(ال)?هدايا';
