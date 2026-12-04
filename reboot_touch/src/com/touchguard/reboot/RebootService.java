package com.touchguard.reboot;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.os.IBinder;

import static com.touchguard.reboot.TouchWatchdog.*;

public class RebootService extends Service {
    public static final int CMD_CANCEL = 1;
    public static final int CMD_STOP = 2;
    public static final int CMD_START = 3;

    public static RebootService instance;
    public static volatile boolean watchdogRunning = false;

    private static final String CHANNEL = "touchguard";
    private static final int NOTIF_ID = 1;

    @Override
    public void onCreate() {
        super.onCreate();
        instance = this;
        TouchWatchdog.setApp(getApplicationContext());
        TouchWatchdog.setService(this);
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null && intent.hasExtra("cmd")) {
            int c = intent.getIntExtra("cmd", 0);
            if (c == CMD_STOP) {
                stopSelf();
                return Service.START_STICKY;
            }
            if (c == CMD_CANCEL) {
                TouchWatchdog.cancelReboot();
                return Service.START_STICKY;
            }
        }

        startForeground(NOTIF_ID, makeNotification("شغال في الخلفية – مراقبة التاتش مفعّلة"));

        if (!watchdogRunning) {
            watchdogRunning = true;
            TouchWatchdog.bootStart();
        }
        return Service.START_STICKY;
    }

    public void refreshNotification() {
        String text;
        switch (TouchWatchdog.state) {
            case GRACE: text = "المهلة: " + TouchWatchdog.status; break;
            case TESTING: text = "فحص التاتش..."; break;
            case LOOP: text = TouchWatchdog.status; break;
            case REBOOTING: text = TouchWatchdog.status; break;
            case OK: text = TouchWatchdog.status; break;
            default: text = "متوقف – " + TouchWatchdog.status; break;
        }
        startForeground(NOTIF_ID, makeNotification(text));
    }

    private Notification makeNotification(String text) {
        NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel ch = new NotificationChannel(CHANNEL, "حامي التاتش", NotificationManager.IMPORTANCE_LOW);
            ch.setDescription("إبقاء التطبيق شغالاً في الخلفية لمراقبة التاتش");
            nm.createNotificationChannel(ch);
        }

        Intent cancelIt = new Intent(this, RebootService.class);
        cancelIt.putExtra("cmd", CMD_CANCEL);
        PendingIntent cancelPi = PendingIntent.getService(this, 101, cancelIt,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);

        Intent stopIt = new Intent(this, RebootService.class);
        stopIt.putExtra("cmd", CMD_STOP);
        PendingIntent stopPi = PendingIntent.getService(this, 102, stopIt,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);

        return new Notification.Builder(this, CHANNEL)
                .setContentTitle("حامي التاتش")
                .setContentText(text)
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setOngoing(true)
                .addAction(android.R.drawable.ic_menu_delete, "إلغاء إعادة التشغيل", cancelPi)
                .addAction(android.R.drawable.ic_media_pause, "إيقاف الخدمة", stopPi)
                .build();
    }

    @Override
    public void onDestroy() {
        super.onDestroy();
        instance = null;
        watchdogRunning = false;
        TouchWatchdog.stopLoop();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }
}
