// «مفتاح الإعلانات»: البحث عن تطبيق في Google Play باسمه، ليملأ المشتري اسمه بالعربية والإنجليزية وحزمته دون كتابة
// - للمشترين المسجلين فقط (جلسة Supabase في Authorization: Bearer ...).
// - ?q=اسم التطبيق (أو اسم حزمة، أو رابط صفحته في Google Play)
// - يعيد حتى 6 نتائج: { package, name_ar, name_en, icon, url }
const SB = 'https://ckounswwbsfbvtwczoqn.supabase.co';
const KEY = 'sb_publishable_5reApMleeJ9PPRSdmAD0MQ_kNlNuECa'; // مفتاح عام منشور أصلًا
const PLAY = 'https://play.google.com';
const PKG = /^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$/;
const UA = 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';

async function signedIn(jwt) {
  const r = await fetch(SB + '/auth/v1/user', { headers: { apikey: KEY, Authorization: 'Bearer ' + jwt } });
  return r.ok;
}

async function page(path, hl) {
  const r = await fetch(PLAY + path + (path.includes('?') ? '&' : '?') + 'hl=' + hl + '&gl=KW', {
    headers: { 'User-Agent': UA, 'Accept-Language': hl },
    signal: AbortSignal.timeout(7000),
  });
  if (r.status === 404) return null;
  if (!r.ok) throw new Error('play_' + r.status);
  return r.text();
}

const decode = s => s
  .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(+n))
  .replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
  .replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');

function meta(html, prop) {
  const m = html && html.match(new RegExp('<meta[^>]+property="' + prop + '"[^>]+content="([^"]*)"'));
  return m ? decode(m[1]).trim() : '';
}
// «اسم التطبيق - Apps on Google Play» ← «اسم التطبيق»
const title = html => meta(html, 'og:title').replace(/\s+[-–]\s+[^-–]*Google Play\s*$/i, '').trim().slice(0, 80);

async function details(pkg) {
  const [ar, en] = await Promise.all([page('/store/apps/details?id=' + pkg, 'ar'), page('/store/apps/details?id=' + pkg, 'en')]);
  if (!ar && !en) return null;
  return {
    package: pkg,
    name_ar: title(ar) || title(en),
    name_en: title(en) || title(ar),
    icon: (meta(ar || en, 'og:image') || '').replace(/=s\d+[^/]*$/, '=s96'),
    url: PLAY + '/store/apps/details?id=' + pkg,
  };
}

async function search(q) {
  // اسم حزمة أو رابط صفحة التطبيق: نذهب إليه مباشرة
  const link = q.match(/[?&]id=([A-Za-z][A-Za-z0-9_.]+)/);
  if (link && PKG.test(link[1])) return [link[1]];
  if (PKG.test(q)) return [q];
  const html = await page('/store/search?q=' + encodeURIComponent(q) + '&c=apps', 'ar');
  const ids = [...(html || '').matchAll(/\/store\/apps\/details\?id=([A-Za-z0-9_.]+)/g)].map(m => m[1]).filter(x => PKG.test(x));
  return [...new Set(ids)].slice(0, 6);
}

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'GET') return res.status(405).json({ error: 'get_only' });
  const auth = String(req.headers.authorization || '');
  const jwt = auth.startsWith('Bearer ') ? auth.slice(7) : '';
  if (!jwt || jwt.length > 4000 || !(await signedIn(jwt).catch(() => false))) return res.status(401).json({ error: 'signed_out' });

  const q = String(req.query.q || '').replace(/\s+/g, ' ').trim();
  if (q.length < 2 || q.length > 200) return res.status(400).json({ error: 'bad_query' });

  try {
    const ids = await search(q);
    const found = (await Promise.all(ids.map(id => details(id).catch(() => null)))).filter(Boolean);
    return res.status(200).json({ results: found });
  } catch (e) {
    return res.status(502).json({ error: 'play_unreachable' });
  }
};
