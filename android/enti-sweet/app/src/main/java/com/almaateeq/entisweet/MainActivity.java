package com.almaateeq.entisweet;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

// متجر enti_sweet: الواجهة مدمجة في التطبيق، وروابط واتساب وإنستغرام تفتح في تطبيقاتها
public class MainActivity extends Activity {
  private static final String LOCAL = "file:///android_asset/index.html";
  private WebView web;

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    InAppUpdates.attach(this);
    getWindow().setStatusBarColor(Color.parseColor("#0b0805"));
    getWindow().setNavigationBarColor(Color.parseColor("#0b0805"));
    web = new WebView(this);
    web.setBackgroundColor(Color.parseColor("#0b0805"));
    setContentView(web);
    WebSettings s = web.getSettings();
    s.setJavaScriptEnabled(true);
    s.setDomStorageEnabled(true);
    s.setSupportMultipleWindows(false);
    s.setTextZoom(100);
    web.setWebViewClient(new WebViewClient() {
      @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return external(r.getUrl()); }
    });
    if (b != null) web.restoreState(b); else web.loadUrl(LOCAL);
  }

  private boolean external(Uri u) {
    if (u == null || "file".equals(u.getScheme())) return false;
    try { startActivity(new Intent(Intent.ACTION_VIEW, u)); } catch (Exception e) { }
    return true;
  }

  @Override protected void onSaveInstanceState(Bundle o) { super.onSaveInstanceState(o); web.saveState(o); }

  @Override public void onBackPressed() {
    // زر الرجوع يغلق السلة أو القائمة أولًا إن كانت مفتوحة
    web.evaluateJavascript("(function(){var d=document.querySelector('.dr.on');if(d){document.getElementById('ov').click();return 1}return 0})()",
      r -> { if (!"1".equals(r)) { if (web.canGoBack()) web.goBack(); else MainActivity.super.onBackPressed(); } });
  }
}
