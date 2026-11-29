// السهل الممتنع لويندوز: يفتح نسخة الموقع فيظهر آخر تحديث دائمًا.
// وبلا إنترنت يقدّم الملفات المدمجة على العنوان نفسه، فتبقى الكتب الأخيرة والإعدادات واحدة في الحالين.
// ويُفتح به أي ملف PDF من «فتح بواسطة» أو بسحبه إلى أيقونته.
const { app, BrowserWindow, protocol, net, shell, Menu } = require('electron');
const path = require('path');
const fs = require('fs');

const LIVE = 'https://www.almaateeq.com/apps/sahl/';
const ROOT = path.join(__dirname, 'app');
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css',
  '.woff2': 'font/woff2', '.woff': 'font/woff', '.ttf': 'font/ttf', '.png': 'image/png', '.svg': 'image/svg+xml',
  '.pdf': 'application/pdf', '.json': 'application/json' };

protocol.registerSchemesAsPrivileged([{ scheme: 'sahlfile', privileges: { standard: true, secure: true, supportFetchAPI: true, corsEnabled: true } }]);
if (!app.requestSingleInstanceLock()) app.quit();

const files = new Map(); let seq = 0;
function pdfArgs(argv) { return argv.slice(1).filter(a => /\.pdf$/i.test(a) && fs.existsSync(a)); }

function bundled(url) {
  let rel = decodeURIComponent(new URL(url).pathname.slice('/apps/sahl/'.length)) || 'index.html';
  if (rel.endsWith('/')) rel += 'index.html';
  const p = path.normalize(path.join(ROOT, rel));
  if (!p.startsWith(ROOT) || !fs.existsSync(p)) return new Response('', { status: 404 });
  return new Response(fs.readFileSync(p), { headers: { 'content-type': MIME[path.extname(p).toLowerCase()] || 'application/octet-stream' } });
}

let win, ready = false; const queue = [];
function openPdf(p) {
  const id = String(++seq); files.set(id, p);
  const js = `window.sahlOpenUrl && window.sahlOpenUrl(${JSON.stringify('sahlfile://open/' + id)}, ${JSON.stringify(path.basename(p))})`;
  if (ready) win.webContents.executeJavaScript(js).catch(() => {}); else queue.push(js);
}

function create() {
  win = new BrowserWindow({
    width: 1280, height: 860, minWidth: 380, minHeight: 600,
    title: 'السهل الممتنع', backgroundColor: '#ffffff',
    icon: path.join(__dirname, 'build', 'icon.ico'), autoHideMenuBar: true,
    webPreferences: { contextIsolation: true, spellcheck: true }
  });
  Menu.setApplicationMenu(null);
  win.webContents.setWindowOpenHandler(({ url }) => { shell.openExternal(url); return { action: 'deny' }; });
  win.webContents.on('will-navigate', (e, url) => { if (!url.startsWith(LIVE)) { e.preventDefault(); shell.openExternal(url); } });
  win.webContents.on('did-finish-load', () => {
    ready = true;
    setTimeout(() => { while (queue.length) win.webContents.executeJavaScript(queue.shift()).catch(() => {}); }, 900);
  });
  win.loadURL(LIVE);
}

app.whenReady().then(() => {
  protocol.handle('https', async (req) => {
    if (req.url.startsWith(LIVE)) {
      try {
        const r = await net.fetch(req, { bypassCustomProtocolHandlers: true });
        if (r.ok) return r;
      } catch (e) { /* بلا إنترنت */ }
      return bundled(req.url);
    }
    return net.fetch(req, { bypassCustomProtocolHandlers: true });
  });
  protocol.handle('sahlfile', (req) => {
    const p = files.get(new URL(req.url).pathname.replace(/^\//, ''));
    if (!p || !fs.existsSync(p)) return new Response('', { status: 404 });
    return new Response(fs.readFileSync(p), { headers: { 'content-type': 'application/pdf', 'access-control-allow-origin': '*' } });
  });
  create();
  pdfArgs(process.argv).forEach(openPdf);
});
app.on('second-instance', (e, argv) => {
  if (win) { if (win.isMinimized()) win.restore(); win.focus(); }
  pdfArgs(argv).forEach(openPdf);
});
app.on('window-all-closed', () => app.quit());
