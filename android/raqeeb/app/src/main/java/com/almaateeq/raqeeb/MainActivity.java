package com.almaateeq.raqeeb;

import android.Manifest;
import android.app.Activity;
import android.content.pm.ActivityInfo;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.os.Build;
import android.os.Bundle;
import android.view.View;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.PermissionRequest;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import java.util.ArrayList;
import java.util.List;

/** «الرقيب»: غلاف أندرويد لصفحة almaateeq.com/apps/raqeeb — يمنح الكاميرا والميكروفون ويبقي الشاشة مضاءة. */
public class MainActivity extends Activity {
    private static final String URL = "https://www.almaateeq.com/apps/raqeeb/";
    private static final int REQ = 7;
    private WebView web;
    private PermissionRequest pending;

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        InAppUpdates.attach(this);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        if (Build.VERSION.SDK_INT >= 27) { setShowWhenLocked(true); setTurnScreenOn(true); }
        else getWindow().addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED | WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON);

        web = new WebView(this);
        web.setBackgroundColor(Color.parseColor("#0b0805"));
        setContentView(web);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false); // يشغّل صوت البث فور وصوله
        s.setCacheMode(WebSettings.LOAD_DEFAULT);

        web.setWebViewClient(new WebViewClient() {
            @Override public void onReceivedError(WebView v, WebResourceRequest r, WebResourceError e) {
                if (r.isForMainFrame()) v.loadDataWithBaseURL(null, OFFLINE, "text/html", "utf-8", null);
            }
        });
        web.setWebChromeClient(new WebChromeClient() {
            @Override public void onPermissionRequest(PermissionRequest r) {
                runOnUiThread(() -> {
                    List<String> need = new ArrayList<>();
                    for (String res : r.getResources()) {
                        if (PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(res) && !has(Manifest.permission.CAMERA)) need.add(Manifest.permission.CAMERA);
                        if (PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(res) && !has(Manifest.permission.RECORD_AUDIO)) need.add(Manifest.permission.RECORD_AUDIO);
                    }
                    if (need.isEmpty()) r.grant(r.getResources());
                    else { pending = r; requestPermissions(need.toArray(new String[0]), REQ); }
                });
            }
        });
        web.addJavascriptInterface(new Object() {
            // تثبيت اتجاه الشاشة من زر «الاتجاه» في الصفحة
            @JavascriptInterface public void setOrientation(String m) {
                final int o = "portrait".equals(m) ? ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT
                        : "landscape".equals(m) ? ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                        : ActivityInfo.SCREEN_ORIENTATION_FULL_SENSOR;
                runOnUiThread(() -> setRequestedOrientation(o));
            }
        }, "RaqeebNative");
        if (b != null) web.restoreState(b); else web.loadUrl(URL);
    }

    private boolean has(String p) { return checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED; }

    @Override public void onRequestPermissionsResult(int code, String[] p, int[] res) {
        if (code != REQ || pending == null) return;
        List<String> ok = new ArrayList<>();
        for (String r : pending.getResources()) {
            if (PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(r) && has(Manifest.permission.CAMERA)) ok.add(r);
            if (PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(r) && has(Manifest.permission.RECORD_AUDIO)) ok.add(r);
        }
        if (ok.isEmpty()) pending.deny(); else pending.grant(ok.toArray(new String[0]));
        pending = null;
    }

    @Override protected void onSaveInstanceState(Bundle o) { super.onSaveInstanceState(o); web.saveState(o); }

    // الرجوع لا يغلق التطبيق حتى لا ينقطع البث أو المراقبة؛ يرسله إلى الخلفية.
    @Override public void onBackPressed() { moveTaskToBack(true); }

    @Override public void onWindowFocusChanged(boolean f) {
        super.onWindowFocusChanged(f);
        if (f) getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE);
    }

    private static final String OFFLINE = "<!DOCTYPE html><html lang=ar dir=rtl><meta name=viewport content='width=device-width'>"
        + "<body style='margin:0;background:#0b0805;color:#f6ead2;font-family:sans-serif;display:grid;place-items:center;height:100vh;text-align:center'>"
        + "<div><h2 style='color:#F2B632'>لا يوجد اتصال بالإنترنت</h2><p>«الرقيب» يحتاج الإنترنت لنقل الصورة.</p>"
        + "<button onclick=\"location.href='" + URL + "'\" style='min-height:52px;padding:0 28px;border:0;border-radius:14px;background:#F2B632;color:#1a120b;font-size:18px;font-weight:700'>أعد المحاولة</button></div></body></html>";
}
