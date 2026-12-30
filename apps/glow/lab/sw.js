/* مختبر قياس: يحاكي شبكة هاتف بطيئة (زمن ذهاب وإياب وسرعة تنزيل محددان) على نسخ المنصة، وبيانات اللوحة هنا وهمية كلها */
let CFG={rtt:150,kbps:1600,srv:120},LOG=[],CONN={},t0=0,Q=[],busy=false;
const RAW=new Map();
self.addEventListener("install",()=>self.skipWaiting());
self.addEventListener("activate",e=>e.waitUntil(self.clients.claim()));
self.addEventListener("message",e=>{const m=e.data;if(m.cmd==="reset"){CFG=Object.assign({rtt:150,kbps:1600,srv:120},m.cfg||{});TICK=0;LOG=[];CONN={};Q.length=0;line=0;t0=performance.now();e.ports[0].postMessage("ok")}else if(m.cmd==="tick")e.ports[0].postMessage(Math.round(TICK));else if(m.cmd==="log")e.ports[0].postMessage(Object.assign(LOG,{}))});
/* مؤقتات المتصفح تتأخر حتى ثانية حين تكون النافذة خلف غيرها، فالانتظار هنا بالساعة نفسها */
const MC=new MessageChannel();let WQ=[];MC.port1.onmessage=()=>{const n=performance.now(),d=WQ.filter(x=>x[0]<=n);WQ=WQ.filter(x=>x[0]>n);d.forEach(x=>x[1]());if(WQ.length)MC.port2.postMessage(0)};
const wait=ms=>new Promise(r=>{WQ.push([performance.now()+ms,r]);if(WQ.length===1)MC.port2.postMessage(0)});
/* خط واحد يتقاسمه الجميع: قطعة لكل طلب بالدور. الزمن محسوب بالساعة لا بعدد المؤقتات */
let line=0,TICK=0;
async function pump(){if(busy)return;busy=true;line=Math.max(line,performance.now());
  while(Q.length){const j=Q.shift(),n=Math.min(4096,j.wire-j.sent);line+=n*8/CFG.kbps;const d=line-performance.now();if(d>4){const w0=performance.now();await wait(d);TICK=Math.max(TICK,performance.now()-w0-d)}j.sent+=n;const to=j.sent>=j.wire?j.body.length:Math.floor(j.body.length*j.sent/j.wire);try{j.c.enqueue(j.body.subarray(j.at,to))}catch(e){j.sent=j.wire}j.at=to;if(j.sent>=j.wire){try{j.c.close()}catch(e){}j.rec.end=performance.now()-t0}else Q.push(j)}
  busy=false}
async function raw(req){const k=req.url;if(RAW.has(k))return RAW.get(k);const p=(async()=>{const r=await fetch(k,{mode:new URL(k).origin===location.origin?"same-origin":"cors",credentials:new URL(k).origin===location.origin?"include":"omit",cache:"default"});const b=new Uint8Array(await r.arrayBuffer()),ct=r.headers.get("content-type")||"";let wire=b.length;
  if(/text|javascript|json|svg|css|manifest|ttf|sfnt/i.test(ct)&&b.length>300){const z=new Response(new Blob([b]).stream().pipeThrough(new CompressionStream("gzip")));wire=(await z.arrayBuffer()).byteLength}
  return{b,ct,wire,ok:r.ok,status:r.status}})();RAW.set(k,p);return p}
const INJ=`<script>(()=>{try{navigator.serviceWorker.register=()=>new Promise(()=>{})}catch(e){}window.WebSocket=class{constructor(){this.readyState=0}send(){}close(){}addEventListener(){}removeEventListener(){}};
const M=window.__M={long:[],m:{},err:[]};addEventListener("error",e=>M.err.push(String(e.message)+" "+e.lineno+" "+String(e.filename).split("?")[0].slice(-30)+" "+String(e.error&&e.error.stack).slice(0,300)));addEventListener("unhandledrejection",e=>M.err.push("rej "+String(e.reason&&e.reason.message||e.reason)));try{new PerformanceObserver(l=>l.getEntries().forEach(e=>M.long.push([Math.round(e.startTime),Math.round(e.duration)]))).observe({type:"longtask",buffered:true})}catch(e){}
try{new PerformanceObserver(l=>l.getEntries().forEach(e=>M.lcp=[Math.round(e.startTime),e.element&&(e.element.id||e.element.className||e.element.tagName)])).observe({type:"largest-contentful-paint",buffered:true})}catch(e){}
M.cls=0;try{new PerformanceObserver(l=>l.getEntries().forEach(e=>{if(!e.hadRecentInput){M.cls+=e.value;(M.sh=M.sh||[]).push([Math.round(e.startTime),+e.value.toFixed(3),e.sources&&e.sources.slice(0,3).map(s=>s.node&&(s.node.id||s.node.className||s.node.nodeName)).join("|")])}})).observe({type:"layout-shift",buffered:true})}catch(e){}
const W={hero:"#hero .slide",cards:"#grid .card",tabs:".tabs .tab",login:"#lf",rows:"#pane .item",stats:".stats .stat"};const look=()=>{for(const k in W)if(!M.m[k]&&document.querySelector(W[k]))M.m[k]=Math.round(performance.now())};
new MutationObserver(look).observe(document,{childList:true,subtree:true})})()</script>`;
const D=n=>new Date(Date.now()+n*864e5).toISOString();
const NM=["تجربة ١","تجربة ٢","تجربة ٣","تجربة ٤","تجربة ٥","تجربة ٦"];
const fake=p=>{if(/rpc\/day_money/.test(p))return{today:D(0).slice(0,10),due:0,subs:[],shop:{n:0,s:0},online:{n:0,s:0},void:0,lines:[],close:null};if(/rpc\/room_day/.test(p))return{list:[],coaches:[]};if(/rpc\/packs/.test(p))return[];if(/rpc\/my_role/.test(p))return CFG.role===undefined?"owner":CFG.role;if(/rpc\/staff_me/.test(p))return CFG.me||{role:"owner",panel:true,gate:true};
  if(/\/requests/.test(p))return Array.from({length:40},(_,i)=>({id:i+1,name:NM[i%6],phone:"0500000000",email:null,package_id:"g1",package_name:"اشتراك شهر",price:490,pay:"في النادي",status:i<4?"new":"approved",start_date:D(1).slice(0,10),created_at:D(-i)}));
  if(/\/members/.test(p))return Array.from({length:120},(_,i)=>({id:i+1,name:NM[i%6],phone:"05000000"+String(i).padStart(2,"0"),plan:"g1",start_date:D(-9).slice(0,10),end_date:D(20-i%25).slice(0,10),status:"active",cycle:1}));
  if(/\/entries/.test(p))return Array.from({length:200},(_,i)=>({id:i+1,member_id:i%120+1,name:NM[i%6],allowed:true,at:D(-i/20)}));
  if(/usage_now/.test(p))return Array.from({length:120},(_,i)=>({member_id:i+1,pt:0,pt_max:0,freeze_d:0,freeze_days:0,freeze_n:0,freeze_times:0}));
  if(/shop_admin/.test(p))return{orders:[],items:[],waits:[],wishes:[]};if(/k=eq\.pre/.test(p))return[{v:[{on:true}],k:"pre"}];if(/shop_public/.test(p))return[];
  if(/auth\/v1\/user/.test(p))return{id:"00000000-0000-4000-8000-000000000000",email:"lab@example.com",aud:"authenticated"};return[]};
async function conn(o,pre){if(!CONN[o])CONN[o]=performance.now()+(pre?0:3)*CFG.rtt;const d=CONN[o]-performance.now();if(d>0)await wait(d)}
self.addEventListener("fetch",e=>{const r=e.request,u=new URL(r.url);const lab=/\/lab\/(before|after|tabs|tog|fxa|fxb)\//;
  if(!lab.test(u.pathname)&&!lab.test(r.referrer)&&!e.clientId)return;if(/\/lab\/(index\.html|pair\.html|sw\.js|)$/.test(u.pathname))return;
  if(/vercel\.live$/.test(u.hostname)){e.respondWith(new Response("",{headers:{"Content-Type":"text/javascript"}}));return}
  e.respondWith((async()=>{const rec={u:u.origin===location.origin?u.pathname.replace(/.*\/lab\/(before|after|tabs|tog|fxa|fxb)\//,"")||"(page)":u.host+u.pathname.slice(0,40),start:performance.now()-t0,wire:0};LOG.push(rec);if(CFG.nolib&&/supabase\.js|supabase-js/.test(r.url))return Response.error();
    if(/supabase\.co$/.test(u.hostname)&&CFG.real){const t=await fetch(r);rec.st=t.status;return t}
    if(/supabase\.co$/.test(u.hostname)){const H={"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"*","Access-Control-Allow-Methods":"*","Content-Type":"application/json"};
      await conn(u.origin);if(!CONN["pf"+u.pathname]){CONN["pf"+u.pathname]=1;await wait(CFG.rtt)}/* طلب الإذن المسبق */
      let d=fake(u.pathname+u.search);if(d&&d.length&&/pgrst\.object/.test(r.headers.get("accept")||""))d=d[0];const b=new TextEncoder().encode(JSON.stringify(d));await wait(CFG.rtt+CFG.srv);const z=await new Response(new Blob([b]).stream().pipeThrough(new CompressionStream("gzip"))).arrayBuffer();rec.wire=z.byteLength;return new Response(send(b,z.byteLength,rec),{headers:H})}
    const nav=r.mode==="navigate";let x;try{x=await raw(r)}catch(err){rec.err=1;return Response.error()}let b=x.b;rec.wire=x.wire;
    if(nav)b=new TextEncoder().encode(new TextDecoder().decode(b).replace(/<head>/,"<head>"+INJ).replace("function open(html){","let open=function(html){"));
    await conn(u.origin);await wait(CFG.rtt);return new Response(send(b,x.wire,rec),{status:x.status,headers:{"Content-Type":x.ct,"Access-Control-Allow-Origin":"*"}})})())});
function send(b,w,rec){return new ReadableStream({start(c){Q.push({c,body:b,wire:Math.max(1,w),sent:0,at:0,rec});pump()}},{highWaterMark:1e9})}
