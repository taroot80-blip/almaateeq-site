-- Glow Fitness: وسائل دخول كل مشتركة كما هي في جهاز الباب (وجه، بصمة، بطاقة). يُشغَّل بعد glow-mail.sql، وإعادة تشغيله لا تضر
-- يُحفظ العدد فقط. لا تُحفظ في الموقع صورة وجه ولا بيانات بصمة
alter table members add column if not exists face_n int;
alter table members add column if not exists fp_n int;
alter table members add column if not exists card_n int;
alter table members add column if not exists access_at timestamptz;

create or replace function gate_access(token text, rows jsonb) returns int language plpgsql security definer set search_path = public, extensions as $$
declare n int;
begin
  if not gate_ok(token) then raise exception 'bad gate token'; end if;
  update members m set face_n = r.face, fp_n = r.fp, card_n = r.card, access_at = now()
    from jsonb_to_recordset(rows) as r(id bigint, face int, fp int, card int)
    where m.id = r.id and (m.face_n, m.fp_n, m.card_n) is distinct from (r.face, r.fp, r.card);
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function gate_access(text, jsonb) from public;
grant execute on function gate_access(text, jsonb) to anon, authenticated;
notify pgrst, 'reload schema';
