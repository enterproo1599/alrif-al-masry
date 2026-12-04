package com.touchguard.reboot;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

public class BootReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        TouchWatchdog.setApp(context.getApplicationContext());
        Intent svc = new Intent(context, RebootService.class);
        context.startService(svc);
    }
}
