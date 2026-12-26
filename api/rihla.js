// رحلة الجبيل المعاتيقية: بوابة التسجيل. كل البيانات في ملف واحد خاص داخل Vercel Blob،
// ويُكتب بشرط ETag حتى لا تمحو عائلة تسجيل عائلة أخرى إن حفظتا في اللحظة نفسها.
const crypto = require('crypto');
const { put, get, del } = require('@vercel/blob');
const core = require('./_rihla-core.js');

const PATH = 'rihla/db.json';
const TOKEN = () => (process.env.BLOB_READ_WRITE_TOKEN ? { token: process.env.BLOB_READ_WRITE_TOKEN } : {});
const crypt = {
  adminHash: '5194927da7b2a02f63d071d651d4c26e438fc8c8e982283826530019e64989ef',
  rand: () => crypto.randomBytes(16).toString('hex'),
  hash: (pass, salt) => new Promise((ok, no) => crypto.scrypt(pass, salt, 32, (e, k) => (e ? no(e) : ok(k.toString('hex'))))),
  sign: (secret, t) => crypto.createHmac('sha256', secret).update(t).digest('hex'),
  sha: t => crypto.createHash('sha256').update(t).digest('hex'),
  eq: (a, b) => { a = Buffer.from(String(a)); b = Buffer.from(String(b)); return a.length === b.length && crypto.timingSafeEqual(a, b); },
};

async function read() {
  const r = await get(PATH, { access: 'private', useCache: false, ...TOKEN() });
  if (!r) return { db: core.fresh(crypto.randomBytes(32).toString('hex')), etag: null };
  if (r.statusCode !== 200) throw new Error('read ' + r.statusCode);
  return { db: JSON.parse(await new Response(r.stream).text()), etag: r.blob.etag };
}
const write = (db, etag) => put(PATH, JSON.stringify(db), {
  ...TOKEN(), access: 'private', contentType: 'application/json', addRandomSuffix: false, cacheControlMaxAge: 60,
  ...(etag ? { allowOverwrite: true, ifMatch: etag } : { allowOverwrite: false }),
});
const photoPath = id => `rihla/photo/${id}.jpg`;
const clash = e => /precondition|etag|already exists/i.test(`${e && e.name} ${e && e.message}`);

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  // نسخة الملف المفتوحة على الجهاز تتصل من خارج الموقع؛ والدخول برمز داخل الطلب لا بملفات الارتباط
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Headers', 'content-type');
  if (req.method === 'OPTIONS') return res.status(204).end();
  const fail = (s, code, msg) => res.status(s).json({ ok: false, code, msg });
  if (req.method !== 'POST') return fail(405, 'method', 'طلب غير مدعوم.');
  let q;
  try { q = typeof req.body === 'string' ? JSON.parse(req.body) : req.body; } catch (e) { q = null; }
  if (!q || typeof q !== 'object') return fail(400, 'body', 'طلب غير مقروء.');
  q.pid = crypto.randomBytes(12).toString('hex');
  let sent = false;
  try {
    for (let i = 0; i < 8; i++) {
      const { db, etag } = await read();
      // أول تشغيل: يُنشأ الملف ثم يُعاد حفظه بشرط ETag، فيثبت أن المخزن يقرأ ويكتب قبل أول تسجيل
      if (!etag || !db.ready) {
        if (etag) db.ready = true;
        try { await write(db, etag); } catch (e) { if (!clash(e)) throw e; }
        continue;
      }
      const r = await core.handle(db, q, crypt, Date.now());
      if (r.photo) {
        const f = await get(photoPath(r.photo), { access: 'private', ...TOKEN() });
        if (!f || f.statusCode !== 200) return fail(404, 'photo', 'الصورة غير موجودة.');
        return res.json({ ok: true, photo: 'data:image/jpeg;base64,' + Buffer.from(await new Response(f.stream).arrayBuffer()).toString('base64') });
      }
      if (r.put && !sent) {
        await put(photoPath(r.put.id), Buffer.from(r.put.data, 'base64'), { ...TOKEN(), access: 'private', contentType: 'image/jpeg', addRandomSuffix: false, allowOverwrite: true });
        sent = true;
      }
      if (r.save) {
        try { await write(db, etag); } catch (e) {
          if (!clash(e)) throw e;
          await new Promise(k => setTimeout(k, 60 + Math.random() * 200 * (i + 1)));
          continue;
        }
      }
      if (r.drop && r.drop.length) await del(r.drop.map(photoPath), TOKEN()).catch(e => console.error('rihla photo', e));
      return r.error ? fail(400, r.error.code, r.error.msg) : res.json({ ok: true, ...r.body });
    }
    return fail(409, 'busy', 'الحفظ مزدحم الآن. اضغط مرة أخرى.');
  } catch (e) {
    if (e instanceof core.Stop) return fail(e.code === 'auth' ? 401 : 400, e.code, e.message);
    console.error('rihla', e);
    return fail(500, 'server', 'تعذّر الوصول إلى الخادم. لم يُحفظ شيء، حاول بعد قليل.');
  }
};
