package app.ruqiclass.carp;
import android.content.*;
import android.content.pm.ApplicationInfo;
import android.net.ConnectivityManager;
import org.lsposed.hiddenapibypass.HiddenApiBypass;

/** Upgrade-only recovery for 2.8.0's Apache-licensed legacy adapter. Never blocks. */
final class LegacyIslandRecovery {
    static boolean restore(Context context){
        SharedPreferences old=context.getSharedPreferences("xiaomi_local_island_v1",Context.MODE_PRIVATE);
        if(old.getBoolean("enabled",false))old.edit().putBoolean("enabled",false).commit();
        if(!old.contains("pendingUid"))return true;
        try {
            int saved=old.getInt("pendingUid",-1);
            ApplicationInfo info=context.getPackageManager().getApplicationInfo("com.xiaomi.xmsf",0);
            String[] names=context.getPackageManager().getPackagesForUid(saved);
            if(saved!=info.uid||saved%100000<10000||names==null||names.length!=1||!"com.xiaomi.xmsf".equals(names[0]))return false;
            HiddenApiBypass.invoke(ConnectivityManager.class,context.getSystemService(ConnectivityManager.class),"updateAurogonUidRule",saved,false);
            return old.edit().remove("pendingUid").commit();
        }catch(Exception|LinkageError e){return false;}
    }
}
