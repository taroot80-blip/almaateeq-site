// سجل استهلاك خدمات Google Cloud لكل تطبيق، شهرًا بشهر (مخزن Vercel Blob خاص)
// الملف: cloud-usage/YYYY-MM.json = { apps: { kiboardi: { stt: { req, sec, billed } } }, t }
// الأسعار: Speech-to-Text v1 ‏0.024$ للدقيقة (كل طلب يُقرَّب إلى 15 ثانية، وأول 60 دقيقة مجانية)،
// وVision لقراءة النص 1.5$ لكل ألف صفحة بعد الألف المجانية في الشهر. الأرقام تقديرية؛ الفاتورة الدقيقة في Google Cloud.
const { put, get } = require('@vercel/blob');

const TOKEN = () => (process.env.BLOB_READ_WRITE_TOKEN ? { token: process.env.BLOB_READ_WRITE_TOKEN } : {});
// kind=min: يُحسب بالدقائق؛ kind=req: يُحسب بعدد الطلبات (صفحة = طلب). free = المجاني الشهري للحساب كله.
const PRICES = {
  stt: { kind: 'min', perUnit: 0.024, roundSec: 15, free: 60, name: 'تحويل الكلام إلى نص', unit: 'دقيقة' },
  ocr: { kind: 'req', perUnit: 0.0015, free: 1000, name: 'قراءة نص الصفحات', unit: 'صفحة' },
  tts: { kind: 'char', perUnit: 0.03, free: 1000, name: 'نطق النصوص', unit: 'ألف حرف' },
};
const APP_NAMES = { kiboardi: 'كيبوردي', camera: 'الكاميرا المحررة', albari: 'Alparia' };
const BUDGET = () => Number(process.env.CLOUD_BUDGET_USD || 30);

const month = (d = new Date()) => d.toISOString().slice(0, 7);
const path = m => `cloud-usage/${m}.json`;

async function read(m) {
  try {
    const r = await get(path(m), { access: 'private', useCache: false, ...TOKEN() });
    if (!r || r.statusCode !== 200) return { apps: {} };
    const buf = Buffer.from(await new Response(r.stream).arrayBuffer());
    return JSON.parse(buf.toString('utf8'));
  } catch (e) {
    return { apps: {} };
  }
}

async function log(app, service, seconds) {
  if (!process.env.BLOB_READ_WRITE_TOKEN && !process.env.BLOB_STORE_ID) return;
  const p = PRICES[service];
  if (!p) return;
  const m = month();
  const data = await read(m);
  const a = (data.apps[app] = data.apps[app] || {});
  const s = (a[service] = a[service] || { req: 0, sec: 0, billed: 0 });
  s.req += 1;
  s.sec += seconds;
  s.billed += p.kind === 'char' ? seconds : p.kind === 'req' ? 1 : Math.ceil(Math.max(seconds, 0.01) / p.roundSec) * p.roundSec;
  data.t = Date.now();
  await put(path(m), JSON.stringify(data), {
    ...TOKEN(), access: 'private', contentType: 'application/json', addRandomSuffix: false, allowOverwrite: true,
  });
}

// ملخص الشهر: تكلفة كل تطبيق وكل خدمة، ونسبة الميزانية، وسبب التنبيه إن تجاوز النصف
function summarize(data, m) {
  const budget = BUDGET();
  const rows = [];
  const byService = {};
  for (const [app, services] of Object.entries(data.apps || {})) {
    for (const [svc, s] of Object.entries(services)) {
      const p = PRICES[svc] || {};
      const units = p.kind === 'char' ? s.billed / 1000 : p.kind === 'req' ? s.req : s.billed / 60;
      byService[svc] = (byService[svc] || 0) + units;
      rows.push({ app, appName: APP_NAMES[app] || app, service: svc, serviceName: p.name || svc, unitName: p.unit || '',
        requests: s.req, minutes: +(s.sec / 60).toFixed(1), billedMinutes: +units.toFixed(1), units: +units.toFixed(1) });
    }
  }
  // المجاني يوزَّع على التطبيقات بنسبة استهلاكها
  let total = 0;
  for (const r of rows) {
    const p = PRICES[r.service];
    const all = byService[r.service] || 1;
    if (!p) { r.cost = 0; continue; }
    const paidAll = Math.max(0, all - p.free);
    r.cost = +(paidAll * (r.units / all) * p.perUnit).toFixed(2);
    total += r.cost;
  }
  rows.sort((a, b) => b.cost - a.cost || b.billedMinutes - a.billedMinutes);
  total = +total.toFixed(2);
  const pct = budget ? Math.round((total / budget) * 100) : 0;
  const top = rows[0];
  let alert = null;
  if (pct >= 50 && top) {
    alert = `تجاوز الاستهلاك ${pct}% من ميزانية الشهر (${budget}$). أكثر المستهلكين: «${top.appName}» في خدمة «${top.serviceName}» بنحو ${top.cost}$ من ${top.requests} طلبًا.`;
  }
  return { month: m, budget, total, pct, alert, rows, updated: data.t || null };
}

module.exports = { log, read, summarize, month };
