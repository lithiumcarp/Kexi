package app.ruqiclass.carp;

import android.content.*;
import android.os.*;
import android.provider.Settings;
import java.util.*;

/** Opt-in Shizuku compatibility. notify() stays in our UID; rollback is independent. */
final class XiaomiLocalIslandCompat {
    static final String ACTION="app.ruqiclass.carp.ISLAND_RECOVER";
    private static final String PREFS="xiaomi_shizuku_island_v2";
    private final Context context;
    private final SharedPreferences prefs;
    XiaomiLocalIslandCompat(Context context){this.context=context.getApplicationContext();prefs=context.getSharedPreferences(PREFS,Context.MODE_PRIVATE);}
    /**
     * R12b: only a definite "no" blocks the switch. Anything we merely fail
     * to read is checked again at send time, where failure falls back to an
     * ordinary course notification (as IslandRecorder / InstallerX do).
     */
    private String hardReason(){
        String brand=(Build.MANUFACTURER+" "+Build.BRAND).toLowerCase(Locale.ROOT);
        if(!(brand.contains("xiaomi")||brand.contains("redmi")||brand.contains("poco")))
            return "超级岛只在小米、红米设备上提供";
        try {
            int protocol=Settings.System.getInt(context.getContentResolver(),"notification_focus_protocol",-1);
            if(protocol>=0&&protocol<3)return "本机系统未提供超级岛（焦点通知协议 "+protocol+"）";
        }catch(Exception ignored){}
        return null;
    }
    private String advisory(){
        try {
            Object island=org.lsposed.hiddenapibypass.HiddenApiBypass.invoke(
                Class.forName("android.os.SystemProperties"),null,"getBoolean","persist.sys.feature.island",false);
            if(!Boolean.TRUE.equals(island))return "未读到系统超级岛特性，将在发送时尝试";
        }catch(Exception|LinkageError e){return "无法确认本机超级岛能力，将在发送时尝试";}
        return null;
    }
    private boolean notificationsAllowed(){
        try{return ((android.app.NotificationManager)context.getSystemService(Context.NOTIFICATION_SERVICE)).areNotificationsEnabled();}
        catch(Exception e){return true;}
    }
    private void record(String message){prefs.edit().putString("last",message).apply();}
    boolean enabled(){return prefs.getBoolean("enabled",false);}
    private boolean pending(){return prefs.contains("token");}
    private void fail(String message){prefs.edit().putBoolean("enabled",false).putString("error",message).commit();}
    private boolean clear(){return prefs.edit().remove("token").remove("uid").remove("rule").commit();}
    private boolean recover(IslandShizukuClient.Session session){
        if(!pending())return true;
        try {
            Bundle state=session.guard.inspect();
            if(!state.getBoolean("pending")&&state.getInt("uid",-1)==prefs.getInt("uid",-2)
                    &&state.getInt("rule",-1)==prefs.getInt("rule",-2))return clear();
            Bundle done=session.guard.finish(prefs.getString("token",""));
            return done.getBoolean("ok")&&clear();
        }catch(Exception e){return false;}
    }
    boolean restoreIfNeeded(){
        if(!LegacyIslandRecovery.restore(context)){fail("旧版联网规则尚未确认恢复，请重新打开课汐或重启手机后检查");return false;}
        if(!pending())return true;
        if(!IslandShizukuClient.authorized()){fail("请启动Shizuku并授权课汐，再点击恢复小米服务联网");return false;}
        IslandShizukuClient.Session session=null;boolean restored=false;
        try{session=IslandShizukuClient.connect(context);restored=recover(session);}
        catch(Exception ignored){}
        finally{if(session!=null)session.close(restored);}
        if(!restored)fail("联网恢复尚未确认；请保留Shizuku运行并重试，必要时重启手机后检查");
        return restored;
    }
    void recoverFromAlarm(int attempt){synchronized(CourseReminders.LOCK){restoreIfNeeded();}}
    Map<String,Object> setEnabled(boolean value){synchronized(CourseReminders.LOCK){
        if(!value){prefs.edit().putBoolean("enabled",false).commit();restoreIfNeeded();}
        else {
            Map<String,Object> state=status();
            if(Boolean.TRUE.equals(state.get("localIslandSupported")))
                prefs.edit().putBoolean("enabled",true).remove("error").commit();
            else fail(String.valueOf(state.get("localIslandDetail")));
        }
        return status();
    }}
    Map<String,Object> status(){synchronized(CourseReminders.LOCK){
        boolean recovered=restoreIfNeeded();
        boolean installed=IslandShizukuClient.installed(context);
        boolean running=IslandShizukuClient.running(),authorized=IslandShizukuClient.authorized();
        boolean notify=notificationsAllowed();
        String reason=hardReason();
        if(reason==null&&!notify)reason="请先允许课汐发送通知";
        if(reason==null&&!installed)reason="请先安装官方Shizuku";
        if(reason==null&&!running)reason="请启动Shizuku，再返回课汐授权";
        if(reason==null&&!authorized)reason="请授权课汐使用Shizuku；已授权时请检查Shizuku是否为13或更高版本";
        if(reason==null&&!recovered)reason="上一次联网恢复尚未确认，请先处理恢复";
        boolean can=reason==null;
        if(can){String hint=advisory();reason=hint==null?"可以开启":"可以开启（"+hint+"）";}
        // A paused Shizuku no longer switches the mode off; sends fall back.
        if(enabled()&&!authorized)reason="已暂停：等待Shizuku运行并授权，期间使用普通课程通知";
        Map<String,Object> result=new HashMap<>();
        result.put("localIslandSupported",can);result.put("localIslandCanEnable",can);
        result.put("localIslandEnabled",enabled());result.put("localIslandRecoveryPending",pending()||!recovered);
        result.put("localIslandDetail",reason);result.put("localIslandError",prefs.getString("error",null));
        result.put("localIslandLastAttempt",prefs.getString("last",null));
        result.put("shizukuInstalled",installed);result.put("shizukuRunning",running);
        result.put("shizukuAuthorized",authorized);result.put("islandBackend","shizuku");
        return result;
    }}
    /** Advanced diagnosis on demand only; never gates the switch. */
    Map<String,Object> diagnose(){synchronized(CourseReminders.LOCK){
        Map<String,Object> result=new HashMap<>();
        IslandShizukuClient.Session session=null;
        try{
            session=IslandShizukuClient.connect(context);Bundle probe=session.guard.inspect();
            result.put("ok",probe.getBoolean("ok"));result.put("reason",probe.getString("reason"));
            result.put("chainEnabled",probe.getBoolean("chainEnabled"));result.put("rule",probe.getInt("rule",-1));
        }catch(Exception e){result.put("ok",false);result.put("reason","Shizuku 服务未响应");}
        finally{if(session!=null)session.close(true);}
        return result;
    }}
    boolean post(Runnable notification){synchronized(CourseReminders.LOCK){
        if(!enabled()||hardReason()!=null||!IslandShizukuClient.authorized())return false;
        if(!restoreIfNeeded())return false;
        IslandShizukuClient.Session session=null;boolean restored=false,posted=false;
        String nonce=UUID.randomUUID().toString().replace("-","");
        try {
            session=IslandShizukuClient.connect(context);
            Bundle prepared=session.guard.prepare(nonce,session.owner);
            if(!prepared.getBoolean("ok"))throw new IllegalStateException(prepared.getString("reason"));
            if(prepared.getBoolean("passthrough")){
                notification.run();record("小米服务已被限制联网，直接显示");
                session.close(true);session=null;return true;
            }
            if(!prefs.edit().putString("token",nonce).putInt("uid",prepared.getInt("uid"))
                    .putInt("rule",prepared.getInt("originalRule")).commit())throw new IllegalStateException("无法保存恢复记录");
            Bundle started=session.guard.begin(nonce);
            if(!started.getBoolean("ok"))throw new IllegalStateException(started.getString("reason"));
            // notify() enqueues asynchronously; 125ms proved tight. Keep the
            // window short but give the system time to accept the focus payload.
            notification.run();posted=true;Thread.sleep(220);
        }catch(InterruptedException e){Thread.currentThread().interrupt();}
        catch(Exception|LinkageError e){record("本次未能上岛，已发普通通知："+(e.getMessage()==null?"系统接口不可用":e.getMessage()));}
        finally {
            if(session!=null){
                boolean interrupted=Thread.interrupted();
                try{restored=session.guard.finish(nonce).getBoolean("ok");if(restored)restored=clear();}
                catch(Exception ignored){}
                finally{session.close(restored);if(interrupted)Thread.currentThread().interrupt();}
            }
        }
        if(session!=null&&!restored&&pending())fail("联网恢复尚未确认，请启动Shizuku并点击恢复；实验模式已停止");
        if(posted&&restored)record("已按超级岛格式发送");
        return posted&&restored;
    }}
}
