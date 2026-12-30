package app.glowfitness.admin;

import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.ContentValues;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.ActivityInfo;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.Uri;
import android.net.http.SslError;
import android.os.Build;
import android.os.Bundle;
import android.os.CancellationSignal;
import android.os.Environment;
import android.os.Message;
import android.os.ParcelFileDescriptor;
import android.print.PageRange;
import android.print.PrintAttributes;
import android.print.PrintDocumentAdapter;
import android.print.PrintManager;
import android.provider.MediaStore;
import android.util.Base64;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.inputmethod.InputMethodManager;
import android.webkit.MimeTypeMap;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.SslErrorHandler;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;
import android.window.OnBackInvokedDispatcher;
import androidx.core.content.FileProvider;
import androidx.webkit.ScriptHandler;
import androidx.webkit.WebViewCompat;
import androidx.webkit.WebViewFeature;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import org.json.JSONObject;

/**
 * إدارة Glow Fitness: يفتح لوحة الإدارة الحية وحدها، فيظهر كل تحديث فيها فورًا دون تحديث التطبيق.
 * الدخول بالبريد وكلمة السر كما في المتصفح، والصلاحيات في قاعدة البيانات لا هنا.
 */
public class MainActivity extends Activity {
  private static final String HOME = "https://glowfitness.app/admin.html";
  private static final String ORIGIN = "https://glowfitness.app";
  private static final int PICK = 41;
  private static final int DARK = Color.parseColor("#2B1A10"), PAPER = Color.parseColor("#EADBA8");
  private boolean en = !"ar".equals(Locale.getDefault().getLanguage());

  private FrameLayout root;
  private WebView web;
  private String shim = "";
  /** الهاتف في الوضع الليلي الآن. */
  private boolean night;
  private final Map<WebView, ScriptHandler> scripts = new HashMap<>();
  /** النوافذ التي تفتحها اللوحة فوقها (إقرار، معاينة نموذج الدفع)، آخرها في الأعلى. */
  private final List<WebView> pops = new ArrayList<>();
  private ValueCallback<Uri[]> pending;
  private File shot;
  private View offline, full;
  private WebChromeClient.CustomViewCallback fullDone;
  private WebView failed;
  private String failedUrl;
  private ConnectivityManager.NetworkCallback net;
  private final Map<String, In> incoming = new HashMap<>();

  private static class In { File file; OutputStream out; String name, mime; }

  private String t(String ar, String eng) { return en ? eng : ar; }
  private void say(String s) { Toast.makeText(this, s, Toast.LENGTH_LONG).show(); }

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    if (BuildConfig.INSPECT) WebView.setWebContentsDebuggingEnabled(true);
    clean(new File(getCacheDir(), "out"));
    night = night(getResources().getConfiguration());
    root = new FrameLayout(this);
    root.setBackgroundColor(base());
    // لا يُغطّي شريطا الهاتف ولا لوحة المفاتيح شيئًا من اللوحة
    if (Build.VERSION.SDK_INT >= 30) {
      getWindow().setDecorFitsSystemWindows(false);
      root.setOnApplyWindowInsetsListener((v, in) -> {
        android.graphics.Insets i = full != null ? android.graphics.Insets.NONE
            : in.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
        v.setPadding(i.left, i.top, i.right, i.bottom);
        return WindowInsets.CONSUMED;
      });
    }
    setContentView(root);
    bars();
    try (InputStream i = getAssets().open("shim.js")) {
      ByteArrayOutputStream o = new ByteArrayOutputStream();
      byte[] buf = new byte[8192];
      for (int n; (n = i.read(buf)) > 0; ) o.write(buf, 0, n);
      shim = new String(o.toByteArray(), StandardCharsets.UTF_8);
    } catch (Exception ignored) { }
    web = make();
    root.addView(web, new FrameLayout.LayoutParams(-1, -1));
    if (Build.VERSION.SDK_INT >= 33)
      getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::back);
    if (b == null || web.restoreState(b) == null) web.loadUrl(HOME);
    net = new ConnectivityManager.NetworkCallback() {
      @Override public void onAvailable(Network n) { runOnUiThread(() -> { if (offline != null) root.postDelayed(MainActivity.this::retry, 800); }); }
    };
    try { getSystemService(ConnectivityManager.class).registerDefaultNetworkCallback(net); } catch (RuntimeException e) { net = null; }
  }

  private WebView make() {
    WebView w = new WebView(this);
    w.setBackgroundColor(base());
    WebSettings s = w.getSettings();
    s.setJavaScriptEnabled(true);
    s.setDomStorageEnabled(true);
    s.setSupportMultipleWindows(true);
    s.setJavaScriptCanOpenWindowsAutomatically(true);
    s.setAllowFileAccess(false);
    s.setAllowContentAccess(false);
    s.setTextZoom(100);
    // الجسر للنطاق وحده: لا تصل إليه صفحة أخرى ولو فُتحت داخل إطار
    if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER) && WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
      Set<String> only = Collections.singleton(ORIGIN);
      WebViewCompat.addWebMessageListener(w, "GlowShell", only, (v, m, from, main, reply) -> {
        if (main && m.getData() != null) try { got(v, new JSONObject(m.getData())); } catch (Exception e) { say(t("تعذّر ذلك. أعيدي المحاولة", "That did not work. Please try again")); }
      });
      script(w);
    }
    w.setWebViewClient(new Client());
    w.setWebChromeClient(new Chrome());
    // ما تنزّله اللوحة بنفسها يمر بالجسر. وما عداه (برنامج البوابة مثلًا) يفتحه متصفح الهاتف
    w.setDownloadListener((url, ua, cd, mime, len) -> { if (url != null && url.startsWith("https:")) open(Uri.parse(url)); });
    return w;
  }

  /** تعرف الصفحة وضع الهاتف قبل أن ترسم شيئًا. */
  private void script(WebView w) {
    if (!WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) return;
    ScriptHandler old = scripts.remove(w);
    if (old != null) old.remove();
    scripts.put(w, WebViewCompat.addDocumentStartJavaScript(w, "window.__glowNight0=" + night + ";\n" + shim, Collections.singleton(ORIGIN)));
  }

  /* ===== الليل والنهار ===== */

  private static boolean night(Configuration c) { return (c.uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES; }

  /** لون ما قبل ظهور الصفحة وشاشة انقطاع الإنترنت: وضع الهاتف، أو آخر لون للوحة إن ثُبّت باليد. */
  private int base() {
    SharedPreferences p = getSharedPreferences("look", MODE_PRIVATE);
    return p.getBoolean("auto", true) ? (night ? DARK : PAPER) : p.getInt("color", night ? DARK : PAPER);
  }

  /** بدّل الهاتف وضعه والتطبيق مفتوح: تتغير الألوان في مكانها، ولا يُعاد فتح الصفحة فلا يضيع ما كُتب فيها. */
  @Override public void onConfigurationChanged(Configuration c) {
    super.onConfigurationChanged(c);
    if (night(c) == night) return;
    night = !night;
    getTheme().applyStyle(R.style.App, true);
    List<WebView> all = new ArrayList<>(pops);
    all.add(web);
    for (WebView w : all) {
      w.setBackgroundColor(base());
      script(w);
      w.evaluateJavascript("window.__glowNight&&__glowNight(" + night + ")", null);
    }
    if (offline != null) { WebView f = failed; root.removeView(offline); offline = null; if (f != null) showOffline(f, failedUrl); }
    bars();
  }

  /* ===== الروابط ===== */

  private static boolean ours(Uri u) {
    String h = u.getHost();
    return "https".equals(u.getScheme()) && ("glowfitness.app".equals(h) || "www.glowfitness.app".equals(h));
  }

  /** يعيد true إن كان الرابط خارج المنصة، بعد أن يفتحه في تطبيقه. */
  private boolean outside(Uri u) {
    if (u == null || ours(u) || "about".equals(u.getScheme()) || "blob".equals(u.getScheme()) || "data".equals(u.getScheme())) return false;
    if ("localhost".equals(u.getHost())) { say(t("بوابة الدخول تُفتح من كمبيوتر النادي فقط", "The entry gate opens on the gym's computer only")); return true; }
    open(u);
    return true;
  }

  private void open(Uri u) {
    String s = u.getScheme() == null ? "" : u.getScheme();
    if (!s.matches("https?|tel|mailto|sms|smsto|whatsapp|geo")) return;
    try { startActivity(new Intent(Intent.ACTION_VIEW, u).addCategory(Intent.CATEGORY_BROWSABLE)); }
    catch (Exception e) {
      try { startActivity(new Intent(Intent.ACTION_VIEW, u)); }
      catch (Exception x) { say(t("لا يوجد في الهاتف تطبيق يفتح هذا", "No app on this phone can open this")); }
    }
  }

  private void close(WebView p) {
    if (!pops.remove(p)) return;
    root.removeView(p);
    scripts.remove(p);
    // بعد انتهاء النداء الجاري منها. والنافذة المنزوعة لا تنفّذ post الخاص بها، فننفّذه من الأب
    root.post(p::destroy);
    top().requestFocus();
    if (failed == p) { failed = null; hideOffline(); }
    bars();
  }

  private class Client extends WebViewClient {
    @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
      if (!r.isForMainFrame() || !outside(r.getUrl())) return false;
      if (v != web && v.getVisibility() != View.VISIBLE) close(v);
      return true;
    }
    @Override public void onPageStarted(WebView v, String url, android.graphics.Bitmap i) {
      if (v == web || !pops.contains(v) || url == null) return;
      Uri u = Uri.parse(url);
      if (ours(u)) {
        if (v.getVisibility() != View.VISIBLE) {
          getSystemService(InputMethodManager.class).hideSoftInputFromWindow(root.getWindowToken(), 0);
          v.setVisibility(View.VISIBLE);
          v.requestFocus();
        }
        bars();
      }
      else if (outside(u)) { v.stopLoading(); close(v); }
    }
    @Override public void onPageFinished(WebView v, String url) { if (v == web && failed == null) hideOffline(); }
    @Override public void onReceivedError(WebView v, WebResourceRequest r, WebResourceError e) {
      if (r.isForMainFrame()) showOffline(v, r.getUrl().toString());
    }
    @Override public void onReceivedSslError(WebView v, SslErrorHandler h, SslError e) {
      h.cancel();
      if (e.getUrl() != null && e.getUrl().equals(v.getUrl())) showOffline(v, e.getUrl());
    }
    /** نفدت ذاكرة الهاتف فأُغلقت الصفحة: تُفتح من جديد بدل أن يسقط التطبيق. */
    @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) {
      if (v != web) { close(v); return true; }
      root.removeView(web); scripts.remove(web); web.destroy();
      for (WebView p : new ArrayList<>(pops)) close(p);
      web = make();
      root.addView(web, 0, new FrameLayout.LayoutParams(-1, -1));
      web.loadUrl(HOME);
      return true;
    }
  }

  /* ===== النوافذ والملفات والفيديو ===== */

  private class Chrome extends WebChromeClient {
    /** اللوحة تفتح نافذة فارغة مع الضغطة، ثم تضع فيها رابط واتساب بعد أن يصل الرد: تبقى مخفية حتى يُعرف ما فيها. */
    @Override public boolean onCreateWindow(WebView v, boolean dialog, boolean gesture, Message m) {
      WebView p = make();
      p.setVisibility(View.INVISIBLE);
      pops.add(p);
      root.addView(p, new FrameLayout.LayoutParams(-1, -1));
      ((WebView.WebViewTransport) m.obj).setWebView(p);
      m.sendToTarget();
      return true;
    }
    @Override public void onCloseWindow(WebView v) { close(v); }

    @Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams p) {
      if (pending != null) pending.onReceiveValue(null);
      pending = cb;
      boolean image = false, any = false;
      List<String> types = new ArrayList<>();
      for (String a : p.getAcceptTypes()) for (String x : a.split(",")) {
        x = x.trim().toLowerCase(Locale.ROOT);
        if (x.isEmpty()) continue;
        String mt = x.startsWith(".") ? MimeTypeMap.getSingleton().getMimeTypeFromExtension(x.substring(1)) : x;
        // ملف النسخة الاحتياطية JSON يعرّفه كل هاتف بنوع مختلف، فلا يُحجب
        if (mt == null || mt.contains("json")) any = true; else types.add(mt);
        if (mt != null && mt.startsWith("image/")) image = true;
      }
      Intent get = new Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE);
      if (any || types.isEmpty()) get.setType("*/*");
      else if (types.size() == 1) get.setType(types.get(0));
      else get.setType("*/*").putExtra(Intent.EXTRA_MIME_TYPES, types.toArray(new String[0]));
      if (p.getMode() == FileChooserParams.MODE_OPEN_MULTIPLE) get.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
      shot = null;
      Intent cam = null;
      if (image) try {
        File d = new File(getCacheDir(), "out/" + System.nanoTime());
        d.mkdirs();
        shot = new File(d, "photo.jpg");
        Uri u = FileProvider.getUriForFile(MainActivity.this, getPackageName() + ".files", shot);
        cam = new Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, u)
            .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_READ_URI_PERMISSION);
        cam.setClipData(ClipData.newRawUri("", u));
      } catch (Exception e) { shot = null; }
      Intent go;
      if (cam != null && p.isCaptureEnabled()) go = cam;
      else {
        go = Intent.createChooser(get, image ? t("صورة من الهاتف أو الكاميرا", "A picture from the phone or camera") : t("اختيار ملف", "Choose a file"));
        if (cam != null) go.putExtra(Intent.EXTRA_INITIAL_INTENTS, new Intent[] { cam });
      }
      try { startActivityForResult(go, PICK); }
      catch (Exception e) { pending = null; say(t("لا يوجد في الهاتف تطبيق يفتح الملفات", "No app on this phone can open files")); return false; }
      return true;
    }

    @Override public void onShowCustomView(View v, CustomViewCallback cb) {
      if (full != null) { cb.onCustomViewHidden(); return; }
      full = v; fullDone = cb;
      v.setBackgroundColor(Color.BLACK);
      root.addView(v, new FrameLayout.LayoutParams(-1, -1));
      immersive(true);
    }
    @Override public void onHideCustomView() { leaveFull(); }
  }

  private void leaveFull() {
    if (full == null) return;
    root.removeView(full);
    full = null;
    immersive(false);
    fullDone.onCustomViewHidden();
  }

  private void immersive(boolean on) {
    setRequestedOrientation(on ? ActivityInfo.SCREEN_ORIENTATION_FULL_USER : ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED);
    if (Build.VERSION.SDK_INT >= 30) {
      WindowInsetsController c = getWindow().getInsetsController();
      if (c != null) {
        c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
        if (on) c.hide(WindowInsets.Type.systemBars()); else c.show(WindowInsets.Type.systemBars());
      }
    }
    root.requestApplyInsets();
  }

  @Override protected void onActivityResult(int req, int res, Intent data) {
    super.onActivityResult(req, res, data);
    if (req != PICK || pending == null) return;
    List<Uri> l = new ArrayList<>();
    if (res == RESULT_OK) {
      if (data != null && data.getClipData() != null)
        for (int i = 0; i < data.getClipData().getItemCount(); i++) { Uri u = data.getClipData().getItemAt(i).getUri(); if (u != null) l.add(u); }
      if (l.isEmpty() && data != null && data.getData() != null) l.add(data.getData());
      if (shot != null && shot.length() > 0 && l.isEmpty()) l.add(FileProvider.getUriForFile(this, getPackageName() + ".files", shot));
    }
    pending.onReceiveValue(l.isEmpty() ? null : l.toArray(new Uri[0]));
    pending = null;
  }

  /* ===== ما تطلبه الصفحة من الهاتف (shim.js) ===== */

  private void got(WebView v, JSONObject o) throws Exception {
    String id = o.optString("id");
    switch (o.getString("t")) {
      case "look": en = o.optBoolean("en"); v.setTag(Color.parseColor(o.getString("c"))); bars();
        if (v == web && String.valueOf(v.getUrl()).contains("/admin")) getSharedPreferences("look", MODE_PRIVATE).edit().putInt("color", (Integer) v.getTag()).apply();
        break;
      case "auto": getSharedPreferences("look", MODE_PRIVATE).edit().putBoolean("auto", o.getBoolean("on")).apply(); break;
      case "copy": getSystemService(ClipboardManager.class).setPrimaryClip(ClipData.newPlainText("Glow Fitness", o.getString("d"))); break;
      case "print": print(v, o.optString("name", "Glow Fitness")); break;
      case "fail": say(t("تعذّر تنزيل الملف. تأكدي من الإنترنت ثم أعيدي", "The file did not download. Check your internet and try again")); break;
      case "start": {
        In f = new In();
        f.name = o.optString("name", "glow-fitness").replaceAll("[\\\\/:*?\"<>|\\p{Cntrl}]", "-").replaceAll("^\\.+", "");
        if (f.name.isEmpty()) f.name = "glow-fitness";
        f.mime = o.optString("mime").split(";")[0].trim();
        int dot = f.name.lastIndexOf('.');
        String byExt = dot < 0 ? null : MimeTypeMap.getSingleton().getMimeTypeFromExtension(f.name.substring(dot + 1).toLowerCase(Locale.ROOT));
        if (dot < 0) { String x = MimeTypeMap.getSingleton().getExtensionFromMimeType(f.mime); if (x != null) f.name += "." + x; }
        else f.mime = byExt == null ? "application/octet-stream" : byExt;
        if (f.mime.isEmpty()) f.mime = "application/octet-stream";
        File d = new File(getCacheDir(), "out/" + System.nanoTime());
        d.mkdirs();
        f.file = new File(d, f.name);
        f.out = new FileOutputStream(f.file);
        incoming.put(id, f);
        break;
      }
      case "part": { In f = incoming.get(id); if (f != null) f.out.write(Base64.decode(o.getString("d"), Base64.DEFAULT)); break; }
      case "drop": { In f = incoming.remove(id); if (f != null) { f.out.close(); f.file.delete(); } break; }
      case "save": { In f = incoming.remove(id); if (f != null) { f.out.close(); save(f); } break; }
      case "share": {
        In f = incoming.remove(id);
        Intent s = new Intent(Intent.ACTION_SEND).setType("text/plain");
        if (!o.optString("text").isEmpty()) s.putExtra(Intent.EXTRA_TEXT, o.getString("text"));
        if (f != null) {
          f.out.close();
          Uri u = FileProvider.getUriForFile(this, getPackageName() + ".files", f.file);
          s.setType(f.mime).putExtra(Intent.EXTRA_STREAM, u).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
          s.setClipData(ClipData.newRawUri("", u));
        }
        startActivity(Intent.createChooser(s, null));
        break;
      }
    }
  }

  private void save(In f) {
    new Thread(() -> {
      Uri u = null;
      try {
        ContentValues c = new ContentValues();
        c.put(MediaStore.MediaColumns.DISPLAY_NAME, f.name);
        c.put(MediaStore.MediaColumns.MIME_TYPE, f.mime);
        c.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS);
        c.put(MediaStore.MediaColumns.IS_PENDING, 1);
        u = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, c);
        try (InputStream i = new FileInputStream(f.file); OutputStream o = getContentResolver().openOutputStream(u)) {
          byte[] b = new byte[65536];
          for (int n; (n = i.read(b)) > 0; ) o.write(b, 0, n);
        }
        c.clear();
        c.put(MediaStore.MediaColumns.IS_PENDING, 0);
        getContentResolver().update(u, c, null, null);
        runOnUiThread(() -> say(t("حُفظ في مجلد التنزيلات: ", "Saved to Downloads: ") + f.name));
      } catch (Exception e) {
        if (u != null) try { getContentResolver().delete(u, null, null); } catch (Exception ignored) { }
        runOnUiThread(() -> say(t("تعذّر حفظ الملف. تأكدي من وجود مساحة في الهاتف", "The file was not saved. Check the phone's free space")));
      }
      f.file.delete();
    }).start();
  }

  private void print(WebView v, String name) {
    PrintDocumentAdapter a = v.createPrintDocumentAdapter(name);
    getSystemService(PrintManager.class).print(name, new PrintDocumentAdapter() {
      @Override public void onStart() { a.onStart(); }
      @Override public void onLayout(PrintAttributes o, PrintAttributes n, CancellationSignal c, LayoutResultCallback cb, Bundle x) { a.onLayout(o, n, c, cb, x); }
      @Override public void onWrite(PageRange[] p, ParcelFileDescriptor d, CancellationSignal c, WriteResultCallback cb) { a.onWrite(p, d, c, cb); }
      @Override public void onFinish() { a.onFinish(); if (v == web || pops.contains(v)) v.evaluateJavascript("window.__glowPrinted&&__glowPrinted()", null); }
    }, new PrintAttributes.Builder().setMediaSize(PrintAttributes.MediaSize.ISO_A4).build());
  }

  /** الصفحة الظاهرة فوق غيرها. */
  private WebView top() {
    WebView top = web;
    for (WebView p : pops) if (p.getVisibility() == View.VISIBLE) top = p;
    return top;
  }

  /** شريطا الهاتف بلون الصفحة الظاهرة، وبأيقونات تُقرأ فوقه. */
  private void bars() {
    Object tag = web == null ? null : top().getTag();
    int c = offline != null || tag == null ? base() : (Integer) tag;
    boolean light = Color.luminance(c) > .4;
    root.setBackgroundColor(c);
    if (Build.VERSION.SDK_INT < 35) { getWindow().setStatusBarColor(c); getWindow().setNavigationBarColor(c); }
    if (Build.VERSION.SDK_INT >= 30) {
      int m = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
      WindowInsetsController w = getWindow().getInsetsController();
      if (w != null) w.setSystemBarsAppearance(light ? m : 0, m);
    } else getWindow().getDecorView().setSystemUiVisibility(light ? View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR : 0);
  }

  /* ===== انقطاع الإنترنت ===== */

  private void showOffline(WebView v, String url) {
    failed = v; failedUrl = url;
    if (offline != null) return;
    float d = getResources().getDisplayMetrics().density;
    LinearLayout l = new LinearLayout(this);
    l.setOrientation(LinearLayout.VERTICAL);
    l.setGravity(Gravity.CENTER);
    int bg = base();
    boolean light = Color.luminance(bg) > .4;
    l.setBackgroundColor(bg);
    l.setClickable(true);
    int p = (int) (28 * d);
    l.setPadding(p, p, p, p);
    TextView h = new TextView(this), s = new TextView(this);
    h.setText(t("لا يوجد اتصال بالإنترنت", "No internet connection"));
    h.setTextColor(Color.parseColor(light ? "#4A2F1D" : "#F2B632")); h.setTextSize(22); h.setGravity(Gravity.CENTER); h.setTypeface(null, android.graphics.Typeface.BOLD);
    s.setText(t("تفتح اللوحة وحدها حين يعود الاتصال.", "The panel opens by itself when the connection is back."));
    s.setTextColor(Color.parseColor(light ? "#2A1F16" : "#F6EAD8")); s.setTextSize(16); s.setGravity(Gravity.CENTER); s.setPadding(0, p / 3, 0, p);
    Button b = new Button(this);
    b.setText(t("إعادة المحاولة", "Try again"));
    b.setAllCaps(false); b.setTextSize(17); b.setTextColor(Color.parseColor(light ? "#FFF8E6" : "#1A120B"));
    GradientDrawable g = new GradientDrawable();
    g.setColor(Color.parseColor(light ? "#2F5A46" : "#F2B632")); g.setCornerRadius(12 * d);
    b.setBackground(g);
    b.setOnClickListener(x -> retry());
    l.addView(h); l.addView(s);
    l.addView(b, new LinearLayout.LayoutParams((int) (220 * d), (int) (54 * d)));
    offline = l;
    root.addView(l, new FrameLayout.LayoutParams(-1, -1));
    bars();
  }

  private void retry() {
    if (offline == null || failed == null) return;
    WebView v = failed;
    failed = null;
    v.loadUrl(failedUrl);
    // إن فشل الفتح ثانيةً عاد failed، فبقيت هذه الشاشة. وإن نجح أزالتها onPageFinished
    if (v != web) hideOffline();
  }

  private void hideOffline() {
    if (offline == null) return;
    root.removeView(offline);
    offline = null;
    bars();
  }

  /* ===== الرجوع والإغلاق ===== */

  @Override public void onBackPressed() { back(); }

  /** يغلق المفتوح أولًا: الفيديو، ثم نافذة في الصفحة، ثم الصفحة المفتوحة فوق اللوحة، ثم الصفحة السابقة، ثم يترك التطبيق في الخلفية. */
  private void back() {
    if (full != null) { leaveFull(); return; }
    if (offline != null) { if (failed != null && failed != web) close(failed); else moveTaskToBack(true); return; }
    final WebView v = top();
    v.evaluateJavascript("window.__glowBack?__glowBack():0", r -> {
      if ("1".equals(r)) return;
      if (v.canGoBack()) v.goBack(); else if (v != web) close(v); else moveTaskToBack(true);
    });
  }

  @Override protected void onSaveInstanceState(Bundle o) { super.onSaveInstanceState(o); web.saveState(o); }

  @Override protected void onDestroy() {
    if (net != null) try { getSystemService(ConnectivityManager.class).unregisterNetworkCallback(net); } catch (RuntimeException ignored) { }
    for (WebView p : new ArrayList<>(pops)) close(p);
    root.removeAllViews();
    web.destroy();
    super.onDestroy();
  }

  private static void clean(File d) {
    File[] l = d.listFiles();
    if (l != null) for (File f : l) { if (f.isDirectory()) clean(f); f.delete(); }
  }
}
