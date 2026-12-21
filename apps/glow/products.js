/* باقات Glow Fitness كما وردت في ملف الإعداد (ديسمبر 2026). الأسعار بالريال السعودي شاملة الضريبة. */
window.SEED_PRODUCTS = [
  { id:"g1", name:"اشتراك شهر", category:"اشتراك جماعي", price:490, big:"١", unit:"شهر", featured:true, sort:1,
    perks:["كل الحصص الجماعية","يبدأ من تاريخ بدء الاشتراك"], description:"اشتراك شهر كامل في الحصص الجماعية." },
  { id:"g3", name:"اشتراك ٣ أشهر", category:"اشتراك جماعي", price:1290, big:"٣", unit:"أشهر", featured:true, sort:2,
    perks:["كل الحصص الجماعية","تجميد ١٠ أيام مرة واحدة","مهلة ٥ أيام من تاريخ الدفع للتفعيل"], description:"" },
  { id:"g6", name:"اشتراك ٦ أشهر", category:"اشتراك جماعي", price:2390, big:"٦", unit:"أشهر", featured:true, sort:3,
    perks:["كل الحصص الجماعية","تجميد حتى ٢٠ يومًا على مرتين","مهلة ٥ أيام من تاريخ الدفع للتفعيل"], description:"" },
  { id:"g12", name:"اشتراك سنة", category:"اشتراك جماعي", price:3700, big:"١٢", unit:"شهرًا", featured:true, badge:"الأوفر", sort:4,
    perks:["كل الحصص الجماعية","تجميد حتى ٣٠ يومًا على ٥ مرات","مهلة ٥ أيام من تاريخ الدفع للتفعيل"], description:"" },
  { id:"pt12", name:"تدريب شخصي ١٢ حصة", category:"تدريب شخصي", price:1500, big:"١٢", unit:"حصة", sort:5,
    perks:["مدرّبة خاصة لكِ","قياسا InBody","تجميد ٣ أيام"], description:"" },
  { id:"pt16", name:"تدريب شخصي ١٦ حصة", category:"تدريب شخصي", price:1800, big:"١٦", unit:"حصة", sort:6,
    perks:["مدرّبة خاصة لكِ","قياسا InBody","تجميد ٣ أيام"], description:"" },
  { id:"pt20", name:"تدريب شخصي ٢٠ حصة", category:"تدريب شخصي", price:2000, big:"٢٠", unit:"حصة", badge:"الأوفر", sort:7,
    perks:["مدرّبة خاصة لكِ","قياسا InBody","تجميد ٧ أيام"], description:"" }
].map(p=>Object.assign({images:[],options:[],stock:null},p));
window.STORE_IMAGES = {};
