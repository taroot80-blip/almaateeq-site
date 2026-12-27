/* تراخيص النادي الرسمية في المنصة: أيقونة مضيئة صغيرة بجانب «عن Glow Fitness»، وضغطة واحدة تُخرج التراخيص مصغّرة.
   القاعدة هي التي تقرر من يراها (glow-licences.sql). ولا تُحفظ الصور في الجهاز، فإن أخفتها الإدارة لم تصل إلى أحد بعدها */
(()=>{
const EN=window.LANG==="en",L=(a,e)=>EN?e:a;
const G=window.GLIC;if(!G)return;const{db:DB,$,esc}=G;
const head=document.querySelector("#about .about h2");if(!head)return;
const BADGE='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2.8l2.3 1.7 2.8-.1.8 2.7 2.3 1.6-.9 2.7.9 2.7-2.3 1.6-.8 2.7-2.8-.1L12 20l-2.3-1.7-2.8.1-.8-2.7-2.3-1.6.9-2.7-.9-2.7 2.3-1.6.8-2.7 2.8.1z"/><path d="M8.6 11.5l2.3 2.3 4.5-4.7"/></svg>';
const css=document.createElement("style");css.textContent=`
.lich{display:flex;align-items:center;flex-wrap:wrap;gap:4px 14px;margin-bottom:8px}.lich h2{margin-bottom:0!important}
.licb{display:inline-flex;align-items:center;gap:9px;min-height:44px;padding:0 4px;color:var(--cink);font-weight:700;font-size:.95rem;transition:transform .14s var(--ease)}
.licb[hidden]{display:none}.licb:active{transform:scale(.96)}
.licb i{position:relative;flex:none;width:30px;height:30px;border-radius:50%;display:grid;place-items:center;background:linear-gradient(145deg,#ffe39a,#F2B632 60%,#d9951b);color:#2a1a08;box-shadow:0 0 0 3px rgba(242,182,50,.2),0 0 14px rgba(242,182,50,.6)}
.licb i::after{content:"";position:absolute;inset:-4px;border-radius:50%;background:conic-gradient(from 0deg,transparent 0 58%,rgba(242,182,50,.25) 72%,#F2B632 92%,#fff3c4 97%,transparent 100%);-webkit-mask:radial-gradient(closest-side,transparent calc(100% - 2.5px),#000 calc(100% - 2px));mask:radial-gradient(closest-side,transparent calc(100% - 2.5px),#000 calc(100% - 2px));animation:ring 3.6s linear infinite}
.licb svg{width:21px;height:21px;fill:none;stroke:currentColor;stroke-width:1.7;stroke-linecap:round;stroke-linejoin:round}
.licb span{border-bottom:1px solid var(--gold);line-height:1.5}
.licg{display:grid;grid-template-columns:repeat(auto-fill,minmax(104px,1fr));gap:12px;margin:14px 0 6px;padding:0;list-style:none}
@media(min-width:560px){.licg{grid-template-columns:repeat(auto-fill,minmax(132px,1fr))}}
.licg button{display:flex;flex-direction:column;gap:6px;width:100%;height:100%;padding:7px 7px 9px;border-radius:calc(14px*var(--rad,1) + 2px);background:var(--fld);border:1px solid var(--line);color:var(--cink);text-align:center;transition:transform .16s var(--ease),border-color .2s;animation:pop .42s var(--ease) both}
.licg button:active{transform:scale(.96)}@media(hover:hover) and (pointer:fine){.licg button:hover{border-color:var(--gold)}}
.licg button[aria-busy=true]{opacity:.6}
.licg img{width:100%;aspect-ratio:3/4;object-fit:contain;border-radius:6px;background:#fff;-webkit-touch-callout:none;-webkit-user-select:none;user-select:none;-webkit-user-drag:none}
.licg b{font-size:.88rem;line-height:1.4;font-weight:700;flex:1}.licg small{font-size:.8rem;color:var(--cmute);line-height:1.4}.licg bdi{display:block;font-weight:800;color:var(--cink);font-variant-numeric:tabular-nums;overflow-wrap:anywhere}
@media print{.licg{display:none!important}}`;document.head.appendChild(css);

const row=document.createElement("div"),b=document.createElement("button");
row.className="lich";head.before(row);row.append(head,b);
b.type="button";b.className="licb";b.id="licB";b.hidden=true;b.setAttribute("data-ntr","");b.innerHTML=`<i>${BADGE}</i><span>${L("تراخيصنا الرسمية","Our official licences")}</span>`;
const who=()=>({tk:G.tk()||null,g:G.guest()});

/* تظهر الأيقونة لمن سمحت لها الإدارة. ويُعاد السؤال حين تدخل بحسابها أو تخرج أو تصير ضيفة */
let last="",turn=0;
async function look(force){const w=who(),k=JSON.stringify(w);if(!force&&k===last)return;last=k;const t=++turn;
  try{const{data,error}=await DB.rpc("lic_count",w);if(t!==turn)return;if(error){last="";b.hidden=true;return}b.hidden=!(data>0)}catch(e){if(t===turn){last="";b.hidden=true}}}
look();
const hello=document.getElementById("hello");if(hello)new MutationObserver(()=>look()).observe(hello,{childList:true,subtree:true});
document.addEventListener("visibilitychange",()=>{if(!document.hidden)look(true)});

const H=t=>`<h2 id="shT" data-ntr>${L("تراخيصنا الرسمية","Our official licences")}</h2><p class="note" data-ntr>${t}</p>`;
b.onclick=async()=>{
  open(H(L("جارٍ فتح التراخيص…","Opening the licences…")));$("#shBody").onclick=null;
  let D=null;try{const{data,error}=await DB.rpc("lic_list",who());if(!error)D=data}catch(e){}
  if(!$("#sheet").classList.contains("on")||!$("#shT")||!/licences|تراخيصنا/.test($("#shT").textContent))return;
  if(!Array.isArray(D)){$("#shBody").innerHTML=H(L("تعذّر فتح التراخيص. تأكدي من الإنترنت ثم اضغطي الأيقونة مرة أخرى.","The licences did not open. Check your internet, then tap the icon again."));return}
  if(!D.length){b.hidden=true;$("#shBody").innerHTML=H(L("التراخيص غير معروضة الآن.","The licences are not on display right now."));return}
  $("#shBody").innerHTML=H(L("اضغطي أي ترخيص لتكبيره. حجبنا الأسماء والأرقام الشخصية حفظًا للخصوصية.","Tap a licence to enlarge it. Names and personal numbers are covered for privacy."))+
    `<ul class="licg" data-ntr>${D.map((x,i)=>`<li><button type="button" data-lic="${+x.id}" style="animation-delay:${i*45}ms"><img src="${esc(x.thumb)}" alt="" draggable="false"><b>${esc(EN?x.title_en:x.title)}</b><small>${L("رقم التصريح","Permit no.")}<bdi dir="ltr">${esc(x.no)}</bdi></small></button></li>`).join("")}</ul>`;
  $("#shBody").onclick=async e=>{const c=e.target.closest("[data-lic]");if(!c||c.getAttribute("aria-busy")==="true")return;c.setAttribute("aria-busy","true");
    let im=null,er=null;try{const r=await DB.rpc("lic_img",{i:+c.dataset.lic,...who()});im=r.data;er=r.error}catch(x){er=x}c.removeAttribute("aria-busy");if(!c.isConnected)return;
    if(er){toast(L("تعذّر فتح الترخيص. تأكدي من الإنترنت","The licence did not open. Check your internet"));return}
    if(!im){toast(L("لم يعد هذا الترخيص معروضًا","This licence is no longer on display"));look(true);return}
    openViewer([im],0,c.querySelector("b").textContent,true)}};
["contextmenu","dragstart"].forEach(v=>document.addEventListener(v,e=>{if(e.target.closest&&e.target.closest(".licg"))e.preventDefault()}));
})();
