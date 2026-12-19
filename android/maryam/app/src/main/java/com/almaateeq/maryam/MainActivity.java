package com.almaateeq.maryam;

import android.app.Activity;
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
public class MainActivity extends Activity {
  private static final String LIVE = "https://www.almaateeq.com/apps/maryam/";
  private static final String LOCAL = "file:///android_asset/index.html";
  private static final int PICK = 41;
  private WebView web;
  private ValueCallback<Uri[]> pending;

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    InAppUpdates.attach(this);
    getWindow().setStatusBarColor(Color.WHITE);
    getWindow().setNavigationBarColor(Color.WHITE);
    getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
    web = new WebView(this);
    web.setBackgroundColor(Color.WHITE);
    setContentView(web);
    WebSettings s = web.getSettings();
    s.setJavaScriptEnabled(true);
    s.setDomStorageEnabled(true);
    s.setSupportMultipleWindows(false);
    s.setTextZoom(100);
    s.setAllowFileAccess(true);
    web.setWebViewClient(new WebViewClient() {
      @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return external(r.getUrl()); }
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
    if ("file".equals(sc)) return false;
    if ("https".equals(sc) && host != null && (host.equals("almaateeq.com") || host.equals("www.almaateeq.com"))) return false;
    try { startActivity(new Intent(Intent.ACTION_VIEW, u)); } catch (Exception e) { }
    return true;
  }

  @Override protected void onSaveInstanceState(Bundle o) { super.onSaveInstanceState(o); web.saveState(o); }

  @Override public void onBackPressed() {
    // زر الرجوع يغلق النافذة المنبثقة (المنتج أو السلة أو القائمة) أولًا إن كانت مفتوحة
    web.evaluateJavascript("(function(){var d=document.querySelector('.sheet.on');if(d){document.getElementById('scrim').click();return 1}return 0})()",
      r -> { if (!"1".equals(r)) { if (web.canGoBack()) web.goBack(); else MainActivity.super.onBackPressed(); } });
  }
}
