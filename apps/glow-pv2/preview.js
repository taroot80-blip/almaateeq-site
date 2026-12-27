/* معاينة: كل الردود من هذه الصفحة وحدها. لا يصل شيء إلى قاعدة النادي، ولا تُرسل رسالة */
(function(){var HOST="vgjefkcizxhzmpvuodfw.supabase.co",on=true,F=window.fetch.bind(window),st={n:0,w:0,req:[],nm:"",em:""};
try{on=sessionStorage.getItem("pv-off")!=="1";window.PV_NOW=sessionStorage.getItem("pv-now")==="1";var o=JSON.parse(sessionStorage.getItem("pv")||"null");if(o)st=o}catch(e){}
function keep(){try{sessionStorage.setItem("pv",JSON.stringify(st))}catch(e){}}
function J(x,c){return Promise.resolve(new Response(JSON.stringify(x),{status:c||200,headers:{"content-type":"application/json"}}))}
function tell(t){var e=document.getElementById("pvT");if(!e)return;e.textContent=t;e.hidden=false;clearTimeout(tell.t);tell.t=setTimeout(function(){e.hidden=true},6500)}
window.fetch=function(u,o){var s=String(u&&u.url||u);if(s.indexOf(HOST)<0)return F(u,o);var b={};try{b=JSON.parse(o&&o.body||"{}")}catch(e){}var m=s.match(/\/rpc\/(\w+)/),f=m&&m[1];
  if(!f){if(s.indexOf("site_layout")>0&&s.indexOf("eq.pre")>0)return J([{v:on?[{on:true}]:[]}]);if(s.indexOf("/requests")>0&&o&&o.method==="POST"){var r=[].concat(b)[0];st.req.unshift({plan:r.package_name,price:r.price,status:"new",at:new Date().toISOString()});st.nm=r.name;st.em=r.email||"";keep();return J([],201)}return J([])}
  if(f==="pay_mode")return J("off");if(f==="site_note"){tell("في المعاينة لا تُرسل الرسالة. وبعد النشر تصل إلى لوحة الإدارة");return J("ok")}
  if(f==="agree_start"){st.w=0;st.nm=b.nm;st.em=b.em;keep();tell("في المعاينة لا يُرسل إيميل. نفترض بعد ثوانٍ أنها فتحته وضغطت «أوافق»");return J({st:"sent",w:"a".repeat(48),wa:null})}
  if(f==="agree_watch"){st.w++;keep();return J(st.w<3?{agreed:false}:{agreed:true,tk:"preview"})}
  if(f==="member_code"){st.em=b.em;keep();tell("في المعاينة لا يصل رمز. اكتبي أي ستة أرقام");return J("sent")}
  if(f==="member_login")return J("preview");
  if(f==="member_me")return J({email:st.em||"name@example.com",members:[],no:1,name:st.nm||"زائرة المعاينة",reqs:st.req});
  st.ord=st.ord||[];st.lk=st.lk||{};var S=(window.PV_SHOP||[]).map(function(x){return Object.assign({},x,{likes:x.likes+(st.lk[x.id]||0)})}),by=function(i){return S.filter(function(x){return x.id==i})[0]};
  if(f==="shop_public")return J(S);
  if(f==="shop_buy"){var its=(b.p_items||[]).map(function(i){var p=by(i.id);return{id:p.id,name:p.name,name_en:p.name_en,price:p.price,qty:i.qty,img:p.images[0]}}),d={no:5001+st.ord.length,total:its.reduce(function(a,i){return a+i.price*i.qty},0),items:its};st.ord.unshift({no:d.no,items:its,total:d.total,status:"new",at:new Date().toISOString()});keep();tell("شراء تجربة: لا يصل إلى النادي ولا يُدفع شيء");return J(d)}
  if(f==="shop_like"){st.lk[b.pid]=b.up?1:0;keep();return J(b.up?1:0)}
  if(f==="shop_rate")return J(true);if(f==="shop_wish"){tell("في المعاينة لا تُرسل الأمنية. وبعد النشر تصل إلى لوحة الإدارة");return J("ok")}
  if(f==="shop_drop"){st.ord.forEach(function(o){if(o.no==b.i)o.status="cancelled"});keep();return J(true)}
  if(f==="shop_mine")return J({orders:st.ord,waits:[],programs:{},rated:{}});return J(null)};
/* واتساب لا يُفتح من المعاينة، حتى لا تصل رسالة تجربة إلى النادي */
document.addEventListener("click",function(e){var a=e.target.closest&&e.target.closest('a[href*="wa.me"]');if(a){e.preventDefault();e.stopImmediatePropagation();tell("هنا يفتح واتساب والرسالة مكتوبة. في المعاينة لا يُفتح")}},true);
document.addEventListener("DOMContentLoaded",function(){var d=document.createElement("div");d.id="pvB";d.setAttribute("data-ntr","");d.dir="rtl";
  d.innerHTML='<b>معاينة: لا يُحفظ شيء ولا تُرسل رسالة</b><span><button type="button" data-v="m">الرسائل التي تصلها</button><button type="button" data-v="s"></button><button type="button" data-v="o"></button><button type="button" data-v="r">من البداية</button></span>';document.body.prepend(d);
  var t=document.createElement("div");t.id="pvT";t.hidden=true;t.dir="rtl";t.setAttribute("data-ntr","");t.setAttribute("role","status");document.body.appendChild(t);
  var w=document.createElement("div");w.id="pvM";w.hidden=true;w.innerHTML='<button type="button" data-v="c">إغلاق الرسائل</button><iframe title="الرسائل" data-src="messages.html"></iframe>';document.body.appendChild(w);
  var S=d.querySelector("[data-v=s]");function lab(){S.textContent=on?"أطفئ الوضع":"شغّل الوضع"}lab();d.querySelector("[data-v=o]").textContent=window.PV_NOW?"نص الافتتاح: الجديد":"نص الافتتاح: كما هو الآن";
  if(window.PV_NOW){var a=document.querySelector('[data-nid=open]'),z=a.querySelector(".dt");z.className="dt";z.innerHTML="<b>٢٦</b><small>ديسمبر</small>";a.querySelector("p").textContent="السبت، الساعة ٣:٠٠ عصرًا، في M Square، الدور الثاني. تعالي وتوهّجي معنا.";a.querySelector("[data-media=tour]").hidden=false;document.querySelector("#about .facts div:last-child span").textContent="السبت ٢٦ ديسمبر، ٣:٠٠ عصرًا"}
  document.addEventListener("click",function(e){var b=e.target.closest&&e.target.closest("[data-v]");if(!b)return;e.stopPropagation();var k=b.dataset.v;
    if(k==="m"){var i=w.querySelector("iframe");if(!i.src)i.src=i.dataset.src;w.hidden=false}else if(k==="c")w.hidden=true;else if(k==="o"){try{window.PV_NOW?sessionStorage.removeItem("pv-now"):sessionStorage.setItem("pv-now","1")}catch(x){}location.reload()}
    else if(k==="s"){on=!on;try{sessionStorage.setItem("pv-off",on?"0":"1")}catch(x){}lab();document.dispatchEvent(new Event("visibilitychange"));tell(on?"يعمل وضع ما قبل الإطلاق":"هكذا تظهر المنصة بعد الإطلاق، بلا الرسائل")}
    else{try{sessionStorage.clear();Object.keys(localStorage).forEach(function(x){if(x.indexOf("gf-")===0)localStorage.removeItem(x)})}catch(x){}location.reload()}},true)});
document.write('<style>#pvB{position:relative;z-index:1;display:flex;flex-wrap:wrap;gap:6px 14px;align-items:center;justify-content:center;padding:max(8px,env(safe-area-inset-top)) 10px 8px;background:#F2B632;color:#1a120b;font:700 14px/1.5 Tajawal,Tahoma,sans-serif}#pvB span{display:flex;flex-wrap:wrap;gap:6px;justify-content:center}#pvB button,#pvM>button{min-height:44px;padding:4px 14px;border-radius:10px;background:#1a120b;color:#ffe9b8;font:700 14px Tajawal,Tahoma,sans-serif;border:0;cursor:pointer}#pvT{pointer-events:none;position:fixed;z-index:95;inset-inline:12px;top:12px;max-width:460px;margin:auto;padding:12px 16px;border-radius:14px;background:#1a120b;color:#ffe9b8;border:1px solid #F2B632;font:700 15px/1.7 Tajawal,Tahoma,sans-serif;text-align:center;box-shadow:0 12px 34px rgba(0,0,0,.5)}#pvM{position:fixed;inset:0;z-index:94;display:grid;grid-template-rows:auto 1fr;gap:8px;padding:max(10px,env(safe-area-inset-top)) 10px 10px;background:#0b0805}#pvM[hidden],#pvT[hidden]{display:none}#pvM iframe{width:100%;height:100%;border:0;border-radius:14px;background:#F6EFDC}</style>')})();
