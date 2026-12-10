// كيبوردي: وسيط الكتابة بالصوت عبر Google Cloud Speech-to-Text
// مفتاح Google لا يخرج من الخادم أبدًا: يُحفظ في متغير البيئة GOOGLE_STT_KEY على Vercel،
// والتطبيق يرسل رمزه الخاص KIBOARDI_TOKEN فقط، ومعه مقطع صوتي خام
// (PCM 16-bit أحادي بتردد 16000) لا يزيد على 55 ثانية.
const crypto = require('crypto');
const usage = require('./_usage');

const MAX_BYTES = 16000 * 2 * 55; // 55 ثانية
const LANGS = new Set(['ar-KW', 'ar-SA', 'ar-EG', 'en-US', 'en-GB']);

function sameToken(a, b) {
  if (!a || !b) return false;
  const x = Buffer.from(String(a)), y = Buffer.from(String(b));
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}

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

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'POST') return res.status(405).json({ error: 'post_only' });
  if (!process.env.GOOGLE_STT_KEY || !process.env.KIBOARDI_TOKEN) {
    return res.status(503).json({ error: 'not_configured' });
  }
  if (!sameToken(req.headers['x-kiboardi-token'], process.env.KIBOARDI_TOKEN)) {
    return res.status(401).json({ error: 'bad_token' });
  }

  let audio;
  try { audio = await readBody(req); } catch (e) {
    return res.status(413).json({ error: 'too_large' });
  }
  if (audio.length < 3200) return res.status(200).json({ text: '' }); // أقل من عُشر ثانية

  const lang = LANGS.has(req.query.lang) ? req.query.lang : 'ar-KW';
  const body = {
    config: {
      encoding: 'LINEAR16',
      sampleRateHertz: 16000,
      audioChannelCount: 1,
      languageCode: lang,
      enableAutomaticPunctuation: true,
      maxAlternatives: 1,
    },
    audio: { content: audio.toString('base64') },
  };

  try {
    const r = await fetch(
      'https://speech.googleapis.com/v1/speech:recognize?key=' + encodeURIComponent(process.env.GOOGLE_STT_KEY),
      { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }
    );
    const j = await r.json().catch(() => ({}));
    if (!r.ok) {
      const msg = (j.error && j.error.message) || ('google_' + r.status);
      console.error('stt google error', r.status, msg);
      return res.status(502).json({ error: 'google', status: r.status, message: msg });
    }
    const text = (j.results || [])
      .map(x => (x.alternatives && x.alternatives[0] && x.alternatives[0].transcript) || '')
      .join(' ')
      .replace(/\s+/g, ' ')
      .trim();
    // سجل الاستهلاك لكل تطبيق (لا يؤخر الرد إن فشل)
    const app = /^[a-z0-9_-]{2,30}$/.test(String(req.headers['x-app'] || '')) ? String(req.headers['x-app']) : 'kiboardi';
    try { await usage.log(app, 'stt', audio.length / 32000); } catch (e) { console.error('usage log failed', e); }
    return res.status(200).json({ text });
  } catch (e) {
    console.error('stt fetch failed', e);
    return res.status(502).json({ error: 'network' });
  }
};

module.exports.config = { api: { bodyParser: false } };
