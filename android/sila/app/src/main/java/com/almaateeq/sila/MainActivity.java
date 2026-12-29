package com.almaateeq.sila;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ClipData;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Insets;
import android.graphics.Outline;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.SystemClock;
import android.print.PrintAttributes;
import android.print.PrintManager;
import android.provider.MediaStore;
import android.util.Base64;
import android.view.Gravity;
import android.view.View;
import android.view.ViewOutlineProvider;
import android.view.WindowInsets;
import android.webkit.JavascriptInterface;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;
import androidx.core.content.FileProvider;
import androidx.webkit.WebViewCompat;
import androidx.webkit.WebViewFeature;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Set;
import org.json.JSONArray;
import org.json.JSONObject;

/** صِلة: يفتح الصفحة الحية، فكل تحديث لها يظهر في التطبيق وحده. */
public class MainActivity extends Activity {
  private static final String LIVE = "https://almaateeq.com/maateeq";
  private static final String APK = "https://almaateeq.com/maateeq/apk";
  private static final String VERSION = "https://almaateeq.com/maateeq/apk-version";
  private static final String OFFLINE = "file:///android_asset/offline.html";
  private static final Set<String> HOSTS = new HashSet<>(Arrays.asList("almaateeq.com", "www.almaateeq.com"));
  private static final Set<String> OUTSIDE = new HashSet<>(Arrays.asList("https", "http", "tel", "mailto", "sms", "smsto", "whatsapp", "geo"));
  private static final int PICK = 7;
  private static final long STALE = 6 * 3600 * 1000L;

  private FrameLayout root;
  private WebView web;
  private View splash;
  private ValueCallback<Uri[]> pending;
  private Uri shot;
  private File shotFile;
  private boolean clearOnLoad = false;
  private boolean failed = false;
  private long leftAt = 0;

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    root = new FrameLayout(this);
    root.setBackgroundColor(getColor(R.color.papyrus));
    // أندرويد 15 فما فوق يمدّ الشاشة تحت الشريطين: نحجز مكانهما ومكان لوحة المفاتيح
    if (Build.VERSION.SDK_INT >= 35) root.setOnApplyWindowInsetsListener((v, in) -> {
      Insets i = in.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
      v.setPadding(i.left, i.top, i.right, i.bottom);
      return WindowInsets.CONSUMED;
    });
    setContentView(root);
    int light = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | (Build.VERSION.SDK_INT >= 26 ? View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR : 0);
    getWindow().getDecorView().setSystemUiVisibility(light);
    tidy();
    makeWeb();
    if (b == null || web.restoreState(b) == null) web.loadUrl(LIVE);
    showSplash();
    if (b == null) checkVersion();
  }

  private void makeWeb() {
    if (BuildConfig.TEST) WebView.setWebContentsDebuggingEnabled(true);
    web = new WebView(this);
    web.setBackgroundColor(getColor(R.color.papyrus));
    root.addView(web, 0, new FrameLayout.LayoutParams(-1, -1));
    WebSettings s = web.getSettings();
    s.setJavaScriptEnabled(true);
    s.setDomStorageEnabled(true);
    s.setTextZoom(100);
    s.setUserAgentString(s.getUserAgentString() + " SilaApp/" + BuildConfig.VERSION_CODE);
    web.addJavascriptInterface(new Bridge(), "SilaApp");
    final boolean early = WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT);
    if (early) WebViewCompat.addDocumentStartJavaScript(web, asset("bridge.js"), new HashSet<>(Arrays.asList("https://almaateeq.com", "https://www.almaateeq.com")));
    web.setWebViewClient(new WebViewClient() {
      @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return r.isForMainFrame() && outside(r.getUrl()); }
      @Override public void onPageStarted(WebView v, String u, Bitmap i) { if (!early && ours(Uri.parse(u))) v.evaluateJavascript(asset("bridge.js"), null); }
      @Override public void onPageFinished(WebView v, String u) {
        if (failed && !OFFLINE.equals(u)) return; // الصفحة الفاشلة لا تُعرض، تليها شاشة الانقطاع
        failed = false;
        if (clearOnLoad) { clearOnLoad = false; v.clearHistory(); }
        v.setVisibility(View.VISIBLE);
        hideSplash();
      }
      @Override public void onReceivedError(WebView v, WebResourceRequest r, WebResourceError e) { if (r.isForMainFrame()) offline(v); }
      @Override public void onReceivedHttpError(WebView v, WebResourceRequest r, WebResourceResponse e) { if (r.isForMainFrame() && e.getStatusCode() >= 500) offline(v); }
      // إن أغلق النظام متصفح التطبيق لقلة الذاكرة نفتحه من جديد بدل أن يتوقف التطبيق
      @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) {
        root.removeView(v); v.destroy(); failed = false; makeWeb(); web.loadUrl(LIVE); return true;
      }
    });
    web.setWebChromeClient(new WebChromeClient() {
      @Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams p) { return pick(cb, p); }
    });
  }

  private void offline(WebView v) {
    if (failed) return;
    failed = true;
    v.setVisibility(View.INVISIBLE);
    v.post(() -> v.loadUrl(OFFLINE));
  }

  private void retry() { failed = false; clearOnLoad = true; web.loadUrl(LIVE); }

  // ---------- الروابط ----------
  private static boolean ours(Uri u) {
    if (!"https".equals(u.getScheme()) || !HOSTS.contains(u.getHost())) return false;
    String p = u.getPath() == null ? "" : u.getPath();
    return p.equals("/maateeq") || p.equals("/maateeq/") || p.equals("/apps/maateeq") || p.startsWith("/apps/maateeq/");
  }

  /** صفحات صِلة وحدها تبقى في التطبيق؛ وواتساب والاتصال وكل رابط آخر يفتح في تطبيقه. */
  private boolean outside(Uri u) {
    if (ours(u)) return false;
    if (u.getScheme() == null || !OUTSIDE.contains(u.getScheme())) return true;
    open(u);
    return true;
  }

  private void open(Uri u) {
    try { startActivity(new Intent(Intent.ACTION_VIEW, u).addCategory(Intent.CATEGORY_BROWSABLE)); }
    catch (Exception e) { say("لا يوجد تطبيق يفتح هذا الرابط"); }
  }

  // ---------- صور الأغراض ----------
  private boolean pick(ValueCallback<Uri[]> cb, WebChromeClient.FileChooserParams p) {
    if (pending != null) pending.onReceiveValue(null);
    pending = cb;
    shot = null;
    Intent files = new Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*")
        .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, p.getMode() == WebChromeClient.FileChooserParams.MODE_OPEN_MULTIPLE);
    Intent chooser = Intent.createChooser(files, "صوّر الغرض أو اختر صوره");
    try {
      shotFile = new File(shots(), "photo_" + System.currentTimeMillis() + ".jpg");
      shot = FileProvider.getUriForFile(this, getPackageName() + ".files", shotFile);
      Intent cam = new Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, shot)
          .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_READ_URI_PERMISSION);
      cam.setClipData(ClipData.newRawUri("", shot));
      chooser.putExtra(Intent.EXTRA_INITIAL_INTENTS, new Intent[]{cam});
    } catch (Exception e) { shot = null; }
    try { startActivityForResult(chooser, PICK); return true; }
    catch (Exception e) { pending = null; return false; }
  }

  @Override protected void onActivityResult(int req, int res, Intent data) {
    super.onActivityResult(req, res, data);
    if (req != PICK || pending == null) return;
    Uri[] out = null;
    if (res == RESULT_OK) {
      ClipData c = data == null ? null : data.getClipData();
      if (c != null && c.getItemCount() > 0) {
        out = new Uri[c.getItemCount()];
        for (int i = 0; i < out.length; i++) out[i] = c.getItemAt(i).getUri();
      } else if (data != null && data.getData() != null) out = new Uri[]{data.getData()};
      else if (shot != null && shotFile.length() > 0) out = new Uri[]{shot};
    }
    pending.onReceiveValue(out);
    pending = null;
  }

  private File shots() { File d = new File(getCacheDir(), "shots"); d.mkdirs(); return d; }

  /** صور الكاميرا والمشاركة مؤقتة: يُحذف ما مضى عليه يوم. */
  private void tidy() {
    File[] l = shots().listFiles();
    if (l != null) for (File f : l) if (System.currentTimeMillis() - f.lastModified() > 86400000L) f.delete();
  }

  // ---------- ما تطلبه الصفحة من الهاتف ----------
  private class Bridge {
    @JavascriptInterface public void retry() { runOnUiThread(MainActivity.this::retry); }

    @JavascriptInterface public void print(String title) {
      runOnUiThread(() -> {
        try {
          ((PrintManager) getSystemService(PRINT_SERVICE)).print(title, web.createPrintDocumentAdapter(title),
              new PrintAttributes.Builder().setMediaSize(PrintAttributes.MediaSize.ISO_A4).build());
        } catch (Exception e) { say("الطباعة غير متاحة على هذا الجهاز"); }
      });
    }

    @JavascriptInterface public void share(String text, String json) {
      ArrayList<Uri> l = new ArrayList<>();
      try {
        JSONArray a = new JSONArray(json);
        for (int i = 0; i < a.length(); i++) {
          JSONObject o = a.getJSONObject(i);
          File f = new File(shots(), System.currentTimeMillis() + "_" + i + "_" + safe(o.getString("name")));
          try (FileOutputStream s = new FileOutputStream(f)) { s.write(Base64.decode(o.getString("data"), Base64.DEFAULT)); }
          l.add(FileProvider.getUriForFile(MainActivity.this, getPackageName() + ".files", f));
        }
      } catch (Exception e) { l.clear(); }
      Intent it = new Intent(l.size() > 1 ? Intent.ACTION_SEND_MULTIPLE : Intent.ACTION_SEND).setType(l.isEmpty() ? "text/plain" : "image/*");
      if (text != null && !text.isEmpty()) it.putExtra(Intent.EXTRA_TEXT, text);
      if (l.size() == 1) it.putExtra(Intent.EXTRA_STREAM, l.get(0));
      if (l.size() > 1) it.putParcelableArrayListExtra(Intent.EXTRA_STREAM, l);
      if (!l.isEmpty()) {
        ClipData c = ClipData.newRawUri("", l.get(0));
        for (int i = 1; i < l.size(); i++) c.addItem(new ClipData.Item(l.get(i)));
        it.setClipData(c);
        it.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
      }
      runOnUiThread(() -> { try { startActivity(Intent.createChooser(it, "شارك عبر")); } catch (Exception e) { say("تعذّرت المشاركة"); } });
    }

    @JavascriptInterface public void save(String name, String type, String data) {
      String m = "حُفظت الصورة في التنزيلات";
      try {
        byte[] d = Base64.decode(data, Base64.DEFAULT);
        if (Build.VERSION.SDK_INT >= 29) {
          ContentValues v = new ContentValues();
          v.put(MediaStore.MediaColumns.DISPLAY_NAME, safe(name));
          v.put(MediaStore.MediaColumns.MIME_TYPE, type);
          v.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS);
          Uri u = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
          try (OutputStream o = getContentResolver().openOutputStream(u)) { o.write(d); }
        } else {
          try (FileOutputStream o = new FileOutputStream(new File(getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), safe(name)))) { o.write(d); }
          m = "حُفظت الصورة في ملفات التطبيق";
        }
      } catch (Exception e) { m = "تعذّر حفظ الصورة"; }
      say(m);
    }
  }

  private static String safe(String n) { return n.replaceAll("[\\\\/:*?\"<>|\\s]+", "-"); }
  private void say(String m) { runOnUiThread(() -> Toast.makeText(this, m, Toast.LENGTH_LONG).show()); }

  // ---------- شاشة البداية ----------
  private int dp(int n) { return Math.round(n * getResources().getDisplayMetrics().density); }

  private void showSplash() {
    LinearLayout l = new LinearLayout(this);
    l.setOrientation(LinearLayout.VERTICAL);
    l.setGravity(Gravity.CENTER);
    l.setBackgroundColor(getColor(R.color.papyrus));
    l.setClickable(true);
    ImageView i = new ImageView(this);
    i.setImageResource(R.drawable.logo);
    i.setClipToOutline(true);
    i.setOutlineProvider(new ViewOutlineProvider() {
      @Override public void getOutline(View v, Outline o) { o.setRoundRect(0, 0, v.getWidth(), v.getHeight(), dp(34)); }
    });
    i.setElevation(dp(6));
    l.addView(i, new LinearLayout.LayoutParams(dp(148), dp(148)));
    TextView t = new TextView(this);
    t.setText(R.string.app_name);
    t.setTypeface(Typeface.createFromAsset(getAssets(), "tajawal-800.ttf"));
    t.setTextSize(44);
    t.setTextColor(Color.parseColor("#2A1F16"));
    LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-2, -2);
    p.topMargin = dp(18);
    l.addView(t, p);
    i.setScaleX(.86f); i.setScaleY(.86f); i.setAlpha(0f);
    i.animate().scaleX(1f).scaleY(1f).alpha(1f).setDuration(420).start();
    t.setAlpha(0f); t.setTranslationY(dp(14));
    t.animate().alpha(1f).translationY(0).setStartDelay(160).setDuration(380).start();
    root.addView(l, new FrameLayout.LayoutParams(-1, -1));
    splash = l;
    root.postDelayed(this::hideSplash, 12000); // لا تبقى وإن أبطأت الشبكة
  }

  private void hideSplash() {
    if (splash == null) return;
    View s = splash;
    splash = null;
    s.setClickable(false);
    s.animate().alpha(0f).setStartDelay(250).setDuration(300).withEndAction(() -> root.removeView(s)).start();
  }

  // ---------- نسخة أحدث من التطبيق نفسه ----------
  private void checkVersion() {
    new Thread(() -> {
      try {
        HttpURLConnection c = (HttpURLConnection) new URL(VERSION).openConnection();
        c.setConnectTimeout(10000); c.setReadTimeout(10000); c.setUseCaches(false);
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        try (InputStream in = c.getInputStream()) { byte[] b = new byte[2048]; int n; while ((n = in.read(b)) > 0 && o.size() < 8192) o.write(b, 0, n); }
        int code = new JSONObject(new String(o.toByteArray(), StandardCharsets.UTF_8)).getInt("code");
        android.content.SharedPreferences p = getSharedPreferences("app", Context.MODE_PRIVATE);
        long day = System.currentTimeMillis() / 86400000L;
        // مرة في اليوم على الأكثر
        if (code <= BuildConfig.VERSION_CODE || p.getLong("asked", 0) == day) return;
        runOnUiThread(() -> {
          if (isFinishing() || isDestroyed()) return;
          p.edit().putLong("asked", day).apply();
          new AlertDialog.Builder(this).setTitle("نسخة جديدة من «صِلة»")
              .setMessage("نزّلها وثبّتها فوق هذه النسخة، ويبقى دخولك محفوظًا.")
              .setPositiveButton("نزّل التحديث", (d, w) -> open(Uri.parse(APK)))
              .setNegativeButton("لاحقًا", null).show();
        });
      } catch (Exception ignored) { }
    }).start();
  }

  // ---------- دورة التطبيق ----------
  @Override protected void onStop() { super.onStop(); leftAt = SystemClock.elapsedRealtime(); }

  /** من عاد بعد ساعات يرى آخر نسخة من الصفحة. */
  @Override protected void onStart() {
    super.onStart();
    if (leftAt == 0 || pending != null) return;
    if (OFFLINE.equals(web.getUrl())) retry();
    else if (SystemClock.elapsedRealtime() - leftAt > STALE) web.reload();
  }

  @Override protected void onSaveInstanceState(Bundle o) { super.onSaveInstanceState(o); web.saveState(o); }

  @Override public void onBackPressed() {
    if (!OFFLINE.equals(web.getUrl()) && web.canGoBack()) web.goBack(); else finish();
  }

  private String asset(String n) {
    try (InputStream in = getAssets().open(n)) {
      ByteArrayOutputStream o = new ByteArrayOutputStream(); byte[] b = new byte[4096]; int k;
      while ((k = in.read(b)) > 0) o.write(b, 0, k);
      return new String(o.toByteArray(), StandardCharsets.UTF_8);
    } catch (Exception e) { return ""; }
  }
}
