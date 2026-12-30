/* Glow Fitness: يعمل دون إنترنت بآخر نسخة محفوظة، ويجلب الجديد دائمًا حين يتوفر الاتصال */
const V = "gf-v5";
/* ما تحتاجه الصفحة لتظهر كاملة إن انقطع الإنترنت بعد أول زيارة. وملفات السكربت تُقرأ من الصفحة نفسها ببصماتها، فلا تُنزَّل مرتين */
const SHELL = ["manifest.webmanifest", "icons/icon-192.png", "icons/icon-512.png", "icons/apple-touch-icon.png", "icons/favicon-64.png",
  "logo-black.png", "logo-gold.png", "logo-light.png", "media/offers-s.webp", "fonts/kb/markazi-500.woff2", "fonts/kb/markazi-700.woff2",
  "fonts/amiri/amiri-arabic-700-normal.woff2", "fonts/amiri/amiri-latin-700-normal.woff2",
  ...[400, 500, 700, 800].flatMap(w => ["arabic", "latin"].map(k => `fonts/tajawal/files/tajawal-${k}-${w}-normal.woff2`))];

self.addEventListener("install", e => {
  e.waitUntil((async () => {
    const c = await caches.open(V), p = await fetch("./", { cache: "no-cache" });
    if (!p.ok) throw new Error("page " + p.status);
    const js = [...new Set([...(await p.clone().text()).matchAll(/src="([\w-]+\.js\?v=\w+)"/g)].map(m => m[1]))];
    await Promise.all([c.put("./", p.clone()), c.put("index.html", p), c.addAll([...js, ...SHELL])]);
    await self.skipWaiting();
  })());
});
self.addEventListener("activate", e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== V && k.startsWith("gf-")).map(k => caches.delete(k))))
    .then(() => self.clients.claim()));
});

const put = (req, res) => { if (res && (res.ok || res.type === "opaque")) caches.open(V).then(c => c.put(req, res)); };

self.addEventListener("fetch", e => {
  const r = e.request;
  if (r.method !== "GET") return;
  const u = new URL(r.url);
  // قاعدة البيانات والدخول: من الشبكة دائمًا، ولا تُحفظ
  if (/supabase\.co$/.test(u.hostname) || u.pathname.endsWith("confirm.html") || u.pathname.endsWith("admin.html") || u.pathname.endsWith("receipt.html") || u.pathname.endsWith("consent.html") || u.pathname.endsWith("pay.html") || u.pathname.endsWith("link.html") || u.pathname.includes("/training/") || u.pathname.endsWith(".mp4")) return;
  // ملف يحمل بصمته في رابطه (?v=): لا يتغير محتواه، فيُؤخذ من المحفوظ فورًا
  if (u.origin === location.origin && /\.js$/.test(u.pathname) && u.searchParams.has("v")) {
    e.respondWith(caches.match(r).then(m => m || fetch(r).then(res => { put(r, res.clone()); return res; })
      .catch(() => caches.match(r, { ignoreSearch: true }))));
    return;
  }
  // الصفحة: الشبكة أولًا، وإن انقطعت فآخر نسخة محفوظة
  if (r.mode === "navigate" || (u.origin === location.origin && /\.(html|js|webmanifest)$/.test(u.pathname))) {
    e.respondWith(fetch(r).then(res => { put(r, res.clone()); return res; })
      .catch(() => caches.match(r).then(m => m || caches.match("index.html"))));
    return;
  }
  // الخطوط والأيقونات وصور المنتجات: المحفوظ فورًا، ويُحدَّث في الخلفية
  if (u.origin === location.origin || /cloudfront\.net$|fonts\.(gstatic|googleapis)\.com$|jsdelivr\.net$|cdnjs\.cloudflare\.com$/.test(u.hostname)) {
    e.respondWith(caches.match(r).then(m => {
      const net = fetch(r).then(res => { put(r, res.clone()); return res; }).catch(() => m);
      return m || net;
    }));
  }
});
