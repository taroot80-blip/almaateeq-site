// لوحة «مفتاح الإعلانات والخدمات»: استهلاك Google Cloud لكل تطبيق هذا الشهر
// الدخول برمز اللوحة نفسه، ويُتحقق منه عند Supabase (ad_admin_check) كما تفعل اللوحة.
const { read, summarize, month } = require('./_usage');

const SB = 'https://ckounswwbsfbvtwczoqn.supabase.co';
const KEY = 'sb_publishable_5reApMleeJ9PPRSdmAD0MQ_kNlNuECa'; // مفتاح عام منشور أصلًا في صفحة اللوحة

async function adminOk(pass) {
  if (!pass || String(pass).length > 200) return false;
  try {
    const r = await fetch(SB + '/rest/v1/rpc/ad_admin_check', {
      method: 'POST',
      headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_pass: String(pass) }),
    });
    return r.ok && (await r.json()) === true;
  } catch (e) {
    return false;
  }
}

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'GET') return res.status(405).json({ error: 'get_only' });
  if (!(await adminOk(req.headers['x-admin-pass']))) return res.status(401).json({ error: 'bad_pass' });
  const m = /^\d{4}-\d{2}$/.test(String(req.query.month || '')) ? req.query.month : month();
  return res.status(200).json(summarize(await read(m), m));
};
