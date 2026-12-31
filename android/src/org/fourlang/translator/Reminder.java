package org.fourlang.translator;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;

import org.json.JSONObject;

import java.util.Calendar;

/**
 * 하루 알림. 웹 화면이 미리 세어 준 "날짜별 복습 개수"를 보관해 두었다가,
 * 사용자가 고른 시각에 복습할 것이 있으면 하루 한 번 알림을 띄운다. 인터넷을 쓰지 않는다.
 */
public class Reminder extends BroadcastReceiver {
    private static final String RING = "org.fourlang.translator.RING", CH = "due";

    static void save(Context c, String json) {
        try {
            new JSONObject(json); // 모양이 맞는 것만 받는다
            prefs(c).edit().putString("json", json).apply();
            arm(c);
        } catch (Exception ignored) { }
    }

    static boolean allowed(Context c) {
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        return nm != null && nm.areNotificationsEnabled();
    }

    private static SharedPreferences prefs(Context c) { return c.getSharedPreferences("remind", Context.MODE_PRIVATE); }

    private static JSONObject load(Context c) {
        try { return new JSONObject(prefs(c).getString("json", "{}")); } catch (Exception e) { return new JSONObject(); }
    }

    private static String day(Calendar x) { return x.get(Calendar.YEAR) + "-" + (x.get(Calendar.MONTH) + 1) + "-" + x.get(Calendar.DAY_OF_MONTH); }

    /** 다음 알림 시각을 건다. 시각을 고르지 않았으면 걸어 둔 것을 없앤다. */
    private static void arm(Context c) {
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        if (am == null) return;
        PendingIntent pi = PendingIntent.getBroadcast(c, 1, new Intent(c, Reminder.class).setAction(RING), PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        am.cancel(pi);
        int h = load(c).optInt("h", -1);
        if (h < 0 || h > 23) return;
        Calendar t = Calendar.getInstance();
        boolean rang = day(t).equals(prefs(c).getString("last", ""));
        t.set(Calendar.HOUR_OF_DAY, h); t.set(Calendar.MINUTE, 0); t.set(Calendar.SECOND, 0); t.set(Calendar.MILLISECOND, 0);
        if (rang || t.getTimeInMillis() <= System.currentTimeMillis()) t.add(Calendar.DAY_OF_MONTH, 1);
        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, t.getTimeInMillis(), pi); // 정확한 분이 아니어도 되므로 특별 권한이 필요 없다
    }

    @Override
    public void onReceive(Context c, Intent it) {
        if (it != null && RING.equals(it.getAction())) ring(c);
        arm(c);
    }

    private static void ring(Context c) {
        JSONObject j = load(c), days = j.optJSONObject("days");
        String today = day(Calendar.getInstance());
        int n = days == null ? 0 : days.optInt(today, 0);
        if (n <= 0 || !allowed(c) || today.equals(prefs(c).getString("last", ""))) return;
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        Notification.Builder b;
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(new NotificationChannel(CH, "Multi_Tran", NotificationManager.IMPORTANCE_DEFAULT));
            b = new Notification.Builder(c, CH);
        } else b = new Notification.Builder(c);
        Intent open = new Intent(c, MainActivity.class).putExtra("study", true).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        b.setSmallIcon(R.drawable.ic_fg).setColor(0xFF1F5F8B)
            .setContentTitle(j.optString("title", "Multi_Tran")).setContentText(j.optString("text", "%d").replace("%d", String.valueOf(n)))
            .setAutoCancel(true).setContentIntent(PendingIntent.getActivity(c, 2, open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        nm.notify(7, b.build());
        prefs(c).edit().putString("last", today).apply();
    }
}
