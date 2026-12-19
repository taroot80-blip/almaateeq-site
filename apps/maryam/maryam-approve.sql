-- متجر مريم المعاتيق: الدخول برابط موافقة
-- الزبون يضغط رابط الموافقة في الإيميل، فتظهر صفحة «تمت الموافقة»،
-- وتدخل صفحة المتجر المفتوحة عنده إلى حسابه وحدها، دون أن يُفتح المتجر داخل تطبيق الإيميل.
create table if not exists public.login_handoff (
  id uuid primary key,
  uid uuid not null,
  at text not null,
  rt text not null,
  created_at timestamptz not null default now()
);
alter table public.login_handoff enable row level security;  -- بلا سياسات: لا يقرؤها أحد مباشرة

-- صفحة الموافقة تضع الدخول باسم الطلب (رقم عشوائي لا يعرفه إلا الجهاز الذي طلب الدخول)
create or replace function public.put_handoff(p_id uuid, p_at text, p_rt text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'غير مسجّل'; end if;
  delete from login_handoff where created_at < now() - interval '15 minutes';
  insert into login_handoff(id, uid, at, rt) values (p_id, auth.uid(), p_at, p_rt)
  on conflict (id) do update set uid = excluded.uid, at = excluded.at, rt = excluded.rt, created_at = now();
end $$;
revoke all on function public.put_handoff(uuid, text, text) from public;
grant execute on function public.put_handoff(uuid, text, text) to authenticated;

-- صفحة المتجر تأخذ الدخول مرة واحدة ثم يُحذف
create or replace function public.take_handoff(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r login_handoff;
begin
  delete from login_handoff where id = p_id and created_at > now() - interval '15 minutes' returning * into r;
  if r.id is null then return null; end if;
  return jsonb_build_object('at', r.at, 'rt', r.rt);
end $$;
revoke all on function public.take_handoff(uuid) from public;
grant execute on function public.take_handoff(uuid) to anon, authenticated;
