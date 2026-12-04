package com.touchguard.reboot;

import android.content.Context;
import android.view.KeyEvent;

public class TouchWatchdog {
    public static final int IDLE = 0;
    public static final int GRACE = 1;
    public static final int TESTING = 2;
    public static final int LOOP = 3;
    public static final int REBOOTING = 4;
    public static final int OK = 5;

    public static volatile int state = IDLE;
    public static volatile boolean cancelled = false;
    public static volatile String status = "متوقف";
    public static volatile String lastDetail = "";

    private static RebootService svc;
    private static Context appCtx;
    private static final TouchOverlay overlay = new TouchOverlay();

    // عدّاد ضغطات أزرار الصوت المتتالية
    private static long upFirst = 0, downFirst = 0;
    private static int upN = 0, downN = 0;
    private static final long WINDOW_MS = 1500;

    public static String getStatus() { return status; }
    public static void setService(RebootService s) { svc = s; }
    public static void setApp(Context c) { appCtx = c.getApplicationContext(); }

    /* ---------- أزرار الصوت ---------- */
    public static void onVolumeKey(int code) {
        long now = System.currentTimeMillis();
        if (code == KeyEvent.KEYCODE_VOLUME_UP) {
            if (now - upFirst > WINDOW_MS) { upFirst = now; upN = 1; } else { upN++; }
            if (upN >= 3) { upN = 0; upFirst = 0; triggerReboot(); }
        } else if (code == KeyEvent.KEYCODE_VOLUME_DOWN) {
            if (now - downFirst > WINDOW_MS) { downFirst = now; downN = 1; } else { downN++; }
            if (downN >= 3) { downN = 0; downFirst = 0; cancelReboot(); }
        }
    }

    /* ---------- بدء من تشغيل الجهاز ---------- */
    public static void bootStart() {
        new Thread() {
            public void run() {
                setState(GRACE);
                status = "تم تشغيل الجهاز - مهلة 10 ثوانٍ لإلغاء الفحص";
                lastDetail = "اضغط إلغاء أو خفض الصوت 3 مرات";
                notifyUi();
                sleepSec(10);
                if (cancelled) { setState(IDLE); status = "تم الإلغاء"; notifyUi(); return; }
                runLoop();
            }
        }.start();
    }

    /* ---------- حلقة المراقبة ---------- */
    public static void runLoop() {
        new Thread() {
            public void run() {
                int fails = 0;
                while (!cancelled) {
                    setState(TESTING);
                    status = "فحص التاتش...";
                    notifyUi();
                    boolean ok = runTouchTest(3000);
                    if (ok) {
                        setState(OK);
                        status = "التاتش شغال طبيعي - تم إيقاف المراقبة";
                        lastDetail = "يمكنك إعادة التشغيل يدوياً من الشاشة";
                        overlay.hide();
                        notifyUi();
                        return;
                    }
                    fails++;
                    status = "التاتش متعطل (محاولة " + fails + ") - إعادة الفحص بعد 10 ثوانٍ";
                    lastDetail = "خفض الصوت 3 مرات للإلغاء";
                    notifyUi();
                    sleepSec(10);
                    if (fails >= 3) { attemptReboot(appCtx); return; }
                }
                setState(IDLE);
                status = "تم الإلغاء";
                notifyUi();
            }
        }.start();
    }

    /* ---------- اختبار يدوي من الشاشة ---------- */
    public static void manualTest(Context ctx) {
        setApp(ctx);
        new Thread() {
            public void run() {
                setState(TESTING);
                status = "فحص التاتش الآن...";
                notifyUi();
                boolean ok = runTouchTest(3000);
                overlay.hide();
                if (ok) {
                    setState(OK);
                    status = "التاتش شغال طبيعي";
                } else {
                    setState(IDLE);
                    status = "التاتش متعطل - ابدأ المراقبة لتشغيل الحلقة";
                }
                notifyUi();
            }
        }.start();
    }

    /* ---------- فحص التاتش عبر نافذة overlay ---------- */
    private static boolean runTouchTest(int millis) {
        overlay.resetTouches();
        if (!overlay.show(appCtx)) {
            status = "يجب منح صلاحية العرض فوق التطبيقات أولاً";
            notifyUi();
            return false;
        }
        sleepMs(millis);
        overlay.hide();
        return overlay.getTouches() > 0;
    }

    /* ---------- إعادة التشغيل ---------- */
    public static void triggerReboot() {
        if (state == REBOOTING) return;
        attemptReboot(appCtx);
    }

    public static void attemptReboot(Context ctx) {
        setApp(ctx);
        new Thread() {
            public void run() {
                setState(REBOOTING);
                status = "إعادة التشغيل خلال 10 ثوانٍ...";
                lastDetail = "خفض الصوت 3 مرات أو زر الإلغاء لإيقاف";
                notifyUi();
                sleepSec(10);
                if (cancelled) { setState(IDLE); status = "تم الإلغاء"; notifyUi(); return; }
                doReboot();
            }
        }.start();
    }

    private static void doReboot() {
        status = "جارٍ إرسال أمر إعادة التشغيل...";
        notifyUi();
        try {
            Process p = new ProcessBuilder("su", "-c", "reboot").start();
            p.waitFor();
        } catch (Exception e) {
            status = "إعادة التشغيل تحتاج صلاحيات جذر (Root) أو أن التطبيق نظامي.";
            lastDetail = "التطبيق ما زال شغالاً في الخلفية.";
            setState(IDLE);
            notifyUi();
        }
    }

    /* ---------- أدوات ---------- */
    public static void cancelReboot() {
        cancelled = true;
        overlay.hide();
        if (svc != null) svc.refreshNotification();
    }

    public static void stopLoop() {
        cancelled = true;
        overlay.hide();
    }

    private static void setState(int s) { state = s; }

    private static void notifyUi() {
        if (svc != null) svc.refreshNotification();
    }

    private static void sleepSec(int s) { sleepMs(s * 1000); }
    private static void sleepMs(int m) {
        try { Thread.sleep(m); } catch (InterruptedException ignored) {}
    }
}
