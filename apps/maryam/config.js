/* إعدادات متجر مريم المعاتيق
   1) من لوحة Supabase: Project Settings ← API انسخ Project URL وanon public key وضعهما هنا.
   2) المفتاح anon مفتاح عام يُوضع في الصفحة عادةً؛ لا تضع هنا مفتاح service_role أبدًا.
   إن بقيا فارغين يعمل المتجر بقائمة المنتجات المدمجة، والطلب يذهب إلى واتساب فقط. */
window.STORE = {
  supabaseUrl: "https://ittpzfwwdfxnghslnkkj.supabase.co",
  supabaseKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Iml0dHB6Znd3ZGZ4bmdoc2xua2tqIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTc2NDE2NTYsImV4cCI6MjExMzIxNzY1Nn0.cXvdTWPTza67KTKsSI_ibSAqt8aF3-2gO6ZMAtf5Olc",
  whatsapp: "96597702992",          // رقم مريم بالصيغة الدولية دون +
  name: "مريم المعاتيق",
  domain: "maryamalmaateeq.com"
};
