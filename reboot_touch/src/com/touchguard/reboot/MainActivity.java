package com.touchguard.reboot;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

public class MainActivity extends Activity {
    TextView status;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        TouchWatchdog.setApp(getApplicationContext());

        ScrollView sc = new ScrollView(this);
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(24, 24, 24, 24);
        root.setGravity(Gravity.CENTER_HORIZONTAL);

        TextView title = new TextView(this);
        title.setText("حامي التاتش");
        title.setTextSize(26);
        title.setTypeface(null, android.graphics.Typeface.BOLD);
        root.addView(title);

        status = new TextView(this);
        status.setTextSize(16);
        status.setGravity(Gravity.CENTER);
        root.addView(status);

        addBtn(root, "بدء المراقبة", new View.OnClickListener() {
            public void onClick(View v) {
                startService(new Intent(MainActivity.this, RebootService.class));
            }
        });
        addBtn(root, "إيقاف الخدمة", new View.OnClickListener() {
            public void onClick(View v) {
                Intent it = new Intent(MainActivity.this, RebootService.class);
                it.putExtra("cmd", RebootService.CMD_STOP);
                startService(it);
            }
        });
        addBtn(root, "اختبار التاتش الآن", new View.OnClickListener() {
            public void onClick(View v) {
                TouchWatchdog.manualTest(MainActivity.this);
            }
        });
        addBtn(root, "إلغاء إعادة التشغيل", new View.OnClickListener() {
            public void onClick(View v) {
                TouchWatchdog.cancelReboot();
            }
        });
        addBtn(root, "إعادة تشغيل تجريبية", new View.OnClickListener() {
            public void onClick(View v) {
                TouchWatchdog.attemptReboot(MainActivity.this);
            }
        });
        addBtn(root, "طلب تجاهل تحسين البطارية", new View.OnClickListener() {
            public void onClick(View v) {
                Intent it = new Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS);
                it.setData(Uri.parse("package:" + getPackageName()));
                startActivity(it);
            }
        });
        addBtn(root, "إعطاء صلاحية العرض فوق التطبيقات", new View.OnClickListener() {
            public void onClick(View v) {
                Intent it = new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION);
                it.setData(Uri.parse("package:" + getPackageName()));
                startActivity(it);
            }
        });
        addBtn(root, "إعدادات إمكانية الوصول (لأزرار الصوت)", new View.OnClickListener() {
            public void onClick(View v) {
                startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS));
            }
        });

        sc.addView(root);
        setContentView(sc);
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (status != null) status.setText(TouchWatchdog.getStatus());
    }

    private void addBtn(LinearLayout root, String label, View.OnClickListener l) {
        Button b = new Button(this);
        b.setText(label);
        b.setOnClickListener(l);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.topMargin = 10;
        root.addView(b, lp);
    }
}
