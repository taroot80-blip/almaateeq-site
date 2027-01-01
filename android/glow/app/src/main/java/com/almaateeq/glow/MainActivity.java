package com.almaateeq.glow;

import android.app.Activity;
import android.content.ContentValues;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.os.Build;
import android.os.Environment;
import android.view.WindowInsets;
import android.widget.FrameLayout;
import com.google.android.play.core.review.ReviewManager;
import com.google.android.play.core.review.ReviewManagerFactory;
import android.provider.MediaStore;
import android.util.Base64;
import android.webkit.JavascriptInterface;
import android.widget.Toast;
import java.io.File;
import java.io.FileOutputStream;
import java.io.OutputStream;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.view.View;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.window.OnBackInvokedDispatcher;
import java.util.Locale;

// Glow Fitness: يفتح منصة النادي الحية فيظهر كل تحديث فورًا، ولا يحفظ بيانات المشتركة على الهاتف.
// وإن انقطع الإنترنت يفتح النسخة المدمجة في التطبيق. واتساب والهاتف والبريد وإنستغرام تفتح في تطبيقاتها.
public class MainActivity extends Activity implements SensorEventListener {
  private static final String LIVE = "https://glowfitness.app/";
  private static final String LOCAL = "file:///android_asset/index.html";
  private static final int PICK = 41;
  private static final int DARK = Color.parseColor("#0b0805");
  /** لغة الصفحة المفتوحة، فتظهر رسائل التطبيق بها. وقبل فتحها: لغة الهاتف. */
  private static volatile boolean en = !"ar".equals(Locale.getDefault().getLanguage());
  static String t(String ar, String eng) { return en ? eng : ar; }
  private WebView web;
  private ValueCallback<Uri[]> pending;
  private SensorManager sm;
  private Sensor light;
  private long lastLux = 0;
  private float sentLux = -1;

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    InAppUpdates.attach(this);
    getWindow().setStatusBarColor(DARK);
    getWindow().setNavigationBarColor(DARK);
    getWindow().getDecorView().setSystemUiVisibility(0);
    web = new WebView(this);
    web.setBackgroundColor(DARK);
    FrameLayout root = new FrameLayout(this);
    root.setBackgroundColor(DARK);
    root.addView(web, new FrameLayout.LayoutParams(-1, -1));
    // أندرويد 15 فما فوق يمدّ الشاشة تحت الشريطين: نحجز مكانهما ومكان لوحة المفاتيح حتى لا يُغطّى شيء من الصفحة
    if (Build.VERSION.SDK_INT >= 35) root.setOnApplyWindowInsetsListener((v, in) -> {
      android.graphics.Insets i = in.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
      v.setPadding(i.left, i.top, i.right, i.bottom);
      return WindowInsets.CONSUMED;
    });
    setContentView(root);
    WebSettings s = web.getSettings();
    s.setJavaScriptEnabled(true);
    s.setDomStorageEnabled(true);
    s.setSupportMultipleWindows(false);
    s.setTextZoom(100);
    // النسخة المدمجة تُفتح من أصول التطبيق دون إذن قراءة ملفات الهاتف
    s.setAllowFileAccess(false);
    // حفظ الفاتورة في التنزيلات من صفحة الشكر
    web.addJavascriptInterface(new Bridge(), "GlowApp");
    // حسّاس الضوء: الوضع التلقائي في الموقع يصير فاتحًا أو داكنًا حسب إضاءة المكان
    sm = (SensorManager) getSystemService(SENSOR_SERVICE);
    light = sm == null ? null : sm.getDefaultSensor(Sensor.TYPE_LIGHT);
    web.setWebViewClient(new WebViewClient() {
      @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return r.isForMainFrame() && external(r.getUrl()); }
      @Override public void onPageFinished(WebView v, String url) {
        v.evaluateJavascript("window.LANG||''", r -> { if ("\"en\"".equals(r)) en = true; else if ("\"ar\"".equals(r)) en = false; });
      }
      @Override public void onReceivedError(WebView v, WebResourceRequest r, WebResourceError e) {
        if (r.isForMainFrame() && !LOCAL.equals(String.valueOf(r.getUrl()))) v.loadUrl(LOCAL);
      }
    });
    // أندرويد 13 فما فوق: الرجوع بالإيماءة يصل من هنا (ومن أندرويد 16 لا يصل من غيره)
    if (Build.VERSION.SDK_INT >= 33)
      getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::back);
    // رفع الملفات من الصفحات عند الحاجة
    web.setWebChromeClient(new WebChromeClient() {
      @Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams p) {
        if (pending != null) pending.onReceiveValue(null);
        pending = cb;
        try { startActivityForResult(p.createIntent(), PICK); }
        catch (Exception e) { pending = null; return false; }
        return true;
      }
    });
    if (b != null) web.restoreState(b); else web.loadUrl(LIVE);
  }

  @Override protected void onActivityResult(int req, int res, Intent data) {
    super.onActivityResult(req, res, data);
    if (req != PICK || pending == null) return;
    pending.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(res, data));
    pending = null;
  }

  private boolean external(Uri u) {
    if (u == null) return false;
    String sc = u.getScheme(), host = u.getHost();
    // لوحة الإدارة ليست جزءًا من تطبيق المشتركات، والإيصال يُحفظ PDF من المتصفح: كلاهما يُفتح في متصفح الهاتف
    String path = u.getPath() == null ? "" : u.getPath();
    boolean admin = path.endsWith("/admin.html"), inBrowser = admin || path.endsWith("/receipt.html") || path.equals("/r") || path.equals("/admin");
    if ("file".equals(sc) && admin) u = Uri.parse(LIVE + "admin.html");
    else if ("file".equals(sc)) return false;
    if (!inBrowser && "https".equals(sc) && host != null && (host.equals("glowfitness.app") || host.equals("www.glowfitness.app"))) return false;
    try { startActivity(new Intent(Intent.ACTION_VIEW, u)); } catch (Exception e) { }
    return true;
  }

  @Override protected void onSaveInstanceState(Bundle o) { super.onSaveInstanceState(o); web.saveState(o); }

  @Override public void onBackPressed() { back(); }

  /** زر الرجوع يغلق المفتوح أولًا (رسالة ما قبل الإطلاق، ثم نافذة المنتج أو السلة أو القائمة)، ثم الصفحة السابقة، ثم يخرج من التطبيق. */
  private void back() {
    web.evaluateJavascript("(function(){var p=document.querySelector('#preD.on [data-x]');if(p){p.click();return 1}"
      + "var d=document.querySelector('.sheet.on');if(d){document.getElementById('scrim').click();return 1}return 0})()",
      r -> { if ("1".equals(r)) return; if (web.canGoBack()) web.goBack(); else if (!moveTaskToBack(true)) finish(); });
  }

  @Override protected void onResume() { super.onResume(); if (light != null) sm.registerListener(this, light, SensorManager.SENSOR_DELAY_NORMAL); }
  @Override protected void onPause() { if (sm != null) sm.unregisterListener(this); super.onPause(); }
  @Override public void onAccuracyChanged(Sensor s, int a) {}
  @Override public void onSensorChanged(SensorEvent e) {
    long now = System.currentTimeMillis();
    float lux = e.values[0];
    if (now - lastLux < 3000 && Math.abs(lux - sentLux) < 40) return;
    lastLux = now; sentLux = lux;
    if (web != null) web.evaluateJavascript("window.mmLux&&mmLux(" + lux + ")", null);
  }

  /** نافذة التقييم الرسمية من Google Play: بعد أن تزور المشتركة النادي عدة مرات وتفتح حسابها، ومرة كل 60 يومًا على الأكثر. */
  private void askReview() {
    android.content.SharedPreferences p = getSharedPreferences("review", MODE_PRIVATE);
    long now = System.currentTimeMillis();
    if (now - p.getLong("at", 0) < 60L * 86400000L) return;
    ReviewManager rm = ReviewManagerFactory.create(this);
    rm.requestReviewFlow().addOnSuccessListener(info -> {
      if (isFinishing() || isDestroyed()) return;
      p.edit().putLong("at", now).apply();
      rm.launchReviewFlow(this, info);
    });
  }

  private class Bridge {
    /** تناديها صفحة «حسابي» بعد عدة زيارات للنادي. */
    @JavascriptInterface public void happy() {
      runOnUiThread(() -> web.postDelayed(() -> { try { askReview(); } catch (Throwable ignored) { } }, 2500));
    }
    @JavascriptInterface public void saveImage(String b64, String name) {
      try {
        byte[] data = Base64.decode(b64, Base64.DEFAULT);
        String safe = name.replaceAll("[\\\\/:*?\"<>|]", "-");
        if (Build.VERSION.SDK_INT >= 29) {
          ContentValues v = new ContentValues();
          v.put(MediaStore.MediaColumns.DISPLAY_NAME, safe);
          v.put(MediaStore.MediaColumns.MIME_TYPE, "image/png");
          v.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS);
          Uri u = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
          try (OutputStream o = getContentResolver().openOutputStream(u)) { o.write(data); }
        } else {
          File d = getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
          try (FileOutputStream o = new FileOutputStream(new File(d, safe))) { o.write(data); }
        }
        runOnUiThread(() -> Toast.makeText(MainActivity.this, t("حُفظت الفاتورة في التنزيلات", "Receipt saved to Downloads"), Toast.LENGTH_SHORT).show());
      } catch (Exception ex) {
        runOnUiThread(() -> Toast.makeText(MainActivity.this, t("تعذّر حفظ الفاتورة", "Could not save the receipt"), Toast.LENGTH_SHORT).show());
      }
    }
  }
}
