// البارع: وسيط المعلّم (Claude) والأصوات (Azure Speech أو Google). المفاتيح لا تخرج من الخادم.
// متغيرات Vercel: ANTHROPIC_API_KEY، وALBARI_CODE (رمز الدخول)، وللأصوات AZURE_SPEECH_KEY مع AZURE_SPEECH_REGION، أو GOOGLE_TTS_KEY.
// اختياري: ALBARI_MODEL.
const crypto = require('crypto');
const usage = require('./_usage');

const env = k => String(process.env[k] || '').trim();
const hash = s => crypto.createHash('sha256').update(String(s)).digest();
const same = (a, b) => crypto.timingSafeEqual(hash(a), hash(b));
const ip = req => String(req.headers['x-real-ip'] || req.headers['x-forwarded-for'] || '').split(',')[0].trim();

// حدّ بسيط في ذاكرة الخادم؛ والسقف الحقيقي للإنفاق يوضع في حساب المفتاح نفسه
const hits = new Map();
function over(key, max, ms) {
  const now = Date.now();
  if (hits.size > 5000) hits.clear();
  const h = hits.get(key);
  if (!h || now > h.t) { hits.set(key, { n: 1, t: now + ms }); return false; }
  return ++h.n > max;
}

function messages(input) {
  if (typeof input === 'string' && input) return [{ role: 'user', content: input }];
  if (!Array.isArray(input) || !input.length || input.length > 40) return null;
  const ok = input.every(m => m && (m.role === 'user' || m.role === 'assistant') && typeof m.content === 'string' && m.content);
  return ok && input[0].role === 'user' && input[input.length - 1].role === 'user'
    ? input.map(m => ({ role: m.role, content: m.content })) : null;
}

async function ask(req, res) {
  if (!env('ANTHROPIC_API_KEY')) return res.status(503).json({ error: 'not_configured' });
  const list = messages(req.body && req.body.input);
  if (!list || JSON.stringify(list).length > 60000) return res.status(400).json({ error: 'invalid_request' });
  // بحث الويب للاختصارات فقط؛ وإن كان معطّلًا في الحساب أُعيد الطلب من دونه
  const send = web => fetch('https://api.anthropic.com/v1/messages', {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-api-key': env('ANTHROPIC_API_KEY'), 'anthropic-version': '2023-06-01' },
    body: JSON.stringify({ model: env('ALBARI_MODEL') || 'claude-sonnet-5-6', max_tokens: 3000, messages: list,
      ...(web ? { tools: [{ type: 'web_search_20250305', name: 'web_search', max_uses: 2 }] } : {}) }),
  });
  let r = await send(req.body.web === true);
  if (r.status === 400 && req.body.web === true) r = await send(false);
  const j = await r.json().catch(() => ({}));
  if (!r.ok) {
    const msg = (j.error && j.error.message) || '';
    console.error('albari claude', r.status, msg);
    const code = r.status === 429 || r.status === 529 ? 'rate_limited'
      : r.status === 401 || r.status === 403 || /credit|billing|usage limit/i.test(msg) ? 'billing' : 'upstream_error';
    return res.status(code === 'rate_limited' ? 429 : 502).json({ error: code });
  }
  return res.status(200).json({ text: (j.content || []).filter(c => c.type === 'text').map(c => c.text).join('') });
}

const xml = s => s.replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/g, '')
  .replace(/[<>&"']/g, c => ({ '<': '&lt;', '>': '&gt;', '&': '&amp;', '"': '&quot;', "'": '&apos;' }[c]));

async function tts(req, res) {
  const b = req.body || {};
  const text = String(b.text || '').trim().slice(0, 2000);
  const rate = Math.min(1.3, Math.max(0.5, Number(b.rate) || 1));
  const v = String(b.voice || '');
  if (!text) return res.status(400).json({ error: 'invalid_request' });
  let audio;
  if (/^z:(ar-[A-Z]{2}|en-US)-[A-Za-z]{2,40}Neural$/.test(v)) {
    const region = env('AZURE_SPEECH_REGION');
    if (!env('AZURE_SPEECH_KEY') || !/^[a-z0-9]{3,30}$/.test(region)) return res.status(503).json({ error: 'no_voice' });
    const name = v.slice(2), lang = name.slice(0, 5);
    const r = await fetch(`https://${region}.tts.speech.microsoft.com/cognitiveservices/v1`, {
      method: 'POST',
      headers: { 'Ocp-Apim-Subscription-Key': env('AZURE_SPEECH_KEY'), 'Content-Type': 'application/ssml+xml',
        'X-Microsoft-OutputFormat': 'audio-24khz-96kbitrate-mono-mp3', 'User-Agent': 'albari' },
      body: `<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" xml:lang="${lang}"><voice name="${name}"><prosody rate="${Math.round((rate - 1) * 100)}%">${xml(text)}</prosody></voice></speak>`,
    });
    if (!r.ok) { console.error('albari azure', r.status, (await r.text()).slice(0, 200)); return res.status(502).json({ error: r.status === 429 ? 'rate_limited' : 'voice_failed' }); }
    audio = Buffer.from(await r.arrayBuffer());
  } else if (/^g:(ar-XA|en-US)-Chirp3-HD-[A-Za-z]{2,20}$/.test(v)) {
    if (!env('GOOGLE_TTS_KEY')) return res.status(503).json({ error: 'no_voice' });
    const name = v.slice(2);
    const r = await fetch('https://texttospeech.googleapis.com/v1/text:synthesize?key=' + encodeURIComponent(env('GOOGLE_TTS_KEY')), {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ input: { text }, voice: { languageCode: name.slice(0, 5), name }, audioConfig: { audioEncoding: 'MP3', speakingRate: rate } }),
    });
    const j = await r.json().catch(() => ({}));
    if (!r.ok || !j.audioContent) { console.error('albari google', r.status, j.error && j.error.message); return res.status(502).json({ error: 'voice_failed' }); }
    audio = Buffer.from(j.audioContent, 'base64');
    try { await usage.log('albari', 'tts', text.length); } catch (e) { console.error('usage log failed', e); }
  } else return res.status(400).json({ error: 'invalid_request' });
  res.setHeader('Content-Type', 'audio/mpeg');
  return res.status(200).send(audio);
}

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'POST') return res.status(405).json({ error: 'post_only' });
  if (!env('ALBARI_CODE')) return res.status(503).json({ error: 'not_configured' });
  const who = ip(req);
  let code = '';
  try { code = decodeURIComponent(req.headers['x-albari-code'] || '').trim(); } catch (e) { /* رمز تالف */ }
  const f = hits.get('bad' + who);
  if (f && f.n >= 20 && Date.now() < f.t) return res.status(429).json({ error: 'rate_limited' });
  if (!code || !same(code, env('ALBARI_CODE'))) {
    over('bad' + who, 20, 36e5);
    return res.status(401).json({ error: 'bad_code' });
  }
  const what = req.query.do;
  try {
    if (what === 'status') {
      return res.status(200).json({ ask: !!env('ANTHROPIC_API_KEY'), azure: !!(env('AZURE_SPEECH_KEY') && env('AZURE_SPEECH_REGION')), google: !!env('GOOGLE_TTS_KEY') });
    }
    if (what === 'ask') return over('ask' + who, 300, 36e5) ? res.status(429).json({ error: 'rate_limited' }) : await ask(req, res);
    if (what === 'tts') return over('tts' + who, 900, 36e5) ? res.status(429).json({ error: 'rate_limited' }) : await tts(req, res);
    return res.status(404).json({ error: 'unknown' });
  } catch (e) {
    console.error('albari failed', e);
    return res.status(502).json({ error: 'upstream_error' });
  }
};
module.exports.config = { maxDuration: 60 };
