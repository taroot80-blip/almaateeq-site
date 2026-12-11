package org.daralemaam.camera;

import android.Manifest;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ContentValues;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.speech.RecognitionListener;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.media.MediaRecorder;
import android.util.Base64;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.PermissionRequest;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import com.google.android.gms.ads.AdListener;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.AdSize;
import com.google.android.gms.ads.AdView;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.RequestConfiguration;
import com.google.android.gms.ads.interstitial.InterstitialAd;
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;
import android.window.OnBackInvokedCallback;
import android.window.OnBackInvokedDispatcher;
import java.io.ByteArrayInputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.Locale;
import java.util.Map;
import org.json.JSONObject;

/**
 * «الكاميرا المحررة»: تطبيق الويب من assets/www عبر أصل https ثابت (يعمل دون إنترنت)،
 * مع الكاميرا، والأوامر الصوتية بمعرّف الكلام في الهاتف، وزرّي الصوت للتصوير،
 * وحفظ الصفحات في: التنزيلات/الكاميرا المحررة/اسم الكتاب.
 */
public class MainActivity extends Activity {
    // يفتح نسخة الموقع فيظهر آخر تحديث دائمًا؛ وبلا إنترنت يقدّم النسخة المدمجة على العنوان نفسه.
    private static final String SITE = "www.almaateeq.com";
    private static final String PATH = "/apps/camera-muharrira/";
    private static final String LIVE = "https://" + SITE + PATH;
    private volatile boolean offline = false;
    private static final String ROOT_DIR = "الكاميرا المحررة";
    private static final int PERMS = 51;

    private WebView web;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private PermissionRequest pendingWebPerm;

    // الكلام
    private SpeechRecognizer recognizer;
    private boolean listening = false;
    // يُعلَّق السماع وهو ينطق أو يسجّل ملاحظة، كي لا يسمع صوته فيحسبه أمرًا
    private boolean ttsHold = false, noteHold = false;
    private TextToSpeech tts;
    private volatile boolean ttsOk = false;
    private int utt = 0;
    private MediaRecorder noteRec;
    private File noteFile;
    private long noteAt = 0, noteLoudAt = 0;
    private boolean noteHeard = false;

    // الملفات المفتوحة للكتابة قطعة قطعة
    private final Map<String, OutputStream> open = Collections.synchronizedMap(new HashMap<String, OutputStream>());
    private final Map<String, String> openPath = Collections.synchronizedMap(new HashMap<String, String>());
    private int seq = 0;
    private volatile File lastShare;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(0xFF173A2B);
        web = new WebView(this);
        web.setBackgroundColor(0xFFF6F7F5);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setTextZoom(100);
        s.setCacheMode(WebSettings.LOAD_DEFAULT);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        web.setWebViewClient(new AssetClient());
        web.setWebChromeClient(new Chrome());
        web.addJavascriptInterface(new Bridge(), "CamAndroid");
        // الصفحة في الأعلى، وتحتها مكان إعلان البانر (يظهر في الشاشة الأولى والمراجعة فقط، لا في التصوير)
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.addView(web, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));
        adBox = new FrameLayout(this);
        adBox.setVisibility(View.GONE);
        col.addView(adBox, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        root.addView(col, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        setContentView(root);
        initAds();

        if (Build.VERSION.SDK_INT >= 35) {
            root.setOnApplyWindowInsetsListener(new View.OnApplyWindowInsetsListener() {
                @Override
                public WindowInsets onApplyWindowInsets(View v, WindowInsets in) {
                    Insets i = in.getInsets(WindowInsets.Type.systemBars()
                            | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
                    v.setPadding(i.left, i.top, i.right, i.bottom);
                    return WindowInsets.CONSUMED;
                }
            });
        }
        if (Build.VERSION.SDK_INT >= 33) {
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_DEFAULT,
                    new OnBackInvokedCallback() {
                        @Override
                        public void onBackInvoked() { handleBack(); }
                    });
        }
        askPermissions();
        initTts();
        web.loadUrl(LIVE);
    }

    /* ===================== الإعلانات (AdMob) =====================
       تعمل فقط إذا ضُبطت معرّفات الوحدات، وكان مفتاح «camera» ومفتاح «all» مفعّلين في لوحة
       «مفتاح الإعلانات والخدمات» (almaateeq.com/ads). تصنيف المحتوى G، وموافقة المستخدم عبر UMP.
       البانر أسفل الشاشة الأولى وشاشة المراجعة، والبينية بعد حفظ الكتاب فقط، ولا تتكرر قبل 3 دقائق. */
    private static final String SB = "https://ckounswwbsfbvtwczoqn.supabase.co";
    private static final String SB_KEY = "sb_publishable_5reApMleeJ9PPRSdmAD0MQ_kNlNuECa";
    private FrameLayout adBox;
    private AdView banner;
    private InterstitialAd inter;
    private volatile boolean adsReady = false;
    private String screen = "home";
    private long lastInter = 0;

    private void initAds() {
        if (BuildConfig.ADMOB_BANNER.isEmpty() && BuildConfig.ADMOB_INTERSTITIAL.isEmpty()) return;
        new Thread(new Runnable() {
            @Override
            public void run() {
                if (!adsAllowed()) return;
                ui.post(new Runnable() { @Override public void run() { consentThenStart(); } });
            }
        }).start();
    }

    private boolean adsAllowed() {
        try {
            java.net.HttpURLConnection c = (java.net.HttpURLConnection) new java.net.URL(
                    SB + "/rest/v1/ad_switches?select=app_id,enabled&app_id=in.(all,camera)").openConnection();
            c.setConnectTimeout(6000);
            c.setReadTimeout(6000);
            c.setRequestProperty("apikey", SB_KEY);
            c.setRequestProperty("Authorization", "Bearer " + SB_KEY);
            if (c.getResponseCode() != 200) return false;
            InputStream in = c.getInputStream();
            java.io.ByteArrayOutputStream b = new java.io.ByteArrayOutputStream();
            byte[] buf = new byte[4096];
            int n;
            while ((n = in.read(buf)) > 0) b.write(buf, 0, n);
            in.close();
            org.json.JSONArray a = new org.json.JSONArray(b.toString("UTF-8"));
            for (int i = 0; i < a.length(); i++) if (!a.getJSONObject(i).optBoolean("enabled", true)) return false;
            return true;
        } catch (Exception e) {
            return false;   // لا اتصال أو خطأ: لا إعلانات
        }
    }

    private void consentThenStart() {
        final ConsentInformation ci = UserMessagingPlatform.getConsentInformation(this);
        ci.requestConsentInfoUpdate(this, new ConsentRequestParameters.Builder().build(),
                new ConsentInformation.OnConsentInfoUpdateSuccessListener() {
                    @Override
                    public void onConsentInfoUpdateSuccess() {
                        UserMessagingPlatform.loadAndShowConsentFormIfRequired(MainActivity.this,
                                new com.google.android.ump.ConsentForm.OnConsentFormDismissedListener() {
                                    @Override
                                    public void onConsentFormDismissed(com.google.android.ump.FormError e) {
                                        if (ci.canRequestAds()) startAds();
                                    }
                                });
                    }
                },
                new ConsentInformation.OnConsentInfoUpdateFailureListener() {
                    @Override
                    public void onConsentInfoUpdateFailure(com.google.android.ump.FormError e) {
                        if (ci.canRequestAds()) startAds();
                    }
                });
    }

    private void startAds() {
        if (adsReady) return;
        adsReady = true;
        MobileAds.setRequestConfiguration(new RequestConfiguration.Builder()
                .setMaxAdContentRating(RequestConfiguration.MAX_AD_CONTENT_RATING_G).build());
        MobileAds.initialize(this, st -> ui.post(new Runnable() {
            @Override
            public void run() {
                if (!BuildConfig.ADMOB_BANNER.isEmpty()) loadBanner();
                if (!BuildConfig.ADMOB_INTERSTITIAL.isEmpty()) loadInter();
            }
        }));
    }

    private void loadBanner() {
        banner = new AdView(this);
        banner.setAdUnitId(BuildConfig.ADMOB_BANNER);
        int w = (int) (getResources().getDisplayMetrics().widthPixels / getResources().getDisplayMetrics().density);
        banner.setAdSize(AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(this, w));
        banner.setAdListener(new AdListener() {
            @Override public void onAdLoaded() { paintAd(); }
        });
        adBox.addView(banner);
        banner.loadAd(new AdRequest.Builder().build());
    }

    private void paintAd() {
        adBox.setVisibility(banner != null && !"cam".equals(screen) ? View.VISIBLE : View.GONE);
    }

    private void loadInter() {
        InterstitialAd.load(this, BuildConfig.ADMOB_INTERSTITIAL, new AdRequest.Builder().build(),
                new InterstitialAdLoadCallback() {
                    @Override public void onAdLoaded(InterstitialAd ad) { inter = ad; }
                    @Override public void onAdFailedToLoad(LoadAdError e) { inter = null; }
                });
    }

    private void showInter() {
        long now = System.currentTimeMillis();
        if (inter == null || now - lastInter < 180000 || !"review".equals(screen)) return;
        lastInter = now;
        InterstitialAd ad = inter;
        inter = null;
        ad.setFullScreenContentCallback(new FullScreenContentCallback() {
            @Override public void onAdDismissedFullScreenContent() { loadInter(); }
            @Override public void onAdFailedToShowFullScreenContent(com.google.android.gms.ads.AdError e) { loadInter(); }
        });
        ad.show(this);
    }

    /* ===================== الأذونات ===================== */

    private boolean has(String p) {
        return checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED;
    }

    private void askPermissions() {
        ArrayList<String> need = new ArrayList<>();
        if (!has(Manifest.permission.CAMERA)) need.add(Manifest.permission.CAMERA);
        if (!has(Manifest.permission.RECORD_AUDIO)) need.add(Manifest.permission.RECORD_AUDIO);
        if (!need.isEmpty()) requestPermissions(need.toArray(new String[0]), PERMS);
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] perms, int[] res) {
        super.onRequestPermissionsResult(code, perms, res);
        if (pendingWebPerm != null) {
            if (has(Manifest.permission.CAMERA)) {
                pendingWebPerm.grant(new String[]{PermissionRequest.RESOURCE_VIDEO_CAPTURE});
            } else {
                pendingWebPerm.deny();
            }
            pendingWebPerm = null;
        }
    }

    private final class Chrome extends WebChromeClient {
        @Override
        public void onPermissionRequest(final PermissionRequest req) {
            ui.post(new Runnable() {
                @Override
                public void run() {
                    boolean wantsVideo = false;
                    for (String r : req.getResources()) {
                        if (PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(r)) wantsVideo = true;
                    }
                    if (!wantsVideo) { req.deny(); return; }
                    if (has(Manifest.permission.CAMERA)) {
                        req.grant(new String[]{PermissionRequest.RESOURCE_VIDEO_CAPTURE});
                    } else {
                        pendingWebPerm = req;
                        requestPermissions(new String[]{Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO}, PERMS);
                    }
                }
            });
        }
    }

    /* ===================== الأوامر الصوتية ===================== */

    private void js(final String code) {
        ui.post(new Runnable() {
            @Override
            public void run() { if (web != null) web.evaluateJavascript(code, null); }
        });
    }

    private static String q(String s) {
        return JSONObject.quote(s == null ? "" : s);
    }

    private Intent speechIntent() {
        Intent i = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
        i.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
        i.putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ar-SA");
        i.putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, "ar-SA");
        i.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true);
        i.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1);
        i.putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, getPackageName());
        // سكوت قصير يكفي لإنهاء الأمر، والتعرّف على الجهاز أسرع من الشبكة إن توفّر.
        i.putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 500L);
        i.putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 500L);
        i.putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true);
        return i;
    }

    private void listenAgain(long delay) {
        ui.postDelayed(new Runnable() {
            @Override
            public void run() {
                if (!listening || recognizer == null || ttsHold || noteHold) return;
                try { recognizer.cancel(); recognizer.startListening(speechIntent()); }
                catch (Exception e) { listenAgain(800); }
            }
        }, delay);
    }

    private void startSpeechUi() {
        if (recognizer == null) {
            recognizer = SpeechRecognizer.createSpeechRecognizer(this);
            recognizer.setRecognitionListener(new RecognitionListener() {
                @Override public void onReadyForSpeech(Bundle b) { js("window.onNativeMic&&onNativeMic(true)"); }
                @Override public void onBeginningOfSpeech() { }
                @Override public void onRmsChanged(float v) { }
                @Override public void onBufferReceived(byte[] b) { }
                @Override public void onEndOfSpeech() { }
                @Override public void onEvent(int t, Bundle b) { }

                @Override
                public void onPartialResults(Bundle b) {
                    ArrayList<String> r = b.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
                    if (r != null && !r.isEmpty()) js("window.onNativeSpeech&&onNativeSpeech(" + q(r.get(0)) + ",false)");
                }

                @Override
                public void onResults(Bundle b) {
                    ArrayList<String> r = b.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
                    if (r != null && !r.isEmpty()) js("window.onNativeSpeech&&onNativeSpeech(" + q(r.get(0)) + ",true)");
                    listenAgain(40);
                }

                @Override
                public void onError(int err) {
                    if (err == SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS) {
                        listening = false;
                        js("window.onNativeMic&&onNativeMic(false)");
                        return;
                    }
                    listenAgain(err == SpeechRecognizer.ERROR_RECOGNIZER_BUSY ? 500 : 60);
                }
            });
        }
        listening = true;
        listenAgain(0);
    }

    private void stopSpeechUi() {
        listening = false;
        if (recognizer != null) {
            try { recognizer.cancel(); recognizer.destroy(); } catch (Exception e) { /* لا شيء */ }
            recognizer = null;
        }
        js("window.onNativeMic&&onNativeMic(false)");
    }

    private void hold() {
        if (recognizer != null) { try { recognizer.cancel(); } catch (Exception e) { /* لا شيء */ } }
    }

    private void release() {
        if (!ttsHold && !noteHold && listening) listenAgain(180);
    }

    /* ===================== النطق ===================== */

    private void initTts() {
        tts = new TextToSpeech(this, new TextToSpeech.OnInitListener() {
            @Override
            public void onInit(int status) {
                if (status != TextToSpeech.SUCCESS || tts == null) return;
                int r = tts.setLanguage(new Locale("ar"));
                if (r < 0) r = tts.setLanguage(new Locale("ar", "SA"));
                ttsOk = r >= 0;
                tts.setSpeechRate(1.1f);
                tts.setOnUtteranceProgressListener(new UtteranceProgressListener() {
                    @Override public void onStart(String id) { }
                    @Override public void onDone(String id) { spoke(); }
                    @Override @SuppressWarnings("deprecation") public void onError(String id) { spoke(); }
                    @Override public void onStop(String id, boolean interrupted) { spoke(); }
                });
            }
        });
    }

    private void spoke() {
        ui.post(new Runnable() {
            @Override
            public void run() {
                if (tts != null && tts.isSpeaking()) return;
                if (ttsHold) { ttsHold = false; release(); }
                js("window.onNativeTtsDone&&onNativeTtsDone()");
            }
        });
    }

    /* ===================== الملاحظة الصوتية ===================== */

    private final Runnable noteTick = new Runnable() {
        @Override
        public void run() {
            if (noteRec == null) return;
            long now = System.currentTimeMillis();
            int a = 0;
            try { a = noteRec.getMaxAmplitude(); } catch (Exception e) { /* لا شيء */ }
            if (a > 1800) { noteHeard = true; noteLoudAt = now; }
            js("window.onNativeNoteLevel&&onNativeNoteLevel(" + Math.min(1f, a / 12000f) + ")");
            // يتوقف وحده: سكوت ثانيتين ونصف بعد الكلام، أو لا كلام في 8 ثوان، أو دقيقة كاملة
            if ((noteHeard && now - noteLoudAt > 2500) || (!noteHeard && now - noteAt > 8000) || now - noteAt > 60000) {
                finishNote(true);
                return;
            }
            ui.postDelayed(this, 150);
        }
    };

    private boolean startNote() {
        if (noteRec != null) return true;
        try {
            noteHold = true;
            hold();
            if (tts != null) tts.stop();
            noteFile = new File(getCacheDir(), "note.m4a");
            MediaRecorder r = Build.VERSION.SDK_INT >= 31 ? new MediaRecorder(this) : new MediaRecorder();
            r.setAudioSource(MediaRecorder.AudioSource.MIC);
            r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4);
            r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC);
            r.setAudioChannels(1);
            r.setAudioSamplingRate(44100);
            r.setAudioEncodingBitRate(64000);
            r.setOutputFile(noteFile.getAbsolutePath());
            r.prepare();
            r.start();
            noteRec = r;
            noteAt = noteLoudAt = System.currentTimeMillis();
            noteHeard = false;
            ui.postDelayed(noteTick, 300);
            return true;
        } catch (Exception e) {
            noteRec = null;
            noteHold = false;
            release();
            return false;
        }
    }

    private void finishNote(boolean keep) {
        ui.removeCallbacks(noteTick);
        MediaRecorder r = noteRec;
        noteRec = null;
        String b64 = "";
        if (r != null) {
            boolean ok = true;
            try { r.stop(); } catch (Exception e) { ok = false; }
            try { r.release(); } catch (Exception e) { /* لا شيء */ }
            if (keep && ok && noteHeard && noteFile != null && noteFile.length() > 0) {
                try {
                    java.io.FileInputStream in = new java.io.FileInputStream(noteFile);
                    byte[] buf = new byte[(int) noteFile.length()];
                    int n = 0, k;
                    while (n < buf.length && (k = in.read(buf, n, buf.length - n)) > 0) n += k;
                    in.close();
                    b64 = Base64.encodeToString(buf, 0, n, Base64.NO_WRAP);
                } catch (IOException e) { b64 = ""; }
            }
            if (noteFile != null) noteFile.delete();
        }
        noteHold = false;
        js("window.onNativeNote&&onNativeNote(" + q(b64) + ")");
        release();
    }

    @Override
    protected void onPause() {
        super.onPause();
        if (recognizer != null) { try { recognizer.cancel(); } catch (Exception e) { /* لا شيء */ } }
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (listening) listenAgain(300);
    }

    @Override
    protected void onDestroy() {
        if (banner != null) banner.destroy();
        if (noteRec != null) finishNote(false);
        if (tts != null) { try { tts.stop(); tts.shutdown(); } catch (Exception e) { /* لا شيء */ } tts = null; }
        stopSpeechUi();
        super.onDestroy();
    }

    /* ===================== زرّا الصوت = زر التصوير ===================== */

    @Override
    public boolean dispatchKeyEvent(KeyEvent e) {
        int k = e.getKeyCode();
        if (k == KeyEvent.KEYCODE_VOLUME_UP || k == KeyEvent.KEYCODE_VOLUME_DOWN) {
            if (e.getAction() == KeyEvent.ACTION_DOWN && e.getRepeatCount() == 0) {
                js("window.nativeShutter&&nativeShutter()");
            }
            return true;
        }
        return super.dispatchKeyEvent(e);
    }

    /* ===================== الرجوع ===================== */

    private void handleBack() {
        web.evaluateJavascript("window.camBack?window.camBack():0", new ValueCallback<String>() {
            @Override
            public void onReceiveValue(String r) {
                if (!"1".equals(r)) finish();
            }
        });
    }

    @Override
    @SuppressWarnings("deprecation")
    public void onBackPressed() { handleBack(); }

    /* ===================== الواجهة بين الصفحة والهاتف ===================== */

    private static String safe(String n) {
        String s = n == null ? "" : n.replaceAll("[\\\\/:*?\"<>|]", "-").trim();
        return s.isEmpty() ? "كتاب بلا اسم" : s;
    }

    private final class Bridge {
        @JavascriptInterface
        public boolean startSpeech() {
            if (!has(Manifest.permission.RECORD_AUDIO)) {
                ui.post(new Runnable() {
                    @Override
                    public void run() { requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, PERMS); }
                });
                return false;
            }
            if (!SpeechRecognizer.isRecognitionAvailable(MainActivity.this)) return false;
            ui.post(new Runnable() {
                @Override
                public void run() { startSpeechUi(); }
            });
            return true;
        }

        /* بعد تنفيذ أمر من نتيجة جزئية: نقطع الجملة الحالية ونستمع فورًا للأمر التالي */
        @JavascriptInterface
        public void restartSpeech() {
            ui.post(new Runnable() {
                @Override
                public void run() {
                    if (!listening || recognizer == null) return;
                    try { recognizer.cancel(); } catch (Exception e) { /* لا شيء */ }
                    listenAgain(30);
                }
            });
        }

        /* النطق بصوت الهاتف؛ يعيد false إن لم يتوفر صوت عربي فتتولاه الصفحة */
        @JavascriptInterface
        public boolean speak(final String text, final boolean flush) {
            if (!ttsOk || tts == null) return false;
            ui.post(new Runnable() {
                @Override
                public void run() {
                    if (tts == null) return;
                    if (!ttsHold) { ttsHold = true; hold(); }
                    tts.speak(text, flush ? TextToSpeech.QUEUE_FLUSH : TextToSpeech.QUEUE_ADD, null, "u" + (++utt));
                }
            });
            return true;
        }

        @JavascriptInterface
        public void stopSpeak() {
            ui.post(new Runnable() {
                @Override
                public void run() { if (tts != null) tts.stop(); spoke(); }
            });
        }

        @JavascriptInterface
        public boolean noteStart() {
            if (!has(Manifest.permission.RECORD_AUDIO)) {
                ui.post(new Runnable() {
                    @Override
                    public void run() { requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, PERMS); }
                });
                return false;
            }
            ui.post(new Runnable() {
                @Override
                public void run() { if (!startNote()) js("window.onNativeNote&&onNativeNote(null)"); }
            });
            return true;
        }

        @JavascriptInterface
        public void noteStop(final boolean keep) {
            ui.post(new Runnable() {
                @Override
                public void run() { if (noteRec != null) finishNote(keep); }
            });
        }

        /* الصفحة تخبر بالشاشة الظاهرة: home أو cam أو review */
        @JavascriptInterface
        public void adScreen(final String s) {
            ui.post(new Runnable() { @Override public void run() { screen = s == null ? "home" : s; if (adBox != null) paintAd(); } });
        }

        /* فاصل طبيعي بعد حفظ الكتاب */
        @JavascriptInterface
        public void adBreak() {
            ui.post(new Runnable() { @Override public void run() { showInter(); } });
        }

        @JavascriptInterface
        public void stopSpeech() {
            ui.post(new Runnable() {
                @Override
                public void run() { stopSpeechUi(); }
            });
        }

        @JavascriptInterface
        public void setBars(final String skin) {
            ui.post(new Runnable() {
                @Override
                public void run() {
                    int c = "basma".equals(skin) ? 0xFF0B0805 : 0xFF173A2B;
                    getWindow().setStatusBarColor(c);
                    getWindow().setNavigationBarColor("basma".equals(skin) ? 0xFF0B0805 : 0xFFFFFFFF);
                }
            });
        }

        /** يفتح ملفًا جديدًا في: التنزيلات/الكاميرا المحررة/folder ، ويعيد معرّفه أو "" */
        @JavascriptInterface
        public String beginFile(String folder, String name, String mime) {
            try {
                String id = String.valueOf(++seq);
                String n = safe(name);
                OutputStream os;
                String where;
                if ("__share".equals(folder)) {
                    File dir = new File(getCacheDir(), "share");
                    File[] old = dir.listFiles();
                    if (old != null) for (File f : old) f.delete();
                    dir.mkdirs();
                    File f = new File(dir, n);
                    os = new FileOutputStream(f);
                    lastShare = f;
                    where = f.getAbsolutePath();
                } else if (Build.VERSION.SDK_INT >= 29) {
                    String rel = Environment.DIRECTORY_DOWNLOADS + "/" + ROOT_DIR + "/" + safe(folder);
                    ContentValues cv = new ContentValues();
                    cv.put(MediaStore.MediaColumns.DISPLAY_NAME, n);
                    cv.put(MediaStore.MediaColumns.MIME_TYPE, mime);
                    cv.put(MediaStore.MediaColumns.RELATIVE_PATH, rel);
                    Uri u = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                    if (u == null) return "";
                    os = getContentResolver().openOutputStream(u);
                    if (os == null) return "";
                    where = rel + "/" + n;
                } else {
                    File dir = new File(getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), ROOT_DIR + "/" + safe(folder));
                    dir.mkdirs();
                    File f = new File(dir, n);
                    os = new FileOutputStream(f);
                    where = f.getAbsolutePath();
                }
                open.put(id, os);
                openPath.put(id, where);
                return id;
            } catch (Exception e) {
                return "";
            }
        }

        @JavascriptInterface
        public boolean appendFile(String id, String b64) {
            OutputStream os = open.get(id);
            if (os == null) return false;
            try {
                os.write(Base64.decode(b64, Base64.DEFAULT));
                return true;
            } catch (Exception e) {
                return false;
            }
        }

        @JavascriptInterface
        public String endFile(String id) {
            OutputStream os = open.remove(id);
            String where = openPath.remove(id);
            if (os == null) return "";
            try { os.close(); } catch (IOException e) { return ""; }
            return where == null ? "" : where;
        }

        @JavascriptInterface
        public void shareLast() {
            final File f = lastShare;
            if (f == null || !f.exists()) return;
            ui.post(new Runnable() {
                @Override
                public void run() {
                    Uri u = Uri.parse("content://" + ShareProvider.AUTHORITY + "/" + Uri.encode(f.getName()));
                    Intent i = new Intent(Intent.ACTION_SEND);
                    i.setType("application/pdf");
                    i.putExtra(Intent.EXTRA_STREAM, u);
                    i.setClipData(ClipData.newRawUri(f.getName(), u));
                    i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    try { startActivity(Intent.createChooser(i, "شارك الكتاب عبر")); }
                    catch (ActivityNotFoundException e) { /* لا تطبيق للمشاركة */ }
                }
            });
        }
    }

    /* ===================== تقديم ملفات الصفحة ===================== */

    private static String mime(String p) {
        if (p.endsWith(".html")) return "text/html";
        if (p.endsWith(".js")) return "text/javascript";
        if (p.endsWith(".css")) return "text/css";
        if (p.endsWith(".svg")) return "image/svg+xml";
        if (p.endsWith(".woff2")) return "font/woff2";
        if (p.endsWith(".png")) return "image/png";
        return "application/octet-stream";
    }

    private final class AssetClient extends WebViewClient {
        @Override
        public void onReceivedError(WebView v, WebResourceRequest r, android.webkit.WebResourceError e) {
            if (r.isForMainFrame() && !offline) { offline = true; v.loadUrl(LIVE); }
        }

        @Override
        public void onReceivedHttpError(WebView v, WebResourceRequest r, WebResourceResponse res) {
            if (r.isForMainFrame() && !offline && res.getStatusCode() >= 400) { offline = true; v.loadUrl(LIVE); }
        }

        @Override
        public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl();
            if (!SITE.equals(u.getHost())) return null;
            String path = u.getPath();
            if (path == null || !path.startsWith(PATH)) return null;
            path = "/" + path.substring(PATH.length());
            if (path.equals("/")) path = "/index.html";
            // الخطوط والمكتبات من داخل التطبيق دائمًا؛ والصفحة من الموقع ما دام الاتصال قائمًا
            boolean fixed = path.startsWith("/fonts/") || path.startsWith("/lib/");
            if (!offline && !fixed) return null;
            Map<String, String> hdr = Collections.<String, String>emptyMap();
            String m = mime(path);
            boolean text = m.startsWith("text/") || m.equals("image/svg+xml");
            try {
                InputStream in = getAssets().open("www" + Uri.decode(path));
                return new WebResourceResponse(m, text ? "utf-8" : null, 200, "OK", hdr, in);
            } catch (IOException e) {
                return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found", hdr, new ByteArrayInputStream(new byte[0]));
            }
        }

        @Override
        public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl();
            if (SITE.equals(u.getHost()) && u.getPath() != null && u.getPath().startsWith(PATH)) return false;
            try { startActivity(new Intent(Intent.ACTION_VIEW, u)); }
            catch (ActivityNotFoundException e) { /* لا يوجد متصفح */ }
            return true;
        }
    }
}
