/* تبويب «التراخيص» في لوحة الإدارة: من يرى تراخيص النادي في المنصة، وإخفاء كل ترخيص وحده. للمديرة فقط، والمنع في القاعدة (glow-licences.sql) */
(()=>{
const EN=window.LANG==="en",L=(a,e)=>EN?e:a;
const css=document.createElement("style");css.textContent=`
.lcs{display:grid;gap:10px;margin:12px 0 2px}.lcs button{display:flex;align-items:center;justify-content:space-between;gap:12px;width:100%;min-height:60px;padding:8px 14px;border-radius:12px;border:1px solid var(--line);background:none;color:var(--ink);font:inherit;text-align:start;cursor:pointer;transition:transform .14s,opacity .2s}
.lcs button:active{transform:scale(.985)}.lcs b{display:block}.lcs small{display:block;color:var(--mute);line-height:1.5}.lcs button:disabled{opacity:.5;cursor:default}
.lcw{position:relative;flex:none;width:58px;height:32px;border-radius:20px;background:#8d8477;transition:background .2s}.lcw::after{content:"";position:absolute;top:4px;inset-inline-start:4px;width:24px;height:24px;border-radius:50%;background:#fff;box-shadow:0 1px 4px rgba(0,0,0,.4);transition:inset-inline-start .2s cubic-bezier(.23,1,.32,1)}
[aria-checked=true]>.lcw{background:#1f7a45}[aria-checked=true]>.lcw::after{inset-inline-start:30px}
.lci{display:grid;grid-template-columns:64px minmax(0,1fr);gap:12px;align-items:center}.lci img{width:64px;height:84px;object-fit:contain;background:#fff;border-radius:8px;border:1px solid var(--line)}.item.lcoff .lci{opacity:.55}`;document.head.appendChild(css);
let D=null,busy=false;
const pane=()=>TAB==="lic"?document.querySelector("#pane"):null,NET=()=>toast(L("لم يُحفظ شيء. تأكدي من الإنترنت","Nothing was saved. Check your internet"));
const WHO=[["visitor",L("الزائرة","Visitor"),L("فتحت المنصة ولم تختر شيئًا بعد","Opened the platform and has not chosen anything yet")],["guest",L("الضيفة","Guest"),L("ضغطت «تصفّح كضيفة»","Pressed “Browse as a guest”")],["member",L("المسجّلة","Registered member"),L("دخلت بحسابها","Signed in to her account")]];
const sw=(k,t,n,on,off)=>`<button type="button" role="switch" aria-checked="${!!on}" data-lk="${k}" ${off?"disabled":""}><span><b>${t}</b><small>${n}</small></span><span class="lcw" aria-hidden="true"></span></button>`;
window.drawLic=async()=>{let p=pane();if(!p)return;if(!D)p.innerHTML=`<div class="card empty" data-ntr>${L("جارٍ فتح التراخيص…","Opening the licences…")}</div>`;
  const{data,error}=await db.rpc("lic_admin");p=pane();if(!p)return;
  if(error||!data||!data.rules){D=null;p.innerHTML=`<div class="card empty" data-ntr>${L("تعذّر فتح التراخيص. تأكدي من الإنترنت ثم اضغطي التبويب مرة أخرى.","The licences did not open. Check your internet, then press the tab again.")}</div>`;return}D=data;paint()};
function paint(){const p=pane();if(!p)return;const R=D.rules,I=D.items,n=I.filter(x=>x.on).length,seen=R.shown&&n?WHO.filter(w=>R[w[0]]).map(w=>w[1]):[];
  p.innerHTML=`<div class="card" data-ntr><h2>${L("ظهور التراخيص في المنصة","Licences on the platform")}</h2>
   <p class="note">${seen.length===3?L("يراها الجميع الآن.","Everyone can see them now."):seen.length?L("تراها الآن: ","Seen now by: ")+seen.join(L("، ",", "))+".":L("لا يراها أحد الآن.","No one can see them now.")}</p>
   <div class="lcs">${sw("shown",L("إظهار التراخيص","Show the licences"),L("إغلاقه يخفي الأيقونة والصور عن الجميع","Turning it off hides the icon and the pictures from everyone"),R.shown)}</div>
   <h3 style="margin:18px 0 0">${L("من يراها؟","Who can see them?")}</h3>
   <div class="lcs">${WHO.map(([k,t,s])=>sw(k,t,s,R[k],!R.shown)).join("")}</div>
   <p class="note">${L("الزائرة تصير ضيفة بضغطة منها، فإخفاؤها عن إحداهما وحدها لا يمنعها. أما المسجّلة فتتحقق منها المنصة بحسابها.","A visitor becomes a guest with one tap, so hiding them from only one of the two does not stop her. A registered member is checked by her account.")}</p></div>
  <div class="card" data-ntr><h2>${L("التراخيص","Licences")}</h2>${I.length?I.map(x=>`<div class="item${x.on?"":" lcoff"}"><div class="lci"><img src="${esc(x.thumb)}" alt=""><div><b dir="auto">${esc(EN?x.title_en:x.title)}</b> <span class="st ${x.on?"a":"x"}">${x.on?L("ظاهر","Shown"):L("مخفي","Hidden")}</span><small><span>${L("رقم التصريح","Permit no.")}</span> <bdi dir="ltr">${esc(x.no)}</bdi></small></div></div><div class="acts"><button class="btn ghost sm" type="button" data-li="${+x.id}">${x.on?L("إخفاء","Hide"):L("إظهار","Show")}</button></div></div>`).join(""):`<p class="empty">${L("لا تراخيص بعد. ما دامت فارغة لا تظهر الأيقونة في المنصة.","No licences yet. While this is empty, the icon does not show on the platform.")}</p>`}</div>`;
  p.onclick=async e=>{if(TAB!=="lic"||busy)return;const k=e.target.closest("[data-lk]"),i=e.target.closest("[data-li]");if(!k&&!i)return;
    const id=i&&+i.dataset.li,x=id&&D.items.find(y=>y.id===id),key=k&&k.dataset.lk,on=k?!D.rules[key]:!x.on,w=key&&WHO.find(y=>y[0]===key);if(k&&k.disabled)return;
    const what=x?(on?[L("تظهر صورته بعلامة النادي المائية لمن سمحتِ لهن.","Its watermarked picture shows to those you allowed.")]:[L("تختفي صورته من المنصة، وتبقى بقية التراخيص.","Its picture leaves the platform. The other licences stay.")])
      :key==="shown"?(on?[L("تعود الأيقونة والصور لمن سمحتِ لهن.","The icon and pictures come back for those you allowed.")]:[L("تختفي الأيقونة والصور عن الجميع.","The icon and pictures disappear for everyone.")])
      :[on?L("تظهر لها الأيقونة والتراخيص.","The icon and licences show to her."):L("لا تظهر لها الأيقونة ولا التراخيص.","Neither the icon nor the licences show to her.")];
    const title=x?(on?L("إظهار ترخيص: ","Show licence: "):L("إخفاء ترخيص: ","Hide licence: "))+(EN?x.title_en:x.title):key==="shown"?(on?L("إظهار التراخيص","Show the licences"):L("إخفاء التراخيص","Hide the licences")):(on?L("إظهار التراخيص: ","Show the licences to: "):L("إخفاء التراخيص: ","Hide the licences from: "))+w[1];
    if(!await ask({title,what,back:L("يمكن تغيير ذلك في أي وقت، ولا يُحذف شيء.","You can change this at any time. Nothing is deleted."),yes:on?L("إظهار","Show"):L("إخفاء","Hide")}))return;
    busy=true;let er=null;try{er=(await db.rpc(x?"lic_show":"lic_rule",x?{i:id,v:on}:{k:key,v:on})).error}catch(z){er=z}busy=false;
    if(er){NET();return}toast(L("حُفظ ✓","Saved ✓"));window.drawLic()}}
})();
