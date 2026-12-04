package com.opencode.touchguard;

import android.accessibilityservice.AccessibilityService;
import android.accessibilityservice.GestureDescription;
import android.content.Context;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.util.Log;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityEvent;

public class TouchAccessibilityService extends AccessibilityService {
    private static final String TAG = "TouchGuard";
    private static volatile TouchAccessibilityService instance;

    private WindowManager windowManager;
    private View overlayView;
    private float tapX = 4f;
    private float tapY = 304f;

    public static TouchAccessibilityService getInstance() {
        return instance;
    }

    @Override
    protected void onServiceConnected() {
        super.onServiceConnected();
        instance = this;
        windowManager = (WindowManager) getSystemService(Context.WINDOW_SERVICE);
        addOverlay();
        Log.d(TAG, "accessibility connected");
    }

    private void addOverlay() {
        if (overlayView != null) {
            return;
        }
        if (windowManager == null) {
            windowManager = (WindowManager) getSystemService(Context.WINDOW_SERVICE);
        }

        overlayView = new View(this);
        overlayView.setBackgroundColor(Color.TRANSPARENT);
        overlayView.setClickable(true);
        overlayView.setOnTouchListener(new View.OnTouchListener() {
            @Override
            public boolean onTouch(View v, MotionEvent event) {
                Log.d(TAG, "overlay touch action=" + event.getAction());
                return true;
            }
        });

        int flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS;

        WindowManager.LayoutParams params = new WindowManager.LayoutParams(
                8,
                8,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                flags,
                PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.TOP | Gravity.START;
        params.x = 0;
        params.y = 300;

        try {
            windowManager.addView(overlayView, params);
            tapX = 4f;
            tapY = 304f;
            Log.d(TAG, "overlay added at 0,300");
        } catch (Throwable t) {
            Log.e(TAG, "overlay add failed", t);
            overlayView = null;
        }
    }

    private void removeOverlay() {
        if (overlayView != null && windowManager != null) {
            try {
                windowManager.removeView(overlayView);
            } catch (Throwable t) {
                Log.w(TAG, "overlay remove failed", t);
            }
        }
        overlayView = null;
    }

    public boolean performSafeTap() {
        if (overlayView == null) {
            Log.d(TAG, "no overlay, skip tap");
            return false;
        }
        Path path = new Path();
        path.moveTo(tapX, tapY);
        GestureDescription.StrokeDescription stroke =
                new GestureDescription.StrokeDescription(path, 0, 2);
        GestureDescription gesture = new GestureDescription.Builder()
                .addStroke(stroke)
                .build();
        boolean ok = dispatchGesture(gesture, null, null);
        Log.d(TAG, "dispatchGesture=" + ok);
        return ok;
    }

    @Override
    public void onAccessibilityEvent(AccessibilityEvent event) {
    }

    @Override
    public void onInterrupt() {
    }

    @Override
    public void onConfigurationChanged(Configuration newConfig) {
        super.onConfigurationChanged(newConfig);
        removeOverlay();
        addOverlay();
    }

    @Override
    public void onDestroy() {
        removeOverlay();
        instance = null;
        Log.d(TAG, "accessibility destroyed");
        super.onDestroy();
    }
}
