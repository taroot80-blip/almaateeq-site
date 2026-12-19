-- =====================================================================
-- متجر مريم المعاتيق — التقييم (5 نجوم) والإعجاب وسطر التعليق وعدد الشراء، وإعدادات ظهورها
-- يُشغَّل مرة واحدة بعد maryam-setup.sql — Supabase ← SQL Editor ← Run
-- =====================================================================
create table if not exists public.product_reviews (
  id bigint generated always as identity primary key,
  product_id text not null,
  rating int not null check (rating between 1 and 5),
  comment text check (char_length(comment) <= 140),
  name text check (char_length(name) <= 40),
  device text not null,
  hidden boolean not null default false,  -- مريم تخفي التعليق أو تظهره
  created_at timestamptz default now(),
  unique (product_id, device)          -- تقييم واحد لكل جهاز على كل منتج (يُعدَّل ولا يتكرر)
);
create table if not exists public.product_likes (
  product_id text primary key,
  likes int not null default 0 check (likes >= 0)
);

alter table public.product_reviews enable row level security;
alter table public.product_likes  enable row level security;

drop policy if exists "reviews read" on public.product_reviews;
create policy "reviews read" on public.product_reviews for select using (not hidden or public.is_admin());
drop policy if exists "reviews admin" on public.product_reviews;
create policy "reviews admin" on public.product_reviews for delete to authenticated using (public.is_admin());
drop policy if exists "reviews admin edit" on public.product_reviews;
create policy "reviews admin edit" on public.product_reviews for update to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "likes read" on public.product_likes;
create policy "likes read" on public.product_likes for select using (true);

-- إضافة تقييم أو تعديله (لا كتابة مباشرة على الجدول من الزوار)
create or replace function public.add_review(p text, r int, c text, n text, dev text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p is null or r not between 1 and 5 or coalesce(char_length(dev),0) < 8 then raise exception 'تقييم غير صالح'; end if;
  insert into product_reviews(product_id, rating, comment, name, device)
  values (left(p,64), r, nullif(left(trim(regexp_replace(coalesce(c,''),'\s+',' ','g')),140),''), nullif(left(trim(coalesce(n,'')),40),''), left(dev,64))
  on conflict (product_id, device) do update set rating = excluded.rating, comment = excluded.comment, name = excluded.name, created_at = now();
end $$;

-- الإعجاب وإلغاؤه (+1 أو -1)
create or replace function public.like_product(p text, d int) returns int
language plpgsql security definer set search_path = public as $$
declare v int;
begin
  if p is null or d not in (1,-1) then raise exception 'غير صالح'; end if;
  insert into product_likes(product_id, likes) values (left(p,64), greatest(d,0))
  on conflict (product_id) do update set likes = greatest(product_likes.likes + d, 0)
  returning likes into v;
  return v;
end $$;

revoke all on function public.add_review(text,int,text,text,text) from public;
revoke all on function public.like_product(text,int) from public;
grant execute on function public.add_review(text,int,text,text,text) to anon, authenticated;
grant execute on function public.like_product(text,int) to anon, authenticated;

-- إعدادات الظهور التي تتحكم بها مريم من لوحتها
create table if not exists public.store_settings (key text primary key, value jsonb not null);
insert into public.store_settings(key, value) values
  ('show_likes','true'),('show_ratings','true'),('show_comments','true'),('show_sales','true')
on conflict do nothing;
alter table public.store_settings enable row level security;
drop policy if exists "settings read" on public.store_settings;
create policy "settings read" on public.store_settings for select using (true);
drop policy if exists "settings admin" on public.store_settings;
create policy "settings admin" on public.store_settings for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- عدد مرات الشراء لكل منتج (من الطلبات غير الملغاة) دون كشف أي بيانات زبائن
create or replace function public.product_sales() returns table(product_id text, sold bigint)
language sql stable security definer set search_path = public as $$
  select i->>'id', sum(coalesce((i->>'qty')::int,1))::bigint
  from orders o, jsonb_array_elements(o.items) i
  where o.status <> 'ملغي' and i->>'id' is not null
  group by 1;
$$;
revoke all on function public.product_sales() from public;
grant execute on function public.product_sales() to anon, authenticated;
