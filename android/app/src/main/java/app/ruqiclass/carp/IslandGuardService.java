package app.ruqiclass.carp;

import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageInfo;
import android.os.*;
import java.lang.reflect.Method;
import java.util.Locale;
import java.util.concurrent.*;

/** Shizuku UserService: fixed-target lease, independent of the Flutter/app process. */
public final class IslandGuardService extends IIslandGuard.Stub {
    private static final String APP="app.ruqiclass.carp", TARGET="com.xiaomi.xmsf";
    private static final int CHAIN=9;
    private final int ownerUid, user;
    private final ScheduledExecutorService clock=Executors.newSingleThreadScheduledExecutor(r->{
        Thread t=new Thread(r,"island-rollback");t.setDaemon(true);return t;
    });
    private IslandRuleLease lease;
    private String token="",lastToken="";
    private IBinder client;
    private IBinder.DeathRecipient death;
    private int uid=-1,original=-1;
    private ScheduledFuture<?> idle;
    private ScheduledFuture<?> preparationDeadline;
    private final Object pm, connectivity;
    private final Class<?> pmType, connectivityType;

    public IslandGuardService(Context context) throws Exception {
        if(!APP.equals(context.getPackageName()))throw new SecurityException("Invalid package");
        ownerUid=context.getApplicationInfo().uid;user=ownerUid/100000;
        if(ownerUid%100000<10000)throw new SecurityException("Invalid owner");
        Class<?> manager=Class.forName("android.os.ServiceManager");
        Method get=manager.getDeclaredMethod("getService",String.class);
        IBinder p=(IBinder)get.invoke(null,"package"),c=(IBinder)get.invoke(null,"connectivity");
        pm=Class.forName("android.content.pm.IPackageManager$Stub").getMethod("asInterface",IBinder.class).invoke(null,p);
        connectivity=Class.forName("android.net.IConnectivityManager$Stub").getMethod("asInterface",IBinder.class).invoke(null,c);
        pmType=Class.forName("android.content.pm.IPackageManager");
        connectivityType=Class.forName("android.net.IConnectivityManager");
        idleExit();
    }
    private void authorize() {
        if(Binder.getCallingUid()!=ownerUid)throw new SecurityException("Only this installation may call");
    }
    private Object pkg(String method,String name) throws Exception {
        return pmType.getMethod(method,String.class,long.class,int.class).invoke(pm,name,0L,user);
    }
    private int target() throws Exception {
        String brand=(Build.MANUFACTURER+" "+Build.BRAND).toLowerCase(Locale.ROOT);
        if(Build.VERSION.SDK_INT<35 || !(brand.contains("xiaomi")||brand.contains("redmi")||brand.contains("poco")))
            throw new IllegalStateException("此系统不支持Shizuku超级岛兼容，保留普通课程通知");
        ApplicationInfo app=(ApplicationInfo)pkg("getApplicationInfo",APP);
        ApplicationInfo info=(ApplicationInfo)pkg("getApplicationInfo",TARGET);
        PackageInfo pack=(PackageInfo)pkg("getPackageInfo",TARGET);
        if(app==null||app.uid!=ownerUid||info==null||pack==null||pack.sharedUserId!=null)
            throw new IllegalStateException("小米服务身份无法安全确认");
        String[] names=(String[])pmType.getMethod("getPackagesForUid",int.class).invoke(pm,info.uid);
        if(info.uid/100000!=user||info.uid%100000<10000||info.uid==ownerUid||names==null||names.length!=1||!TARGET.equals(names[0]))
            throw new IllegalStateException("小米服务使用共享身份，无法安全兼容");
        return info.uid;
    }
    private Object call(String method,Class<?>[] types,Object... args) throws Exception {
        return connectivityType.getMethod(method,types).invoke(connectivity,args);
    }
    private boolean chain() throws Exception {
        return (Boolean)call("getFirewallChainEnabled",new Class[]{int.class},CHAIN);
    }
    private int read(int target) throws Exception {
        return (Integer)call("getUidFirewallRule",new Class[]{int.class,int.class},CHAIN,target);
    }
    private void setChain(boolean value) throws Exception {
        // Only the fixed OEM chain 9, only inside a lease that restores it.
        call("setFirewallChainEnabled",new Class[]{int.class,boolean.class},CHAIN,value);
    }
    private void write(int target,int rule) throws Exception {
        if(target!=target())throw new SecurityException("Target identity changed");
        call("setUidFirewallRule",new Class[]{int.class,int.class,int.class},CHAIN,target,rule);
    }
    private Bundle result(boolean ok,String reason) {
        Bundle b=new Bundle();b.putBoolean("ok",ok);b.putString("reason",reason);
        b.putBoolean("pending",lease!=null&&lease.pending());
        return b;
    }
    private String reason(Exception e) {
        return e instanceof IllegalStateException ? e.getMessage() : "系统拒绝兼容接口，保留普通课程通知";
    }
    @Override public synchronized Bundle inspect() {
        authorize();
        if(lease==null)idleExit();
        try {
            int target=target();boolean enabled=chain();int rule=read(target);
            Bundle b=result(rule==0||rule==1||rule==2,
                rule==2&&enabled?"小米服务已被限制联网，发送时直接显示":
                !enabled?"小米规则链未启用，发送时临时启用并在用完后关回":
                rule==0||rule==1?"接口可用":"本机联网规则无法确认");
            b.putInt("uid",target);b.putInt("rule",rule);b.putBoolean("chainEnabled",enabled);
            b.putString("leaseToken",token.isEmpty()?lastToken:token);return b;
        } catch(Exception e){return result(false,reason(e));}
    }
    @Override public synchronized Bundle prepare(String nonce,IBinder owner) {
        authorize();
        if(nonce==null||!nonce.matches("[a-f0-9]{32}")||owner==null||!owner.isBinderAlive())return result(false,"兼容任务无效");
        if(lease!=null&&(!token.isEmpty()||lease.pending()))return result(false,"上一任务尚未恢复，请先点击恢复");
        try {
            uid=target();final int fixed=uid;
            lease=new IslandRuleLease(new IslandRuleLease.Backend(){
                public boolean chainEnabled() throws Exception{return chain();}
                public void setChainEnabled(boolean v) throws Exception{setChain(v);}
                public int read() throws Exception{return IslandGuardService.this.read(fixed);}
                public void write(int rule) throws Exception{IslandGuardService.this.write(fixed,rule);}
            },(rollback,millis)->{
                IslandRuleLease fixedLease=lease;
                ScheduledFuture<?> future=clock.schedule(()->rollbackAndRetry(fixedLease,0),millis,TimeUnit.MILLISECONDS);
                return ()->future.cancel(false);
            });
            original=lease.prepare();
            if(original==IslandRuleLease.PASSTHROUGH){
                lease=null;Bundle b=result(true,"小米服务已被限制联网");b.putBoolean("passthrough",true);
                b.putInt("uid",uid);b.putInt("originalRule",2);return b;
            }
            token=nonce;client=owner;
            if(idle!=null)idle.cancel(false);
            IslandRuleLease fixedLease=lease;
            preparationDeadline=clock.schedule(()->rollbackAndRetry(fixedLease,0),2500,TimeUnit.MILLISECONDS);
            death=()->rollbackAndRetry(fixedLease,0);client.linkToDeath(death,0);
            Bundle b=result(true,"已准备独立恢复任务");b.putInt("uid",uid);b.putInt("originalRule",original);return b;
        } catch(Exception e){clearOwner();if(lease==null||!lease.pending()){lease=null;token="";}return result(false,reason(e));}
    }
    @Override public synchronized Bundle begin(String nonce) {
        authorize();
        if(!token.equals(nonce)||token.isEmpty()||lease==null||client==null||!client.isBinderAlive())return result(false,"兼容任务已失效");
        try {lease.begin();if(preparationDeadline!=null)preparationDeadline.cancel(false);return result(true,"已提交临时规则");}
        catch(Exception e){boolean pending=lease.pending();if(!pending)complete();return result(false,reason(e));}
    }
    @Override public synchronized Bundle finish(String nonce) {
        authorize();
        if(nonce==null||nonce.isEmpty())return result(false,"无可恢复任务");
        if(lease==null&&nonce.equals(lastToken))return result(true,"规则已恢复");
        if(!nonce.equals(token)||lease==null)return result(false,"无法确认旧任务，请重新检查或重启手机");
        boolean restored=lease.finish();if(restored)complete();return result(restored,restored?"已恢复并确认联网规则":"恢复尚未确认，请保留Shizuku运行并重试");
    }
    private synchronized void rollbackAndRetry(IslandRuleLease expected,int retry) {
        if(lease==null||lease!=expected)return;
        if(lease.finish()){complete();return;}
        if(retry<2)clock.schedule(()->rollbackAndRetry(expected,retry+1),500,TimeUnit.MILLISECONDS);
    }
    private void clearOwner(){if(client!=null&&death!=null)client.unlinkToDeath(death,0);client=null;death=null;}
    private void complete(){clearOwner();if(preparationDeadline!=null)preparationDeadline.cancel(false);lastToken=token;token="";lease=null;idleExit();}
    private void idleExit(){
        if(idle!=null)idle.cancel(false);
        idle=clock.schedule(()->{synchronized(this){if(lease==null){clock.shutdown();System.exit(0);}}},60,TimeUnit.SECONDS);
    }
    @Override public synchronized void destroy(){
        if(Binder.getCallingUid()!=ownerUid&&Binder.getCallingUid()!=android.os.Process.myUid())throw new SecurityException("Invalid destroy caller");
        if(lease!=null&&!lease.finish())return;clearOwner();clock.shutdown();System.exit(0);
    }
}
