package com.opencode.touchguard;

import android.app.KeyguardManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.PowerManager;
import android.util.Log;

public class TouchService extends Service {
    public static final String ACTION_STOP = "com.opencode.touchguard.STOP";
    public static final String ACTION_TAP_NOW = "com.opencode.touchguard.TAP_NOW";

    private static final String TAG = "TouchGuard";
    private static final String CHANNEL_ID = "touch_guard";
    private static final long INTERVAL_MS = 3 * 60 * 1000L;

    public static volatile boolean isRunning = false;

    private Handler handler;

    private final Runnable tick = new Runnable() {
        @Override
        public void run() {
            if (!isRunning) {
                return;
            }
            try {
                doTapNow();
            } catch (Throwable t) {
                Log.e(TAG, "tap error", t);
            }
            if (handler != null) {
                handler.postDelayed(this, INTERVAL_MS);
            }
        }
    };

    @Override
    public void onCreate() {
        super.onCreate();
        createChannel();
        try {
            startForeground(1, buildNotification());
        } catch (Throwable t) {
            Log.e(TAG, "startForeground failed", t);
            stopSelf();
            return;
        }
        isRunning = true;
        handler = new Handler(Looper.getMainLooper());
        // Give the accessibility service a moment to bind before the first tap.
        handler.postDelayed(tick, 5000L);
        Log.d(TAG, "service started");
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null) {
            String action = intent.getAction();
            if (ACTION_STOP.equals(action)) {
                stopSelf();
                return START_NOT_STICKY;
            }
            if (ACTION_TAP_NOW.equals(action)) {
                doTapNow();
            }
        }
        return START_STICKY;
    }

    private void doTapNow() {
        PowerManager pm = (PowerManager) getSystemService(Context.POWER_SERVICE);
        KeyguardManager km = (KeyguardManager) getSystemService(Context.KEYGUARD_SERVICE);

        boolean interactive = pm != null && pm.isInteractive();
        boolean locked = km != null && km.isKeyguardLocked();
        TouchAccessibilityService service = TouchAccessibilityService.getInstance();

        if (!interactive) {
            Log.d(TAG, "skip: screen off");
            return;
        }
        if (locked) {
            Log.d(TAG, "skip: keyguard");
            return;
        }
        if (service == null) {
            Log.d(TAG, "skip: accessibility not connected");
            return;
        }

        boolean ok = service.performSafeTap();
        Log.d(TAG, "tap sent=" + ok);
    }

    private void createChannel() {
        NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null) {
            return;
        }
        NotificationChannel channel = new NotificationChannel(
                CHANNEL_ID,
                "Touch Guard",
                NotificationManager.IMPORTANCE_LOW);
        channel.setDescription("لمسة وهمية كل 3 دقائق عندما تكون الشاشة مفتوحة");
        channel.setShowBadge(false);
        nm.createNotificationChannel(channel);
    }

    private Notification buildNotification() {
        Intent open = new Intent(this, MainActivity.class);
        PendingIntent content = PendingIntent.getActivity(
                this,
                0,
                open,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);

        Intent stop = new Intent(this, TouchService.class).setAction(ACTION_STOP);
        PendingIntent stopPending = PendingIntent.getService(
                this,
                1,
                stop,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);

        Notification.Builder builder = new Notification.Builder(this, CHANNEL_ID)
                .setContentTitle("Touch Guard شغال")
                .setContentText("لمسة آمنة كل 3 دقائق — الشاشة مفتوحة")
                .setSmallIcon(R.drawable.ic_notification)
                .setContentIntent(content)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setShowWhen(false);
        builder.addAction(android.R.drawable.ic_media_pause, "إيقاف", stopPending);
        return builder.build();
    }

    @Override
    public void onDestroy() {
        isRunning = false;
        if (handler != null) {
            handler.removeCallbacksAndMessages(null);
            handler = null;
        }
        stopForeground(true);
        Log.d(TAG, "service stopped");
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }
}
