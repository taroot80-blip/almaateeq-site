/* تعريب متجر مريم: عربي / English
   - الواجهة كلها تترجم من قاموس، والنصوص التي يكتبها الزبون أو مريم (أسماء المنتجات، الأوصاف، العناوين) تبقى كما هي.
   - خانات الكتابة تقبل العربي والإنجليزي في الواجهتين (dir=auto)، والأرقام العربية تُقبل أيضًا. */
(function(){
"use strict";
var KEY=window.I18N_KEY||"mm-lang",LANG="ar";try{LANG=localStorage.getItem(KEY)==="en"?"en":"ar"}catch(e){}
window.LANG=LANG;window.LOC=LANG==="en"?"en-US":"ar-KW";
var H=document.documentElement;
window.setLang=function(l){try{localStorage.setItem(KEY,l)}catch(e){}
  try{sessionStorage.setItem("mm-relang","1")}catch(e){}
  H.classList.add("lswap");setTimeout(function(){location.reload()},220)};
if(LANG!=="en")return;
H.lang="en";H.dir="ltr";
document.title=window.I18N_TITLE||"Maryam Almaateeq · Made with love for Al-Hussain";

/* القاموس: النص العربي كاملًا ← الإنجليزي */
var D={
"مريم المعاتيق":"Maryam Almaateeq","بطاقة بنكية: فيزا، ماستركارد، مدى":"Bank card: Visa, Mastercard, mada","تدفع الآن في صفحة آمنة. بطاقة كي نت لها رابط من مريم.":"Pay now on a secure page. For KNET, Maryam sends you a link.","قريبًا":"Coming soon","ستتمكن من الدفع ببطاقتك من هنا مباشرة.":"You will be able to pay with your card right here.","ادفع الآن بالبطاقة":"Pay now by card","تعذّر فتح صفحة الدفع. طلبك محفوظ. جرّب مرة أخرى، أو أرسله لمريم على واتساب.":"The payment page did not open. Your order is saved. Try again, or send it to Maryam on WhatsApp.","إبلاغ":"Report","اضغط مرة أخرى للإبلاغ":"Tap again to report","لم يُرسل البلاغ، حاول مرة أخرى":"Report not sent, please try again","وصل البلاغ، شكرًا لك":"Report received, thank you","حذف حسابي نهائيًا":"Delete account","يُحذف بريدك واسمك ورقمك وعناوينك وسلتك وتقييماتك، ولا يمكن التراجع عن ذلك.":"Your email, name, phone, addresses, cart and reviews are deleted. This cannot be undone.","تبقى المنتجات والمبالغ في الطلبات المنتهية للحسابات، بلا اسم ولا عنوان. وإن كان لك طلب جارٍ بقي ما يلزم لتوصيله، ثم يُمسح.":"Items and amounts of finished orders are kept for accounting, with no name or address. If an order is in progress, what is needed to deliver it stays until then, and is erased afterwards.","أبقِ حسابي":"Keep my account","احذف حسابي":"Delete my account","اضغط مرة أخرى لتأكيد الحذف":"Tap again to confirm deletion","جارٍ الحذف…":"Deleting…","حُذف حسابك":"Your account was deleted","تعذّر الحذف الآن. حاول مرة أخرى، أو راسلنا من صفحة حذف الحساب.":"Could not delete now. Try again, or write to us from the account deletion page.","سياسة الخصوصية":"Privacy policy","حذف الحساب":"Delete account",
"صُنِعَ بِحُبِّ":"Made with love for","صُنِعَ بِحُبِّ الحسين":"Made with love for Al-Hussain","الحسين":"Al-Hussain",
"عليه السلام":"(peace be upon him)","· صُنع في الكويت":"· Made in Kuwait","صُنع في الكويت":"Made in Kuwait",
"صُنِعَ بِحُبِّ الحسين عليه السلام":"Made with love for Al-Hussain (pbuh)",
"الإعدادات والقائمة":"Settings & menu","البحث":"Search","التلقائي: واجهة ٢ في النهار والمكان المضيء، وواجهة ١ في الليل والمكان المظلم.":"Auto: look 2 by day and in bright places, look 1 at night and in dark places.","واجهة ٢: بيج هادئ بلمسات ذهبية.":"Look 2: calm beige with gold touches.","الإضاءة: تلقائي":"Lighting: auto","الإضاءة: نهار":"Lighting: day","الإضاءة: ليل":"Lighting: night","الإضاءة: تلقائي — تتبع الوقت وإضاءة المكان":"Lighting: auto — follows time and room light","الإضاءة: نهار ☀️":"Lighting: day ☀️","الإضاءة: ليل 🌙":"Lighting: night 🌙","المفضلة":"Favorites","السلة":"Cart","ابحث عن لوحة أو ملصق أو دبوس…":"Search for a frame, sticker or pin…",
"ابحث عن لوحة أو ملصق أو دبوس":"Search for a frame, sticker or pin",
"مختارات مريم":"Maryam's picks","كل المنتجات":"All products","الأقسام":"Categories","الكل":"All",
"عروض":"Offers","ملصقات":"Stickers","لوحات":"Frames","دبابيس":"Pins","أخرى":"Other","عروض ·":"Offers ·","ملصقات ·":"Stickers ·","لوحات ·":"Frames ·","دبابيس ·":"Pins ·","أخرى ·":"Other ·",
"من هي مريم المعاتيق؟":"Who is Maryam Almaateeq?","من هي مريم":"About Maryam",
"هاوية لعدّة فنون، أفضّل توظيفها في خدمة الإمام الحنون - الحسين بن علي عليهما السلام - بصناعة منتجات بتصاميم فريدة وأسعار رمزية.":"An amateur of several arts, which I love to put in the service of the kind Imam, Al-Hussain ibn Ali (peace be upon them), by making products with unique designs at token prices.",
"أرجو من الله ورسوله وأهل بيت رسوله القبول.":"I ask God, His Messenger and the Messenger's Household to accept it.",
"للتواصل":"Contact","التواصل":"Contact","الهاتف":"Phone","واتساب":"WhatsApp","الشحن الدولي: التكلفة والمدة":"International shipping: cost and time","تجدني في":"Find me on",
"إنستغرام":"Instagram","شارك المتجر":"Share the store","قيّم التطبيق":"Rate the app","شارك التطبيق":"Share the app","إعادة عرض الجولة التعريفية":"Replay the intro tour","فيسبوك":"Facebook","بنترست":"Pinterest",
"إشراف وتصميم وإعداد":"Supervision, design & build","المطوّر:":"Developer:","المطوّر":"Developer","تصميم مواقع ومنصات وتطبيقات":"Websites, platforms & apps design",
"إغلاق":"Close","رجوع":"Back","حسنًا":"OK","حفظ":"Save","تعديل":"Edit","إرسال":"Send","تطبيق":"Apply","دخول":"Sign in","خروج":"Sign out","شكرًا":"Thank you",
"شعار مريم المعاتيق":"Maryam Almaateeq logo","نفدت الكمية":"Sold out","بطاقة الهدايا":"Gift card","حدد مبلغ الهدية ليشتري به ما يحب":"Choose a gift amount so they can buy what they love","أهدِ الآن من تحب":"Gift someone you love","مبلغ آخر":"Other amount","اختر المبلغ":"Choose amount","اسم المُهدى إليه":"Recipient name","أضف البطاقة إلى السلة":"Add card to cart","متوفر":"In stock","مسجّلة رسميًا كممارسة حرة · اعرض الوثيقة":"Officially registered freelancer · view certificate","اقترح منتجًا":"Suggest a product","بلّغ عن مشكلة":"Report a problem","أرسل الاقتراح":"Send suggestion","أرسل البلاغ":"Send report","أرسله عبر واتساب أيضًا":"Also send via WhatsApp","＋ أضف صورة":"＋ Add image","اسمك (اختياري)":"Your name (optional)","رقمك أو إيميلك للرد (اختياري)":"Your phone or email for a reply (optional)","أين تريد التوصيل؟":"Where should we deliver?","داخلي":"Domestic","خارجي":"International","داخل الكويت":"Inside Kuwait","خارجي (الخليج)":"International (GCC)","الشحن الخارجي المجاني":"Free international shipping","قيمة الطلب:":"Order value:","لتحصل على شحن خارجي مجاني!":"to get free international shipping!","أضف":"Add","🎉 صار الشحن الخارجي مجانيًا لطلبك!":"🎉 Your international shipping is now free!","طلب مسبق":"Pre-order","جاهز للاستلام":"Ready for pickup","نفدت":"Sold out","اطلب الآن":"Order now","جديد":"New","المنتج":"Product","المنتجات":"Products","منتج":"Product",
"لا يوجد منتج بهذا الاسم. جرّب كلمة أخرى مثل: لوحة أو دبوس.":"No product with this name. Try another word like: frame or pin.",
"اختر التصميم":"Choose a design","اختر تصميمًا أولًا":"Choose a design first","الكمية":"Quantity","زيادة":"Increase","إنقاص":"Decrease",
"كل الكمية المتوفرة في سلّتك":"All available stock is in your cart","نفدت الكمية حاليًا. أضفه إلى المفضلة لتجده حين يتوفر.":"Sold out for now. Add it to your favorites to find it when it is back.",
"أضف إلى السلة":"Add to cart","أُضيف إلى السلة ✓":"Added to cart ✓","أُضيف إلى السلة":"Added to cart",
"سلتك فارغة. اختر من المنتجات وأضفها هنا.":"Your cart is empty. Pick some products and add them here.","تصفّح المنتجات":"Browse products",
"التوصيل (سعر موحّد)":"Delivery (flat rate)","المجموع":"Total","التوصيل":"Delivery","توصيل":"Delivery","استلام":"Pickup","الخصم":"Discount","المبلغ":"Amount",
"بعض المنتجات نفدت أو قلّت كميتها. احذفها أو أنقص الكمية لتكمل الطلب.":"Some products sold out or are running low. Remove them or reduce the quantity to complete the order.",
"إتمام الطلب":"Checkout","هذه كل الكمية المتوفرة":"That's all the available stock","تُفرَّغ السلة المتروكة بعد 3 أيام":"An abandoned cart is emptied after 3 days",
"صباحًا":"AM","مساءً":"PM","الاستلام متوقف حاليًا":"Pickup is currently paused","اليوم بتوقيت الكويت":"Today, Kuwait time",
"ساعة بعقارب تُحرَّك باليد":"Clock with hands you move by hand","ساعة لاختيار الوقت: اسحب العقرب القصير للساعة والطويل للدقائق":"Time picker: drag the short hand for hours and the long hand for minutes",
"بيانات الطلب":"Order details","تُحفظ بياناتك في حسابك.":"Your details are saved in your account.",
"تُحفظ بياناتك على هذا الجهاز. سجّل حسابًا لتحفظها وتتابع طلباتك.":"Your details are saved on this device. Create an account to keep them and track your orders.",
"الاسم":"Name","اكتب الاسم":"Enter your name","رقم الهاتف":"Phone number","اكتب رقمًا صحيحًا من ٨ أرقام":"Enter a valid 8-digit number","رقم من 8 أرقام":"8-digit number",
"البريد الإلكتروني (اختياري)":"Email (optional)","صيغة البريد غير صحيحة":"Invalid email format","طريقة الاستلام":"Delivery method","(متوقف حاليًا)":"(currently paused)","متوقف حاليًا)":"currently paused)",
"عنوان التوصيل":"Delivery address","اختر عنوانًا أو أضف عنوانًا جديدًا":"Choose an address or add a new one","المنطقة":"Area","اختر منطقتك":"Choose your area",
"منطقتي غير موجودة، سأكتبها بيدي":"My area isn't listed, I'll type it","اختر المنطقة":"Choose the area","اكتب المنطقة والمحافظة":"Type the area and governorate","اكتب المنطقة":"Type the area",
"القطعة":"Block","الشارع":"Street","الجادة":"Avenue","المنزل":"House","المحافظة":"Governorate",
"احفظ هذا العنوان ليظهر في عناوينك عند الشراء القادم":"Save this address for your next purchase",
"تحتاج المنتج قبل تاريخ معين؟":"Need it before a certain date?","هذا للطلبات المستعجلة.":"This is for urgent orders.","التاريخ":"Date","اختر تاريخًا من اليوم فصاعدًا":"Choose a date from today on",
"أرسل الطلب":"Send order","حذف هذا العنوان":"Delete this address","عنوان جديد":"New address","الخصم غير متاح الآن":"Discounts are not available now","جارٍ التحقق…":"Checking…","جارٍ التحقق":"Checking",
"طُبّق الخصم":"Discount applied","طُبّق الخصم ✓":"Discount applied ✓","الكود غير صالح":"Invalid code","جارٍ حفظ الطلب…":"Saving the order…","جارٍ حفظ الطلب":"Saving the order",
"كود الخصم":"Discount code","كود الخصم (اختياري)":"Discount code (optional)","ملاحظات":"Notes","ملاحظات (اختياري)":"Notes (optional)","البريد":"Email","العنوان":"Address",
"طلبك جاهز للإرسال إلى مريم.":"Your order is ready to send to Maryam.","الدفع أونلاين":"Online payment",
"بعد أن تؤكد مريم طلبك يصلك رابط الدفع الإلكتروني (كي نت أو بطاقة) على واتساب، ويبدأ تجهيز طلبك بعد الدفع.":"Once Maryam confirms your order, you'll get an online payment link (KNET or card) on WhatsApp, and your order is prepared after payment.",
"أرسل الطلب لمريم على واتساب":"Send the order to Maryam on WhatsApp","تحميل الفاتورة":"Download invoice","العودة إلى المتجر":"Back to the store","فاتورة":"Invoice","الفاتورة":"Invoice",
"يصلك رابط الدفع الإلكتروني على واتساب بعد تأكيد الطلب.":"You'll get the online payment link on WhatsApp after the order is confirmed.","حُمّلت الفاتورة":"Invoice downloaded",
"أُضيف إلى المفضلة":"Added to favorites","أُضيف إلى المفضلة ♥":"Added to favorites ♥","حُذف من المفضلة":"Removed from favorites","إزالة من المفضلة":"Remove from favorites",
"لم تضيف منتجات إلى المفضلة بعد. اضغط ♡ على أي منتج ليُحفظ هنا.":"No favorites yet. Tap ♡ on any product to keep it here.",
"الشحن الدولي":"International shipping","نشحن منتجاتنا إلى دول الخليج والعالم.":"We ship our products to the Gulf countries and worldwide.",
"• تُحسب تكلفة الشحن حسب البلد ووزن الطلب.":"• Shipping cost depends on the country and order weight.","• مدة الوصول عادةً من 5 إلى 10 أيام عمل.":"• Delivery usually takes 5 to 10 working days.",
"• راسلينا على واتساب مع اسم البلد والمدينة، ونرسل لك التكلفة قبل التأكيد.":"• Message us on WhatsApp with your country and city, and we'll send you the cost before confirming.",
"• راسلنا على واتساب مع اسم البلد والمدينة، ونرسل لك التكلفة قبل التأكيد.":"• Message us on WhatsApp with your country and city, and we'll send you the cost before confirming.",
"اسأل عن الشحن إلى بلدك":"Ask about shipping to your country",
"الخط ١":"Font 1","الخط ٢":"Font 2","الخط ٣":"Font 3","الخط ٤":"Font 4","حسابي":"My account","ثبّت المتجر على هاتفك":"Install the store on your phone",
"حجم الخط":"Text size","تصغير الخط":"Smaller text","تكبير الخط":"Larger text","الخط":"Font","الواجهة":"Look","الإضاءة":"Lighting","التلقائي":"Auto","الذهبي":"Gold","الفاتح":"Light","البردي":"Papyrus",
"التلقائي: ذهبي مع البيجي في النهار والمكان المضيء، وأسود مع الذهبي في الليل والمكان المظلم.":"Auto: gold on beige by day and in bright places, black with gold at night and in dark places.",
"التسويق: أبيض بلمسات خضراء وذهبية.":"Marketing: white with green and gold touches.","البيجي: ذهبي على أرضية بيجية فاتحة.":"Beige: gold on a light beige ground.","البيجي":"Beige","التسويق":"Marketing","البردي: ورق بردي على رفوف المكتبة.":"Papyrus: papyrus paper on library shelves.","الذهبي: داكن دافئ بلمسات ذهبية.":"Gold: warm dark with golden touches.",
"خروج بضغطتين":"Sign out (2 taps)","ضيف":"Guest","تسجيل الدخول":"Sign in","ستخرج من حسابك · اضغط للتأكيد":"You'll be signed out · tap to confirm","خرجتَ من الحساب":"You signed out",
"اضغط مرة أخرى للخروج":"Tap again to sign out","انتبه! ستخرج من الحساب · اضغط للتأكيد":"Careful! You'll be signed out · tap to confirm","جارٍ الخروج…":"Signing out…","جارٍ الخروج":"Signing out",
"جارٍ تثبيت المتجر…":"Installing the store…","يصير المتجر أيقونة على شاشتك، ويفتح كالتطبيق، ويعمل حتى دون إنترنت بآخر نسخة.":"The store becomes an icon on your screen, opens like an app, and works offline with its latest version.",
"افتح المتجر في متصفح":"Open the store in the browser","اضغط زر المشاركة":"Tap the Share button","في أسفل الشاشة.":"at the bottom of the screen.","اختر":"Choose","اضغط":"Tap",
"(إضافة إلى الشاشة الرئيسية).":"(Add to Home Screen).","(إضافة).":"(Add).","اضغط النقاط الثلاث":"Tap the three dots","في أعلى المتصفح.":"at the top of the browser.","(تثبيت التطبيق) أو":"(Install app) or","(تثبيت).":"(Install).",
"رسالة من متجر مريم المعاتيق":"A message from Maryam Almaateeq's store","عذرًا، دخولك إلى المتجر موقوف":"Sorry, your access to the store is suspended",
"أوقفت إدارة متجر مريم المعاتيق دخولك إلى المتجر. إن كان في الأمر خطأ فتواصل مع المتجر.":"The store's management has suspended your access. If this is a mistake, please contact the store.",
"أهلًا وسهلًا يا 🌸":"Welcome 🌸","أهلًا وسهلًا يا":"Welcome","أنت داخل حسابك":"You're signed in","أهلًا وسهلًا بضيفنا العزيز 🌸":"Welcome, dear guest 🌸","أهلًا وسهلًا بضيفنا العزيز":"Welcome, dear guest",
"تتصفّح كضيف":"Browsing as a guest","حسابي · تسجيل الدخول":"My account · Sign in","تصفّح كضيف":"Browse as guest","اضغط مرة أخرى":"Tap again","اخرج من الإعدادات ⚙":"Sign out from settings ⚙","اخرج من الإعدادات":"Sign out from settings",
"تسجيل الخروج":"Sign out","خرجتَ من وضع الضيف":"You left guest mode","انتبه! ستخرج من وضع الضيف · اضغط للتأكيد":"Careful! You'll leave guest mode · tap to confirm",
"حجم الخط والواجهات":"Text size & looks","الذهبية":"Gold","دافئة بلمسات ذهبية وحركة حيّة (الأساسية)":"Warm, golden touches and lively motion (default)","البيضاء":"White","بيضاء بسيطة كمتجر مريم الأصلي":"Simple white like Maryam's original store",
"تسويق":"Marketing","فاتحة خفيفة، أخضر وذهبي وبطاقات بيضاء":"Light and airy: green, gold and white cards","مكتبية":"Library","ورق بردي على رفوف مكتبة من خشب الجوز":"Papyrus paper on walnut library shelves","اختر الواجهة":"Choose a look",
"تُحفظ على هذا الجهاز. ولكل واجهة نسخة فاتحة وداكنة تتبع «الإضاءة» في الإعدادات.":"Saved on this device. Each look has light and dark versions that follow “Lighting” in settings.",
"إعجاب":"Like","عدد الشراء":"Purchases","تقييم":"Rating","لا تقييم بعد":"No ratings yet","سجّل الدخول لتقييم المنتج والتعليق":"Sign in to rate and comment","قيّم المنتج":"Rate this product",
"عدد النجوم":"Stars","سطر تعليق (اختياري)":"A line of comment (optional)","زبون":"Customer","اختر عدد النجوم أولًا":"Choose the number of stars first","لم يُرسل التقييم، حاول مرة أخرى":"Rating not sent, try again","شكرًا لك، حُفظ تقييمك":"Thank you, your rating is saved",
"أهلًا بك في متجر مريم المعاتيق":"Welcome to Maryam Almaateeq's store","كيف تحب الدخول؟":"How would you like to continue?","تسجيل الدخول أو حساب جديد":"Sign in or create an account",
"تُحفظ بياناتك وعنوانك، وتتابع طلباتك، وتقيّم المنتجات":"Keep your details and address, track your orders, and rate products","الحسابات غير متاحة الآن.":"Accounts are not available right now.",
"يصلك على بريدك رابط دخول أو كود. وإن لم يكن لك حساب يُنشأ لك.":"You'll get a sign-in link or code by email. If you have no account, one is created for you.",
"بالإيميل":"By email","بالهاتف":"By phone","قريبًا":"Soon","(أو واتساب)":"(or WhatsApp)","البريد الإلكتروني":"Email","اكتب بريدًا صحيحًا":"Enter a valid email","أرسل الرابط أو الكود":"Send link or code","متابعة كضيف":"Continue as guest",
"جارٍ الإرسال…":"Sending…","جارٍ الإرسال":"Sending","انتظر دقيقة ثم أعد المحاولة":"Wait a minute, then try again","لم يُرسل الكود، تأكد من البريد":"Code not sent, check the email","افتح بريدك":"Open your email",
"أرسلنا رسالة إلى":"We sent a message to","(وانظر في الرسائل غير المرغوبة أيضًا).":"(check your spam folder too).","اضغط رابط الموافقة":"Tap the approval link","في الإيميل":"in the email","أو":"or",
"، ثم ارجع إلى هذه الصفحة، فتدخل حسابك وحدها.":", then come back to this page and you'll be signed in automatically.","أو اكتب الكود":"Or type the code","هنا إن وصلك كود من 6 أرقام.":"here if you got a 6-digit code.",
"ننتظر موافقتك من الإيميل…":"Waiting for your approval from the email…","ننتظر موافقتك من الإيميل":"Waiting for your approval from the email","تغيير البريد":"Change email","تمت الموافقة، أهلًا وسهلًا":"Approved, welcome!",
"الكود غير صحيح أو انتهت مدته":"The code is wrong or expired","أهلًا بك، دخلتَ إلى حسابك":"Welcome, you're signed in","بياناتي وعنواني":"My details & address","طلباتي":"My orders","أكمل بياناتك":"Complete your details",
"لم تُحفظ، حاول مرة أخرى":"Not saved, try again","حُفظت بياناتك":"Your details are saved","جارٍ تحميل طلباتك…":"Loading your orders…","تعذّر تحميل الطلبات.":"Couldn't load the orders.","لا طلبات بعد في حسابك.":"No orders in your account yet.",
"ثُبّت المتجر على هاتفك":"The store is installed on your phone","لا يوجد اتصال بالإنترنت، وتعرض الصفحة آخر نسخة محفوظة":"No internet connection; showing the last saved version","عاد الاتصال بالإنترنت":"Back online",
"في سلّتك منتجات تنتظرك، وتُفرَّغ بعد 3 أيام من إضافتها":"Products are waiting in your cart; it empties 3 days after adding them",
"قيد التجهيز":"Preparing","قيد":"Pending","تم":"Done","ملغي":"Cancelled","جديد":"New","تم التسليم":"Delivered",
"عرض الصورة":"Image viewer","الصورة السابقة":"Previous image","الصورة التالية":"Next image","اسحب لتتنقل · ضمّ إصبعين أو اضغط مرتين للتكبير":"Swipe to browse · pinch or double-tap to zoom","صورة":"Image",
"الأصوات":"Sounds","إظهار الواجهة العلوية":"Show the top bar","الكويت":"Kuwait","أستراليا":"Australia","ألمانيا":"Germany","كندا":"Canada","الولايات المتحدة":"United States","المملكة المتحدة":"United Kingdom","تركيا":"Turkey","إيران":"Iran","اليمن":"Yemen","مصر":"Egypt","سوريا":"Syria","لبنان":"Lebanon","الأردن":"Jordan","العراق":"Iraq","عُمان":"Oman","قطر":"Qatar","البحرين":"Bahrain","الإمارات":"UAE","السعودية":"Saudi Arabia","البلد":"Country","دولة أخرى":"Other country","اكتب اسم الدولة":"Type the country name","المدينة":"City","اكتب المدينة":"Enter the city","العنوان بالتفصيل":"Full address","اكتب العنوان":"Enter the address","الرمز البريدي (اختياري)":"Postal code (optional)","الحي، الشارع، رقم المبنى أو المنزل":"District, street, building or house number","طريقة التوصيل والشحن":"Delivery & shipping method","طريقة الدفع":"Payment method","مجانًا":"Free","التوصيل داخل الكويت":"Delivery in Kuwait","خارج الكويت؟ تختار البلد وطريقة الشحن في الخطوة التالية.":"Outside Kuwait? Choose your country and shipping in the next step.","لا تتوفر طريقة شحن لهذا البلد الآن، فراسل مريم على واتساب":"No shipping method for this country yet; message Maryam on WhatsApp","اكتب الرقم مع مفتاح الدولة":"Enter the number with country code","توصيل داخل الكويت":"Delivery inside Kuwait","الشحن إلى دول الخليج":"Shipping to the Gulf","الشحن إلى الأردن ولبنان ومصر":"Shipping to Jordan, Lebanon & Egypt","رابط دفع أونلاين (كي نت أو بطاقة)":"Online payment link (KNET or card)","الدفع نقدًا عند الاستلام":"Cash on delivery","طريقة الشحن هذه غير متاحة لبلدك أو لمجموع طلبك":"This shipping method isn't available for your country or order total","واجهة ١":"Look 1","واجهة ٢":"Look 2","واجهة ٣":"Look 3","واجهة ٤":"Look 4","واجهة ١: أسود دافئ بلمسات ذهبية.":"Look 1: warm black with golden touches.","واجهة ٢: أبيض بلمسات خضراء وذهبية.":"Look 2: white with green and gold touches.","واجهة ٣: ورق بردي على رفوف المكتبة.":"Look 3: papyrus paper on library shelves.","واجهة ٤: بيج هادئ بلمسات ذهبية.":"Look 4: calm beige with golden touches.","أ+":"A+","أ−":"A−","م":"M","اكتب الكود إن وُجد":"Enter a code if you have one","مثال: اسم التصميم، أو وقت مناسب للتوصيل":"e.g. design name, or a good delivery time","الوقت: حرّك العقربين بإصبعك (القصير للساعة، والطويل للدقائق)":"Time: move the hands with your finger (short for hours, long for minutes)","اللغة":"Language","كتم الأصوات":"Mute sounds","تشغيل الأصوات":"Turn sounds on","مستعجل":"Urgent","طلب مستعجل":"Urgent order"
};
/* المناطق والمحافظات */
var AREAS={"العاصمة":"Capital","حولي":"Hawalli","الفروانية":"Farwaniya","الأحمدي":"Ahmadi","الجهراء":"Jahra","مبارك الكبير":"Mubarak Al-Kabeer",
"مدينة الكويت":"Kuwait City","شرق":"Sharq","المرقاب":"Mirqab","القبلة":"Qibla","الصالحية":"Salhiya","دسمان":"Dasman","بنيد القار":"Bneid Al-Gar","الدسمة":"Dasma","الدعية":"Daiya","الشامية":"Shamiya","الروضة":"Rawda","العديلية":"Adailiya","الخالدية":"Khaldiya","كيفان":"Kaifan","القادسية":"Qadsiya","الفيحاء":"Faiha","المنصورية":"Mansouriya","النزهة":"Nuzha","قرطبة":"Qurtuba","السرة":"Surra","اليرموك":"Yarmouk","الشويخ":"Shuwaikh","الصليبخات":"Sulaibikhat","الدوحة":"Doha","غرناطة":"Granada","القيروان":"Qairawan","النهضة":"Nahda","ضاحية عبدالله السالم":"Abdullah Al-Salem","شمال غرب الصليبخات":"North West Sulaibikhat",
"السالمية":"Salmiya","الرميثية":"Rumaithiya","الجابرية":"Jabriya","الشعب":"Shaab","بيان":"Bayan","مشرف":"Mishref","سلوى":"Salwa","الشهداء":"Shuhada","حطين":"Hitteen","الزهراء":"Zahra","الصديق":"Siddiq","السلام":"Salam","البدع":"Bida'a","ميدان حولي":"Maidan Hawalli","جنوب السرة":"South Surra","أنجفة":"Anjafa",
"خيطان":"Khaitan","جليب الشيوخ":"Jleeb Al-Shuyoukh","العمرية":"Omariya","الرابية":"Rabiya","الرحاب":"Rehab","الأندلس":"Andalus","الرقعي":"Riggae","الضجيج":"Dhajeej","العارضية":"Ardiya","إشبيلية":"Ishbiliya","الفردوس":"Firdous","صباح الناصر":"Sabah Al-Nasser","عبدالله المبارك":"Abdullah Al-Mubarak","غرب عبدالله المبارك":"West Abdullah Al-Mubarak","جنوب عبدالله المبارك":"South Abdullah Al-Mubarak","العباسية":"Abbasiya","الحساوي":"Hasawi",
"القرين":"Qurain","القصور":"Qusour","العدان":"Adan","صباح السالم":"Sabah Al-Salem","المسيلة":"Messila","أبو فطيرة":"Abu Fatira","الفنيطيس":"Funaitees","المسايل":"Masayel","أبو الحصانية":"Abu Al-Hasaniya","صبحان":"Sabhan",
"الفحيحيل":"Fahaheel","الفنطاس":"Fintas","المنقف":"Mangaf","أبو حليفة":"Abu Halifa","المهبولة":"Mahboula","الرقة":"Riqqa","هدية":"Hadiya","الصباحية":"Sabahiya","العقيلة":"Egaila","الظهر":"Dhaher","جابر العلي":"Jaber Al-Ali","فهد الأحمد":"Fahad Al-Ahmad","علي صباح السالم":"Ali Sabah Al-Salem","صباح الأحمد السكنية":"Sabah Al-Ahmad Residential","الخيران":"Khairan","الوفرة":"Wafra","الزور":"Zour","النويصيب":"Nuwaiseeb","ميناء عبدالله":"Mina Abdullah","الجليعة":"Julaia","بنيدر":"Bnaider",
"القصر":"Qasr","العيون":"Oyoun","النعيم":"Naeem","النسيم":"Naseem","الواحة":"Waha","تيماء":"Taima","الصليبية":"Sulaibiya","أمغرة":"Amghara","سعد العبدالله":"Saad Al-Abdullah","جابر الأحمد":"Jaber Al-Ahmad","كبد":"Kabd","العبدلي":"Abdali","الصبية":"Subiya","المطلاع":"Mutlaa"};
if(window.I18N_EXTRA)for(var e in window.I18N_EXTRA)D[e]=window.I18N_EXTRA[e];
for(var k in AREAS){if(!D[k])D[k]=AREAS[k];D["محافظة "+k]=AREAS[k]+" Governorate"}

/* أنماط فيها متغيرات */
var P=[
[/^من (.+)$/,"From $1"],[/^(.+) صباحًا$/,"$1 AM"],[/^(.+) مساءً$/,"$1 PM"],[/^المتوفر (.+?) قطع فقط( ·)?$/,"Only $1 left$2"],[/^المتوفر (.+?) فقط$/,"Only $1 available"],[/^متبقٍ (.+)$/,"$1 left"],
[/^نتائج «(.+)»$/,"Results for “$1”"],[/^(.+?) تصاميم للاختيار$/,"$1 designs to choose from"],[/^الشريحة (.+)$/,"Slide $1"],
[/^أضف إلى السلة · (.+)$/,"Add to cart · $1"],[/^شكرًا لك يا (.+?)( 🌸)?$/,"Thank you, $1$2"],[/^وصل طلبك رقم (.+?) إلى مريم\.?$/,"Your order #$1 reached Maryam."],
[/^طلب رقم (.+)$/,"Order #$1"],[/^طلب مستعجل: قبل (.+)$/,"Urgent order: before $1"],[/^مستعجل: قبل (.+)$/,"Urgent: before $1"],[/^(.+)، الساعة (.+)$/,"$1, at $2"],
[/^نفدت الكمية: (.+)$/,"Sold out: $1"],[/^تغيّر سعر «(.+)»\. حدّثنا سلّتك، فراجعها$/,"The price of “$1” changed. Your cart is updated, please review it"],[/^المنتج «(.+)» غير متاح الآن( بهذا التصميم)?\. حدّثنا سلّتك، فراجعها$/,"“$1” is not available now. Your cart is updated, please review it"],[/^المتوفر من «(.+)» (.+) فقط$/,"Only $2 of “$1” available"],[/^(.+) \(بعد ما في سلّتك\)$/,"$1 (after what's in your cart)"],
[/^المتوفر الآن (.+)$/,"Available now: $1"],[/^طُبّق الخصم: (.+)$/,"Discount applied: $1"],[/^الفاتورة: صورة (.+)$/,"Invoice: $1 image"]
];
/* جُمل جزئية تُستبدل داخل النص الأطول (الأطول أولًا) */
var FR=Object.keys(D).filter(function(s){return s.length>5&&/\s/.test(s)}).sort(function(a,b){return b.length-a.length});

var DIG={"٠":"0","١":"1","٢":"2","٣":"3","٤":"4","٥":"5","٦":"6","٧":"7","٨":"8","٩":"9","٫":".","٬":",","،":","};
function digits(s){return s.replace(/[٠-٩٫٬]/g,function(c){return DIG[c]}).replace(/د\.ك/g,"KWD")}
var AR=/[\u0600-\u06FF]/;
function tr(s){
  var t=s.trim();if(!t||!AR.test(t))return digits(s);
  var lead=s.slice(0,s.indexOf(t[0])),tail=s.slice(s.lastIndexOf(t[t.length-1])+1);
  var o=D[t];
  if(o==null){var td=digits(t);o=D[td];
    if(o==null)for(var i=0;i<P.length;i++){if(P[i][0].test(td)){o=td.replace(P[i][0],P[i][1]);o=o.replace(/[\u0600-\u06FF][^A-Za-z0-9]*/g,function(m){var x=D[m.trim()];return x!=null?x+(/\s$/.test(m)?" ":""):m});break}}
    if(o==null){o=td;for(var j=0;j<FR.length;j++)if(o.indexOf(FR[j])>-1)o=o.split(FR[j]).join(D[FR[j]])}
  }
  return lead+digits(o)+tail;
}
window.T=function(s){return LANG==="en"?tr(String(s)):s};
function skip(el){return !el||el.closest&&el.closest("script,style,textarea,[data-ntr],[translate=no]")}
var ATTR=["placeholder","aria-label","title","alt","label","content"];
function doText(n){if(n.__en===n.data)return;if(skip(n.parentElement))return;var v=tr(n.data);if(v!==n.data){n.__en=v;n.data=v}}
function doEl(el){if(!el||el.closest&&el.closest("script,style,[data-ntr],[translate=no]"))return;
  if(el.tagName==="INPUT"||el.tagName==="TEXTAREA"){if(!el.hasAttribute("dir"))el.setAttribute("dir","auto")}
  for(var i=0;i<ATTR.length;i++){var a=ATTR[i];if(a==="content"&&el.tagName!=="META")continue;var v=el.getAttribute&&el.getAttribute(a);if(v&&AR.test(v)){var w=tr(v);if(w!==v)el.setAttribute(a,w)}}
  if((el.tagName==="INPUT")&&/^(button|submit)$/.test(el.type)&&AR.test(el.value))el.value=tr(el.value)}
function walk(root){if(root.nodeType===3){doText(root);return}if(root.nodeType!==1)return;doEl(root);
  var w=document.createTreeWalker(root,NodeFilter.SHOW_ELEMENT|NodeFilter.SHOW_TEXT),n;while(n=w.nextNode()){if(n.nodeType===3)doText(n);else doEl(n)}}
var mo=new MutationObserver(function(L){for(var i=0;i<L.length;i++){var m=L[i];
  if(m.type==="characterData")doText(m.target);
  else if(m.type==="attributes")doEl(m.target);
  else for(var j=0;j<m.addedNodes.length;j++)walk(m.addedNodes[j])}});
mo.observe(H,{childList:true,subtree:true,characterData:true,attributes:true,attributeFilter:ATTR});
document.addEventListener("DOMContentLoaded",function(){walk(document.head);walk(document.body)});
/* رسائل المتصفح */
["alert","confirm"].forEach(function(f){var o=window[f];window[f]=function(m){return o.call(window,tr(String(m)))}});
/* الفاتورة المرسومة */
var C=CanvasRenderingContext2D.prototype,ft=C.fillText;C.fillText=function(t,x,y,mw){try{this.direction="ltr"}catch(e){}return mw==null?ft.call(this,tr(String(t)),x,y):ft.call(this,tr(String(t)),x,y,mw)};
})();
