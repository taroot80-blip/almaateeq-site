package com.almaateeq.rihla;

import android.app.Activity;
import android.content.ContentValues;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.print.PrintAttributes;
import android.print.PrintManager;
import android.provider.MediaStore;
import android.view.View;
import android.view.WindowInsets;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import android.widget.Toast;
import java.io.File;
import java.io.FileOutputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;

// رحلة الجبيل المعاتيقية: يفتح الموقع الحي، فكل تحديث للموقع يظهر في التطبيق وحده.
public class MainActivity extends Activity {
  private static final String LIVE = "https://www.almaateeq.com/apps/rihla/";
  private static final String OFFLINE = "file:///android_asset/offline.html";
  private WebView web;
  private FrameLayout root;
  private ValueCallback<Uri[]> pending;
  private static final int PICK = 41;

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    InAppUpdates.attach(this);
    web = new WebView(this);
    root = new FrameLayout(this);
    root.addView(web, new FrameLayout.LayoutParams(-1, -1));
    // أندرويد 15 فما فوق يمدّ الشاشة تحت الشريطين: نحجز مكانهما ومكان لوحة المفاتيح
    if (Build.VERSION.SDK_INT >= 35) root.setOnApplyWindowInsetsListener((v, in) -> {
      android.graphics.Insets i = in.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
      v.setPadding(i.left, i.top, i.right, i.bottom);
      return WindowInsets.CONSUMED;
    });
    setContentView(root);
    paint(false);
    WebSettings s = web.getSettings();
    s.setJavaScriptEnabled(true);
    s.setDomStorageEnabled(true);
    s.setTextZoom(100);
    s.setUserAgentString(s.getUserAgentString() + " RihlaApp/" + BuildConfig.VERSION_CODE);
    web.addJavascriptInterface(new Bridge(), "RihlaApp");
    // صورة المفقود من معرض الهاتف
    web.setWebChromeClient(new WebChromeClient() {
      @Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams p) {
        if (pending != null) pending.onReceiveValue(null);
        pending = cb;
        try { startActivityForResult(p.createIntent(), PICK); }
        catch (Exception e) { pending = null; return false; }
        return true;
      }
    });
    web.setWebViewClient(new WebViewClient() {
      @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return external(r.getUrl()); }
      @Override public void onReceivedError(WebView v, WebResourceRequest r, WebResourceError e) {
        if (r.isForMainFrame() && "https".equals(r.getUrl().getScheme())) v.loadUrl(OFFLINE);
      }
    });
    if (b == null || web.restoreState(b) == null) web.loadUrl(LIVE);
  }

  /** صفحات الرحلة وحدها تبقى داخل التطبيق؛ والاتصال وواتساب والخرائط وتنزيل النسخة تفتح في تطبيقاتها. */
  private boolean external(Uri u) {
    String h = u.getHost(), p = u.getPath() == null ? "" : u.getPath();
    boolean ours = "https".equals(u.getScheme()) && ("www.almaateeq.com".equals(h) || "almaateeq.com".equals(h));
    if (ours && (p.startsWith("/apps/rihla") || p.equals("/rihla"))) return false;
    try { startActivity(new Intent(Intent.ACTION_VIEW, u)); }
    catch (Exception e) { Toast.makeText(this, "لا يوجد تطبيق يفتح هذا الرابط", Toast.LENGTH_SHORT).show(); }
    return true;
  }

  @Override protected void onActivityResult(int req, int res, Intent data) {
    super.onActivityResult(req, res, data);
    if (req != PICK || pending == null) return;
    pending.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(res, data));
    pending = null;
  }

  private void paint(boolean light) {
    int c = Color.parseColor(light ? "#f4e7d0" : "#120c07");
    getWindow().setStatusBarColor(c);
    getWindow().setNavigationBarColor(c);
    root.setBackgroundColor(c);
    web.setBackgroundColor(c);
    int f = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | (Build.VERSION.SDK_INT >= 26 ? View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR : 0);
    getWindow().getDecorView().setSystemUiVisibility(light ? f : 0);
  }

  @Override protected void onSaveInstanceState(Bundle o) { super.onSaveInstanceState(o); web.saveState(o); }

  @Override public void onBackPressed() {
    web.evaluateJavascript("(function(){var d=document.getElementById('dlg');if(d&&d.open){d.close();return 1}return 0})()", r -> {
      if ("1".equals(r)) return;
      if (web.canGoBack()) web.goBack(); else finish();
    });
  }

  private class Bridge {
    @JavascriptInterface public void retry() { runOnUiThread(() -> { web.clearHistory(); web.loadUrl(LIVE); }); }
    @JavascriptInterface public void theme(String t) { runOnUiThread(() -> paint("light".equals(t))); }
    @JavascriptInterface public void print(String title) {
      runOnUiThread(() -> ((PrintManager) getSystemService(PRINT_SERVICE)).print(title, web.createPrintDocumentAdapter(title),
          new PrintAttributes.Builder().setMediaSize(PrintAttributes.MediaSize.ISO_A4.asLandscape()).build()));
    }
    @JavascriptInterface public void save(String name, String text) {
      String msg = "حُفظ الكشف في مجلد التنزيلات";
      try {
        byte[] data = text.getBytes(StandardCharsets.UTF_8);
        String safe = name.replaceAll("[\\\\/:*?\"<>|]", "-");
        if (Build.VERSION.SDK_INT >= 29) {
          ContentValues v = new ContentValues();
          v.put(MediaStore.MediaColumns.DISPLAY_NAME, safe);
          v.put(MediaStore.MediaColumns.MIME_TYPE, "text/csv");
          v.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS);
          Uri u = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
          try (OutputStream o = getContentResolver().openOutputStream(u)) { o.write(data); }
        } else {
          File f = new File(getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), safe);
          try (FileOutputStream o = new FileOutputStream(f)) { o.write(data); }
          msg = "حُفظ الكشف في ملفات التطبيق";
        }
      } catch (Exception e) { msg = "تعذّر حفظ الكشف"; }
      String m = msg;
      runOnUiThread(() -> Toast.makeText(MainActivity.this, m, Toast.LENGTH_LONG).show());
    }
  }
}
