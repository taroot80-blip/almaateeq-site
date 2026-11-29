// البوصلة السلوكية لويندوز: يفتح نسخة الموقع فيظهر آخر تحديث دائمًا.
// وبلا إنترنت يقدّم النسخة المدمجة على العنوان نفسه، فتبقى البيانات المحفوظة واحدة في الحالين.
const { app, BrowserWindow, protocol, net, shell, Menu } = require('electron');
const path = require('path');
const fs = require('fs');

const LIVE = 'https://www.almaateeq.com/apps/bawsala/';
const LOCAL = path.join(__dirname, 'app', 'index.html');

if (!app.requestSingleInstanceLock()) app.quit();

function isPage(u) {
  return u === LIVE || u.startsWith(LIVE + 'index.html') || u.startsWith(LIVE + '?') || u.startsWith(LIVE + '#');
}

function bundled() {
  return new Response(fs.readFileSync(LOCAL), { headers: { 'content-type': 'text/html; charset=utf-8' } });
}

let win;
function create() {
  win = new BrowserWindow({
    width: 1280, height: 860, minWidth: 380, minHeight: 600,
    title: 'البوصلة السلوكية', backgroundColor: '#eef7f8',
    icon: path.join(__dirname, 'build', 'icon.ico'), autoHideMenuBar: true,
    webPreferences: { contextIsolation: true, spellcheck: true }
  });
  Menu.setApplicationMenu(null);
  win.webContents.setWindowOpenHandler(({ url }) => { shell.openExternal(url); return { action: 'deny' }; });
  win.webContents.on('will-navigate', (e, url) => { if (!url.startsWith(LIVE)) { e.preventDefault(); shell.openExternal(url); } });
  win.webContents.session.setSpellCheckerLanguages(['ar']);
  win.loadURL(LIVE);
}

app.whenReady().then(() => {
  protocol.handle('https', async (req) => {
    if (isPage(req.url)) {
      try {
        const r = await net.fetch(req, { bypassCustomProtocolHandlers: true });
        if (r.ok) return r;
      } catch (e) { /* بلا إنترنت */ }
      return bundled();
    }
    return net.fetch(req, { bypassCustomProtocolHandlers: true });
  });
  create();
});
app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
app.on('window-all-closed', () => app.quit());
