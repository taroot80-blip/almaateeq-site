// النبضة اليومية: طلب صغير إلى كل قاعدة Supabase في nabda/nabda.json يُبقيها نشطة.
// يفشل التشغيل (فيصلك بريد من GitHub) إن وُجد مشروع يجب أن يعمل وهو لا يجيب.
import { readFile } from 'node:fs/promises';

const { projects } = JSON.parse(await readFile(new URL('../nabda/nabda.json', import.meta.url), 'utf8'));
let bad = 0;
const seen = new Set();   // تطبيقات المتجر تشترك في قاعدة واحدة: تكفيها نبضة واحدة
for (const p of projects) {
  if (p.ref && seen.has(p.ref)) { console.log(`= ${p.id}: يشارك قاعدة نبضت للتو`); continue; }
  if (p.ref) seen.add(p.ref);
  if (!p.ref || !p.key || !p.table) { console.log(`- ${p.id}: لم يُربط بعد (ينقصه المفتاح العام أو الجدول)`); continue; }
  let state = 'paused', detail = '';
  for (let attempt = 1; attempt <= 2; attempt++) {
    try {
      const r = await fetch(`https://${p.ref}.supabase.co/rest/v1/${p.table}?select=*&limit=1`, {
        headers: { apikey: p.key, Authorization: `Bearer ${p.key}` },
        signal: AbortSignal.timeout(20000),
      });
      detail = `HTTP ${r.status}`;
      state = r.status < 500 ? 'alive' : 'paused';
    } catch (e) { detail = e.name || 'network'; }
    if (state === 'alive') break;
    await new Promise(r => setTimeout(r, 4000));
  }
  const expected = p.expect || 'alive';
  const mark = state === 'alive' ? '✓ ينبض' : expected === 'paused' ? '• متوقف بعلمك' : '✗ متوقف';
  console.log(`${mark}  ${p.id} (${detail})`);
  if (state !== 'alive' && expected === 'alive') {
    bad++;
    console.log(`::error title=النبضة::${p.id} لا يجيب. شغّله من https://supabase.com/dashboard/project/${p.ref}`);
  }
  if (state === 'alive' && expected === 'paused') {
    console.log(`::notice title=النبضة::${p.id} عاد يعمل. غيّر expect إلى alive في nabda/nabda.json`);
  }
}
process.exit(bad ? 1 : 0);
