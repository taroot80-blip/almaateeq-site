// تنزيل ملفات التطبيقات من موقع almaateeq.com بدل روابط GitHub المباشرة.
// الملفات تبقى في «الإصدارات» على GitHub كما تبنيها سير العمل، والزائر يرى رابط الموقع فقط.
// إن وُجد في Vercel المتغير GH_DOWNLOADS_TOKEN (رمز GitHub للقراءة فقط) يُجلب الملف ولو صار المستودع خاصًا؛
// وإن لم يوجد يُحوَّل الزائر إلى رابط GitHub العام كما كان، فلا يتعطل شيء قبل إضافة الرمز.
'use strict';

const OWNER = 'taroot80-blip';
// المفتاح: [المستودع، وسم الإصدار أو latest، اسم الملف]
const FILES = {
  rihla: ['almaateeq-site', 'rihla-latest', 'rihla.apk'],
  site: ['almaateeq-site', 'site-latest', 'almaateeq.apk'],
  raqeeb: ['almaateeq-site', 'raqeeb-latest', 'raqeeb.apk'],
  bawsala: ['almaateeq-site', 'bawsala-latest', 'bawsala.apk'],
  'bawsala-win': ['almaateeq-site', 'bawsala-windows', 'Bawsala-Setup.exe'],
  'sahl-win': ['almaateeq-site', 'sahl-windows', 'Sahl-Setup.exe'],
  'hawza-university': ['almaateeq-site', 'hawza-university-latest', 'hawza-university.apk'],
  namodaj: ['almaateeq-site', 'namodaj-latest', 'namodaj.apk'],
  jisr: ['almaateeq-site', 'jisr-latest', 'jisr-alataa.apk'],
  camera: ['almaateeq-site', 'camera-latest', 'camera-muharrira.apk'],
  subs: ['almaateeq-site', 'subs-latest', 'munabbih-alishtirakat.apk'],
  sahl: ['sahl-mumtani', 'sahl-latest', 'sahl.apk'],
  basma: ['basma-marna', 'latest', 'basma.apk'],
  iqaa: ['iqaa-alshier', 'latest', 'iqaa-alshier.apk'],
  'iqaa-mac': ['iqaa-alshier', 'latest', 'iqaa-alshier-mac.dmg'],
};

const publicUrl = ([repo, tag, name]) =>
  tag === 'latest'
    ? `https://github.com/${OWNER}/${repo}/releases/latest/download/${name}`
    : `https://github.com/${OWNER}/${repo}/releases/download/${tag}/${name}`;

async function signedUrl([repo, tag, name], token) {
  const api = `https://api.github.com/repos/${OWNER}/${repo}/releases`;
  const h = { Authorization: `Bearer ${token}`, 'X-GitHub-Api-Version': '2022-11-28', 'User-Agent': 'almaateeq-site' };
  const rel = await fetch(tag === 'latest' ? `${api}/latest` : `${api}/tags/${encodeURIComponent(tag)}`, {
    headers: { ...h, Accept: 'application/vnd.github+json' },
  });
  if (!rel.ok) return null;
  const asset = ((await rel.json()).assets || []).find(a => a.name === name);
  if (!asset) return null;
  const file = await fetch(`${api}/assets/${asset.id}`, {
    headers: { ...h, Accept: 'application/octet-stream' },
    redirect: 'manual',
  });
  return file.headers.get('location');
}

const page = (res, code, msg) => {
  res.statusCode = code;
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  res.setHeader('Cache-Control', 'no-store');
  res.end(`<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><meta name="robots" content="noindex">` +
    `<body style="background:#1a1410;color:#F2B632;font-family:sans-serif;text-align:center;padding:3em">${msg}</body></html>`);
};

module.exports = async (req, res) => {
  const key = String((req.query && req.query.f) || '');
  const file = Object.prototype.hasOwnProperty.call(FILES, key) ? FILES[key] : null;
  if (!file) return page(res, 404, 'الملف غير موجود.');
  const token = process.env.GH_DOWNLOADS_TOKEN;
  let url = null;
  if (token) {
    try { url = await signedUrl(file, token); } catch (e) { url = null; }
  }
  if (!url) url = publicUrl(file);
  res.statusCode = 302;
  res.setHeader('Location', url);
  res.setHeader('Cache-Control', 'no-store');
  res.end();
};
