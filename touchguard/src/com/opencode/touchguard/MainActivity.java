package com.opencode.touchguard;

import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

public class MainActivity extends Activity {
    private TextView status;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        buildUi();

        if (Build.VERSION.SDK_INT >= 33
                && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, 1001);
        }

        startTouchService();
    }

    @Override
    protected void onResume() {
        super.onResume();
        updateStatus();
    }

    private int dp(int value) {
        return (int) (value * getResources().getDisplayMetrics().density + 0.5f);
    }

    private void buildUi() {
        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Color.WHITE);
        int pad = dp(24);
        root.setPadding(pad, pad, pad, pad);
        scroll.addView(root);

        TextView title = new TextView(this);
        title.setText("Touch Guard");
        title.setTextSize(28);
        title.setTextColor(Color.rgb(21, 101, 192));
        title.setTypeface(null, Typeface.BOLD);
        root.addView(title);

        TextView subtitle = new TextView(this);
        subtitle.setText("لمسة وهمية آمنة كل 3 دقائق عندما تكون الشاشة مفتوحة");
        subtitle.setTextSize(16);
        subtitle.setPadding(0, dp(8), 0, dp(18));
        root.addView(subtitle);

        status = new TextView(this);
        status.setTextSize(16);
        status.setPadding(0, 0, 0, dp(12));
        root.addView(status);

        addButton(root, "تشغيل اللمسات", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                startTouchService();
                Toast.makeText(MainActivity.this, "تم تشغيل الخدمة", Toast.LENGTH_SHORT).show();
                updateStatus();
            }
        });

        addButton(root, "لمسة الآن (اختبار)", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                try {
                    startService(new Intent(MainActivity.this, TouchService.class)
                            .setAction(TouchService.ACTION_TAP_NOW));
                    Toast.makeText(MainActivity.this, "تم إرسال لمسة اختبار", Toast.LENGTH_SHORT).show();
                } catch (Throwable t) {
                    Toast.makeText(MainActivity.this, "تعذر إرسال اللمسة", Toast.LENGTH_SHORT).show();
                }
            }
        });

        addButton(root, "إيقاف", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                stopService(new Intent(MainActivity.this, TouchService.class));
                Toast.makeText(MainActivity.this, "تم إيقاف الخدمة", Toast.LENGTH_SHORT).show();
                updateStatus();
            }
        });

        addButton(root, "فتح إعدادات Accessibility", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                try {
                    startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS));
                } catch (Throwable t) {
                    Toast.makeText(MainActivity.this, "تعذر فتح الإعدادات", Toast.LENGTH_SHORT).show();
                }
            }
        });

        addButton(root, "إيقاف تحسين البطارية", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                try {
                    Intent i = new Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS);
                    i.setData(Uri.parse("package:" + getPackageName()));
                    startActivity(i);
                } catch (Throwable t) {
                    try {
                        startActivity(new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS));
                    } catch (Throwable ignored) {
                        Toast.makeText(MainActivity.this, "تعذر فتح الإعدادات", Toast.LENGTH_SHORT).show();
                    }
                }
            }
        });

        addButton(root, "حذف التطبيق", new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                try {
                    startActivity(new Intent(Intent.ACTION_DELETE, Uri.parse("package:" + getPackageName())));
                } catch (Throwable t) {
                    Toast.makeText(MainActivity.this, "استخدم ضغطة طويلة على الأيقونة للحذف", Toast.LENGTH_LONG).show();
                }
            }
        });

        TextView note = new TextView(this);
        note.setText("ملاحظة مهمة: اللمسة دي مش بتصلح عطل التاتش نفسه. الحل اللي بيمنع المشكلة هو إن الشاشة متطفيش. ولو التاتش علّق، استخدم ماوس بلوتوث أو USB كخطة بديلة.");
        note.setTextSize(14);
        note.setTextColor(Color.DKGRAY);
        note.setPadding(0, dp(20), 0, dp(8));
        root.addView(note);

        TextView info = new TextView(this);
        info.setText("الأيقونة باسم «لمسة تلقائية». تقدر تحذف التطبيق من زر الحذف أو بضغطة طويلة على الأيقونة.");
        info.setTextSize(13);
        info.setTextColor(Color.GRAY);
        root.addView(info);

        setContentView(scroll);
        updateStatus();
    }

    private Button addButton(LinearLayout root, String text, View.OnClickListener listener) {
        Button button = new Button(this);
        button.setText(text);
        button.setAllCaps(false);
        button.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.topMargin = dp(8);
        root.addView(button, lp);
        button.setOnClickListener(listener);
        return button;
    }

    private void startTouchService() {
        try {
            Intent i = new Intent(this, TouchService.class);
            if (Build.VERSION.SDK_INT >= 26) {
                startForegroundService(i);
            } else {
                startService(i);
            }
        } catch (Throwable t) {
            Toast.makeText(this, "تعذر تشغيل الخدمة: " + t.getMessage(), Toast.LENGTH_LONG).show();
        }
    }

    private boolean isAccessibilityEnabled() {
        String services = Settings.Secure.getString(
                getContentResolver(),
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES);
        if (services == null) {
            return false;
        }
        String me = getPackageName() + "/" + TouchAccessibilityService.class.getName();
        return services.contains(me);
    }

    private void updateStatus() {
        if (status == null) {
            return;
        }
        boolean accessibility = isAccessibilityEnabled();
        String text = "الخدمة: " + (TouchService.isRunning ? "شغالة" : "متوقفة")
                + "\nخدمة Accessibility: " + (accessibility ? "مفعّلة" : "غير مفعّلة");
        status.setText(text);
        status.setTextColor(accessibility && TouchService.isRunning
                ? Color.rgb(46, 125, 50)
                : Color.rgb(198, 40, 40));
    }
}
