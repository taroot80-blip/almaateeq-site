-- Glow Fitness: وضع ما قبل الإطلاق، وآراء الزائرات. يُشغَّل بعد glow-perms.sql، وإعادة تشغيله لا تضر
-- المفتاح صف واحد في site_layout اسمه pre: ‏[{"on":true}] يعمل، و[] مطفأ. تديره المديرة من تبويب «الإعلانات». لا يمس الطلبات ولا الحسابات
alter table site_layout drop constraint if exists site_layout_k_check;
alter table site_layout add constraint site_layout_k_check check (k in ('hero', 'news', 'pre'));
insert into site_layout(k, v) values ('pre', '[{"on":true}]') on conflict (k) do nothing;

-- رأي أو اقتراح أو بلاغ. تكتبه أي زائرة، ولا يقرؤه إلا المديرة
create table if not exists site_notes (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('idea', 'bug')),
  body text not null check (length(body) between 2 and 1000),
  contact text check (length(contact) <= 120),
  dev text not null, done boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists site_notes_at on site_notes(created_at);
alter table site_notes enable row level security;
revoke all on site_notes from public, anon, authenticated;
grant select, update (done), delete on site_notes to authenticated;
drop policy if exists "owner notes" on site_notes;
create policy "owner notes" on site_notes for all to authenticated using (is_owner()) with check (is_owner());

-- خمس رسائل في اليوم من الجهاز الواحد، ومئتان من الجميع. الجواب: ok | bad | many
create or replace function site_note(b text, c text, d text, k text) returns text language plpgsql security definer set search_path = public, extensions as $$
declare t text := trim(coalesce(b, '')); ct text := nullif(trim(coalesce(c, '')), ''); w text := sha(coalesce(d, ''));
begin
  if k is null or k not in ('idea', 'bug') or length(t) not between 2 and 1000 or length(ct) > 120 or length(coalesce(d, '')) not between 8 and 60 then return 'bad'; end if;
  perform pg_advisory_xact_lock(7313);
  if (select count(*) from site_notes where dev = w and created_at > now() - interval '1 day') >= 5
    or (select count(*) from site_notes where created_at > now() - interval '1 day') >= 200 then return 'many'; end if;
  insert into site_notes(kind, body, contact, dev) values (k, t, ct, w); return 'ok'; end $$;
revoke all on function site_note(text, text, text, text) from public, anon, authenticated;
grant execute on function site_note(text, text, text, text) to anon, authenticated;
notify pgrst, 'reload schema';
