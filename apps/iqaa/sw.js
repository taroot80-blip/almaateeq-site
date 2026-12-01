/* إيقاع الشعر — يعمل دون إنترنت بعد أول فتح. غيّر الرقم عند كل تحديث. */
const C = 'iqaa-1.2.2';
const FILES = ['./', 'index.html', 'dict.js', 'tasrif.js', 'manifest.webmanifest', 'icon-192.png', 'icon-512.png', 'apple-touch-icon.png',
  'fonts/amiri-400.woff2', 'fonts/amiri-700.woff2', 'fonts/markazi-400.woff2', 'fonts/markazi-600.woff2'];
self.addEventListener('install', e => e.waitUntil(caches.open(C).then(c => c.addAll(FILES)).then(() => self.skipWaiting())));
self.addEventListener('activate', e => e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== C).map(k => caches.delete(k)))).then(() => self.clients.claim())));
self.addEventListener('fetch', e => {
  const r = e.request;
  if (r.method !== 'GET' || new URL(r.url).origin !== location.origin) return;
  e.respondWith(caches.match(r, { ignoreSearch: true }).then(hit => hit || fetch(r).then(res => {
    if (res.ok) { const copy = res.clone(); caches.open(C).then(c => c.put(r, copy)); }
    return res;
  })));
});
