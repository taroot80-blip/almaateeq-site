package com.almaateeq.nabda;

import android.Manifest;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.os.Build;

import androidx.annotation.NonNull;
import androidx.core.app.NotificationCompat;
import androidx.core.app.NotificationManagerCompat;
import androidx.core.content.ContextCompat;
import androidx.work.Constraints;
import androidx.work.ExistingPeriodicWorkPolicy;
import androidx.work.NetworkType;
import androidx.work.PeriodicWorkRequest;
import androidx.work.WorkManager;
import androidx.work.Worker;
import androidx.work.WorkerParameters;

import org.json.JSONArray;
import org.json.JSONObject;

import java.net.HttpURLConnection;
import java.net.URL;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.TimeUnit;
import java.util.regex.Pattern;

/**
 * النبضة اليومية في الخلفية: طلب قراءة صغير من الهاتف مباشرة إلى كل قاعدة أضافها المستخدم، يُبقيها نشطة.
 * تعمل ما دامت الخطة سارية (prefs: until)، وتتوقف وحدها بعدها. المتوقف يُنبَّه عليه بإشعار.
 */
public class PulseWorker extends Worker {
    static final String WORK = "nabda-daily";
    static final String CHANNEL = "nabda_alerts";
    private static final Pattern REF = Pattern.compile("^[a-z0-9]{20}$");
    private static final Pattern TABLE = Pattern.compile("^[A-Za-z_][A-Za-z0-9_]{0,62}$");

    public PulseWorker(@NonNull Context context, @NonNull WorkerParameters params) {
        super(context, params);
    }

    static void schedule(Context c) {
        PeriodicWorkRequest req = new PeriodicWorkRequest.Builder(PulseWorker.class, 24, TimeUnit.HOURS)
                .setConstraints(new Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .build();
        WorkManager.getInstance(c.getApplicationContext())
                .enqueueUniquePeriodicWork(WORK, ExistingPeriodicWorkPolicy.KEEP, req);
    }

    static void cancel(Context c) {
        WorkManager.getInstance(c.getApplicationContext()).cancelUniqueWork(WORK);
    }

    @NonNull
    @Override
    public Result doWork() {
        Context ctx = getApplicationContext();
        SharedPreferences sp = Store.prefs(ctx);
        if (System.currentTimeMillis() > sp.getLong("until", 0L)) return Result.success();
        try {
            JSONArray arr = new JSONArray(Store.readProjects(ctx));
            Map<String, Boolean> seen = new HashMap<>();
            JSONArray bad = new JSONArray();
            int ok = 0;
            for (int i = 0; i < arr.length(); i++) {
                JSONObject p = arr.optJSONObject(i);
                if (p == null) continue;
                String ref = p.optString("ref", ""), key = p.optString("key", ""), table = p.optString("table", "");
                if (!REF.matcher(ref).matches() || !TABLE.matcher(table).matches() || key.isEmpty() || key.length() > 600) continue;
                Boolean alive = seen.get(ref);
                if (alive == null) { alive = ping(ref, key, table); seen.put(ref, alive); }
                if (alive) ok++;
                else if (!"paused".equals(p.optString("expect", "alive"))) bad.put(p.optString("name", ref));
            }
            JSONObject run = new JSONObject();
            run.put("at", System.currentTimeMillis());
            run.put("ok", ok);
            run.put("bad", bad);
            sp.edit().putString("lastRun", run.toString()).apply();
            if (bad.length() > 0) alert(ctx, bad);
        } catch (Exception ignored) { }
        return Result.success();
    }

    /** يجيب المشروع بأي ردّ دون 500 = يعمل. المتوقف يردّ 540، والمنقطع لا يردّ. محاولتان. */
    private static boolean ping(String ref, String key, String table) {
        for (int attempt = 0; attempt < 2; attempt++) {
            HttpURLConnection con = null;
            try {
                URL u = new URL("https://" + ref + ".supabase.co/rest/v1/" + table + "?select=*&limit=1");
                con = (HttpURLConnection) u.openConnection();
                con.setConnectTimeout(20000);
                con.setReadTimeout(20000);
                con.setUseCaches(false);
                con.setRequestProperty("apikey", key);
                con.setRequestProperty("Authorization", "Bearer " + key);
                con.setRequestProperty("Accept", "application/json");
                int code = con.getResponseCode();
                if (code > 0 && code < 500) return true;
            } catch (Exception ignored) {
            } finally {
                if (con != null) con.disconnect();
            }
            try { Thread.sleep(4000); } catch (InterruptedException e) { return false; }
        }
        return false;
    }

    private static void alert(Context ctx, JSONArray bad) {
        try {
            if (Build.VERSION.SDK_INT >= 33
                    && ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return;
            NotificationManagerCompat nm = NotificationManagerCompat.from(ctx);
            if (!nm.areNotificationsEnabled()) return;
            if (Build.VERSION.SDK_INT >= 26) {
                NotificationManager sys = (NotificationManager) ctx.getSystemService(Context.NOTIFICATION_SERVICE);
                if (sys != null) sys.createNotificationChannel(
                        new NotificationChannel(CHANNEL, ctx.getString(R.string.alerts_channel), NotificationManager.IMPORTANCE_DEFAULT));
            }
            StringBuilder names = new StringBuilder();
            for (int i = 0; i < bad.length(); i++) { if (i > 0) names.append("، "); names.append(bad.optString(i)); }
            Intent open = new Intent(ctx, MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
            PendingIntent pi = PendingIntent.getActivity(ctx, 0, open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
            NotificationCompat.Builder b = new NotificationCompat.Builder(ctx, CHANNEL)
                    .setSmallIcon(android.R.drawable.stat_notify_error)
                    .setContentTitle(ctx.getString(R.string.alert_title))
                    .setContentText(names.toString())
                    .setStyle(new NotificationCompat.BigTextStyle().bigText(names.toString()))
                    .setContentIntent(pi)
                    .setAutoCancel(true)
                    .setPriority(NotificationCompat.PRIORITY_DEFAULT);
            nm.notify(7301, b.build());
        } catch (Exception ignored) { }
    }
}
