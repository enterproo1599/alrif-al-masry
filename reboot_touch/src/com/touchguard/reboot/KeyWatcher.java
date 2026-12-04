package com.touchguard.reboot;

import android.accessibilityservice.AccessibilityService;
import android.view.KeyEvent;

public class KeyWatcher extends AccessibilityService {
    public interface Listener {
        void onVolUpTriple();
        void onVolDownTriple();
    }
    public static Listener listener;

    private static long upFirst = 0, downFirst = 0;
    private static int upN = 0, downN = 0;
    private static final long WINDOW_MS = 1500;

    @Override
    public void onServiceConnected() {
        listener = new Listener() {
            public void onVolUpTriple() {
                TouchWatchdog.triggerReboot();
            }
            public void onVolDownTriple() {
                TouchWatchdog.cancelReboot();
            }
        };
    }

    @Override
    public void onDestroy() {
        listener = null;
        super.onDestroy();
    }

    @Override
    public void onInterrupt() {
    }

    @Override
    public void onAccessibilityEvent(android.view.accessibility.AccessibilityEvent event) {
    }

    @Override
    protected boolean onKeyEvent(KeyEvent event) {
        if (event.getAction() == KeyEvent.ACTION_DOWN && listener != null) {
            int code = event.getKeyCode();
            long now = System.currentTimeMillis();
            if (code == KeyEvent.KEYCODE_VOLUME_UP) {
                if (now - upFirst > WINDOW_MS) { upFirst = now; upN = 1; }
                else { upN++; }
                if (upN >= 3) { upN = 0; upFirst = 0; listener.onVolUpTriple(); return true; }
            } else if (code == KeyEvent.KEYCODE_VOLUME_DOWN) {
                if (now - downFirst > WINDOW_MS) { downFirst = now; downN = 1; }
                else { downN++; }
                if (downN >= 3) { downN = 0; downFirst = 0; listener.onVolDownTriple(); return true; }
            }
        }
        return super.onKeyEvent(event);
    }
}
