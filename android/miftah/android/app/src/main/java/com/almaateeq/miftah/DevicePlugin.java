package com.almaateeq.miftah;

import android.accessibilityservice.AccessibilityServiceInfo;
import android.app.AppOpsManager;
import android.app.usage.UsageEvents;
import android.app.usage.UsageStatsManager;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.net.ConnectivityManager;
import android.net.LinkProperties;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.Uri;
import android.os.Build;
import android.os.Process;
import android.provider.Settings;
import android.view.accessibility.AccessibilityManager;

import com.google.android.play.core.review.ReviewInfo;
import com.google.android.play.core.review.ReviewManager;
import com.google.android.play.core.review.ReviewManagerFactory;
import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * صفحة «اشتراكاتي»: ما يسمح به أندرويد فقط، ويبقى كله على الهاتف ولا يُرسل إلى أي خادم.
 * - لا يقرأ اشتراكات التطبيقات الأخرى ولا بيانات البطاقات (أندرويد وGoogle Play لا يسمحان بذلك)،
 *   بل يفتح صفحات Google Play الرسمية للاشتراكات وطرق الدفع.
 * - التطبيقات العاملة في الخلفية: من «الوصول إلى بيانات الاستخدام» الذي يمنحه المستخدم بنفسه.
 * - ما يمنع تطبيقات البنوك ونفاذ وهويتي: VPN نشط، وتطبيقات VPN، وخيارات المطوّر وتصحيح USB،
 *   وخدمات إمكانية الوصول المفعّلة، وDNS الخاص.
 */
@CapacitorPlugin(name = "MiftahDevice")
public class DevicePlugin extends Plugin {

    private Context ctx() { return getContext(); }

    private String label(String pkg) {
        PackageManager pm = ctx().getPackageManager();
        try {
            ApplicationInfo ai = pm.getApplicationInfo(pkg, 0);
            return String.valueOf(pm.getApplicationLabel(ai));
        } catch (Exception e) {
            return pkg;
        }
    }

    /** هل يرى أندرويد هذا التطبيق لنا؟ (ما لا نراه لا نعرضه باسم حزمة مبهم) */
    private boolean visible(String pkg) {
        try { ctx().getPackageManager().getApplicationInfo(pkg, 0); return true; }
        catch (Exception e) { return false; }
    }

    private boolean isSystem(String pkg) {
        try {
            ApplicationInfo ai = ctx().getPackageManager().getApplicationInfo(pkg, 0);
            return (ai.flags & ApplicationInfo.FLAG_SYSTEM) != 0 && (ai.flags & ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) == 0;
        } catch (Exception e) {
            return false;
        }
    }

    private boolean hasUsageAccess() {
        try {
            AppOpsManager ops = (AppOpsManager) ctx().getSystemService(Context.APP_OPS_SERVICE);
            int mode;
            if (Build.VERSION.SDK_INT >= 29) {
                mode = ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), ctx().getPackageName());
            } else {
                mode = ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), ctx().getPackageName());
            }
            return mode == AppOpsManager.MODE_ALLOWED;
        } catch (Exception e) {
            return false;
        }
    }

    /** حالة الهاتف كلها في نداء واحد. */
    @PluginMethod
    public void status(PluginCall call) {
        JSObject r = new JSObject();
        r.put("usageAccess", hasUsageAccess());
        r.put("sdk", Build.VERSION.SDK_INT);

        // VPN نشط الآن؟ وDNS خاص؟ (من واجهات أندرويد العامة)
        boolean vpn = false;
        String dnsHost = null;
        boolean dnsOn = false;
        try {
            ConnectivityManager cm = (ConnectivityManager) ctx().getSystemService(Context.CONNECTIVITY_SERVICE);
            for (Network n : cm.getAllNetworks()) {
                NetworkCapabilities c = cm.getNetworkCapabilities(n);
                if (c != null && c.hasTransport(NetworkCapabilities.TRANSPORT_VPN)) vpn = true;
            }
            Network act = cm.getActiveNetwork();
            if (act != null && Build.VERSION.SDK_INT >= 28) {
                LinkProperties lp = cm.getLinkProperties(act);
                if (lp != null && lp.isPrivateDnsActive()) {
                    dnsOn = true;
                    dnsHost = lp.getPrivateDnsServerName(); // null = الوضع التلقائي، لا خادم محدد
                }
            }
        } catch (Exception ignored) { }
        r.put("vpnActive", vpn);

        // تطبيقات فيها خدمة VPN (منها حاجب الإعلانات ونحوه)
        JSArray vpnApps = new JSArray();
        try {
            List<ResolveInfo> list = ctx().getPackageManager()
                    .queryIntentServices(new Intent("android.net.VpnService"), 0);
            Set<String> seen = new HashSet<>();
            for (ResolveInfo ri : list) {
                if (ri.serviceInfo == null) continue;
                String pkg = ri.serviceInfo.packageName;
                if (!seen.add(pkg) || isSystem(pkg)) continue;
                JSObject o = new JSObject();
                o.put("package", pkg);
                o.put("name", label(pkg));
                vpnApps.put(o);
            }
        } catch (Exception ignored) { }
        r.put("vpnApps", vpnApps);

        // خيارات المطوّر وتصحيح USB
        boolean dev = false, adb = false;
        try {
            dev = Settings.Global.getInt(ctx().getContentResolver(), Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 0) == 1;
            adb = Settings.Global.getInt(ctx().getContentResolver(), Settings.Global.ADB_ENABLED, 0) == 1;
        } catch (Exception ignored) { }
        r.put("developer", dev);
        r.put("usbDebug", adb);

        // DNS الخاص بخادم محدد (بعض حاجبات الإعلانات تعمل به)؛ الوضع التلقائي العادي لا يُعدّ
        r.put("privateDns", dnsOn && dnsHost != null && !dnsHost.isEmpty() ? dnsHost : null);

        // خدمات إمكانية الوصول المفعّلة (بعض تطبيقات البنوك والهوية ترفض العمل معها)
        JSArray acc = new JSArray();
        try {
            AccessibilityManager am = (AccessibilityManager) ctx().getSystemService(Context.ACCESSIBILITY_SERVICE);
            Set<String> seen = new HashSet<>();
            for (AccessibilityServiceInfo si : am.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)) {
                if (si.getResolveInfo() == null || si.getResolveInfo().serviceInfo == null) continue;
                String pkg = si.getResolveInfo().serviceInfo.packageName;
                if (!seen.add(pkg) || isSystem(pkg)) continue;
                JSObject o = new JSObject();
                o.put("package", pkg);
                o.put("name", label(pkg));
                acc.put(o);
            }
        } catch (Exception ignored) { }
        r.put("accessibility", acc);

        call.resolve(r);
    }

    /**
     * التطبيقات التي عملت في الخلفية خلال الساعات الثلاث الأخيرة، من بيانات الاستخدام.
     * «service»: بدأت خدمة أمامية ولم توقفها (تعمل الآن في الغالب).
     * «recent»: خرجت إلى الخلفية مؤخرًا.
     */
    @PluginMethod
    public void background(PluginCall call) {
        if (!hasUsageAccess()) { call.reject("no_usage_access"); return; }
        long now = System.currentTimeMillis(), from = now - 3L * 60 * 60 * 1000;
        Map<String, Long> svcOn = new HashMap<>();
        Map<String, Long> lastBg = new HashMap<>();
        Set<String> fgNow = new HashSet<>();
        try {
            UsageStatsManager usm = (UsageStatsManager) ctx().getSystemService(Context.USAGE_STATS_SERVICE);
            UsageEvents ev = usm.queryEvents(from, now);
            UsageEvents.Event e = new UsageEvents.Event();
            while (ev.hasNextEvent()) {
                ev.getNextEvent(e);
                String p = e.getPackageName();
                int t = e.getEventType();
                if (t == 19) svcOn.put(p, e.getTimeStamp());            // FOREGROUND_SERVICE_START
                else if (t == 20) svcOn.remove(p);                     // FOREGROUND_SERVICE_STOP
                else if (t == UsageEvents.Event.ACTIVITY_RESUMED) fgNow.add(p);
                else if (t == UsageEvents.Event.ACTIVITY_PAUSED || t == 23) { // 23 = ACTIVITY_STOPPED
                    fgNow.remove(p);
                    lastBg.put(p, e.getTimeStamp());
                }
            }
        } catch (Exception ex) {
            call.reject("usage_failed"); return;
        }
        String me = ctx().getPackageName();
        String home = null;
        try {
            ResolveInfo h = ctx().getPackageManager().resolveActivity(
                    new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0);
            if (h != null && h.activityInfo != null) home = h.activityInfo.packageName;
        } catch (Exception ignored) { }

        List<JSObject> out = new ArrayList<>();
        Set<String> done = new HashSet<>();
        for (Map.Entry<String, Long> en : svcOn.entrySet()) {
            String p = en.getKey();
            if (p.equals(me) || p.equals(home) || "android".equals(p) || !visible(p) || isSystem(p)) continue;
            JSObject o = new JSObject();
            o.put("package", p); o.put("name", label(p)); o.put("kind", "service"); o.put("since", en.getValue());
            out.add(o); done.add(p);
        }
        for (Map.Entry<String, Long> en : lastBg.entrySet()) {
            String p = en.getKey();
            if (done.contains(p) || fgNow.contains(p) || p.equals(me) || p.equals(home) || !visible(p) || isSystem(p)) continue;
            JSObject o = new JSObject();
            o.put("package", p); o.put("name", label(p)); o.put("kind", "recent"); o.put("since", en.getValue());
            out.add(o);
        }
        out.sort((a, b) -> {
            int ka = "service".equals(a.optString("kind")) ? 0 : 1, kb = "service".equals(b.optString("kind")) ? 0 : 1;
            if (ka != kb) return ka - kb;
            return Long.compare(b.optLong("since"), a.optLong("since"));
        });
        JSArray arr = new JSArray();
        for (JSObject o : out) arr.put(o);
        JSObject r = new JSObject();
        r.put("apps", arr);
        call.resolve(r);
    }

    private void start(Intent i, PluginCall call) {
        try {
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            ctx().startActivity(i);
            call.resolve();
        } catch (ActivityNotFoundException e) {
            call.reject("not_found");
        } catch (Exception e) {
            call.reject("failed");
        }
    }

    /** يفتح شاشة من إعدادات الهاتف: usage أو vpn أو accessibility أو developer أو app (مع package). */
    @PluginMethod
    public void openSettings(PluginCall call) {
        String what = call.getString("what", "");
        Intent i;
        switch (what) {
            case "usage": i = new Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS); break;
            case "vpn": i = new Intent(Settings.ACTION_VPN_SETTINGS); break;
            case "accessibility": i = new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS); break;
            case "developer": i = new Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS); break;
            case "network": i = new Intent(Settings.ACTION_WIRELESS_SETTINGS); break;
            case "app": {
                String pkg = call.getString("package", "");
                if (!pkg.matches("^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z0-9_]+)+$")) { call.reject("bad_package"); return; }
                i = new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + pkg));
                break;
            }
            default: call.reject("unknown"); return;
        }
        try {
            start(i, call);
        } catch (Exception e) {
            start(new Intent(Settings.ACTION_SETTINGS), call);
        }
    }

    /** يفتح صفحة من Google Play في تطبيق المتجر (الاشتراكات أو طرق الدفع) ولا يقبل غير play.google.com. */
    @PluginMethod
    public void openPlay(PluginCall call) {
        String url = call.getString("url", "");
        if (!url.startsWith("https://play.google.com/store/")) { call.reject("bad_url"); return; }
        Intent i = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
        i.setPackage("com.android.vending");
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        try {
            ctx().startActivity(i);
            call.resolve();
        } catch (Exception e) {
            Intent w = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
            start(w, call);
        }
    }

    /** طلب التقييم الرسمي من Google Play داخل التطبيق (Google يقرر هل يظهر). */
    @PluginMethod
    public void review(PluginCall call) {
        try {
            ReviewManager rm = ReviewManagerFactory.create(ctx());
            rm.requestReviewFlow().addOnCompleteListener(t -> {
                if (!t.isSuccessful() || getActivity() == null) { call.resolve(); return; }
                ReviewInfo info = t.getResult();
                rm.launchReviewFlow(getActivity(), info).addOnCompleteListener(x -> call.resolve());
            });
        } catch (Exception e) {
            call.resolve();
        }
    }
}
