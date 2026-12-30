/* منصة المشتركة للتصوير: أسماء مخترعة، ولا اتصال بقاعدة النادي، ولا يُرسل شيء. الساعة ثابتة على الثلاثاء 5 يناير 2027، 10:20 صباحًا */
(function(){var Q=new URLSearchParams(location.search),RD=Date,OFF=RD.parse("2027-01-05T10:20:00+03:00")-RD.now(),HOST="vgjefkcizxhzmpvuodfw.supabase.co",F=window.fetch.bind(window);
class FD extends RD{constructor(...a){a.length?super(...a):super(RD.now()+OFF)}static now(){return RD.now()+OFF}}window.Date=FD;
/* مانع الإعلانات يقفل open على نطاق المعاينات، فيتوقف سكربت المنصة كله */try{Object.defineProperty(window,"open",{configurable:true,writable:true,enumerable:true,value:function(){return null}})}catch(e){}
document.write("<style>*,*::before,*::after{animation-duration:.001s!important;animation-delay:0s!important;transition:none!important;caret-color:transparent!important}*{scrollbar-width:none!important}html{scroll-behavior:auto!important}::-webkit-scrollbar{display:none}</style>");
addEventListener("click",function(e){var a=e.target.closest&&e.target.closest("a[target=_blank]");if(a)e.preventDefault()},true);
try{localStorage.clear();sessionStorage.clear();localStorage.setItem("gf-look","bardi");if(Q.get("in"))localStorage.setItem("gf-mtk","mem");else if(!Q.get("new"))localStorage.setItem("gf-guest","1")}catch(e){}
try{if(navigator.serviceWorker)navigator.serviceWorker.register=function(){return Promise.reject()}}catch(e){}
var J=function(x,c){return Promise.resolve(new Response(JSON.stringify(x),{status:c||200,headers:{"content-type":"application/json"}}))};
var P=function(i,n,p,m,fd,ft,ib,pt){return{id:i,name:n,price:p,offer_price:null,offer_until:null,off:false,months:m,freeze_days:fd,freeze_times:ft,inbody:ib,pt:pt}};
var ME={email:"sara@example.com",no:null,name:"سارة محمد",reqs:[],members:[{id:1001,name:"سارة محمد",plan:"g6",start:"2026-12-30",end:"2027-06-29",status:"active",use:{pt:0,pt_max:0,inbody:1,inbody_max:3,freeze_n:0,freeze_times:2,freeze_d:0,freeze_days:25},receipts:[{plan:"اشتراك ٦ أشهر",price:2390,token:"x"}],visits:["2027-01-05T09:12:00+03:00","2027-01-03T18:40:00+03:00"]}]};
var ad=function(){return[{id:3,title:"تحدي الخطوات لشهر يناير",body:"سجّلي اسمكِ عند الاستقبال.",img:null,until:"2027-01-31"}]};
var CW=[{id:2,day:"2027-01-05",name:"زومبا",name_en:"Zumba",at:"18:30",coach:"جود",kind:"g",cap:20,n:14,me:null},{id:3,day:"2027-01-07",name:"كروس فت",name_en:"CrossFit",at:"19:00",coach:"ليان",kind:"g",cap:12,n:12,me:null},{id:1,day:"2027-01-10",name:"يوغا",name_en:"Yoga",at:"17:00",coach:"ليان",kind:"g",cap:15,n:6,me:null}];
window.MOCKLOG=[];
window.fetch=function(u,o){var s=String(u&&u.url||u);if(s.indexOf(HOST)<0)return/^https?:/.test(s)&&s.indexOf(location.origin)?Promise.reject(Error("no net")):F(u,o);var b={};try{b=JSON.parse(o&&o.body||"{}")}catch(e){}var m=s.match(/\/rpc\/(\w+)/),f=m&&m[1];window.MOCKLOG.push(f||s.replace(/^.*\/v1\//,"").replace(/\?.*/,""));
  if(!f){if(s.indexOf("site_layout")>0)return J([{k:"pre",v:[{on:false},{open:"2027-01-02T15:00:00+03:00"}]}]);if(s.indexOf("site_ads")>0)return J(ad());return J([],o&&o.method==="POST"?201:200)}
  if(f==="pay_mode")return J("off");if(f==="agree_start")return J({st:"sent",w:"a".repeat(48),wa:null});if(f==="agree_watch")return J({agreed:true,tk:"new"});
  if(f==="member_code")return J("sent");if(f==="member_login")return J("mem");if(f==="member_delete")return J(true);
  if(f==="member_me")return J(b.tk==="new"?{email:"noura@example.com",no:1,name:"نورة خالد",members:[],reqs:[]}:ME);
  if(f==="shop_public")return J((window.PV_SHOP||[]));if(f==="shop_mine")return J({orders:[],waits:[],programs:{1001:"إحماء عشر دقائق، ثم ثلاث جولات للجزء السفلي، ثم تمدد."},rated:{}});
  if(f==="body_mine")return J({1001:{ok:true,list:[{day:"2026-12-30",kg:64.2,fat:31,muscle:23.6}]}});if(f==="class_past")return J(Q.get("rate")&&!window.RATED?[{id:5,day:"2027-01-03",name:"يوغا",name_en:"Yoga",coach:"ليان",stars:null}]:[]);if(f==="class_rate"){window.RATED=1;return J("ok")}
  if(f==="class_rules")return J({cancel_h:2,can:true,until:null});if(f==="class_week")return J(CW);if(f==="class_set"){var c=CW.find(function(x){return x.id==b.cid});c.me=b.want?(c.n>=c.cap?"wait":"in"):null;return J(b.want?c.me:"ok")}if(f==="coaches")return J([{name:"ليان",job:"مدربة يوغا"}]);
  return J(null)}})();
