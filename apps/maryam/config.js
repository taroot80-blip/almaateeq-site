/* إعدادات متجر مريم المعاتيق
   1) من لوحة Supabase: Project Settings ← API انسخ Project URL وanon public key وضعهما هنا.
   2) المفتاح anon مفتاح عام يُوضع في الصفحة عادةً؛ لا تضع هنا مفتاح service_role أبدًا.
   إن بقيا فارغين يعمل المتجر بقائمة المنتجات المدمجة، والطلب يذهب إلى واتساب فقط. */
window.STORE = {
  supabaseUrl: "",
  supabaseKey: "",
  whatsapp: "96597702992",          // رقم مريم بالصيغة الدولية دون +
  name: "مريم المعاتيق",
  domain: "maryamalmaateeq.com"
};
