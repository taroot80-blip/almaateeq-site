/* باقات Glow Fitness. price السعر الأصلي، وoffer سعر العرض حتى OFFER_UNTIL، ثم يعود الأصلي وحده. يطابقها glow-offers.sql. الأسعار بالريال السعودي شاملة الضريبة. */
window.OFFER_UNTIL = Date.parse("2027-01-02T15:00:00+03:00");
window.SEED_PRODUCTS = [
  { id:"e1", name:"أجهزة فقط، شهر", category:"أجهزة فقط", price:450, offer:400, big:"١", unit:"شهر", sort:0,
    perks:["كل أجهزة النادي","دون الحصص الجماعية"], description:"اشتراك شهر كامل في الأجهزة." },
  { id:"g1", name:"اشتراك شهر", category:"اشتراك جماعي", price:550, offer:490, big:"١", unit:"شهر", featured:true, sort:1,
    perks:["كل الحصص الجماعية","يبدأ من تاريخ بدء الاشتراك"], description:"اشتراك شهر كامل في الحصص الجماعية." },
  { id:"g3", name:"اشتراك ٣ أشهر", category:"اشتراك جماعي", price:1350, offer:1200, big:"٣", unit:"أشهر", featured:true, sort:2,
    perks:["كل الحصص الجماعية","تجميد ١٥ يومًا مرة واحدة","قياسا InBody","مهلة ٥ أيام من تاريخ الدفع للتفعيل"], description:"" },
  { id:"g6", name:"اشتراك ٦ أشهر", category:"اشتراك جماعي", price:2390, offer:2200, big:"٦", unit:"أشهر", featured:true, sort:3,
    perks:["كل الحصص الجماعية","تجميد حتى ٢٥ يومًا على مرتين","٣ قياسات InBody","مهلة ٥ أيام من تاريخ الدفع للتفعيل"], description:"" },
  { id:"g12", name:"اشتراك سنة", category:"اشتراك جماعي", price:3700, offer:3200, big:"١٢", unit:"شهرًا", featured:true, badge:"الأوفر", sort:4,
    perks:["كل الحصص الجماعية","تجميد حتى ٤٠ يومًا على ٥ مرات","٥ قياسات InBody","مهلة ٥ أيام من تاريخ الدفع للتفعيل"], description:"" },
  { id:"pt12", name:"تدريب شخصي ١٢ حصة", category:"تدريب شخصي", price:1500, big:"١٢", unit:"حصة", sort:5,
    perks:["مدرّبة خاصة لكِ","قياسا InBody","تجميد ٣ أيام"], description:"" },
  { id:"pt16", name:"تدريب شخصي ١٦ حصة", category:"تدريب شخصي", price:1800, big:"١٦", unit:"حصة", sort:6,
    perks:["مدرّبة خاصة لكِ","قياسا InBody","تجميد ٣ أيام"], description:"" },
  { id:"pt20", name:"تدريب شخصي ٢٠ حصة", category:"تدريب شخصي", price:2000, big:"٢٠", unit:"حصة", badge:"الأوفر", sort:7,
    perks:["مدرّبة خاصة لكِ","قياسا InBody","تجميد ٧ أيام"], description:"" }
].map(p=>Object.assign({images:[],options:[],stock:null},p));
(()=>{const L=window.SEED_PRODUCTS.filter(p=>p.offer),left=window.OFFER_UNTIL-Date.now();if(left<=0)return;
  L.forEach(p=>{p.was=p.price;p.price=p.offer});
  if(left<2e9)setTimeout(()=>{L.forEach(p=>{p.price=p.was;delete p.was});dispatchEvent(new Event("glow-prices"))},left)})();
window.STORE_IMAGES = {};
/* الباقات من القاعدة (packs في glow-room.sql): تغيّرها المديرة من «غرفة التحكم»، فتُطبَّق على القائمة نفسها. وما فوق يبقى لمن لا إنترنت عنده.
   all: تُبقي المخفية (للوحة الإدارة، لأن مشتركات عليها). تعيد true إن تغيّر شيء */
window.glowPacks = (() => { let t = 0; const L = window.SEED_PRODUCTS, ar = n => String(n).replace(/\d/g, d => "٠١٢٣٤٥٦٧٨٩"[d]), un = (n, a) => n === 1 ? a[0] : n === 2 ? a[1] : ar(n) + " " + (n < 11 ? a[2] : a[3]);
  const own = Object.fromEntries(L.map(p => [p.id, p])), D = {e1:[0,0,0],g1:[0,0,0],g3:[15,1,2],g6:[25,2,3],g12:[40,5,5],pt12:[3,1,2],pt16:[3,1,2],pt20:[7,1,2]};
  const perks = r => [...(r.sessions ? ["مدرّبة خاصة لكِ"] : ["المدة " + un(r.months || 1, ["شهر", "شهران", "أشهر", "شهرًا"])]), ...(r.fd ? ["تجميد " + un(r.fd, ["يوم واحد", "يومين", "أيام", "يومًا"]) + (r.ft === 1 ? " مرة واحدة" : r.ft === 2 ? " على مرتين" : " على " + ar(r.ft) + (r.ft < 11 ? " مرات" : " مرة"))] : []), ...(r.inbody ? [r.inbody === 1 ? "قياس InBody واحد" : r.inbody === 2 ? "قياسا InBody" : ar(r.inbody) + (r.inbody < 11 ? " قياسات InBody" : " قياسًا InBody")] : [])];
  const f = (rows, all) => { if (!Array.isArray(rows) || !rows.length) return false; const was = JSON.stringify(L), out = []; let next = 0;
    rows.forEach((r, i) => { if (!r || !r.id || !r.shown && !(all && r.name)) return; const o = own[r.id], d = D[r.id], same = o && d && d[0] === (r.fd || 0) && (d[0] ? d[1] === r.ft : true) && d[2] === (r.inbody || 0), off = r.offer && Date.parse(r.until) > Date.now();
      const p = Object.assign({ images: [], options: [], stock: null, description: "", big: ar(r.sessions || (r.months === 12 ? 12 : r.months || 1)), unit: r.sessions ? (r.sessions < 11 ? "حصص" : "حصة") : (r.months || 1) < 2 ? "شهر" : r.months === 2 ? "شهران" : r.months < 11 ? "أشهر" : "شهرًا" }, o || {}, { id: r.id, name: r.name, category: r.cat || (r.sessions ? "تدريب شخصي" : "اشتراك جماعي"), sort: i, months: r.months, price: off ? +r.offer : +r.price, description: r.about || "", color: r.color || null, img: r.img || null, aud: r.aud || "all", bk_day: r.bk_day, bk_week: r.bk_week, bk_month: r.bk_month, scans_day: r.scans_day, to_d: r.to_d, perks: same ? o.perks : [...(o ? o.perks.filter(x => !/تجميد|InBody|المدة/.test(x)) : []), ...perks(r).filter(x => !o || !/المدة|مدرّبة/.test(x))] });
      delete p.was; delete p.until; if (r.shown === false) p.hidden = true; else delete p.hidden; if (off) { p.was = +r.price; p.until = r.until; const x = Date.parse(r.until); if (!next || x < next) next = x } out.push(p) });
    if (!out.length) return false; L.splice(0, L.length, ...out); clearTimeout(t); if (next && next - Date.now() < 2e9) t = setTimeout(() => { if (f(rows, all)) dispatchEvent(new Event("glow-packs")) }, next - Date.now() + 500);
    return JSON.stringify(L) !== was };
  return f })();
