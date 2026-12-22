-- =====================================================================
-- متجر مريم المعاتيق: متطلبات Google Play (حذف الحساب + الإبلاغ عن التعليقات)
-- يُشغَّل مرة واحدة، وإعادة تشغيله لا تضر. لا يحذف شيئًا عند تشغيله.
-- Supabase ← SQL Editor ← New query ← الصق الملف كله ← Run
-- =====================================================================

-- 1) الإبلاغ عن تعليق مسيء (تراه مريم في لوحتها، وهي التي تخفيه أو تحذفه)
create table if not exists public.review_reports (
  review_id bigint not null references public.product_reviews(id) on delete cascade,
  device text not null,
  created_at timestamptz not null default now(),
  primary key (review_id, device)
);
alter table public.review_reports enable row level security;
drop policy if exists "reports admin" on public.review_reports;
create policy "reports admin" on public.review_reports for all to authenticated using (public.is_admin()) with check (public.is_admin());

create or replace function public.report_review(p_id bigint, dev text) returns void
language plpgsql security definer set search_path = public as $$
begin
  dev := coalesce(auth.uid()::text, left(nullif(trim(dev),''),80));
  if dev is null or not exists (select 1 from product_reviews where id = p_id and not hidden) then raise exception 'غير صالح'; end if;
  insert into review_reports(review_id, device) values (p_id, dev) on conflict do nothing;
end $$;
revoke all on function public.report_review(bigint,text) from public;
grant execute on function public.report_review(bigint,text) to anon, authenticated;

-- 2) حذف الزبون حسابه بنفسه
-- يُحذف: الدخول والبريد والاسم والهاتف والعناوين والسلة والتقييمات والإعجابات.
-- الطلبات المنتهية تبقى للحسابات (المنتجات والمبلغ) بلا اسم ولا عنوان.
-- والطلب الجاري يبقى معه ما يلزم لتوصيله، ثم يُمسح وحده حين يُسلَّم أو يُرجَع أو يُلغى.
alter table public.customers add column if not exists erase_after boolean not null default false;

create or replace function public.scrub_customer(cid uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update orders set address = null, notes = null where customer_id = cid and status in ('تم التسليم','مُرجَع','ملغي');
  if exists (select 1 from orders where customer_id = cid and status not in ('تم التسليم','مُرجَع','ملغي')) then return; end if;
  delete from customers where id = cid;            -- الطلبات تبقى، ويصير صاحبها فارغًا
end $$;
revoke all on function public.scrub_customer(uuid) from public, anon, authenticated;

create or replace function public.scrub_after_order() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.customer_id is not null and new.status in ('تم التسليم','مُرجَع','ملغي') and new.status is distinct from old.status
     and exists (select 1 from customers where id = new.customer_id and erase_after) then
    perform scrub_customer(new.customer_id);
  end if;
  return null;
end $$;
revoke all on function public.scrub_after_order() from public, anon, authenticated;
drop trigger if exists orders_scrub on public.orders;
create trigger orders_scrub after update of status on public.orders for each row execute function public.scrub_after_order();

create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid := auth.uid(); cid uuid;
begin
  if uid is null then raise exception 'سجّل الدخول أولًا'; end if;
  if public.is_admin() then raise exception 'لا يُحذف حساب الإدارة من هنا'; end if;
  select id into cid from customers where user_id = uid;
  delete from product_reviews where device = uid::text;
  delete from product_like_log where user_id = uid or device = uid::text;
  delete from review_reports where device = uid::text;
  delete from visitors where user_id = uid;
  delete from login_handoff h where h.uid = auth.uid();
  update feedback set name = null, contact = null, device = null where user_id = uid;
  delete from carts where user_id = uid;
  if cid is not null then
    -- الهاتف يُنقل إلى خانة الملاحظات حتى لا يختلط هذا السطر بطلب ضيف جديد بالرقم نفسه
    update customers set user_id = null, erase_after = true, email = null, addrs = '[]'::jsonb,
      notes = 'حساب محذوف، هاتف الطلب الجاري: ' || coalesce(phone,''), phone = null where id = cid;
    perform scrub_customer(cid);
  end if;
  delete from auth.users where id = uid;
end $$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
notify pgrst, 'reload schema';

select 'جاهز لـ Google Play ✓' as "النتيجة";
