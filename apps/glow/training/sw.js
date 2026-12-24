/* كتالوج التدريب دون نت. لا يحفظ شيئًا وحده: الصفحة تملأ المخزن حين تضغط الموظفة زر الحفظ */
self.addEventListener("install",()=>self.skipWaiting());
self.addEventListener("activate",e=>e.waitUntil(self.clients.claim()));
const hit=async(r,o)=>{for(const k of(await caches.keys()).filter(k=>k.startsWith("gt-")).reverse()){const m=await(await caches.open(k)).match(r,o);if(m)return m}};
/* الصوت والفيديو يُطلبان على أجزاء، فنقطع الجزء المطلوب من المحفوظ */
const part=async(m,h)=>{const b=await m.blob(),t=/^bytes=(\d*)-(\d*)$/.exec(h);if(!t||!t[1]&&!t[2])return new Response(b,{headers:m.headers});
  const n=b.size,s=t[1]?+t[1]:Math.max(0,n-+t[2]),z=t[1]&&t[2]?Math.min(+t[2],n-1):n-1;if(s>=n)return new Response(null,{status:416,headers:{"Content-Range":"bytes */"+n}});
  return new Response(b.slice(s,z+1),{status:206,headers:{"Content-Type":m.headers.get("Content-Type")||"","Content-Range":`bytes ${s}-${z}/${n}`,"Content-Length":String(z-s+1),"Accept-Ranges":"bytes"}})};
self.addEventListener("fetch",e=>{const r=e.request,u=new URL(r.url);if(r.method!=="GET"||u.origin!==location.origin)return;
  if(r.mode==="navigate"){e.respondWith(fetch(r).catch(async()=>await hit(new URL("./",self.registration.scope).href)||Response.error()));return}
  if(!u.href.startsWith(self.registration.scope))return;
  e.respondWith((async()=>{const m=await hit(u.href);if(!m)return fetch(r);const h=r.headers.get("range");return h?part(m,h):m})())});
