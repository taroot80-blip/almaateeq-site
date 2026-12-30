/* وضع ما قبل الإطلاق: كل رسائله هنا وحدها، ومفتاحه صف واحد في القاعدة (glow-pre.sql).
   يعمل: رسالة بعد اختيار التسجيل أو الدخول ضيفةً، و«قريبًا» لوصلات الدفع. مطفأ: كأن هذا الملف غير موجود، إلا نموذج الرأي والبلاغ.
   تديره المديرة من لوحة الإدارة، تبويب «الإعلانات». */
(function(){"use strict";
var S=window.STORE||{},U=S.gymUrl,K=S.gymKey,EN=window.LANG==="en";if(!U||!K)return;
var t=function(a,e){return EN?e:a},
  esc=function(v){return String(v==null?"":v).replace(/[&<>"']/g,function(c){return{"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]})},
  num=function(n){return new Intl.NumberFormat(window.LOC||"ar-SA").format(n)},
  ls=function(k,v){try{if(v===undefined)return localStorage.getItem(k);localStorage.setItem(k,v)}catch(e){return null}},
  isOn=function(v){return Array.isArray(v)&&!!v[0]&&v[0].on===true};
var app=document.getElementById("app");
if(app)admin();else if(document.getElementById("hello"))site();

function site(){
  var c0=ls("gf-pre"),on=c0==="1"?true:c0==="0"?false:null,H={apikey:K,Authorization:"Bearer "+K,"Content-Type":"application/json"},pass=false;
  function load(){return fetch(U+"/rest/v1/site_layout?select=v&k=eq.pre",{headers:H,cache:"no-store"}).then(function(r){if(!r.ok)throw 0;return r.json()}).then(function(d){on=isOn(d[0]&&d[0].v);ls("gf-pre",on?"1":"0");paint()}).catch(function(){})}
  var ready=load();document.addEventListener("visibilitychange",function(){if(!document.hidden)load()});
  var known=function(){return on!==null?Promise.resolve():Promise.race([ready,new Promise(function(r){setTimeout(r,2500)})])};
  var inside=function(){return!!ls("gf-mtk")||!!(window.STF&&window.STF())};

  /* نافذة فوق نافذة المنصة: لا يضيع ما كُتب تحتها */
  var D=null,back=null;
  function shut(){if(!D)return;var d=D;D=null;d.classList.remove("on");document.removeEventListener("keydown",key,true);setTimeout(function(){d.remove()},220);var s=document.getElementById("sheet");if(!s||!s.classList.contains("on"))document.body.style.overflow="";if(back&&back.isConnected)try{back.focus({preventScroll:true})}catch(e){}}
  function key(e){if(!D)return;if(e.key==="Escape"){e.preventDefault();e.stopPropagation();shut();return}
    if(e.key!=="Tab")return;var f=[].filter.call(D.querySelectorAll("button,textarea,input"),function(x){return!x.disabled});if(!f.length)return;var a=f[0],z=f[f.length-1],n=document.activeElement;if(!D.contains(n)){e.preventDefault();a.focus()}else if(e.shiftKey&&(n===a||n.id==="preT")){e.preventDefault();z.focus()}else if(!e.shiftKey&&n===z){e.preventDefault();a.focus()}}
  function show(html,act){var fresh=!D;if(fresh){back=document.activeElement;D=document.createElement("div");D.id="preD";D.setAttribute("data-ntr","");D.innerHTML='<div class="pc" role="dialog" aria-modal="true" aria-labelledby="preT"><i class="pl" aria-hidden="true"></i><button type="button" class="px" data-x aria-label="'+t("إغلاق","Close")+'">✕</button><div class="pb"></div></div>';document.body.appendChild(D);document.body.style.overflow="hidden";document.addEventListener("keydown",key,true)}
    D.querySelector(".pb").innerHTML=html;D.querySelector(".pc").scrollTop=0;
    D.onclick=function(e){e.stopPropagation();if(e.target===D||e.target.closest("[data-x]")){shut();return}var b=e.target.closest("[data-do]");if(b&&act&&act[b.dataset.do])act[b.dataset.do](b)};
    var h=D.querySelector("#preT");h.tabIndex=-1;if(fresh){void D.offsetWidth;D.classList.add("on")}h.focus({preventScroll:true})}
  var MARK='<div class="pm" aria-hidden="true"><svg viewBox="44 26 284 262"><use href="#gmark"/></svg></div>',
    ARROW='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="'+(EN?"M5 12h14M13 6l6 6-6 6":"M19 12H5M11 6l-6 6 6 6")+'"/></svg>',
    SAY='<button type="button" class="pa" data-do="say"><span>'+t("يهمّنا رأيكم واقتراحاتكم فيما توفره المنصة","Tell us what you think, and what you suggest for the platform")+"</span>"+ARROW+"</button>",
    btn=function(k,x,g){return'<button type="button" class="btn'+(g?" ghost":"")+'" data-do="'+k+'">'+x+"</button>"};

  /* الرسالة بعد اختيار التسجيل أو الدخول ضيفةً */
  function intro(kind,go){var G=kind==="guest",again=function(){intro(kind,go)};
    show(MARK+'<h2 id="preT">'+t("المنصة الآن في وضع التجربة، والإطلاق قريبًا","The platform is in its trial stage and launches soon")+"</h2><p>"
      +(G?t("هي في مرحلة التهيئة ما قبل الإطلاق، لكنها تقبل التسجيل. تصفّحيها ضيفةً، وسجّلي متى شئتِ.","We are still getting it ready for launch, but registration is open. Look around as a guest and register whenever you like.")
         :t("هي في مرحلة التهيئة ما قبل الإطلاق، لكنها تقبل التسجيل. أكملي تجربتكِ: سجّلي ووثّقي تسجيلكِ.","We are still getting it ready for launch, but registration is open. Go ahead: register and confirm your registration."))+"</p>"
      +(G?btn("go",t("أكملي الدخول ضيفةً","Continue as a guest"))+btn("reg",t("سجّلي ووثّقي تسجيلكِ","Register and confirm"),1)
         :btn("reg",t("سجّلي الآن","Register now"))+btn("go",t("عندي حساب، أدخل إليه","I have an account, sign in"),1))+SAY,
      {go:function(){shut();go()},reg:function(){shut();reg()},say:function(){note("idea",again)}})}
  /* التسجيل الجديد يبدأ من الباقة، كما هو في المنصة */
  function reg(){var sc=document.getElementById("scrim");if(sc&&sc.classList.contains("on"))sc.click();if(window.helloPop)window.helloPop.hide(true);var s=document.getElementById("shop");if(s)s.scrollIntoView({behavior:"smooth"});if(window.toast)window.toast(t("اختاري باقتكِ، ثم اكتبي بياناتكِ","Choose your plan, then fill in your details"))}
  function soon(b){var shop=b&&b.closest("#scF"),pay=shop||b&&b.closest("#sPay");
    show(MARK+'<h2 id="preT">'+(pay?t("وصلات الدفع تتوفر قريبًا","Payment links are coming soon"):t("قريبًا","Coming soon"))+"</h2><p>"+(shop?t("أكملي شراءكِ الآن، وادفعي عند الاستلام في النادي.","Complete your purchase now and pay when you collect it at the gym."):pay?t("تسجيلكِ لا ينتظرها. أكمليه الآن، ويكون الدفع في النادي.","Your registration does not have to wait. Complete it now and pay at the gym."):t("تُفتح هذه الخدمة مع إطلاق المنصة.","This opens when the platform launches."))+"</p>"+btn("ok",shop?t("أكمل الشراء","Continue"):pay?t("أكمل التسجيل","Continue registering"):t("حسنًا","OK")),{ok:shut})}

  /* الرأي والاقتراح والبلاغ: يصل إلى لوحة الإدارة وحدها */
  function note(kind,ret){var B=kind==="bug",busy=false,end=ret||shut;
    show('<h2 id="preT">'+(B?t("بلّغي عن مشكلة","Report a problem"):t("يهمّنا رأيكم واقتراحاتكم","We value your opinion"))+'</h2><form id="preF" novalidate><label for="preB">'+(B?t("ما المشكلة التي واجهتكِ؟","What went wrong?"):t("ما رأيكِ فيما توفره المنصة؟ وماذا تقترحين؟","What do you think of what the platform offers? What would you add?"))+'</label><textarea id="preB" rows="4" maxlength="1000" dir="auto"></textarea><label for="preC">'+t("جوالكِ أو إيميلكِ إن أردتِ أن نرد عليكِ (اختياري)","Mobile or email, if you would like a reply (optional)")+'</label><input id="preC" maxlength="120" dir="auto"><p class="pe" id="preM" role="status"></p><button type="submit" class="btn" id="preS">'+t("أرسلي","Send")+"</button></form>"+btn("end",ret?t("رجوع","Back"):t("إلغاء","Cancel"),1),{end:end});
    var q=function(i){return D&&D.querySelector(i)};q("#preF").onsubmit=function(e){e.preventDefault();if(busy)return;var b=q("#preB").value.trim(),M=q("#preM");if(b.length<2){M.textContent=B?t("اكتبي المشكلة أولًا","Write the problem first"):t("اكتبي رأيكِ أولًا","Write your opinion first");q("#preB").focus();return}
      var dv=ls("gf-dev")||"";if(dv.length<8){dv=[].map.call(crypto.getRandomValues(new Uint8Array(12)),function(x){return x.toString(16).padStart(2,"0")}).join("");ls("gf-dev",dv)}
      busy=true;q("#preS").disabled=true;M.textContent="";
      fetch(U+"/rest/v1/rpc/site_note",{method:"POST",headers:H,body:JSON.stringify({b:b,c:q("#preC").value.trim(),d:dv,k:kind})}).then(function(r){if(!r.ok)throw 0;return r.json()}).then(function(r){if(!q("#preF"))return;
        if(r!=="ok"){busy=false;q("#preS").disabled=false;M.textContent=r==="many"?t("وصلتنا رسائلكِ اليوم. اكتبي المزيد غدًا","We have your messages for today. Please write again tomorrow"):t("لم تُرسل. راجعي ما كتبتِ ثم أعيدي","Not sent. Check what you wrote and try again");return}
        show(MARK+'<h2 id="preT">'+t("وصلت رسالتكِ","We got your message")+"</h2><p>"+t("تقرؤها إدارة النادي بنفسها. شكرًا لكِ.","The gym's management will read it. Thank you.")+"</p>"+btn("end",ret?t("متابعة","Continue"):t("إغلاق","Close")),{end:end})
      }).catch(function(){busy=false;if(q("#preM")){q("#preS").disabled=false;q("#preM").textContent=t("لم تُرسل. تأكدي من الإنترنت ثم أعيدي","Not sent. Check your internet and try again")}})}}

  /* الضغطات: تُلتقط هنا قبل أن تصل إلى المنصة، ثم تُعاد إليها حين تختار المتابعة */
  var ACC="[data-acc2],[data-acc],[data-go=login]",GST="[data-guest2],[data-guest]";
  function replay(el,sel){var x=el.isConnected?el:document.querySelector(sel);if(!x)return;pass=true;try{x.click()}finally{pass=false}}
  document.addEventListener("click",function(e){if(pass||!e.target.closest||e.target.closest("#preD"))return;
    var n=e.target.closest("[data-suggest],[data-report]");if(n){stop(e);note(n.hasAttribute("data-report")?"bug":"idea");return}
    if(on===false)return;var p=e.target.closest("[data-soon]"),a=e.target.closest(ACC),g=e.target.closest(GST),el=p||a||g;if(!el||(a&&!p&&inside()))return;
    stop(e);known().then(function(){if(!on){replay(el,a?ACC:GST);return}if(p)soon(p);else intro(g?"guest":"acc",function(){replay(el,a?ACC:GST)})})},true);
  function stop(e){e.preventDefault();e.stopImmediatePropagation()}

  /* سطر بوابة الدخول، وخيارات الدفع التي لم تكتمل */
  var held=false,hello=document.getElementById("hello"),sh=document.getElementById("shBody");
  function paint(){
    var two=hello.querySelector(".two"),l=hello.querySelector(".preN");
    if(on&&two&&!l)two.insertAdjacentHTML("afterbegin",'<p class="preN" data-ntr>'+t("المنصة في مرحلة التجربة قبل الإطلاق، والتسجيل مفتوح","The platform is in its trial stage before launch, and registration is open")+"</p>");else if(!on&&l)l.remove();
    if(on&&two&&!held&&hello.classList.contains("show")&&window.helloPop){held=true;window.helloPop.show(false)}/* تبقى حتى تختار، ولا تنطوي وحدها */
    if(!on||!sh)return;
    sh.querySelectorAll('.opt[disabled],#sPay [data-sp="رابط دفع"]:not([data-soon])').forEach(function(b){if(b.disabled&&!/قريب|soon/i.test(b.textContent))return;b.disabled=false;b.setAttribute("data-soon","");b.style.cssText="border-style:dashed";if(!/قريب|soon/i.test(b.textContent))b.insertAdjacentHTML("beforeend",' <span data-ntr>'+t("(قريبًا)","(soon)")+"</span>")});
    var P=sh.querySelector("#sPay");if(P&&!P.parentNode.querySelector(".preP"))P.insertAdjacentHTML("afterend",'<p class="note preP" data-ntr>'+t("وصلات الدفع تتوفر قريبًا. أكملي تسجيلكِ الآن، ويكون الدفع في النادي.","Payment links are coming soon. Complete your registration now and pay at the gym.")+"</p>")}
  new MutationObserver(paint).observe(hello,{childList:true,attributes:true,attributeFilter:["class"]});if(sh)new MutationObserver(paint).observe(sh,{childList:true});paint();

  var mark=document.querySelector('meta[name=glow-css]');(mark||document.head).insertAdjacentHTML(mark?"beforebegin":"beforeend",'<style>#preD{position:fixed;inset:0;z-index:70;display:grid;place-items:center;padding:max(14px,env(safe-area-inset-top)) 14px max(14px,env(safe-area-inset-bottom));background:rgba(0,0,0,.62);opacity:0;transition:opacity .18s;overscroll-behavior:contain}#preD.on{opacity:1}'
   +'#preD .pc{position:relative;width:min(430px,100%);max-height:92dvh;overflow:auto;background:var(--sheet,var(--bg));color:var(--cink);border:1px solid var(--gold);border-radius:24px;padding:26px 20px 18px;text-align:center;box-shadow:0 24px 60px rgba(0,0,0,.5);transform:translateY(16px) scale(.94);transition:transform .2s cubic-bezier(.23,1,.32,1)}#preD.on .pc{transform:none;transition:transform .5s cubic-bezier(.34,1.5,.5,1)}'
   +'#preD .pl{position:absolute;top:0;inset-inline:0;height:3px;overflow:hidden;border-radius:24px 24px 0 0}#preD .pl::before{content:"";position:absolute;inset-block:0;width:45%;background:linear-gradient(90deg,transparent,var(--gold),#fff6d8,var(--gold),transparent);animation:preL 2.8s linear infinite}@keyframes preL{from{transform:translateX(-110%)}to{transform:translateX(330%)}}'
   +'#preD .px{position:absolute;top:10px;inset-inline-end:10px;width:44px;height:44px;border-radius:50%;font-size:1.05rem;color:var(--cink)}#preD .pm{width:84px;height:84px;margin:0 auto 12px;border-radius:50%;display:grid;place-items:center;background:#1c120a;border:2px solid var(--gold);animation:preG 3.2s ease-in-out infinite}#preD .pm svg{width:58px;height:54px;color:#F2B632;fill:currentColor}@keyframes preG{0%,100%{box-shadow:0 0 0 4px rgba(242,182,50,.16),0 0 12px rgba(242,182,50,.25)}50%{box-shadow:0 0 0 4px rgba(242,182,50,.34),0 0 28px rgba(242,182,50,.55)}}'
   +'#preD h2{font-size:1.4rem;line-height:1.45;margin:0 0 8px;color:var(--cink);outline:none;text-wrap:balance}#preD p{margin:0 0 16px;line-height:1.8;color:var(--cink)}#preD .btn{display:grid;place-items:center;width:100%;min-height:52px;margin:0 0 10px}#preD .btn.ghost{background:var(--fld);color:var(--cink);border:1px solid var(--gold);box-shadow:none;text-shadow:none}#preD form{text-align:start}#preD label{display:block;font-weight:700;margin:10px 0 6px}#preD textarea,#preD input{width:100%;min-height:50px;border-radius:12px;border:1px solid var(--line);background:var(--fld);color:var(--cink);font:inherit;font-size:16px;padding:10px 14px;resize:vertical}#preD textarea:focus,#preD input:focus{outline:2px solid var(--gold);outline-offset:1px}#preD .pe{min-height:1.6em;margin:8px 0;color:var(--bad);font-weight:700}'
   +'#preD .pa{display:flex;align-items:center;justify-content:center;gap:10px;width:100%;min-height:52px;margin-top:4px;padding:8px 6px 0;border-top:1px solid var(--line);font-weight:700;color:var(--cink);text-align:start;line-height:1.5}#preD .pa svg{width:26px;flex:none;fill:none;stroke:var(--gold);stroke-width:2.2;stroke-linecap:round;stroke-linejoin:round;animation:preA 1.5s ease-in-out infinite}@keyframes preA{50%{transform:translateX('+(EN?"":"-")+'6px)}}'
   +'#hello .two:has(.preN){padding:10px;border-radius:18px;border:1px solid var(--gold)}.hello .two .preN{grid-column:1/-1;margin:2px 4px 4px;text-align:center;font-weight:700;line-height:1.6;color:var(--cink);text-wrap:balance}.preP{margin:8px 0 0}@media(prefers-reduced-motion:reduce){#preD *,#preD,#preD *::before{animation:none!important;transition:none!important}}</style>')}

/* لوحة الإدارة: المفتاح والرسائل، للمديرة وحدها */
function admin(){
  var pre=null,N=null,at=0,open=false,box=null,day="";/* day: موعد الافتتاح كما كُتب، بتوقيت السعودية */
  var row=function(on,d){var v=on||d?[{on:!!on}]:[];if(d)v.push({open:d});return{k:"pre",v:v,updated_at:new Date().toISOString()}},
    dayT=function(d){var x=new Date(d),f=function(o){return new Intl.DateTimeFormat(EN?"en-GB":"ar-SA-u-ca-gregory-nu-latn",Object.assign({timeZone:"Asia/Riyadh"},o)).format(x)};return f({weekday:"long"})+" "+f({day:"numeric"})+" "+f({month:"long"})+(EN?", ":"، الساعة ")+f({hour:"numeric",minute:"2-digit",hour12:true})};
  window.OPENS=function(){return day?dayT(day):""};
  if(EN){var A={"انتبهي: إنهاء وضع ما قبل الإطلاق":"Careful: ending pre-launch mode","انتبهي: تشغيل وضع ما قبل الإطلاق":"Careful: turning on pre-launch mode","انتبهي: حذف الرسالة":"Careful: deleting the message","انتبهي: حفظ موعد الافتتاح":"Careful: saving the opening date","انتبهي: مسح موعد الافتتاح":"Careful: clearing the opening date"},T0=window.T;window.T=function(s){return A[s]||T0(s)}}
  function load(){at=Date.now();return Promise.all([db.from("site_layout").select("v").eq("k","pre").maybeSingle(),db.from("site_notes").select("id,kind,body,contact,done,created_at").order("id",{ascending:false}).limit(200)]).then(function(r){if(!r[0].error){var v0=r[0].data&&r[0].data.v;pre=isOn(v0);day=((Array.isArray(v0)&&v0.find(function(x){return x&&x.open}))||{}).open||""}N=r[1].error?null:r[1].data;put(true)}).catch(function(){})}
  function put(force){var tabs=app.querySelector(".tabs"),pane=app.querySelector("#pane");if(!tabs||!pane||!OWN()){if(box)box.remove();return}if(pre===null){if(Date.now()-at>4000)load();return}if(N&&Date.now()-at>60000)load();
    var nw=(N||[]).filter(function(x){return!x.done}).length,ads=app.querySelector('.tab[data-tab=ads][aria-selected=true]');if(!pre&&!nw&&!ads){if(box)box.remove();return}
    if(!box){box=document.createElement("div");box.className="card";box.id="preC";box.setAttribute("data-ntr","");box.onclick=click}
    if(box.nextElementSibling!==tabs)tabs.before(box);else if(!force)return;
    box.innerHTML='<div class="tools"><h2 style="flex:1">'+t("وضع ما قبل الإطلاق","Pre-launch mode")+' <span class="st '+(pre?"w":"x")+'">'+(pre?t("يعمل","On"):t("مطفأ","Off"))+'</span></h2><button type="button" class="btn sm'+(pre?"":" ghost")+'" data-p="sw">'+(pre?t("إنهاء الوضع عند الإطلاق","End it at launch"):t("تشغيل الوضع","Turn it on"))+"</button></div>"
      +'<p class="note">'+(pre?t("من تختار التسجيل أو الدخول ضيفةً ترى أن المنصة في مرحلة التجربة قبل الإطلاق، ووصلات الدفع تقول «قريبًا». والتسجيل يعمل.","Whoever chooses to register or enter as a guest sees that the platform is in its trial stage, and payment links say “soon”. Registration works."):t("تظهر المنصة كاملة بلا رسائل ما قبل الإطلاق.","The full platform shows, without the pre-launch messages."))+"</p>"
      +'<form data-op novalidate><label for="preO">'+t("موعد الافتتاح","Opening date and time")+'</label><div class="tools"><input id="preO" type="datetime-local" dir="ltr" style="flex:1;min-width:200px;margin:0" value="'+esc(day.slice(0,16))+'"><button type="button" class="btn sm" data-p="dt">'+t("حفظ الموعد","Save the date")+"</button>"+(day?'<button type="button" class="btn ghost sm" data-p="dx">'+t("مسح","Clear")+"</button>":"")+'</div><p class="note">'+(day?t("تعرضه المنصة: ","The platform shows: ")+dayT(day):t("ما دام فارغًا تقول المنصة: نعلن موعد الافتتاح قريبًا.","While it is empty the platform says: opening date to be announced soon."))+"</p></form>"
      +(N?'<button type="button" class="btn ghost full" data-p="ls" aria-expanded="'+open+'">'+t("الآراء والاقتراحات","Opinions and suggestions")+" · "+(nw?t("جديد: ","New: ")+num(nw):t("لا جديد","Nothing new"))+"</button>":"")
      +(N&&open?(N.length?N.map(function(x){return'<div class="item"><div><span class="st '+(x.done?"x":"n")+'">'+(x.kind==="bug"?t("بلاغ عن مشكلة","Problem"):t("رأي أو اقتراح","Opinion"))+'</span> <small><bdi>'+new Date(x.created_at).toLocaleString(EN?"en-GB":"ar-SA-u-ca-gregory",{timeZone:"Asia/Riyadh",day:"numeric",month:"long",hour:"numeric",minute:"2-digit"})+'</bdi></small><p dir="auto" style="white-space:pre-line;overflow-wrap:anywhere;margin:6px 0">'+esc(x.body)+"</p>"+(x.contact?'<small>'+t("للرد: ","Reply to: ")+'<bdi>'+esc(x.contact)+"</bdi></small>":"")+'</div><div class="acts"><button type="button" class="btn ghost sm" data-p="rd" data-i="'+x.id+'">'+(x.done?t("إعادتها جديدة","Mark as new"):t("قرأتها","Mark as read"))+'</button><button type="button" class="btn ghost sm red" data-p="rm" data-i="'+x.id+'">'+t("حذف","Delete")+"</button></div></div>"}).join(""):'<p class="empty">'+t("لم تصل رسائل بعد.","No messages yet.")+"</p>"):"")}
  function fail(){toast(t("لم يُحفظ. تأكدي من الإنترنت","Not saved. Check your internet"))}
  function click(e){var b=e.target.closest("[data-p]");if(!b)return;var k=b.dataset.p,x=N&&N.find(function(y){return y.id==b.dataset.i});
    if(k==="ls"){open=!open;put(true)}
    else if(k==="dt"||k==="dx"){var w0=k==="dt"?box.querySelector("#preO").value:"",d1=w0?w0.slice(0,16)+":00+03:00":"";if(k==="dt"&&!w0){toast(t("اختاري اليوم والساعة أولًا","Choose the day and time first"));return}
      ask({title:d1?"حفظ موعد الافتتاح":"مسح موعد الافتتاح",what:d1?[t("يظهر في المنصة لكل الزائرات: ","All visitors see: ")+dayT(d1),+new Date(d1)>Date.now()?t("يبدأ العدّ التنازلي في الشريحة الأولى.","The countdown starts on the first slide."):t("هذا الموعد مضى، فتقول المنصة: افتُتح النادي.","This time has passed, so the platform says the gym is open.")]:[t("تعود المنصة إلى: نعلن موعد الافتتاح قريبًا.","The platform goes back to: opening date to be announced soon.")],back:t("يمكن تغييره في أي وقت.","You can change it at any time."),yes:d1?t("حفظ الموعد","Save the date"):t("مسح","Clear")}).then(function(v){if(!v)return;db.from("site_layout").upsert(row(pre,d1)).then(function(r){if(r.error)return fail();day=d1;put(true);toast(t("حُفظ ✓","Saved ✓"))})})}
    else if(k==="rd")db.from("site_notes").update({done:!x.done}).eq("id",x.id).then(function(r){if(r.error)return fail();x.done=!x.done;put(true)});
    else if(k==="rm")ask({danger:true,title:"حذف الرسالة",what:[t("تُحذف هذه الرسالة من اللوحة.","This message is deleted from the panel.")],back:t("لا يمكن التراجع.","This cannot be undone."),yes:t("حذف","Delete")}).then(function(v){if(v)db.from("site_notes").delete().eq("id",x.id).then(function(r){if(r.error)return fail();N=N.filter(function(y){return y!==x});put(true)})});
    else ask(pre?{title:"إنهاء وضع ما قبل الإطلاق",what:[t("تختفي رسائل التجربة وما قبل الإطلاق عند كل الزائرات.","The trial and pre-launch messages disappear for all visitors."),t("يعود خيار «أرسلوا لي رابط دفع» إلى العمل، فيصل طلبها إلى اللوحة لترسلي لها الرابط.","The “Send me a payment link” choice works again: the request reaches this panel for you to send the link."),t("تبقى كل التسجيلات والطلبات كما هي.","All registrations and requests stay as they are.")],back:t("يمكن تشغيله مرة أخرى بالزر نفسه.","You can turn it on again with the same button."),yes:t("إنهاء الوضع","End it")}
      :{title:"تشغيل وضع ما قبل الإطلاق",what:[t("ترى كل زائرة تختار التسجيل أو الدخول ضيفةً أن المنصة في مرحلة التجربة.","Every visitor who chooses to register or enter as a guest sees that the platform is in its trial stage."),t("تقول وصلات الدفع «قريبًا»، ويبقى الدفع في النادي.","Payment links say “soon”; paying at the gym stays.")],back:t("يمكن إنهاؤه بالزر نفسه.","You can end it with the same button."),yes:t("تشغيل","Turn on")}).then(function(v){if(!v)return;var n=!pre;
      db.from("site_layout").upsert(row(n,day)).then(function(r){if(r.error)return fail();pre=n;put(true);toast(n?t("يعمل وضع ما قبل الإطلاق ✓","Pre-launch mode is on ✓"):t("انتهى وضع ما قبل الإطلاق ✓","Pre-launch mode ended ✓"))})})}
  new MutationObserver(function(){put()}).observe(app,{childList:true});put()}
})();
