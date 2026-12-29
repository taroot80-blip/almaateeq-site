package com.almaateeq.nabda;

import android.Manifest;
import android.content.Context;
import android.content.SharedPreferences;
import android.content.pm.PackageInfo;
import android.os.Build;

import androidx.core.app.ActivityCompat;
import androidx.core.app.NotificationManagerCompat;

import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.google.android.play.core.review.ReviewInfo;
import com.google.android.play.core.review.ReviewManager;
import com.google.android.play.core.review.ReviewManagerFactory;

/**
 * جسر «النبضة» بين الصفحة والهاتف: حفظ المشاريع مشفّرة، وتشغيل النبض اليومي وإيقافه،
 * ومعلومات النسخة، وطلب الإشعارات والتقييم.
 */
@CapacitorPlugin(name = "Nabda")
public class NabdaPlugin extends Plugin {
    private Context ctx() { return getContext().getApplicationContext(); }

    @PluginMethod
    public void info(PluginCall call) {
        JSObject out = new JSObject();
        SharedPreferences sp = Store.prefs(ctx());
        long first = 0L;
        String version = "";
        try {
            PackageInfo pi = ctx().getPackageManager().getPackageInfo(ctx().getPackageName(), 0);
            first = pi.firstInstallTime;
            version = pi.versionName == null ? "" : pi.versionName;
        } catch (Exception ignored) { }
        out.put("firstInstall", first);
        out.put("version", version);
        out.put("owner", sp.getBoolean("owner", false));
        out.put("notif", NotificationManagerCompat.from(ctx()).areNotificationsEnabled());
        out.put("lastRun", sp.getString("lastRun", null));
        call.resolve(out);
    }

    @PluginMethod
    public void load(PluginCall call) {
        JSObject out = new JSObject();
        out.put("projects", Store.readProjects(ctx()));
        call.resolve(out);
    }

    @PluginMethod
    public void save(PluginCall call) {
        String json = call.getString("projects");
        if (json == null || json.length() > 200000) { call.reject("bad_projects"); return; }
        try { Store.writeProjects(ctx(), json); call.resolve(); }
        catch (Exception e) { call.reject("save_failed"); }
    }

    /** until: آخر وقت (بالميلي ثانية) يُسمح فيه بالنبض اليومي. صفر = أوقفه. */
    @PluginMethod
    public void setActive(PluginCall call) {
        long until = 0L;
        try { until = Long.parseLong(call.getString("until", "0")); } catch (Exception ignored) { }
        Store.prefs(ctx()).edit().putLong("until", until).apply();
        try {
            if (until > System.currentTimeMillis()) PulseWorker.schedule(ctx()); else PulseWorker.cancel(ctx());
        } catch (Exception ignored) { }
        call.resolve();
    }

    @PluginMethod
    public void setOwner(PluginCall call) {
        Store.prefs(ctx()).edit().putBoolean("owner", Boolean.TRUE.equals(call.getBoolean("on", false))).apply();
        call.resolve();
    }

    @PluginMethod
    public void askNotify(PluginCall call) {
        try {
            if (Build.VERSION.SDK_INT >= 33 && getActivity() != null)
                ActivityCompat.requestPermissions(getActivity(), new String[]{Manifest.permission.POST_NOTIFICATIONS}, 7302);
        } catch (Exception ignored) { }
        call.resolve();
    }

    @PluginMethod
    public void review(PluginCall call) {
        try {
            ReviewManager rm = ReviewManagerFactory.create(ctx());
            rm.requestReviewFlow().addOnCompleteListener(t -> {
                if (!t.isSuccessful() || getActivity() == null) { call.resolve(); return; }
                ReviewInfo info = t.getResult();
                rm.launchReviewFlow(getActivity(), info).addOnCompleteListener(x -> call.resolve());
            });
        } catch (Exception e) { call.resolve(); }
    }
}
