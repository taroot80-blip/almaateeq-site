package com.almaateeq.eenas;

import android.Manifest;
import android.app.Activity;
import android.content.ContentValues;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.provider.MediaStore;
import android.speech.RecognizerIntent;
import android.speech.tts.TextToSpeech;
import org.json.JSONObject;
import java.util.ArrayList;
import android.webkit.GeolocationPermissions;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Toast;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.Locale;

/**
 * «إيناس»: غلاف أندرويد لصفحة almaateeq.com/apps/eenas.
 * يمنح الموقع، ويختار الصور، وينطق بالعربية عبر محرك الهاتف، ويشارك، ويحفظ النسخة الاحتياطية،
 * ويفتح النسخة المحفوظة داخل التطبيق إذا انقطعت الشبكة (بنفس أصل الموقع فتبقى البيانات واحدة).
 */
public class MainActivity extends Activity {
    private static final String BASE = "https://www.almaateeq.com/apps/eenas/";
    private static final int REQ_LOC = 11, REQ_FILE = 12, REQ_SPEECH = 13;
    private String micField;
    private WebView web;
    private TextToSpeech tts;
    private boolean ttsReady = false;
    private ValueCallback<Uri[]> fileCb;
    private GeolocationPermissions.Callback geoCb;
    private String geoOrigin;
    private String pendingHash = null;

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        web = new WebView(this);
        web.setBackgroundColor(Color.parseColor("#191209"));
        setContentView(web);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setGeolocationEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setCacheMode(WebSettings.LOAD_DEFAULT);
        s.setAllowFileAccess(false);

        tts = new TextToSpeech(this, st -> {
            if (st == TextToSpeech.SUCCESS) {
                int r = tts.setLanguage(new Locale("ar"));
                ttsReady = r != TextToSpeech.LANG_MISSING_DATA && r != TextToSpeech.LANG_NOT_SUPPORTED;
            }
        });

        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
                Uri u = r.getUrl();
                String h = u.getHost() == null ? "" : u.getHost();
                if (("https".equals(u.getScheme())) && h.endsWith("almaateeq.com") && u.getPath() != null && u.getPath().startsWith("/apps/eenas")) return false;
                try { startActivity(new Intent(Intent.ACTION_VIEW, u)); } catch (Exception e) { toast("لا يوجد تطبيق يفتح هذا الرابط"); }
                return true;
            }
            @Override public void onPageFinished(WebView v, String url) {
                if (pendingHash != null) { v.evaluateJavascript("location.hash=" + org.json.JSONObject.quote(pendingHash), null); pendingHash = null; }
            }
        });

        web.setWebChromeClient(new WebChromeClient() {
            @Override public void onGeolocationPermissionsShowPrompt(String origin, GeolocationPermissions.Callback cb) {
                if (hasLoc()) { cb.invoke(origin, true, true); return; }
                geoCb = cb; geoOrigin = origin;
                requestPermissions(new String[]{Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION}, REQ_LOC);
            }
            @Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams p) {
                if (fileCb != null) fileCb.onReceiveValue(null);
                fileCb = cb;
                Intent pick = new Intent(Intent.ACTION_GET_CONTENT);
                pick.addCategory(Intent.CATEGORY_OPENABLE);
                String[] types = p.getAcceptTypes();
                boolean json = types != null && types.length > 0 && types[0] != null && types[0].contains("json");
                pick.setType(json ? "*/*" : "image/*");
                if (p.getMode() == FileChooserParams.MODE_OPEN_MULTIPLE) pick.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
                Intent chooser = Intent.createChooser(pick, json ? "اختر ملف النسخة" : "اختر صور الشاهد");
                try { startActivityForResult(chooser, REQ_FILE); } catch (Exception e) { fileCb = null; return false; }
                return true;
            }
        });

        web.addJavascriptInterface(new Bridge(), "EenasNative");
        // التطبيق يعمل دائمًا من نسخته المضمّنة (بأصل الموقع نفسه لتبقى البيانات واحدة)،
        // ولا يطلب إذن الموقع عند الفتح؛ يُطلب حين يحتاجه المستخدم بعد شاشة التوضيح داخل التطبيق.
        handleIntent(getIntent());
        loadBundled();
    }

    /** النسخة المضمّنة في التطبيق، تُحمَّل بأصل الموقع نفسه لتبقى القبور المحفوظة كما هي. */
    private void loadBundled() {
        try (InputStream in = getAssets().open("index.html")) {
            ByteArrayOutputStream o = new ByteArrayOutputStream();
            byte[] buf = new byte[16384]; int n;
            while ((n = in.read(buf)) > 0) o.write(buf, 0, n);
            web.loadDataWithBaseURL(BASE, o.toString("UTF-8"), "text/html", "utf-8", null);
        } catch (Exception e) { toast("تعذّر فتح النسخة المحفوظة"); }
    }

    private boolean hasLoc() { return checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED; }
    private void toast(String t) { runOnUiThread(() -> Toast.makeText(this, t, Toast.LENGTH_SHORT).show()); }

    @Override public void onRequestPermissionsResult(int code, String[] p, int[] res) {
        if (code == REQ_LOC && geoCb != null) { geoCb.invoke(geoOrigin, hasLoc(), true); geoCb = null; }
    }

    @Override protected void onActivityResult(int code, int result, Intent data) {
        if (code == REQ_SPEECH) {
            String text = "";
            if (result == RESULT_OK && data != null) {
                ArrayList<String> r = data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS);
                if (r != null && !r.isEmpty()) text = r.get(0);
            }
            String js = "window.eenasDictation&&eenasDictation(" + JSONObject.quote(micField == null ? "" : micField) + "," + JSONObject.quote(text) + ")";
            web.evaluateJavascript(js, null);
            micField = null;
            return;
        }
        if (code != REQ_FILE || fileCb == null) return;
        Uri[] out = null;
        if (result == RESULT_OK && data != null) {
            if (data.getClipData() != null) {
                int c = data.getClipData().getItemCount(); out = new Uri[c];
                for (int i = 0; i < c; i++) out[i] = data.getClipData().getItemAt(i).getUri();
            } else if (data.getData() != null) out = new Uri[]{data.getData()};
        }
        fileCb.onReceiveValue(out); fileCb = null;
    }

    class Bridge {
        @JavascriptInterface public boolean hasVoice() { return ttsReady; }
        @JavascriptInterface public void speak(String t) {
            if (tts == null) return;
            if (!ttsReady) { toast("ثبّت الصوت العربي من إعدادات «تحويل النص إلى كلام» في الهاتف"); return; }
            tts.setSpeechRate(0.95f);
            tts.speak(t, TextToSpeech.QUEUE_FLUSH, null, "eenas");
        }
        @JavascriptInterface public void stop() { if (tts != null) tts.stop(); }
        /** كتابة بالصوت: يفتح محرك التعرّف على الكلام في الهاتف بالعربية، ويعيد النص إلى المربع. */
        @JavascriptInterface public void listen(String fieldId) {
            micField = fieldId;
            Intent i = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
            i.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
            i.putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ar-SA");
            i.putExtra(RecognizerIntent.EXTRA_PROMPT, "تحدّث الآن");
            runOnUiThread(() -> {
                try { startActivityForResult(i, REQ_SPEECH); }
                catch (Exception e) {
                    toast("لا يوجد محرك إملاء صوتي في الهاتف؛ استعمل ميكروفون لوحة المفاتيح");
                    web.evaluateJavascript("window.eenasDictation&&eenasDictation('', '')", null);
                }
            });
        }
        @JavascriptInterface public void share(String title, String text) {
            Intent i = new Intent(Intent.ACTION_SEND);
            i.setType("text/plain");
            i.putExtra(Intent.EXTRA_TEXT, text);
            runOnUiThread(() -> startActivity(Intent.createChooser(i, title)));
        }
        @JavascriptInterface public boolean saveFile(String name, String content) {
            try {
                if (Build.VERSION.SDK_INT >= 29) {
                    ContentValues v = new ContentValues();
                    v.put(MediaStore.Downloads.DISPLAY_NAME, name);
                    v.put(MediaStore.Downloads.MIME_TYPE, "application/json");
                    v.put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS);
                    Uri u = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
                    try (OutputStream o = getContentResolver().openOutputStream(u)) { o.write(content.getBytes(StandardCharsets.UTF_8)); }
                    toast("حُفظت النسخة في مجلد التنزيلات: " + name);
                    return true;
                }
                share("النسخة الاحتياطية", content);
                return true;
            } catch (Exception e) { toast("تعذّر حفظ الملف"); return false; }
        }
    }

    private void handleIntent(Intent i) {
        Uri d = i != null ? i.getData() : null;
        if (d != null && d.getFragment() != null) pendingHash = d.getFragment();
    }

    @Override protected void onNewIntent(Intent i) {
        super.onNewIntent(i); handleIntent(i);
        if (pendingHash != null) { web.evaluateJavascript("location.hash=" + org.json.JSONObject.quote(pendingHash), null); pendingHash = null; }
    }

    @Override public void onBackPressed() { if (web.canGoBack()) web.goBack(); else super.onBackPressed(); }

    @Override protected void onDestroy() { if (tts != null) tts.shutdown(); super.onDestroy(); }
}
