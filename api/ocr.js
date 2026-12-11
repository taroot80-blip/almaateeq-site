// الكاميرا المحررة: قراءة نص الصفحة عبر Google Cloud Vision (DOCUMENT_TEXT_DETECTION)
// المفتاح لا يخرج من الخادم: GOOGLE_VISION_KEY (أو GOOGLE_STT_KEY إن فُعّلت فيه خدمة Vision).
// حماية الميزانية: حدّ شهري لعدد الصفحات (OCR_MONTHLY_CAP، الافتراضي 900) تحت الألف المجانية في Google.
const usage = require('./_usage');

const MAX_BYTES = 3.5 * 1024 * 1024;
const CAP = () => Number(process.env.OCR_MONTHLY_CAP || 900);

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    req.on('data', c => {
      size += c.length;
      if (size > MAX_BYTES) { reject(new Error('too_large')); req.destroy(); return; }
      chunks.push(c);
    });
    req.on('end', () => resolve(Buffer.concat(chunks)));
    req.on('error', reject);
  });
}

async function usedThisMonth() {
  try {
    const d = await usage.read(usage.month());
    let n = 0;
    for (const a of Object.values(d.apps || {})) n += (a.ocr && a.ocr.req) || 0;
    return n;
  } catch (e) {
    return 0;
  }
}

// صورة الصفحتين المتقابلتين (أعرض من طولها): الكتاب العربي يُقرأ من الصفحة اليمنى ثم اليسرى،
// وكل صفحة من أعلاها إلى أسفلها؛ وغير ذلك يبقى ترتيب Google كما هو.
function blockText(b) {
  let s = '';
  for (const p of b.paragraphs || []) {
    for (const w of p.words || []) {
      for (const y of w.symbols || []) {
        s += y.text || '';
        const t = y.property && y.property.detectedBreak && y.property.detectedBreak.type;
        if (t === 'LINE_BREAK' || t === 'EOL_SURE_SPACE') s += '\n';
        else if (t) s += ' ';
      }
    }
    s += '\n';
  }
  return s.trim();
}
function ordered(full) {
  if (!full) return '';
  const pg = (full.pages || [])[0];
  if (!pg || !pg.width || !pg.height || pg.width < pg.height * 1.15 || !(pg.blocks || []).length) return full.text || '';
  const mid = pg.width / 2;
  const box = b => {
    const v = (b.boundingBox && b.boundingBox.vertices) || [];
    const xs = v.map(p => p.x || 0), ys = v.map(p => p.y || 0);
    return { cx: (Math.min(...xs) + Math.max(...xs)) / 2, top: Math.min(...ys) };
  };
  const items = pg.blocks.map(b => ({ b, ...box(b) }));
  const right = items.filter(i => i.cx >= mid).sort((a, b) => a.top - b.top);
  const left = items.filter(i => i.cx < mid).sort((a, b) => a.top - b.top);
  const part = arr => arr.map(i => blockText(i.b)).filter(Boolean).join('\n');
  return [part(right), part(left)].filter(Boolean).join('\n\n');
}

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'POST') return res.status(405).json({ error: 'post_only' });
  const key = process.env.GOOGLE_VISION_KEY || process.env.GOOGLE_STT_KEY;
  if (!key) return res.status(503).json({ error: 'not_configured' });
  const app = /^[a-z0-9_-]{2,30}$/.test(String(req.headers['x-app'] || '')) ? String(req.headers['x-app']) : '';
  if (!app) return res.status(400).json({ error: 'no_app' });

  if ((await usedThisMonth()) >= CAP()) return res.status(429).json({ error: 'cap', cap: CAP() });

  let img;
  try { img = await readBody(req); } catch (e) { return res.status(413).json({ error: 'too_large' }); }
  if (img.length < 1000) return res.status(400).json({ error: 'no_image' });

  const body = {
    requests: [{
      image: { content: img.toString('base64') },
      features: [{ type: 'DOCUMENT_TEXT_DETECTION' }],
      imageContext: { languageHints: ['ar', 'en'] },
    }],
  };
  try {
    const r = await fetch('https://vision.googleapis.com/v1/images:annotate?key=' + encodeURIComponent(key), {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
    });
    const j = await r.json().catch(() => ({}));
    const one = (j.responses && j.responses[0]) || {};
    if (!r.ok || one.error) {
      const msg = (j.error && j.error.message) || (one.error && one.error.message) || ('google_' + r.status);
      console.error('ocr google error', r.status, msg);
      const disabled = /has not been used|disabled|not enabled|blocked/i.test(msg);
      return res.status(502).json({ error: disabled ? 'vision_disabled' : 'google', status: r.status, message: msg });
    }
    const text = ordered(one.fullTextAnnotation).replace(/[ \t]+/g, ' ').replace(/\n{3,}/g, '\n\n').trim();
    try { await usage.log(app, 'ocr', 1); } catch (e) { console.error('usage log failed', e); }
    return res.status(200).json({ text });
  } catch (e) {
    console.error('ocr fetch failed', e);
    return res.status(502).json({ error: 'network' });
  }
};

module.exports.config = { api: { bodyParser: false } };
