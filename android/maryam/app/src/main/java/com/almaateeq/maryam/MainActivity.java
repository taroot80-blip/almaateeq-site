package com.almaateeq.maryam;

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

// متجر مريم المعاتيق: يفتح المتجر الحي من الموقع فيظهر كل تحديث فورًا،
// وإن انقطع الإنترنت يفتح النسخة المدمجة في التطبيق. واتساب والهاتف والبريد وإنستغرام تفتح في تطبيقاتها.
public class MainActivity extends Activity implements SensorEventListener {
  private static final String LIVE = "https://www.almaateeq.com/apps/maryam/";
  private static final String LOCAL = "file:///android_asset/index.html";
  private static final int PICK = 41;
  private WebView web;
  private ValueCallback<Uri[]> pending;
  private SensorManager sm;
  private Sensor light;
  private long lastLux = 0;
  private float sentLux = -1;

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    InAppUpdates.attach(this);
    getWindow().setStatusBarColor(Color.WHITE);
    getWindow().setNavigationBarColor(Color.WHITE);
    getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
    web = new WebView(this);
    web.setBackgroundColor(Color.WHITE);
    FrameLayout root = new FrameLayout(this);
    root.setBackgroundColor(Color.WHITE);
    root.addView(web, new FrameLayout.LayoutParams(-1, -1));
    // أندرويد 15 فما فوق يمدّ الشاشة تحت الشريطين: نحجز مكانهما ومكان لوحة المفاتيح حتى لا يُغطّى شيء من المتجر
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
    s.setAllowFileAccess(true);
    // حفظ الفاتورة في التنزيلات من صفحة الشكر
    web.addJavascriptInterface(new Bridge(), "MaryamApp");
    // حسّاس الضوء: الوضع التلقائي في المتجر يصير فاتحًا أو داكنًا حسب إضاءة المكان
    sm = (SensorManager) getSystemService(SENSOR_SERVICE);
    light = sm == null ? null : sm.getDefaultSensor(Sensor.TYPE_LIGHT);
    web.setWebViewClient(new WebViewClient() {
      @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return r.isForMainFrame() && external(r.getUrl()); }
      @Override public void onReceivedError(WebView v, WebResourceRequest r, WebResourceError e) {
        if (r.isForMainFrame() && !LOCAL.equals(String.valueOf(r.getUrl()))) v.loadUrl(LOCAL);
      }
    });
    // رفع الملفات في لوحة مريم (استيراد الزبائن والمنتجات، وصور المنتجات)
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
    // لوحة الإدارة ليست جزءًا من تطبيق الزبائن: تُفتح في متصفح الهاتف
    boolean admin = u.getPath() != null && u.getPath().endsWith("/admin.html");
    if ("file".equals(sc) && admin) u = Uri.parse(LIVE + "admin.html");
    else if ("file".equals(sc)) return false;
    if (!admin && "https".equals(sc) && host != null && (host.equals("almaateeq.com") || host.equals("www.almaateeq.com"))) return false;
    try { startActivity(new Intent(Intent.ACTION_VIEW, u)); } catch (Exception e) { }
    return true;
  }

  @Override protected void onSaveInstanceState(Bundle o) { super.onSaveInstanceState(o); web.saveState(o); }

  @Override public void onBackPressed() {
    // المتجر نفسه يغلق أعلى نافذة مفتوحة، أو يسأل عن الخروج في الشاشة الرئيسية (mmBack).
    // والصفحات الفرعية (الدفع والخصوصية) ليس فيها mmBack: الرجوع فيها كالمعتاد.
    web.evaluateJavascript("(function(){try{return window.mmBack?mmBack():0}catch(e){return 0}})()",
      r -> { if (!"1".equals(r)) { if (web.canGoBack()) web.goBack(); else confirmExit(); } });
  }

  /** نافذة الخروج الاحتياطية، حين لا تكون صفحة المتجر قد حُمّلت بعد. */
  private void confirmExit() {
    if (isFinishing() || isDestroyed()) return;
    boolean en = english(this);
    new android.app.AlertDialog.Builder(this)
      .setTitle(en ? "Exit the app?" : "الخروج من التطبيق؟")
      .setPositiveButton(en ? "Exit" : "خروج", (d, w) -> finish())
      .setNegativeButton(en ? "Cancel" : "إلغاء", null)
      .show();
  }

  /** لغة المتجر التي اختارها المستخدم، للنوافذ التي يرسمها أندرويد. */
  static boolean english(Activity a) { return "en".equals(a.getSharedPreferences("ui", MODE_PRIVATE).getString("lang", "ar")); }

  private static final String PKG = "com.almaateeq.maryam";
  private void openStorePage() {
    try { startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=" + PKG)).setPackage("com.android.vending")); }
    catch (Exception e) {
      try { startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=" + PKG))); } catch (Exception x) { }
    }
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

  /** نافذة التقييم الرسمية من Google Play: بعد نجاح الطلب فقط، ومرة كل 60 يومًا على الأكثر. */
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
    @JavascriptInterface public void setLang(String l) { getSharedPreferences("ui", MODE_PRIVATE).edit().putString("lang", "en".equals(l) ? "en" : "ar").apply(); }
    /** الجولة التعريفية: تُحفظ هنا لا في الصفحة، فلا تعود بعد حذف الحساب ولا في النسخة التي تعمل بلا إنترنت. */
    @JavascriptInterface public boolean tourSeen() { return getSharedPreferences("ui", MODE_PRIVATE).getBoolean("tour", false); }
    @JavascriptInterface public void setTourSeen() { getSharedPreferences("ui", MODE_PRIVATE).edit().putBoolean("tour", true).apply(); }
    @JavascriptInterface public void exitApp() { runOnUiThread(MainActivity.this::finish); }
    @JavascriptInterface public void rateApp() { runOnUiThread(MainActivity.this::openStorePage); }
    @JavascriptInterface public void shareApp(String text, String title) {
      runOnUiThread(() -> {
        try { startActivity(Intent.createChooser(new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), title)); } catch (Exception e) { }
      });
    }
    /** يناديها المتجر حين يصل الطلب بنجاح. */
    @JavascriptInterface public void orderDone() {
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
        runOnUiThread(() -> Toast.makeText(MainActivity.this, english(MainActivity.this) ? "Invoice saved to Downloads" : "حُفظت الفاتورة في التنزيلات", Toast.LENGTH_SHORT).show());
      } catch (Exception ex) {
        runOnUiThread(() -> Toast.makeText(MainActivity.this, english(MainActivity.this) ? "Couldn't save the invoice" : "تعذّر حفظ الفاتورة", Toast.LENGTH_SHORT).show());
      }
    }
  }
}
