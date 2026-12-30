// فحص صِلة على المحاكي: يفتح التطبيق على الصفحة الحية دون أن يكتب فيها شيئًا، ويجرّب ما يضيفه التطبيق
import { execSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
mkdirSync('shots', { recursive: true });
const ID = 'com.almaateeq.sila', wait = s => new Promise(r => setTimeout(r, s * 1000));
const adb = (c, o = {}) => { try { return execSync('adb ' + c, { encoding: o.bin ? 'buffer' : 'utf8', maxBuffer: 5e7, timeout: 40000 }); } catch (e) { if (o.must) throw e; return String(e.stdout || '') + String(e.stderr || ''); } };
const shot = n => writeFileSync(`shots/${n}.png`, adb('exec-out screencap -p', { bin: true }));
const start = () => adb(`shell am start -W -n ${ID}/.MainActivity`);
const top = () => (adb('shell dumpsys activity activities').match(/(?:topResumedActivity|mResumedActivity|ResumedActivity)[=:].*/) || [''])[0];
const started = () => adb('logcat -d -s ActivityTaskManager:I').split('\n').filter(l => /START u0/.test(l)).join('\n');
const clear = () => adb('logcat -c');
const res = []; const ok = (n, v, x = '') => { res.push(`${v ? 'PASS' : 'FAIL'}  ${n}${x ? '  | ' + String(x).replace(/\s+/g, ' ').slice(0, 260) : ''}`); console.log(res.at(-1)); writeFileSync('shots/results.txt', res.join('\n') + '\n'); };
setTimeout(() => { ok('انتهى وقت الفحص', false); shot('98-timeout'); process.exit(1); }, 8 * 60000).unref();

let id = 0;
async function page() {
  for (let k = 0; k < 6; k++) {
    try {
      const pid = adb(`shell pidof ${ID}`).trim().split(' ')[0];
      adb('forward --remove-all'); adb(`forward tcp:9333 localabstract:webview_devtools_remote_${pid}`);
      const l = await (await fetch('http://127.0.0.1:9333/json')).json(); const t = l.find(x => x.type === 'page');
      if (t) {
        const ws = new WebSocket(t.webSocketDebuggerUrl); await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
        return { url: t.url, close: () => ws.close(), run: e => new Promise((r, j) => { const n = ++id; const f = m => { const d = JSON.parse(m.data); if (d.id !== n) return; ws.removeEventListener('message', f); r(d.result?.exceptionDetails ? 'ERR ' + JSON.stringify(d.result.exceptionDetails).slice(0, 300) : d.result?.result?.value); }; ws.addEventListener('message', f); setTimeout(() => j(new Error('cdp timeout ' + e.slice(0, 60))), 12000).unref(); ws.send(JSON.stringify({ id: n, method: 'Runtime.evaluate', params: { expression: e, userGesture: true, awaitPromise: true, returnByValue: true } })); }) };
      }
    } catch (e) { }
    await wait(1.5);
  }
  throw new Error('no page');
}
const ev = async e => { const p = await page(); try { return await p.run(e); } finally { p.close(); } };
const until = async (e, s = 40) => { let v; const end = Date.now() + s * 1000; while (Date.now() < end) { try { v = await ev(e); if (v) return v; } catch (x) { } await wait(1); } return v; };
const link = h => `(()=>{const a=document.createElement('a');a.href=${JSON.stringify(h)};a.target='_blank';a.rel='noopener';document.body.appendChild(a);a.click();a.remove();return 1})()`;
const home = async () => { for (let k = 0; k < 3 && !top().includes(ID); k++) { adb('shell input keyevent 4'); await wait(1.5); } if (!top().includes(ID)) start(); await wait(1); };
const ui = re => { adb('shell uiautomator dump /sdcard/u.xml'); const x = adb('shell cat /sdcard/u.xml'); const n = [...x.matchAll(/<node [^>]*>/g)].map(m => m[0]).find(m => re.test((m.match(/ text="([^"]*)"/) || [])[1] || '') || re.test((m.match(/content-desc="([^"]*)"/) || [])[1] || '')); if (!n) return { all: [...x.matchAll(/(?: text|content-desc)="([^"]+)"/g)].map(m => m[1]).join(' / ') }; const b = n.match(/bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/).slice(1).map(Number); return { x: (b[0] + b[2]) / 2 | 0, y: (b[1] + b[3]) / 2 | 0 }; };
const tap = p => adb(`shell input tap ${p.x} ${p.y}`);

try {
  adb('shell settings put global hidden_api_policy 1'); adb('shell svc power stayon true'); adb('shell wm dismiss-keyguard');
  ok('تثبيت النسخة الأولى', /Success/.test(adb('install out/check-1.apk')));
  clear(); start(); await wait(1.2); shot('01-splash');
  const live = await until(`!!document.querySelector('#fam') && location.href`); await wait(2); shot('02-home');
  ok('تفتح الصفحة الحية وشاشة الرمز العائلي', /almaateeq\.com\/apps\/maateeq/.test(String(live)), live);
  ok('جسر الهاتف محقون', await ev(`window.__sila===1 && / SilaApp\\/1$/.test(navigator.userAgent)`), await ev('navigator.userAgent'));
  await ev(`localStorage.setItem('sila_ci','kept')`);

  clear(); await ev(link('https://wa.me/?text=ci')); await wait(3); ok('رابط واتساب يخرج من التطبيق', /VIEW.*wa\.me/.test(started()), started()); shot('03-whatsapp'); await home();
  ok('والصفحة بقيت مكانها', /apps\/maateeq/.test(await ev('location.href')));
  clear(); await ev(link('tel:+96500000000')); await wait(3); ok('رابط الاتصال يخرج إلى الهاتف', /VIEW.*tel:/.test(started()), started()); await home();
  clear(); await ev(`location.href='https://almaateeq.com/bawsala'`); await wait(3); ok('بقية الموقع لا تُفتح داخل التطبيق', /VIEW.*almaateeq/.test(started()) && /apps\/maateeq/.test(await ev('location.href')), started()); await home();

  clear(); await ev(`(async()=>{const c=document.createElement('canvas');c.width=c.height=300;const x=c.getContext('2d');x.fillStyle='#24553f';x.fillRect(0,0,300,300);const b=await new Promise(r=>c.toBlob(r,'image/jpeg'));const f=new File([b],'TA-1.jpg',{type:'image/jpeg'});if(!navigator.canShare({files:[f]}))return 0;await navigator.share({files:[f],text:'فحص'});return 1})()`);
  await wait(4); ok('مشاركة صورة مع نصها', /CHOOSER/.test(started()), started()); shot('04-share'); await home();
  await ev(`(async()=>{const c=document.createElement('canvas');c.width=c.height=50;const b=await new Promise(r=>c.toBlob(r,'image/jpeg'));const a=document.createElement('a');a.href=URL.createObjectURL(b);a.download='sila-ci.jpg';document.body.appendChild(a);a.click();a.remove();return 1})()`);
  await wait(3); const f = adb('shell ls -l /sdcard/Download/'); ok('حفظ صورة في التنزيلات', /sila-ci\.jpg/.test(f), f);
  clear(); await ev(`window.print()`); await wait(6); ok('الطباعة تفتح', /PRINT|printspooler/i.test(started() + top()), top()); shot('05-print'); await home();

  // اختيار صورة ورفعها إلى الصفحة: من المعرض، ثم من الكاميرا
  const input = n => `(()=>{let i=document.createElement('input');i.type='file';i.accept='image/*';i.multiple=true;i.onchange=()=>{const f=i.files[0];const r=new FileReader();r.onload=()=>window.${n}=i.files.length+' '+f.type+' '+r.result.byteLength;r.readAsArrayBuffer(f)};document.body.appendChild(i);i.click();return 1})()`;
  clear(); await ev(input('gal')); await wait(4); shot('06-chooser'); ok('يعرض المعرض والكاميرا', /CHOOSER/.test(started()), ui(/zzz/).all);
  let p = ui(/^(files|photos|media picker|documents)$/i); if (p.x) { tap(p); await wait(5); } shot('07-gallery');
  // المنتقي قد يبطئ في إظهار زر «Done»، فننتظره ونعيد لمس الصورة إن لم تُحدَّد
  for (let k = 0; k < 8 && !top().includes(ID); k++) {
    const done = ui(/^(select|open|done|add)\b/i); if (done.x) { tap(done); await wait(3); continue; }
    if (k % 3 === 0) { p = ui(/sila-ci|^photo taken/i); if (p.x) tap(p); }
    await wait(3);
  }
  shot('07b-picked');
  let got = top().includes(ID) ? await until('window.gal', 15) : ''; ok('صورة من المعرض تصل إلى الصفحة', /^1 image/.test(String(got)), got || ui(/zzz/).all); await home();
  clear(); await ev(input('cam')); await wait(4); p = ui(/^camera/i); if (p.x) { tap(p); await wait(8); shot('08-camera');
    for (const r of [/^(while using|allow|only this time|next|got it|ok|turn on)/i, /^(while using|allow|next|got it|ok|no thanks)/i]) { const q = ui(r); if (q.x) { tap(q); await wait(3); } }
    let s = ui(/shutter/i); if (s.x) tap(s); else adb('shell input keyevent 27'); await wait(6); shot('09-shot'); let d = ui(/^(done|ok|save)$/i); if (d.x) tap(d); await wait(5); }
  got = top().includes(ID) ? await until('window.cam', 15) : ''; ok('صورة من الكاميرا تصل إلى الصفحة', /^1 image/.test(String(got)), got || ui(/zzz/).all); await home(); shot('10-after');

  await ev(`(()=>{window.popped=0;addEventListener('popstate',()=>window.popped++);history.pushState({modal:1},'');return 1})()`);
  adb('shell input keyevent 4'); await wait(2); ok('زر الرجوع يغلق النافذة لا التطبيق', top().includes(ID) && await ev('window.popped') === 1, top());

  adb(`shell am force-stop ${ID}`);
  ok('النسخة الثانية تُثبَّت فوق الأولى', /Success/.test(adb('install -r out/check-2.apk')) && /versionCode=2 /.test(adb(`shell dumpsys package ${ID}`)));
  await wait(4); start(); await until(`!!document.querySelector('#fam')`); ok('المحفوظ في الجهاز باقٍ بعد التحديث', await ev(`localStorage.getItem('sila_ci')`) === 'kept');

  adb(`shell am force-stop ${ID}`); adb('shell svc wifi disable'); adb('shell svc data disable'); await wait(5);
  start(); await wait(6); shot('11-offline'); ok('شاشة الانقطاع بلا إنترنت', /offline\.html/.test(await ev('location.href')));
  adb('shell svc wifi enable'); adb('shell svc data enable'); await wait(15); await ev(`document.getElementById('r').click()`);
  ok('إعادة المحاولة تفتح الصفحة', await until(`/almaateeq/.test(location.host) && !!document.querySelector('#fam')`)); await wait(2); shot('12-back-online');
  adb('shell input keyevent 4'); await wait(2); ok('الرجوع من الصفحة الأولى يخرج', !top().includes(ID), top());

  adb('shell cmd uimode night yes'); clear();
  ok('نسخة النشر تُثبَّت فوقها', /Success/.test(adb('install -r out/sila.apk'))); await wait(4); start(); await wait(14); // مهلة حتى ينهي النظام استبدال الحزمة
  shot('13-release-night');
  ok('نسخة النشر تعمل', !!adb(`shell pidof ${ID}`).trim() && top().includes(ID)); 
  const dbg = f => execSync(`unzip -p ${f} 'classes*.dex' | grep -c setWebContentsDebuggingEnabled || true`, { encoding: 'utf8' }).trim() !== '0';
  ok('نسخة النشر بلا باب الفحص', dbg('out/check-1.apk') && !dbg('out/sila.apk'));
  ok('لا انهيار', !/FATAL EXCEPTION/.test(adb('logcat -d -s AndroidRuntime:E')), adb('logcat -d -s AndroidRuntime:E'));
} catch (e) { ok('توقف الفحص', false, e.stack); shot('99-stopped'); }
writeFileSync('shots/log.txt', adb('logcat -d -t 1500')); writeFileSync('shots/results.txt', res.join('\n') + '\n');
process.exit(res.some(r => r.startsWith('FAIL')) ? 1 : 0);
