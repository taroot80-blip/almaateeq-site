/* منتجات مريم المنقولة من متجرها القديم (almaateeqmaryam.company.site) — ديسمبر 2026
   تُستعمل حين لا تكون قاعدة Supabase مربوطة بعد. بعد ربطها تُدار المنتجات من لوحة التحكم. */
window.SEED_PRODUCTS = (() => {
  const C = "https://d2j6dbq0eux0bg.cloudfront.net/images/76525814/";
  const nums = ["١","٢","٣","٤","٥","٦","٧","٨","٩"];
  return [
    { id:"sibtain", name:"مجموعة السبطين | عرض المولد", category:"عروض", price:10, images:[C+"products/820612246/5628204332.jpg"], options:[], stock:null, featured:true, sort:1,
      description:"" },
    { id:"ahfad-4", name:"أحفاد الطُّهر ٤ - ملصق معدني", category:"ملصقات", price:4.5, images:[C+"products/811003762/5536856764.jpg"], options:[], stock:null, featured:true, sort:2, description:"" },
    { id:"ghadir", name:"لوحة عيد الغدير - مضيئة", category:"لوحات", price:8.5, images:[C+"products/628657753/4121287121.jpg"], options:[], stock:7, featured:true, sort:3, description:"" },
    { id:"ahfad", name:"أحفاد الطُّهر", category:"ملصقات", price:0, images:[C+"products/724157726/4756500971.jpg"],
      options:[{name:"أحفاد الطُّهر ١",price:7},{name:"أحفاد الطُّهر ٣",price:7},{name:"أحفاد الطُّهر ٤",price:4.5}], stock:null, featured:false, sort:4, description:"" },
    { id:"ana-wa-ali", name:"لوحة أنا وعلي من شجرةٍ واحدة", category:"لوحات", price:8, images:[C+"4726197119.jpg"], options:[], stock:2, featured:true, sort:5, description:"" },
    { id:"sticker-packs", name:"حُزم الملصقات", category:"ملصقات", price:0, images:[C+"4693662296.jpg"],
      options:[{name:"ضامن الغزال وجواد الآل",price:1.4},{name:"سنا الزهراء",price:1.4},{name:"وعد الله المضمون",price:1.4}], stock:null, featured:false, sort:6,
      description:"إذا اخترتِ أكثر من تصميم، أضيفي كل تصميم إلى السلة على حدة." },
    { id:"pins", name:"دبابيس", category:"دبابيس", price:0, images:[C+"products/474541988/5619156241.jpg"],
      options:["الحُسين طفلاً","جناح فطرس","لا تبرد أبدًا","هُوني","خطوة الوصول","الحسن طفلاً"].map(n=>({name:n,price:7})), stock:null, featured:false, sort:7,
      description:"إذا اخترتِ أكثر من تصميم، أضيفي كل تصميم إلى السلة على حدة." },
    { id:"stickers", name:"ملصقات", category:"ملصقات", price:0, images:[C+"4089975183.jpg"],
      options:nums.map(n=>({name:"تصميم "+n,price:0.5})), stock:null, featured:false, sort:8,
      description:"إذا اخترتِ أكثر من تصميم، أضيفي كل تصميم إلى السلة على حدة." },
    { id:"gift-card", name:"بطاقة هدايا", category:"أخرى", price:0, images:[C+"3128174453.jpg"],
      options:[{name:"٥ د.ك",price:5},{name:"١٠ د.ك",price:10},{name:"١٥ د.ك",price:15}], stock:null, featured:false, sort:9,
      description:"بطاقة رقمية تُستعمل في شراء أي منتج من المتجر." }
  ];
})();
window.STORE_IMAGES = {
  logo: "https://d2j6dbq0eux0bg.cloudfront.net/images/76525814/3128174453.jpg",
  owner: "https://d2j6dbq0eux0bg.cloudfront.net/startersite/images/76525814/1656374644033.jpg"
};
