package app.ruqiclass.carp;

import android.content.*;

/** Explicit, non-exported receiver. Finite recovery only; no persistent service. */
public final class IslandRecoveryReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context,Intent intent) {
        if(intent==null || !XiaomiLocalIslandCompat.ACTION.equals(intent.getAction()))return;
        PendingResult result=goAsync();
        Context app=context.getApplicationContext();
        int attempt=Math.max(0,Math.min(2,intent.getIntExtra("attempt",0)));
        new Thread(() -> {
            try {new XiaomiLocalIslandCompat(app).recoverFromAlarm(attempt);}
            finally {result.finish();}
        },"island-recovery").start();
    }
}
