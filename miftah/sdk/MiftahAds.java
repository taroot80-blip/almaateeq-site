package com.example.app; // ← غيّر هذا السطر إلى حزمة تطبيقك

/*
 * مفتاح الإعلانات (Miftah Ads) — ملف ربط واحد لتطبيقات أندرويد.
 * https://www.almaateeq.com/miftah/
 *
 * يقرأ عند كل فتح مفاتيح تطبيقك من لوحة «مفتاح الإعلانات»، فيُظهر الإعلان أو يخفيه
 * دون تحديث التطبيق. إن لم يتصل بالإنترنت عمل بآخر حالة محفوظة، وفي أول تشغيل
 * دون اتصال تبقى الإعلانات مطفأة.
 * وفي أول اتصال يرسل حزمة تطبيقك واسمه بالعربية والإنجليزية إلى اللوحة، فتملأ الفارغ منها وحده.
 *
 * المكتبات المطلوبة في app/build.gradle:
 *   implementation 'com.google.android.gms:play-services-ads:24.4.0'
 *   implementation 'com.google.android.ump:user-messaging-platform:3.2.0'
 * وفي AndroidManifest.xml داخل <application>:
 *   <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID"
 *              android:value="ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY"/>
 *
 * الاستعمال (في onCreate للنشاط الرئيسي):
 *   MiftahAds.start(this, "مفتاح التطبيق من اللوحة",
 *       new MiftahAds.Units()
 *           .banner("ca-app-pub-…/…")
 *           .interstitial("ca-app-pub-…/…")
 *           .rewarded("ca-app-pub-…/…")
 *           .appOpen("ca-app-pub-…/…")
 *           .testMode(BuildConfig.DEBUG));   // نسخة التطوير تعرض إعلانات تجريبية
 *   MiftahAds.attachBanner(this, findViewById(R.id.ad_container));
 *   MiftahAds.showInterstitial(this);                  // عند استراحة طبيعية
 *   MiftahAds.showRewarded(this, (amount, type) -> { … });
 *   وفي onResume / onPause / onDestroy: MiftahAds.onResume(this) / onPause() / onDestroy()
 *
 * موافقة أوروبا (EEA وبريطانيا وسويسرا):
 *   1. انشر رسالة «اللوائح التنظيمية الأوروبية» لتطبيقك في AdMob ← الخصوصية والمراسلة. الملف يعرضها قبل أي إعلان.
 *   2. أضف في إعدادات تطبيقك زر «خيارات الخصوصية» ليغيّر المستخدم موافقته لاحقًا:
 *      btn.setVisibility(MiftahAds.privacyOptionsNeeded(this) ? View.VISIBLE : View.GONE);
 *      btn.setOnClickListener(v -> MiftahAds.showPrivacyOptions(this));
 */

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;

import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdListener;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.AdSize;
import com.google.android.gms.ads.AdView;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.RequestConfiguration;
import com.google.android.gms.ads.appopen.AppOpenAd;
import com.google.android.gms.ads.interstitial.InterstitialAd;
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;

import org.json.JSONObject;

import java.io.InputStream;
import java.lang.ref.WeakReference;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Scanner;

public final class MiftahAds {
    private MiftahAds() {}

    // ---- عنوان الخدمة (مفتاح القراءة العام فقط، لا يكشف شيئًا) ----
    private static final String API = "https://ckounswwbsfbvtwczoqn.supabase.co/rest/v1/rpc/mf_config";
    private static final String REPORT = "https://ckounswwbsfbvtwczoqn.supabase.co/rest/v1/rpc/mf_report";
    private static final String PUBLIC_KEY = "sb_publishable_5reApMleeJ9PPRSdmAD0MQ_kNlNuECa";

    // وحدات جوجل التجريبية الرسمية
    private static final String T_BANNER = "ca-app-pub-3940256099942544/6300978111";
    private static final String T_INTER = "ca-app-pub-3940256099942544/1033173712";
    private static final String T_REWARD = "ca-app-pub-3940256099942544/5224354917";
    private static final String T_OPEN = "ca-app-pub-3940256099942544/9257395921";

    /** أرقام الوحدات الإعلانية لتطبيقك من AdMob. اترك ما لا تستعمله. */
    public static final class Units {
        String banner = "", interstitial = "", rewarded = "", appOpen = "";
        boolean test;
        public Units banner(String id) { banner = id == null ? "" : id; return this; }
        public Units interstitial(String id) { interstitial = id == null ? "" : id; return this; }
        public Units rewarded(String id) { rewarded = id == null ? "" : id; return this; }
        public Units appOpen(String id) { appOpen = id == null ? "" : id; return this; }
        /** true: إعلانات جوجل التجريبية بدل الحقيقية (ضع BuildConfig.DEBUG). */
        public Units testMode(boolean on) { test = on; return this; }
        String b() { return banner.isEmpty() ? "" : test ? T_BANNER : banner; }
        String i() { return interstitial.isEmpty() ? "" : test ? T_INTER : interstitial; }
        String r() { return rewarded.isEmpty() ? "" : test ? T_REWARD : rewarded; }
        String o() { return appOpen.isEmpty() ? "" : test ? T_OPEN : appOpen; }
    }

    /** يُستدعى حين يستحق المستخدم المكافأة. */
    public interface OnReward { void onReward(int amount, String type); }

    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static Context app;
    private static WeakReference<Activity> last = new WeakReference<>(null);
    private static SharedPreferences prefs;
    private static String key = "";
    private static Units units = new Units();
    private static volatile boolean on, bannerOn, interOn, rewardOn, openOn, started, openShown;
    private static volatile boolean fetching;
    private static volatile long gapMs = 180_000;
    private static volatile String rating = "G";   // تقييم المحتوى الأقصى من اللوحة: G أو PG أو T أو MA
    private static int gen;                         // يزيد مع كل تغيير في التقييم، فيُهمل إعلان طُلب بالتقييم السابق
    private static long lastInter, lastFetch;

    // الاستماع المباشر: ما دام التطبيق ظاهرًا يقرأ المفتاح كل LIVE_MS، فيصل التبديل خلال ثوانٍ
    private static final long LIVE_MS = 3000;
    private static boolean visible;
    private static final Runnable LIVE = new Runnable() {
        @Override public void run() {
            if (!visible) return;
            fetch();
            MAIN.postDelayed(this, LIVE_MS);
        }
    };

    private static ViewGroup holder;
    private static AdView banner;
    private static InterstitialAd inter;
    private static RewardedAd reward;
    private static AppOpenAd open;
    private static boolean loadingInter, loadingReward, loadingOpen;

    /** ابدأ مرة واحدة في onCreate. */
    public static void start(Activity act, String appKey, Units u) {
        app = act.getApplicationContext();
        last = new WeakReference<>(act);
        key = appKey == null ? "" : appKey.trim();
        units = u == null ? new Units() : u;
        prefs = app.getSharedPreferences("miftah_ads", Context.MODE_PRIVATE);
        on = prefs.getBoolean("on", false);
        bannerOn = prefs.getBoolean("banner", false);
        interOn = prefs.getBoolean("interstitial", false);
        rewardOn = prefs.getBoolean("rewarded", false);
        openOn = prefs.getBoolean("app_open", false);
        gapMs = prefs.getLong("gap", 180_000);
        rating = cleanRating(prefs.getString("rating", "G"));
        fetch();
        ConsentInformation ci = UserMessagingPlatform.getConsentInformation(act);
        ci.requestConsentInfoUpdate(act, new ConsentRequestParameters.Builder().build(),
                () -> UserMessagingPlatform.loadAndShowConsentFormIfRequired(act, e -> { if (ci.canRequestAds()) init(act); }),
                e -> { if (ci.canRequestAds()) init(act); });
        if (ci.canRequestAds()) init(act);
    }

    /** هل على تطبيقك أن يعرض زر «خيارات الخصوصية»؟ نعم في أوروبا وبريطانيا وسويسرا، بعد نشر رسالة أوروبا في AdMob. */
    public static boolean privacyOptionsNeeded(Activity act) {
        return UserMessagingPlatform.getConsentInformation(act).getPrivacyOptionsRequirementStatus()
                == ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED;
    }

    /** يفتح نافذة Google ليغيّر المستخدم موافقته أو يسحبها. استدعِه من زر في إعدادات تطبيقك. */
    public static void showPrivacyOptions(Activity act) {
        UserMessagingPlatform.showPrivacyOptionsForm(act, e -> { });
    }

    private static void init(Activity act) {
        if (started) return;
        started = true;
        setRating();
        MobileAds.initialize(app, s -> MAIN.post(() -> apply(act)));
    }

    /** ما لا نعرفه يُعامل بالأشد: G. */
    private static String cleanRating(String r) { return "PG".equals(r) || "T".equals(r) || "MA".equals(r) ? r : "G"; }

    /** لا يُعرض إعلان أعلى من هذا التقييم. قيمه في مكتبة جوجل هي نفسها G وPG وT وMA. */
    private static void setRating() {
        MobileAds.setRequestConfiguration(MobileAds.getRequestConfiguration().toBuilder().setMaxAdContentRating(rating).build());
    }

    /** تغيّر التقييم في اللوحة: تُرمى الإعلانات المحمّلة بالتقييم السابق ويُطلب غيرها. */
    private static void changeRating(String r) {
        rating = r;
        if (!started) return;
        gen++;
        setRating();
        inter = null; reward = null; loadingInter = false; loadingReward = false;
        if (banner != null) {
            if (holder != null) { holder.setVisibility(View.GONE); holder.removeAllViews(); }
            banner.destroy();
            banner = null;
        }
    }

    /** هل نوع الإعلان مسموح الآن؟ النوع: banner, interstitial, rewarded, app_open */
    public static boolean isOn(String type) {
        if (!on) return false;
        switch (type == null ? "" : type) {
            case "banner": return bannerOn;
            case "interstitial": return interOn;
            case "rewarded": return rewardOn;
            case "app_open": return openOn;
            default: return false;
        }
    }

    /** ضع البانر داخل حاوية (FrameLayout مثلًا). تختفي الحاوية حين يكون البانر مطفأ. */
    public static void attachBanner(Activity act, ViewGroup container) {
        if (holder != null && holder != container && banner != null) { holder.removeAllViews(); banner.destroy(); banner = null; }
        holder = container;
        last = new WeakReference<>(act);
        if (holder != null) holder.setVisibility(View.GONE);
        apply(act);
    }

    /** يعرض إعلانًا بينيًا إن كان مسموحًا وجاهزًا ومضت المدة المحددة. يعيد true إن عُرض. */
    public static boolean showInterstitial(Activity act) {
        long now = System.currentTimeMillis();
        if (!isOn("interstitial") || inter == null || now - lastInter < gapMs) return false;
        lastInter = now;
        InterstitialAd ad = inter;
        inter = null;
        ad.setFullScreenContentCallback(new FullScreenContentCallback() {
            @Override public void onAdDismissedFullScreenContent() { loadInter(); }
            @Override public void onAdFailedToShowFullScreenContent(AdError e) { loadInter(); }
        });
        ad.show(act);
        return true;
    }

    /** هل إعلان المكافأة جاهز ومسموح؟ استعمله لإظهار زر «شاهد واربح». */
    public static boolean isRewardedReady() { return isOn("rewarded") && reward != null; }

    /** يعرض إعلان المكافأة. يعيد false إن لم يكن جاهزًا أو كان مطفأ. */
    public static boolean showRewarded(Activity act, OnReward cb) {
        if (!isRewardedReady()) return false;
        RewardedAd ad = reward;
        reward = null;
        ad.setFullScreenContentCallback(new FullScreenContentCallback() {
            @Override public void onAdDismissedFullScreenContent() { loadReward(); }
            @Override public void onAdFailedToShowFullScreenContent(AdError e) { loadReward(); }
        });
        ad.show(act, item -> { if (cb != null) cb.onReward(item.getAmount(), item.getType()); });
        return true;
    }

    public static void onResume(Activity act) {
        last = new WeakReference<>(act);
        if (banner != null) banner.resume();
        visible = true;
        MAIN.removeCallbacks(LIVE);
        MAIN.post(LIVE); // قراءة فورية ثم كل LIVE_MS ما دام التطبيق ظاهرًا
    }
    public static void onPause() { visible = false; MAIN.removeCallbacks(LIVE); if (banner != null) banner.pause(); }
    public static void onDestroy() {
        visible = false; MAIN.removeCallbacks(LIVE);
        if (banner != null) { banner.destroy(); banner = null; }
        if (holder != null) { holder.removeAllViews(); holder = null; }
    }

    // ———— داخلي ————

    private static void apply(Activity act) {
        if (!started || app == null) return;
        // البانر
        boolean wantBanner = isOn("banner") && !units.b().isEmpty() && holder != null;
        if (wantBanner && banner == null) {
            banner = new AdView(act);
            banner.setAdUnitId(units.b());
            banner.setAdSize(AdSize.BANNER);
            final ViewGroup h = holder;
            banner.setAdListener(new AdListener() {
                @Override public void onAdLoaded() { if (h == holder && isOn("banner")) h.setVisibility(View.VISIBLE); }
                @Override public void onAdFailedToLoad(LoadAdError e) { h.setVisibility(View.GONE); }
            });
            holder.removeAllViews();
            if (holder instanceof FrameLayout) holder.addView(banner, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
            else holder.addView(banner);
            banner.loadAd(new AdRequest.Builder().build());
        } else if (!wantBanner && banner != null) {
            if (holder != null) { holder.setVisibility(View.GONE); holder.removeAllViews(); }
            banner.destroy();
            banner = null;
        }
        // البيني والمكافأة
        if (isOn("interstitial")) loadInter(); else inter = null;
        if (isOn("rewarded")) loadReward(); else reward = null;
        // إعلان الفتح: مرة واحدة عند أول تشغيل في هذه الجلسة
        if (isOn("app_open") && !openShown) loadOpen(act);
    }

    private static void loadInter() {
        String id = units.i();
        if (id.isEmpty() || inter != null || loadingInter || app == null || !isOn("interstitial")) return;
        loadingInter = true;
        final int g = gen;
        InterstitialAd.load(app, id, new AdRequest.Builder().build(), new InterstitialAdLoadCallback() {
            @Override public void onAdLoaded(InterstitialAd ad) { if (g != gen) return; loadingInter = false; inter = ad; }
            @Override public void onAdFailedToLoad(LoadAdError e) { if (g != gen) return; loadingInter = false; inter = null; }
        });
    }

    private static void loadReward() {
        String id = units.r();
        if (id.isEmpty() || reward != null || loadingReward || app == null || !isOn("rewarded")) return;
        loadingReward = true;
        final int g = gen;
        RewardedAd.load(app, id, new AdRequest.Builder().build(), new RewardedAdLoadCallback() {
            @Override public void onAdLoaded(RewardedAd ad) { if (g != gen) return; loadingReward = false; reward = ad; }
            @Override public void onAdFailedToLoad(LoadAdError e) { if (g != gen) return; loadingReward = false; reward = null; }
        });
    }

    private static void loadOpen(Activity act) {
        String id = units.o();
        if (id.isEmpty() || open != null || loadingOpen || app == null) return;
        loadingOpen = true;
        final int g = gen;
        final long asked = System.currentTimeMillis();
        AppOpenAd.load(app, id, new AdRequest.Builder().build(), new AppOpenAd.AppOpenAdLoadCallback() {
            @Override public void onAdLoaded(AppOpenAd ad) {
                loadingOpen = false;
                // لا نعرضه إن تأخر أكثر من 4 ثوانٍ، حتى لا يفاجئ المستخدم وسط استعماله
                if (g != gen || openShown || !isOn("app_open") || System.currentTimeMillis() - asked > 4000
                        || act.isFinishing() || act.isDestroyed()) return;
                openShown = true;
                ad.show(act);
            }
            @Override public void onAdFailedToLoad(LoadAdError e) { loadingOpen = false; }
        });
    }

    /** يقرأ مفاتيح التطبيق من اللوحة في خيط جانبي. */
    private static void fetch() {
        if (key.length() != 32 || fetching) return;
        fetching = true;
        lastFetch = System.currentTimeMillis();
        new Thread(() -> {
            try {
                HttpURLConnection c = (HttpURLConnection) new URL(API).openConnection();
                c.setConnectTimeout(6000);
                c.setReadTimeout(6000);
                c.setRequestMethod("POST");
                c.setDoOutput(true);
                c.setRequestProperty("apikey", PUBLIC_KEY);
                c.setRequestProperty("Content-Type", "application/json");
                byte[] body = new JSONObject().put("p_key", key).toString().getBytes(StandardCharsets.UTF_8);
                try (OutputStream out = c.getOutputStream()) { out.write(body); }
                if (c.getResponseCode() != 200) return;
                String s;
                try (InputStream in = c.getInputStream(); Scanner sc = new Scanner(in, "UTF-8").useDelimiter("\\A")) {
                    s = sc.hasNext() ? sc.next().trim() : "null";
                }
                // null: المفتاح غير موجود (حُذف التطبيق من اللوحة) فتُطفأ الإعلانات
                JSONObject j = "null".equals(s) ? new JSONObject() : new JSONObject(s);
                final boolean nOn = j.optBoolean("on", false);
                final boolean nB = j.optBoolean("banner", false), nI = j.optBoolean("interstitial", false);
                final boolean nR = j.optBoolean("rewarded", false), nO = j.optBoolean("app_open", false);
                final long nGap = Math.max(30, j.optLong("gap", 180)) * 1000L;
                final String nRate = cleanRating(j.optString("rating", "G"));
                final boolean rateChanged = !nRate.equals(rating);
                final boolean changed = rateChanged || nOn != on || nB != bannerOn || nI != interOn || nR != rewardOn || nO != openOn || nGap != gapMs;
                if (changed) prefs.edit().putBoolean("on", nOn).putBoolean("banner", nB).putBoolean("interstitial", nI)
                        .putBoolean("rewarded", nR).putBoolean("app_open", nO).putLong("gap", nGap).putString("rating", nRate).apply();
                // الأولوية للمفتاح: تُطبَّق حالته فورًا قبل أي خطوة أخرى
                if (changed || !started) MAIN.post(() -> {
                    on = nOn; bannerOn = nB; interOn = nI; rewardOn = nR; openOn = nO; gapMs = nGap;
                    if (!nRate.equals(rating)) changeRating(nRate);
                    Activity a = last.get();
                    if (a != null && !a.isFinishing() && !a.isDestroyed()) apply(a);
                });
                // بعده، مرة واحدة وفي الخلفية: يرسل التطبيق حزمته واسمه بالعربية والإنجليزية، فتملأ اللوحة الفارغ منها
                if (!"null".equals(s) && !prefs.getBoolean("reported_v1", false) && report()) {
                    prefs.edit().putBoolean("reported_v1", true).apply();
                }
            } catch (Exception ignored) {
                // دون اتصال: تبقى آخر حالة محفوظة
            } finally {
                fetching = false;
            }
        }).start();
    }

    /** اسم التطبيق بلغة معيّنة كما في ملف المانيفست (android:label). */
    private static String label(java.util.Locale loc) {
        try {
            android.content.pm.ApplicationInfo ai = app.getApplicationInfo();
            if (ai.labelRes != 0) {
                android.content.res.Configuration cf = new android.content.res.Configuration(app.getResources().getConfiguration());
                cf.setLocale(loc);
                return app.createConfigurationContext(cf).getResources().getString(ai.labelRes).trim();
            }
            return ai.nonLocalizedLabel == null ? "" : ai.nonLocalizedLabel.toString().trim();
        } catch (Exception e) {
            return "";
        }
    }

    /** يرسل الحزمة والاسمين إلى اللوحة (لا تكتب اللوحة فوق ما ملأه المشتري). */
    private static boolean report() {
        try {
            HttpURLConnection c = (HttpURLConnection) new URL(REPORT).openConnection();
            c.setConnectTimeout(6000);
            c.setReadTimeout(6000);
            c.setRequestMethod("POST");
            c.setDoOutput(true);
            c.setRequestProperty("apikey", PUBLIC_KEY);
            c.setRequestProperty("Content-Type", "application/json");
            byte[] body = new JSONObject().put("p_key", key).put("p_package", app.getPackageName())
                    .put("p_name_ar", label(new java.util.Locale("ar")))
                    .put("p_name_en", label(java.util.Locale.ENGLISH))
                    .toString().getBytes(StandardCharsets.UTF_8);
            try (OutputStream out = c.getOutputStream()) { out.write(body); }
            int code = c.getResponseCode();
            return code >= 200 && code < 300;
        } catch (Exception e) {
            return false;
        }
    }
}
