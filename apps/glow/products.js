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
