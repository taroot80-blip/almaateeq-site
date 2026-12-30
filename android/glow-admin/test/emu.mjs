// تجربة تطبيق الإدارة على هاتف افتراضي، على اللوحة الحية دون دخول، ودون كتابة أي شيء في قاعدة البيانات
import { execFileSync } from "node:child_process";
import { writeFileSync } from "node:fs";
const P = "app.glowfitness.admin", APK = process.argv[2];
const adb = (...a) => { try { return execFileSync("adb", a, { encoding: "utf8", timeout: 60000, maxBuffer: 1e8 }).trim(); } catch (e) { return "ERR " + (e.stdout || e.message); } };
const sh = c => adb("shell", c), wait = s => new Promise(r => setTimeout(r, s * 1000));
const snap = n => { try { writeFileSync(`shots/${n}.png`, execFileSync("adb", ["exec-out", "screencap", "-p"], { maxBuffer: 1e8 })); } catch (e) { console.log("no shot", n); } };
const topA = () => (/ActivityRecord\{\S+ \S+ (\S+)/.exec(sh("dumpsys activity activities | grep -m1 topResumedActivity")) || [])[1] || "?";
let bad = 0; const ok = (n, v, x = "") => { if (!v) bad++; console.log(`${v ? "PASS" : "FAIL"} ${n} ${x}`); };
const pages = async () => { const pid = sh(`pidof ${P}`); adb("forward", "tcp:9333", `localabstract:webview_devtools_remote_${pid}`); return (await (await fetch("http://127.0.0.1:9333/json")).json()).filter(x => x.type === "page"); };
async function ev(code, gesture = true, pick = l => l.find(x => /admin/.test(x.url)) || l[0]) {
  const pg = pick(await pages()); const ws = new WebSocket(pg.webSocketDebuggerUrl.replace(/\/\/[^/]+/, "//127.0.0.1:9333"));
  await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
  const res = await new Promise((r, j) => { ws.onmessage = m => { const d = JSON.parse(m.data); if (d.id === 1) r(d); }; setTimeout(() => j(Error("cdp timeout")), 30000); ws.send(JSON.stringify({ id: 1, method: "Runtime.evaluate", params: { expression: code, userGesture: gesture, awaitPromise: true, returnByValue: true } })); });
  ws.close(); if (res.result?.exceptionDetails) return "EXC " + (res.result.exceptionDetails.exception?.description || "").slice(0, 300);
  return res.result?.result?.value;
}
const open = async () => { sh(`am start -n ${P}/.MainActivity`); await wait(3); };
const tapText = async re => { sh("uiautomator dump /sdcard/u.xml"); const x = sh("cat /sdcard/u.xml"); for (const m of x.matchAll(/<node [^>]*>/g)) { const t = /text="([^"]*)"/.exec(m[0])?.[1] || "", b = /bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"/.exec(m[0]); if (re.test(t) && b) { sh(`input tap ${(+b[1] + +b[3]) >> 1} ${(+b[2] + +b[4]) >> 1}`); return t; } } return ""; };
const ONLY = process.env.ONLY && new RegExp(process.env.ONLY);
const step = async (n, f) => { if (ONLY && !ONLY.test(n)) return; try { await f(); } catch (e) { ok(n, false, String(e).slice(0, 200)); } };

console.log("sdk", sh("getprop ro.build.version.sdk"), "| webview", sh("dumpsys webviewupdate | grep -m1 'Current WebView'"));
console.log(adb("install", "-r", APK)); adb("logcat", "-c");
sh("cmd uimode night no");
await open(); await wait(12);
await step("open", async () => {
  ok("opens the panel", topA().startsWith(P), topA());
  ok("live address", (await ev("location.href")) === "https://glowfitness.app/admin.html", await ev("location.href"));
  ok("sign-in form", await ev("!!document.querySelector('#lf #lP')"));
  ok("bridge", await ev("window.__glowShim===1&&typeof navigator.share==='function'"));
  ok("stays signed in by default (shared box off)", (await ev("document.querySelector('#lS').checked")) === false);
  snap("01-login");
});
await step("keyboard", async () => { await ev("document.querySelector('#lP').focus()"); const b = JSON.parse(await ev("JSON.stringify((r=>[r.x+r.width/2,r.y+r.height/2,devicePixelRatio])(document.querySelector('#lP').getBoundingClientRect()))")); sh(`input tap ${Math.round(b[0] * b[2])} ${Math.round(b[1] * b[2] + 130)}`); await wait(3); snap("02-keyboard"); console.log("ime", sh("dumpsys input_method | grep -m1 mInputShown")); });
await step("skin", async () => { await ev("document.querySelector('#skB').click()"); await wait(1); snap("03-dark"); ok("dark look", (await ev("document.documentElement.dataset.skin")) === "bunni"); await ev("document.querySelector('#skB').click()"); });
const look = () => ev("document.documentElement.dataset.skin+'|'+localStorage.getItem('gf-admin-look')+'|'+document.querySelector('#glowAuto').getAttribute('aria-pressed')");
const nightTo = async v => { sh(`cmd uimode night ${v}`); await wait(4); };
const is = async (n, w) => { const g = await look(); ok(n, g === w, g); };
await step("day and night", async () => {
  await is("the panel's own button fixes the look by hand", "bardi|bardi|false");
  await nightTo("yes"); await is("fixed look ignores the phone", "bardi|bardi|false"); await nightTo("no");
  await ev("document.querySelector('#skB').click()"); await wait(7); /* يكتب أندرويد الاختيار على القرص بعد ثوانٍ */ sh(`am force-stop ${P}`); await open(); await wait(8); await is("fixed look kept after reopening", "bunni|bunni|false"); snap("n1-manual-dark-on-day-phone");
  await ev("document.querySelector('#glowAuto').click()"); await wait(1); await is("Auto returns to the phone (day)", "bardi|bardi|true"); snap("n2-auto-day");
  await ev("window.__keep=1;document.querySelector('#lE').value='abc';modal('<h2>مفتوحة</h2>')&&1");
  await nightTo("yes"); await is("phone goes dark while open", "bunni|bunni|true"); ok("nothing typed or open is lost", await ev("window.__keep===1&&document.querySelector('#lE').value==='abc'&&!!document.querySelector('.modal')")); snap("n3-auto-night");
  await ev("document.querySelector('.modal [data-x]').click()"); await wait(1);
  ok("other pages get the mode too", (await ev("matchMedia('(prefers-color-scheme: dark)').matches")) === true);
  await nightTo("no"); await is("phone goes light while open", "bardi|bardi|true");
  sh("input keyevent 3"); await wait(2); await nightTo("yes"); await open(); await wait(3); await is("switched while in the background", "bunni|bunni|true"); snap("n4-from-background");
  sh(`am force-stop ${P}`); await nightTo("no"); await open(); await wait(8); await is("opens light on a light phone", "bardi|bardi|true");
  sh(`am force-stop ${P}`); await nightTo("yes"); await open(); await wait(8); await is("opens dark on a dark phone", "bunni|bunni|true");
  await ev("setLang('en')"); await wait(7); ok("English label", (await ev("document.querySelector('#glowAuto').textContent")) === "Auto"); snap("n5-english"); await ev("setLang('ar')"); await wait(7);
  sh("wm size 1080x2340; wm density 480"); await wait(4); await ev("document.querySelector('#whoBox').hidden=false"); await wait(1); snap("n6-narrow-signed-in-header"); ok("no sideways scroll at 360", await ev("document.documentElement.scrollWidth<=innerWidth"), await ev("innerWidth")); sh("wm size reset; wm density reset"); await wait(4);
  sh("svc wifi disable; svc data disable"); await wait(4); await ev("location.reload()"); await wait(4); snap("n7-offline-night"); await nightTo("no"); snap("n8-offline-day"); sh("svc wifi enable; svc data enable"); await wait(20); await is("back online in the day look", "bardi|bardi|true");
});
await step("download", async () => {
  await ev(`(()=>{const a=document.createElement("a");a.href=URL.createObjectURL(new Blob(["\\ufeffالاسم,العدد\\nتجربة,1"],{type:"text/csv;charset=utf-8"}));a.download="glow-تجربة.csv";a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000)})()`); await wait(3); snap("04-saved");
  await ev(`(()=>{const b=new Blob([JSON.stringify({x:"ن".repeat(9e6)})],{type:"application/json"}),a=document.createElement("a");a.href=URL.createObjectURL(b);a.download="glow-backup.json";document.body.append(a);a.click();a.remove();window.__size=b.size})()`); await wait(15);
  const l = sh("ls -l /sdcard/Download"), size = await ev("window.__size"); console.log(l); ok("CSV saved", l.includes("glow-تجربة.csv")); ok("18 MB JSON saved whole", l.includes(String(size)) && l.includes("glow-backup.json"), size);
});
await step("popup to WhatsApp", async () => {
  await ev(`(async()=>{const w=window.open("about:blank","_blank");await new Promise(r=>setTimeout(r,1500));try{w.opener=null}catch(e){}w.location.href="https://wa.me/966500000000?text="+encodeURIComponent("تجربة")})()`); await wait(5);
  ok("wa.me leaves the app", !topA().startsWith(P), topA()); snap("05-wa"); await open(); ok("hidden window closed", (await pages()).length === 1, (await pages()).length);
  await ev(`(()=>{const a=document.createElement("a");a.href="https://wa.me/966500000000";a.target="_blank";a.rel="noopener";document.body.append(a);a.click();a.remove()})()`); await wait(4);
  ok("wa.me link leaves the app", !topA().startsWith(P), topA()); await open(); ok("window closed", (await pages()).length === 1);
});
await step("page over the panel", async () => {
  await ev(`(()=>{const a=document.createElement("a");a.href="pay.html?preview=1";a.target="_blank";a.rel="noopener";document.body.append(a);a.click();a.remove()})()`); await wait(7); snap("06-pay-preview");
  ok("opens inside", topA().startsWith(P) && (await pages()).some(p => /pay\.html/.test(p.url)), (await pages()).map(p => p.url).join(" ")); sh("input keyevent 4"); await wait(3); ok("back closes it", (await pages()).length === 1 && topA().startsWith(P));
});
await step("back closes a dialog", async () => { await ev(`modal("<h2>تجربة</h2>")&&1`); sh("input keyevent 4"); await wait(2); ok("dialog closed, app stays", (await ev("!document.querySelector('.modal')")) && topA().startsWith(P)); });
await step("copy", async () => { ok("copy", (await ev("navigator.clipboard.writeText('نص').then(()=>'ok')")) === "ok"); await wait(1); });
await step("share", async () => { console.log("share", await ev(`(async()=>{const b=await adImage("تجربة المشاركة\\nGlow Fitness");await navigator.share({files:[new File([b],"glow-fitness.png",{type:"image/png"})],text:"نص الإعلان"});return b.size})()`)); await wait(5); snap("07-share"); ok("share window", !topA().startsWith(P), topA()); sh("input keyevent 4"); await wait(2); await open(); });
await step("print", async () => {
  console.log("stats", await ev(`(async()=>{ROLE="owner";REQ=[];MEM=[];ENT=[];TAB="st";draw();await new Promise(r=>setTimeout(r,4000));const fk=()=>new Proxy(function(){},{get:(t,k)=>k==="then"?(ok=>ok({data:[],error:null})):fk(),apply:()=>fk()});window.GlowStats.mount(document.querySelector("#pane"),{db:{from:()=>fk(),rpc:()=>fk()},PK});await new Promise(r=>setTimeout(r,2500));const d=document.querySelector("[data-demo]");d&&d.click();await new Promise(r=>setTimeout(r,2500));return !!d})()`)); snap("08-stats");
  console.log("print", await ev(`(()=>{window.__ap=0;addEventListener("afterprint",()=>window.__ap++);const b=document.querySelector("[data-prall]");b?b.click():print();return !!b})()`)); await wait(14); snap("09-print");
  ok("print window", /print/i.test(topA()), topA()); const during = await ev("window.__ap"); sh("input keyevent 4"); await wait(3); if (/print/i.test(topA())) { sh("input keyevent 4"); await wait(3); } ok("page restored only after printing ends", during === 0 && (await ev("window.__ap")) === 1, `${during}/${await ev("window.__ap")}`);
  await ev("location.reload()"); await wait(8);
});
await step("files", async () => {
  await ev(`(()=>{const i=document.createElement("input");i.type="file";i.accept="image/*";i.multiple=true;i.id="tI";document.body.append(i);i.click()})()`); await wait(5); snap("10-picture-chooser"); ok("picture chooser", !topA().startsWith(P), topA()); sh("input keyevent 4"); await wait(3); if (!topA().startsWith(P)) sh("input keyevent 4"); await wait(1);
  await ev(`(()=>{const i=document.createElement("input");i.type="file";i.accept=".json,application/json";i.onchange=async()=>{window.__got=i.files[0].name+"|"+i.files[0].size+"|"+(await i.files[0].text()).length};document.body.append(i);i.click()})()`); await wait(6); snap("11-file-chooser");
  let t = await tapText(/glow-backup/); if (!t) { await tapText(/^(Files|Media picker|Downloads)$/); await wait(3); t = await tapText(/glow-backup/); } await wait(5); snap("12-picked"); const g = await ev("window.__got||''"); ok("backup file reaches the page", /^glow-backup\.json\|\d{8}/.test(g), `${t} ${g}`); await open();
});
await step("rotation", async () => { await ev("window.__keep=1"); sh("settings put system accelerometer_rotation 0; settings put system user_rotation 1"); await wait(5); snap("13-landscape"); ok("turns without reloading", (await ev("window.__keep===1&&innerWidth>innerHeight"))); sh("settings put system user_rotation 0"); await wait(4); });
await step("video", async () => { /* رسالة أندرويد عن ملء الشاشة تظهر أول مرة وتأخذ زر الرجوع */ sh("settings put secure immersive_mode_confirmations confirmed"); await ev(`location.href="training/"`); await wait(8); snap("14-training"); const any = l => l[0]; console.log("video", await ev(`(async()=>{const v=document.querySelector("video");if(!v){const d=document.createElement("div");d.textContent="full";document.body.append(d);await d.requestFullscreen();return "div"}await v.requestFullscreen();return "full"})()`, true, any)); await wait(3); snap("15-full"); sh("input keyevent 4"); await wait(2); ok("back leaves full screen", !(await ev("!!document.fullscreenElement", true, any)) && topA().startsWith(P)); sh("input keyevent 4"); await wait(5); ok("back to the panel", /admin\.html/.test((await pages())[0].url), (await pages())[0].url); });
await step("kept after closing", async () => { await ev("localStorage.setItem('gf-test','1')"); await wait(3); sh("input keyevent 4"); await wait(2); ok("back leaves the app", !topA().startsWith(P), topA()); snap("16-home"); sh(`am force-stop ${P}`); await open(); await wait(7); ok("storage kept", (await ev("localStorage.getItem('gf-test')")) === "1"); });
await step("offline", async () => {
  sh("svc wifi disable; svc data disable"); await wait(4); await ev("location.reload()"); await wait(5); snap("17-offline"); sh("uiautomator dump /sdcard/u.xml"); const x = sh("cat /sdcard/u.xml"); ok("offline page", /إعادة المحاولة|Try again/.test(x));
  sh(`am force-stop ${P}`); await open(); await wait(3); snap("18-offline-start"); sh("svc wifi enable; svc data enable"); await wait(25); snap("19-back-online"); ok("opens by itself when back", await ev("!!document.querySelector('#lf')"));
});
await step("release build", async () => { if (!process.argv[3]) return; adb("uninstall", P); console.log(adb("install", process.argv[3])); await open(); await wait(12); snap("20-release"); ok("release build opens", topA().startsWith(P) && sh("dumpsys package " + P + " | grep versionName").includes("1.1"), topA()); });
const log = adb("logcat", "-d"); ok("no crash", !log.includes("FATAL EXCEPTION"), (log.match(/FATAL EXCEPTION[\s\S]{0,900}/) || [""])[0]);
console.log(bad ? `${bad} FAILED` : "ALL PASS"); process.exit(bad ? 1 : 0);
