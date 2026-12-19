package app.ruqiclass.carp;
import android.app.*;
import android.content.*;
import android.net.Uri;
import android.os.Build;
import java.util.*;

/** Independent PendingIntents survive normal process reclamation. */
final class ReminderAlarmScheduler {
    static final String PREFS="course_reminder_runtime_v2";
    private final Context context;
    private final AlarmManager alarms;
    private final SharedPreferences prefs;
    private final ReminderDiagnostics log;
    boolean exactUsed;
    String error;
    ReminderAlarmScheduler(Context c,ReminderDiagnostics log){context=c;this.log=log;alarms=(AlarmManager)c.getSystemService(Context.ALARM_SERVICE);prefs=c.getSharedPreferences(PREFS,0);}
    private PendingIntent intent(long at,boolean create){
        return PendingIntent.getBroadcast(context,7500,new Intent(context,ReminderReceiver.class)
            .setAction(CourseReminders.ACTION).setData(Uri.parse("ruqiclass://reminder/wake/"+at)).putExtra("planned",at),
            (create?PendingIntent.FLAG_UPDATE_CURRENT:PendingIntent.FLAG_NO_CREATE)|PendingIntent.FLAG_IMMUTABLE);
    }
    private void cancel(long at){PendingIntent p=intent(at,false);if(p!=null){alarms.cancel(p);p.cancel();}}
    private void cancelLegacy(){
        PendingIntent p=PendingIntent.getBroadcast(context,7401,new Intent(context,ReminderReceiver.class).setAction(CourseReminders.ACTION),PendingIntent.FLAG_NO_CREATE|PendingIntent.FLAG_IMMUTABLE);
        if(p!=null){alarms.cancel(p);p.cancel();}
    }
    void clear(){replace(Collections.emptyList(),false);}
    int count(){return prefs.getStringSet("wakes",Collections.emptySet()).size();}
    void replace(List<Long> times,boolean exact){
        exactUsed=exact;error=null;cancelLegacy();
        Set<String> old=new HashSet<>(prefs.getStringSet("wakes",Collections.emptySet())), desired=new HashSet<>();
        for(long at:times)desired.add(Long.toString(at));
        // Persist the union first so a killed/restarted reconciliation can clean
        // up every possibly registered intent, including a partially added batch.
        Set<String> union=new HashSet<>(old);union.addAll(desired);
        if(!prefs.edit().putStringSet("wakes",union).commit())throw new IllegalStateException("Cannot save alarm registry");
        for(String value:old)if(!desired.contains(value)){try{cancel(Long.parseLong(value));}catch(NumberFormatException ignored){}}
        Set<String> installed=new HashSet<>();
        for(long at:times){
            PendingIntent p=intent(at,true);
            try{
                if(exactUsed){
                    try{alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,p);}
                    catch(SecurityException denied){exactUsed=false;alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,p);}
                }else alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,p);
                installed.add(Long.toString(at));
            }catch(RuntimeException failure){try{alarms.cancel(p);p.cancel();}catch(RuntimeException ignored){}error="部分提醒未能登记，请检查系统设置后重新同步";log.add("schedule_failed",at,"系统未接受时间点");}
        }
        if(!old.equals(installed)||prefs.getBoolean("exact",false)!=exactUsed)log.add("scheduled",times.isEmpty()?null:times.get(0),installed.size()+" 个时间点 · "+(exactUsed?"精确":"可能延迟"));
        if(!prefs.edit().putStringSet("wakes",installed).putBoolean("exact",exactUsed).commit())throw new IllegalStateException("Cannot save alarm registry");
    }
}
