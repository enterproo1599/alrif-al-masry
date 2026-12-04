package com.touchguard.reboot;

import android.content.Context;
import android.graphics.PixelFormat;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.TextView;

public class TouchOverlay {
    private WindowManager wm;
    private View view;
    private int touches = 0;

    public boolean show(Context ctx) {
        if (!android.provider.Settings.canDrawOverlays(ctx)) {
            return false;
        }
        wm = (WindowManager) ctx.getSystemService(Context.WINDOW_SERVICE);
        FrameLayout fl = new FrameLayout(ctx);
        fl.setBackgroundColor(0x3a07101f);
        TextView tv = new TextView(ctx);
        tv.setText("كشف التاتش - لمّس الشاشة للتحقق");
        tv.setTextColor(0xFFFFFFFF);
        tv.setTextSize(20);
        tv.setGravity(Gravity.CENTER);
        fl.addView(tv, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        fl.setOnTouchListener(new View.OnTouchListener() {
            public boolean onTouch(View v, MotionEvent e) {
                touches++;
                return true;
            }
        });
        int type;
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            type = WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY;
        } else {
            type = WindowManager.LayoutParams.TYPE_PHONE;
        }
        WindowManager.LayoutParams lp = new WindowManager.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
                type,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT);
        lp.gravity = Gravity.FILL;
        lp.setTitle("TouchGuard overlay");
        wm.addView(fl, lp);
        view = fl;
        return true;
    }

    public void hide() {
        if (view != null && wm != null) {
            try {
                wm.removeView(view);
            } catch (Exception ignored) {
            }
            view = null;
        }
        wm = null;
    }

    public int getTouches() { return touches; }
    public void resetTouches() { touches = 0; }
    public boolean isShowing() { return view != null; }
}
