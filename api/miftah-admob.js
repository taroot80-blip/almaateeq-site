// «مفتاح الإعلانات» للمطوّرين: قراءة حساب AdMob الخاص بالمشتري (قراءة فقط)
// - المشتري يرسل جلسته في Supabase (Authorization: Bearer ...)، فلا يقرأ إلا رمزه هو (دالة mf_google_token).
// - سرّ عميل Google في متغيرات Vercel وحدها: MIFTAH_GOOGLE_CLIENT_ID و MIFTAH_GOOGLE_CLIENT_SECRET.
// - لوحة صاحب الموقع (/ads/) ترسل رمزها في X-Admin-Pass بدل الجلسة، فيُقرأ حسابه هو وحده (دالة ad_admob_token).
// الإجراءات: ?action=apps (التطبيقات والوحدات) و ?action=report&days=7 (الأرباح ومرات الظهور لكل تطبيق)
//            و ?action=panel (للوحة /ads/: التطبيقات وحالتها، وأرقام آخر 7 أيام والسبعة التي قبلها)
const crypto = require('crypto');
const SB = 'https://ckounswwbsfbvtwczoqn.supabase.co';
const KEY = 'sb_publishable_5reApMleeJ9PPRSdmAD0MQ_kNlNuECa'; // مفتاح عام منشور أصلًا
const ADMOB = 'https://admob.googleapis.com/v1';

async function refreshToken(jwt) {
  const r = await fetch(SB + '/rest/v1/rpc/mf_google_token', {
    method: 'POST',
    headers: { apikey: KEY, Authorization: 'Bearer ' + jwt, 'Content-Type': 'application/json' },
    body: '{}',
  });
  if (r.status === 401 || r.status === 403) return { error: 'signed_out' };
  if (!r.ok) return { error: 'db' };
  const t = await r.json();
  return t ? { token: t } : { error: 'not_linked' };
}

// صاحب الموقع برمز لوحته: القاعدة لا تعطي الرمز إلا مع بصمة هذا الخادم، فلا يصل إليه متصفح ولو عرف رمز اللوحة
async function ownerToken(pass) {
  const secret = process.env.MIFTAH_GOOGLE_CLIENT_SECRET;
  if (!secret) return { error: 'server_not_ready' };
  const proof = crypto.createHmac('sha256', secret).update('ads-panel-v1').digest('hex');
  const r = await fetch(SB + '/rest/v1/rpc/ad_admob_token', {
    method: 'POST',
    headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' },
    body: JSON.stringify({ p_pass: pass, p_proof: proof }),
  });
  if (r.status === 404) return { error: 'need_sql' };
  if (r.status === 401 || r.status === 403) return { error: 'signed_out' };
  if (!r.ok) return { error: 'db' };
  const t = await r.json();
  return t ? { token: t } : { error: 'not_linked' };
}

async function accessToken(refresh) {
  const id = process.env.MIFTAH_GOOGLE_CLIENT_ID, secret = process.env.MIFTAH_GOOGLE_CLIENT_SECRET;
  if (!id || !secret) return { error: 'server_not_ready' };
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: id, client_secret: secret, refresh_token: refresh, grant_type: 'refresh_token' }),
  });
  const j = await r.json().catch(() => ({}));
  if (!r.ok || !j.access_token) return { error: j.error === 'invalid_grant' ? 'relink' : 'google' };
  return { token: j.access_token };
}

async function g(path, at, body) {
  const r = await fetch(ADMOB + path, {
    method: body ? 'POST' : 'GET',
    headers: { Authorization: 'Bearer ' + at, 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  });
  const j = await r.json().catch(() => null);
  if (!r.ok) { const e = new Error('admob'); e.status = r.status; e.detail = j && j.error && j.error.message; throw e; }
  return j;
}

async function listAll(path, at, field) {
  let out = [], page = '';
  for (let i = 0; i < 10; i++) {
    const j = await g(path + '?pageSize=500' + (page ? '&pageToken=' + encodeURIComponent(page) : ''), at);
    out = out.concat((j && j[field]) || []);
    page = j && j.nextPageToken;
    if (!page) break;
  }
  return out;
}

const ymd = d => ({ year: d.getUTCFullYear(), month: d.getUTCMonth() + 1, day: d.getUTCDate() });

module.exports = async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'GET') return res.status(405).json({ error: 'get_only' });
  const auth = String(req.headers.authorization || '');
  const jwt = auth.startsWith('Bearer ') ? auth.slice(7) : '';
  const pass = String(req.headers['x-admin-pass'] || '');
  if (jwt ? jwt.length > 4000 : (!pass || pass.length > 200)) return res.status(401).json({ error: 'signed_out' });

  const rt = jwt ? await refreshToken(jwt) : await ownerToken(pass);
  if (rt.error) return res.status(rt.error === 'signed_out' ? 401 : 409).json({ error: rt.error });
  const at = await accessToken(rt.token);
  if (at.error) return res.status(at.error === 'relink' ? 409 : 503).json({ error: at.error });

  try {
    const accounts = await g('/accounts', at.token);
    const acc = accounts && accounts.account && accounts.account[0];
    if (!acc) return res.status(404).json({ error: 'no_admob_account' });
    const pub = acc.name; // accounts/pub-XXXX

    if (req.query.action === 'apps') {
      const [apps, units] = await Promise.all([listAll('/' + pub + '/apps', at.token, 'apps'), listAll('/' + pub + '/adUnits', at.token, 'adUnits')]);
      return res.status(200).json({
        publisher: acc.publisherId, currency: acc.currencyCode,
        apps: apps.map(a => ({
          id: a.appId, platform: a.platform,
          name: (a.linkedAppInfo && a.linkedAppInfo.displayName) || (a.manualAppInfo && a.manualAppInfo.displayName) || a.appId,
          store_id: a.linkedAppInfo && a.linkedAppInfo.appStoreId || null,
          units: units.filter(u => u.appId === a.appId).map(u => ({ id: u.adUnitId, name: u.displayName, format: u.adFormat })),
        })),
      });
    }

    if (req.query.action === 'report') {
      const days = Math.min(90, Math.max(1, parseInt(req.query.days, 10) || 7));
      const end = new Date(), start = new Date(Date.now() - (days - 1) * 864e5);
      const rows = await g('/' + pub + '/networkReport:generate', at.token, {
        reportSpec: {
          dateRange: { startDate: ymd(start), endDate: ymd(end) },
          dimensions: ['APP'],
          metrics: ['ESTIMATED_EARNINGS', 'IMPRESSIONS', 'CLICKS'],
          localizationSettings: { currencyCode: acc.currencyCode || 'USD' },
        },
      });
      const list = (Array.isArray(rows) ? rows : []).filter(x => x.row).map(x => {
        const d = x.row.dimensionValues.APP || {}, m = x.row.metricValues || {};
        return {
          app_id: d.value, name: d.displayLabel || d.value,
          earnings: Number((m.ESTIMATED_EARNINGS && m.ESTIMATED_EARNINGS.microsValue) || 0) / 1e6,
          impressions: Number((m.IMPRESSIONS && m.IMPRESSIONS.integerValue) || 0),
          clicks: Number((m.CLICKS && m.CLICKS.integerValue) || 0),
        };
      });
      return res.status(200).json({ days, currency: acc.currencyCode, rows: list });
    }

    if (req.query.action === 'panel') {
      const DAYS = 7, day = n => new Date(Date.now() - n * 864e5);
      const key = d => d.toISOString().slice(0, 10).replace(/-/g, '');
      const dates = Array.from({ length: DAYS }, (_, i) => key(day(DAYS - 1 - i))); // من الأقدم إلى اليوم
      const [apps, raw] = await Promise.all([
        listAll('/' + pub + '/apps', at.token, 'apps'),
        g('/' + pub + '/networkReport:generate', at.token, {
          reportSpec: {
            dateRange: { startDate: ymd(day(DAYS * 2 - 1)), endDate: ymd(day(0)) },
            dimensions: ['DATE', 'APP'],
            metrics: ['ESTIMATED_EARNINGS', 'IMPRESSIONS', 'CLICKS', 'AD_REQUESTS', 'MATCHED_REQUESTS'],
            localizationSettings: { currencyCode: acc.currencyCode || 'USD' },
          },
        }),
      ]);
      const zero = () => ({ earnings: 0, impressions: 0, clicks: 0, requests: 0, matched: 0 });
      const out = new Map(apps.map(a => [a.appId, {
        id: a.appId, platform: a.platform, state: a.appApprovalState || null,
        name: (a.linkedAppInfo && a.linkedAppInfo.displayName) || (a.manualAppInfo && a.manualAppInfo.displayName) || a.appId,
        store_id: (a.linkedAppInfo && a.linkedAppInfo.appStoreId) || null,
        cur: zero(), prev: zero(), days: dates.map(() => 0), last: null,
      }]));
      for (const x of Array.isArray(raw) ? raw : []) {
        if (!x.row) continue;
        const d = x.row.dimensionValues || {}, m = x.row.metricValues || {}, id = d.APP && d.APP.value, date = d.DATE && d.DATE.value;
        if (!id || !date) continue;
        // تطبيق حُذف من الحساب وبقيت أرقامه: يدخل في المجموع حتى يطابق AdMob
        if (!out.has(id)) out.set(id, { id, platform: null, state: null, name: d.APP.displayLabel || id, store_id: null, gone: true, cur: zero(), prev: zero(), days: dates.map(() => 0), last: null });
        const a = out.get(id), t = date >= dates[0] ? a.cur : a.prev, n = k => Number((m[k] && m[k].integerValue) || 0);
        const imp = n('IMPRESSIONS');
        t.earnings += Number((m.ESTIMATED_EARNINGS && m.ESTIMATED_EARNINGS.microsValue) || 0) / 1e6;
        t.impressions += imp; t.clicks += n('CLICKS'); t.requests += n('AD_REQUESTS'); t.matched += n('MATCHED_REQUESTS');
        const i = dates.indexOf(date); if (i >= 0) a.days[i] += imp;
        if (imp && (!a.last || date > a.last)) a.last = date;
      }
      return res.status(200).json({ publisher: acc.publisherId, currency: acc.currencyCode, dates, apps: [...out.values()] });
    }
    return res.status(400).json({ error: 'bad_action' });
  } catch (e) {
    const code = e.status === 401 ? 'relink' : e.status === 403 ? 'admob_denied' : e.status === 404 ? 'no_admob_account' : 'admob';
    return res.status(e.status === 403 ? 403 : e.status === 404 ? 404 : e.status === 401 ? 409 : 502).json({ error: code, detail: e.detail || null });
  }
};
