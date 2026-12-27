-- Glow Fitness: تراخيص النادي الرسمية، ومن يراها. يُشغَّل بعد glow-perms.sql وglow-store.sql، وإعادة تشغيله لا تضر
-- الصور هنا في القاعدة لا في ملفات المنصة: الملف العام يبقى مفتوحًا لمن يعرف رابطه، وما في القاعدة لا يخرج إلا بهذه الدوال، فالإخفاء إخفاء حقيقي
-- لا تُحفظ هنا إلا صورة طُمست أسماؤها وأرقامها الشخصية في الصورة نفسها. الأصل لا يدخل القاعدة ولا المستودع
create table if not exists licences (
  id bigint generated always as identity primary key,
  title text not null check (length(title) between 2 and 80),
  title_en text not null check (length(title_en) between 2 and 80),
  no text not null check (length(no) between 1 and 40),
  sort int not null default 0,
  on_ boolean not null default true,
  thumb text not null check (thumb ~ '^data:image/(webp|jpeg);base64,[A-Za-z0-9+/=]+$' and length(thumb) < 60000),
  img text not null check (img ~ '^data:image/(webp|jpeg);base64,[A-Za-z0-9+/=]+$' and length(img) < 700000),
  created_at timestamptz not null default now()
);
create unique index if not exists licences_no on licences(no);
-- صف واحد: مفتاح عام، ثم من يرى. الأصل أن يراها الجميع
create table if not exists licence_rules (
  one boolean primary key default true check (one),
  shown boolean not null default true, visitor boolean not null default true, guest boolean not null default true, member boolean not null default true,
  updated_at timestamptz not null default now()
);
insert into licence_rules default values on conflict do nothing;
alter table licences enable row level security; alter table licence_rules enable row level security;
revoke all on licences, licence_rules from public, anon, authenticated;

-- tk: جلسة المسجّلة. g: ضغطت «تصفّح كضيفة». والزائرة من لم تضغط شيئًا بعد. المسجّلة تتحقق منها القاعدة، والضيفة والزائرة كلتاهما بلا حساب
create or replace function lic_ok(tk text, g boolean) returns boolean language sql stable security definer set search_path = public, extensions as
$$ select coalesce((select r.shown and case when shop_acc(tk) is not null then r.member when coalesce(g, false) then r.guest else r.visitor end from licence_rules r), false) $$;
-- عددها فقط، لتظهر الأيقونة أو لا تظهر. صفر إن كانت مخفية عنها
create or replace function lic_count(tk text default null, g boolean default false) returns int language sql stable security definer set search_path = public, extensions as
$$ select case when lic_ok(tk, g) then (select count(*)::int from licences where on_) else 0 end $$;
create or replace function lic_list(tk text default null, g boolean default false) returns jsonb language sql stable security definer set search_path = public, extensions as
$$ select case when lic_ok(tk, g) then coalesce((select jsonb_agg(jsonb_build_object('id', id, 'title', title, 'title_en', title_en, 'no', no, 'thumb', thumb) order by sort, id) from licences where on_), '[]') else '[]' end $$;
create or replace function lic_img(i bigint, tk text default null, g boolean default false) returns text language sql stable security definer set search_path = public, extensions as
$$ select img from licences where id = i and on_ and lic_ok(tk, g) $$;

-- للمديرة وحدها، ولا تفتحها صلاحية قسم لموظفة
create or replace function lic_admin() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  return jsonb_build_object('rules', (select to_jsonb(r) - 'one' - 'updated_at' from licence_rules r),
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'title', title, 'title_en', title_en, 'no', no, 'on', on_, 'thumb', thumb) order by sort, id) from licences), '[]')); end $$;
create or replace function lic_rule(k text, v boolean) returns boolean language plpgsql security definer set search_path = public as $$
begin if not is_owner() then raise exception 'not allowed'; end if;
  if v is null or k is null or k not in ('shown','visitor','guest','member') then raise exception 'bad rule'; end if;
  update licence_rules set shown = case when k = 'shown' then v else shown end, visitor = case when k = 'visitor' then v else visitor end,
    guest = case when k = 'guest' then v else guest end, member = case when k = 'member' then v else member end, updated_at = now();
  insert into staff_log(who, act, name, detail) values (coalesce((select a.name from my_admin() a), 'المديرة'), 'licences:' || case when v then 'show' else 'hide' end,
    case k when 'shown' then 'الكل' when 'visitor' then 'الزائرات' when 'guest' then 'الضيفات' else 'المسجّلات' end, '{}');
  return true; end $$;
create or replace function lic_show(i bigint, v boolean) returns boolean language plpgsql security definer set search_path = public as $$
declare t text; begin if not is_owner() then raise exception 'not allowed'; end if;
  update licences set on_ = coalesce(v, on_) where id = i returning title into t; if t is null then return false; end if;
  insert into staff_log(who, act, name, detail) values (coalesce((select a.name from my_admin() a), 'المديرة'), 'licences:' || case when v then 'show' else 'hide' end, t, '{}');
  return true; end $$;

revoke all on function lic_ok(text, boolean), lic_count(text, boolean), lic_list(text, boolean), lic_img(bigint, text, boolean), lic_admin(), lic_rule(text, boolean), lic_show(bigint, boolean) from public, anon, authenticated;
grant execute on function lic_count(text, boolean), lic_list(text, boolean), lic_img(bigint, text, boolean) to anon, authenticated;
grant execute on function lic_admin(), lic_rule(text, boolean), lic_show(bigint, boolean) to authenticated;
notify pgrst, 'reload schema';
