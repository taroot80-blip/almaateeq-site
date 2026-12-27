package com.almaateeq.albari;

import android.Manifest;
import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.speech.RecognitionListener;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.speech.tts.Voice;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import com.google.android.play.core.review.ReviewManager;
import com.google.android.play.core.review.ReviewManagerFactory;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.Locale;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * «البارع» لتعليم الإنجليزية: غلاف حيّ لصفحة almaateeq.com/apps/albari، فكل تحديث للصفحة يصل دون تثبيت جديد.
 * يضيف إلى الصفحة ما ينقص WebView: التعرّف على الكلام والنطق من الجهاز.
 */
public class MainActivity extends Activity {
    private static final String HOST = "www.almaateeq.com";
    private static final String URL = "https://" + HOST + "/apps/albari/";
    private static final int REQ = 7;
    private WebView web;
    private FrameLayout root;
    private AdsManager ads;
    private TextToSpeech tts;
    private boolean ttsReady, pageReady;
    private SpeechRecognizer rec;
    private String recId, pendingLang;

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        InAppUpdates.attach(this);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        web = new WebView(this);
        web.setBackgroundColor(Color.parseColor("#150e08"));
        root = new FrameLayout(this);
        root.setBackgroundColor(Color.parseColor("#150e08"));
        // الصفحة فوق والإعلان تحتها منفصلًا عنها بفاصل، فلا يلاصق زر الميكروفون ولا يغطي شيئًا
        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.addView(web, new LinearLayout.LayoutParams(-1, 0, 1));
        FrameLayout holder = new FrameLayout(this);
        holder.setPadding(0, Math.round(12 * getResources().getDisplayMetrics().density), 0, 0);
        col.addView(holder, new LinearLayout.LayoutParams(-1, -2));
        root.addView(col, new FrameLayout.LayoutParams(-1, -1));
        ads = new AdsManager(this, holder);
        // أندرويد 15 فما بعد يمدّ الشاشة خلف الأشرطة ولوحة المفاتيح
        if (Build.VERSION.SDK_INT >= 30) root.setOnApplyWindowInsetsListener((v, in) -> {
            android.graphics.Insets i = in.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
            v.setPadding(i.left, i.top, i.right, i.bottom);
            ads.keyboard(in.isVisible(WindowInsets.Type.ime()));
            return WindowInsets.CONSUMED;
        });
        setContentView(root);

        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setAllowFileAccess(false);
        web.setWebChromeClient(new WebChromeClient());
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
                Uri u = r.getUrl();
                if (ours(u)) return false;
                if (r.isForMainFrame()) try { startActivity(new Intent(Intent.ACTION_VIEW, u)); } catch (Exception ignored) { }
                return true;
            }
            @Override public void onPageStarted(WebView v, String u, android.graphics.Bitmap i) { pageReady = false; }
            @Override public void onReceivedError(WebView v, WebResourceRequest r, WebResourceError e) { if (r.isForMainFrame()) offline(); }
            @Override public void onReceivedHttpError(WebView v, WebResourceRequest r, WebResourceResponse e) { if (r.isForMainFrame()) offline(); }
        });
        web.addJavascriptInterface(new Bridge(), "AlbariNative");
        web.loadUrl(URL);
        ads.start();
        tts = new TextToSpeech(this, st -> runOnUiThread(() -> {
            if (st != TextToSpeech.SUCCESS || tts == null) return;
            ttsReady = true;
            tts.setOnUtteranceProgressListener(new UtteranceProgressListener() {
                @Override public void onStart(String id) { js(id, "start", null); }
                @Override public void onDone(String id) { js(id, "done", null); }
                @Override public void onError(String id) { js(id, "error", null); }
            });
            voices();
        }));
    }

    /** لون الأشرطة وأيقوناتها مع الوضع النهاري والليلي. */
    @SuppressWarnings("deprecation")
    private void paint(boolean day) {
        int c = Color.parseColor(day ? "#f5e8c9" : "#150e08");
        root.setBackgroundColor(c);
        web.setBackgroundColor(c);
        getWindow().setStatusBarColor(c);
        getWindow().setNavigationBarColor(c);
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController w = getWindow().getInsetsController();
            int m = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            if (w != null) w.setSystemBarsAppearance(day ? m : 0, m);
        } else getWindow().getDecorView().setSystemUiVisibility(day ? View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | (Build.VERSION.SDK_INT >= 26 ? View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR : 0) : 0);
    }

    @Override public void onConfigurationChanged(Configuration c) {
        super.onConfigurationChanged(c);
        if (web != null) web.evaluateJavascript("window.__knLook&&__knLook()", null);
    }

    private static boolean ours(Uri u) {
        return "https".equals(u.getScheme()) && HOST.equals(u.getHost()) && u.getPath() != null && u.getPath().startsWith("/apps/albari") && !u.getPath().endsWith("privacy.html");
    }

    /** بلا إنترنت: تُعرض النسخة المحفوظة في التطبيق بالعنوان نفسه، فيبقى التقدم محفوظًا. */
    private void offline() {
        try (InputStream in = getAssets().open("index.html")) {
            ByteArrayOutputStream o = new ByteArrayOutputStream();
            byte[] buf = new byte[16384];
            for (int n; (n = in.read(buf)) > 0; ) o.write(buf, 0, n);
            web.loadDataWithBaseURL(URL, o.toString("UTF-8"), "text/html", "utf-8", URL);
        } catch (Exception ignored) { }
    }

    private void js(String id, String type, Object payload) {
        String c = "window.__kn&&__kn(" + JSONObject.quote(id) + "," + JSONObject.quote(type) + ","
                + (payload == null ? "null" : payload instanceof String ? JSONObject.quote((String) payload) : payload.toString()) + ")";
        runOnUiThread(() -> { if (web != null) web.evaluateJavascript(c, null); });
    }

    private void voices() {
        if (!ttsReady || !pageReady) return;
        JSONArray a = new JSONArray();
        try {
            for (Voice v : tts.getVoices()) {
                if (v.isNetworkConnectionRequired() || v.getFeatures().contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)) continue;
                a.put(new JSONObject().put("name", v.getName()).put("lang", v.getLocale().toLanguageTag()));
            }
        } catch (Exception ignored) { }
        js("voices", "list", a);
    }

    private void endRec(String error) {
        String id = recId;
        recId = null;
        if (rec != null) { rec.destroy(); rec = null; }
        if (id == null) return;
        if (error != null) js(id, "error", error);
        js(id, "end", null);
    }

    private void startRec(String lang) {
        if (!SpeechRecognizer.isRecognitionAvailable(this)) { endRec("audio-capture"); return; }
        if (rec != null) rec.destroy();
        rec = SpeechRecognizer.createSpeechRecognizer(this);
        final String id = recId;
        rec.setRecognitionListener(new RecognitionListener() {
            private void send(String type, Bundle r) {
                ArrayList<String> l = r == null ? null : r.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
                if (l != null && !l.isEmpty() && id != null && id.equals(recId)) js(id, type, new JSONArray(l));
            }
            @Override public void onPartialResults(Bundle r) { send("partial", r); }
            @Override public void onResults(Bundle r) { send("final", r); if (id != null && id.equals(recId)) endRec(null); }
            @Override public void onError(int e) {
                if (id == null || !id.equals(recId)) return;
                endRec(e == SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS ? "not-allowed" : e == SpeechRecognizer.ERROR_AUDIO ? "audio-capture"
                        : e == SpeechRecognizer.ERROR_NO_MATCH || e == SpeechRecognizer.ERROR_SPEECH_TIMEOUT ? "no-speech" : "network");
            }
            @Override public void onReadyForSpeech(Bundle p) { }
            @Override public void onBeginningOfSpeech() { }
            @Override public void onRmsChanged(float v) { }
            @Override public void onBufferReceived(byte[] x) { }
            @Override public void onEndOfSpeech() { }
            @Override public void onEvent(int t, Bundle p) { }
        });
        rec.startListening(new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang)
                .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
                .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 1500L)
                .putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 1500L));
    }

    private final class Bridge {
        @JavascriptInterface public void ready() { runOnUiThread(() -> { pageReady = true; voices(); }); }
        @JavascriptInterface public void speak(String id, String text, String voice, String lang, float rate) {
            runOnUiThread(() -> {
                if (!ttsReady) { js(id, "error", null); return; }
                Voice pick = null;
                try { for (Voice v : tts.getVoices()) if (v.getName().equals(voice)) pick = v; } catch (Exception ignored) { }
                if (pick != null) tts.setVoice(pick); else tts.setLanguage(Locale.forLanguageTag(lang));
                tts.setSpeechRate(rate);
                if (tts.speak(text, TextToSpeech.QUEUE_ADD, null, id) != TextToSpeech.SUCCESS) js(id, "error", null);
            });
        }
        @JavascriptInterface public void stopSpeaking() { runOnUiThread(() -> { if (ttsReady) tts.stop(); }); }
        @JavascriptInterface public void listen(String id, String lang) {
            runOnUiThread(() -> {
                if (recId != null) endRec(null);
                recId = id;
                if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) startRec(lang);
                else { pendingLang = lang; requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO}, REQ); }
            });
        }
        @JavascriptInterface public void stopListening() { runOnUiThread(() -> { if (rec != null) rec.stopListening(); }); }
        @JavascriptInterface public void cancelListening() { runOnUiThread(() -> { recId = null; pendingLang = null; endRec(null); }); }
        @JavascriptInterface public boolean isNight() {
            return (getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
        }
        @JavascriptInterface public void setDay(boolean day) { runOnUiThread(() -> paint(day)); }
        /** نافذة التقييم الرسمية من Google Play، تُطلب بعد نجاح حقيقي في التدريب. */
        @JavascriptInterface public void askReview() {
            runOnUiThread(() -> {
                try {
                    ReviewManager m = ReviewManagerFactory.create(MainActivity.this);
                    m.requestReviewFlow().addOnCompleteListener(t -> { if (t.isSuccessful() && !isFinishing()) m.launchReviewFlow(MainActivity.this, t.getResult()); });
                } catch (Throwable ignored) { }
            });
        }
        /** استراحة طبيعية: انتقال المتعلم إلى مستوى آخر. */
        @JavascriptInterface public void adBreak() { runOnUiThread(() -> { if (recId == null) ads.maybeShowInterstitial(); }); }
        @JavascriptInterface public boolean adPrivacyNeeded() { return ads.privacyNeeded(); }
        @JavascriptInterface public void adPrivacy() { runOnUiThread(() -> ads.showPrivacy()); }
        @JavascriptInterface public void share(String t) {
            runOnUiThread(() -> startActivity(Intent.createChooser(new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, t), null)));
        }
        @JavascriptInterface public void copy(String t) {
            runOnUiThread(() -> ((ClipboardManager) getSystemService(CLIPBOARD_SERVICE)).setPrimaryClip(ClipData.newPlainText("ملاحظات", t)));
        }
    }

    @Override public void onRequestPermissionsResult(int code, String[] p, int[] r) {
        if (code != REQ || pendingLang == null) return;
        String lang = pendingLang;
        pendingLang = null;
        if (r.length > 0 && r[0] == PackageManager.PERMISSION_GRANTED) startRec(lang); else endRec("not-allowed");
    }

    @Override protected void onResume() { super.onResume(); ads.resume(); }
    @Override protected void onPause() { ads.pause(); super.onPause(); }

    @Override protected void onStop() {
        super.onStop();
        if (ttsReady) tts.stop();
        web.evaluateJavascript("window.__knStop&&__knStop()", null);
        endRec("not-visible");
    }

    @Override protected void onDestroy() {
        endRec(null);
        if (tts != null) { tts.shutdown(); tts = null; }
        ads.destroy();
        web.destroy();
        web = null;
        super.onDestroy();
    }

    @Override public void onBackPressed() {
        web.evaluateJavascript("!!(window.__knBack&&__knBack())", v -> { if (!"true".equals(v)) moveTaskToBack(true); });
    }
}
