package app.ruqiclass.carp;

import android.content.*;
import android.content.pm.PackageManager;
import android.os.*;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.function.Consumer;
import rikka.shizuku.Shizuku;

/** Official Shizuku client. Bind/permission actions run on main; waits never do. */
public final class IslandShizukuClient {
    public static final String MANAGER="moe.shizuku.privileged.api";
    private static final Handler MAIN=new Handler(Looper.getMainLooper());
    private static final AtomicBoolean PERMISSION_BUSY=new AtomicBoolean();
    public static boolean running(){try{return Shizuku.pingBinder();}catch(Throwable e){return false;}}
    public static boolean authorized(){try{return running()&&Shizuku.getVersion()>=13&&Shizuku.checkSelfPermission()==PackageManager.PERMISSION_GRANTED;}catch(Throwable e){return false;}}
    public static boolean installed(Context context){try{context.getPackageManager().getPackageInfo(MANAGER,0);return true;}catch(PackageManager.NameNotFoundException e){return false;}}
    public static void requestPermission(Consumer<Boolean> result) {
        if(!running()){result.accept(false);return;}
        if(authorized()){result.accept(true);return;}
        if(!PERMISSION_BUSY.compareAndSet(false,true)){result.accept(false);return;}
        final AtomicBoolean done=new AtomicBoolean();
        final Shizuku.OnRequestPermissionResultListener[] listener=new Shizuku.OnRequestPermissionResultListener[1];
        final Runnable[] timeout=new Runnable[1];
        Consumer<Boolean> complete=value->{if(done.compareAndSet(false,true)){
            PERMISSION_BUSY.set(false);
            Shizuku.removeRequestPermissionResultListener(listener[0]);
            if(timeout[0]!=null)MAIN.removeCallbacks(timeout[0]);result.accept(value);
        }};
        listener[0]=(code,grant)->{if(code==7412)complete.accept(grant==PackageManager.PERMISSION_GRANTED);};
        timeout[0]=()->complete.accept(false);
        try {
            if(Shizuku.getVersion()<13){PERMISSION_BUSY.set(false);result.accept(false);return;}
            Shizuku.addRequestPermissionResultListener(listener[0]);
            MAIN.postDelayed(timeout[0],30_000);Shizuku.requestPermission(7412);
        }catch(RuntimeException e){complete.accept(false);}
    }
    static Session connect(Context context) throws Exception {
        if(Looper.myLooper()==Looper.getMainLooper())throw new IllegalStateException("请稍后重试检测");
        if(!authorized())throw new IllegalStateException("请先启动Shizuku并授权课汐");
        Session session=new Session(context);
        MAIN.post(session::bind);
        if(!session.ready.await(7000,TimeUnit.MILLISECONDS)||session.guard==null){session.close(true);throw new IllegalStateException("恢复服务连接未完成，请确认Shizuku运行后重试");}
        return session;
    }
    /**
     * Shizuku keeps a daemon UserService alive across app updates and reuses it
     * while the version is unchanged. A constant version made an updated or
     * reinstalled APK bind to the stale guard process (old code path), so the
     * probe failed and the island switch stayed disabled. Derive the version
     * from this install so every update/reinstall restarts the guard.
     */
    static int serviceVersion(Context context){
        try{
            android.content.pm.PackageInfo info=context.getPackageManager().getPackageInfo(context.getPackageName(),0);
            long code=Build.VERSION.SDK_INT>=28?info.getLongVersionCode():info.versionCode;
            return (int)((code*100_000L+(info.lastUpdateTime/1000L)%100_000L)&0x7fffffff);
        }catch(Exception e){return 98;}
    }
    static final class Session implements ServiceConnection {
        final CountDownLatch ready=new CountDownLatch(1);
        final AtomicBoolean closed=new AtomicBoolean();
        final Binder owner=new Binder();
        final Shizuku.UserServiceArgs args;
        volatile IIslandGuard guard;
        Session(Context context){args=new Shizuku.UserServiceArgs(new ComponentName(context,IslandGuardService.class))
            .daemon(true).processNameSuffix("island_guard").debuggable(false).version(serviceVersion(context)).tag("kexi-island-guard-v2");}
        void bind(){if(closed.get())return;try{Shizuku.bindUserService(args,this);}catch(RuntimeException e){ready.countDown();}}
        @Override public void onServiceConnected(ComponentName name,IBinder binder){
            if(closed.get()){try{Shizuku.unbindUserService(args,this,false);}catch(RuntimeException ignored){}return;}
            guard=IIslandGuard.Stub.asInterface(binder);ready.countDown();
        }
        @Override public void onServiceDisconnected(ComponentName name){guard=null;ready.countDown();}
        void close(boolean recovered){if(!closed.compareAndSet(false,true))return;
            // UserService exits after a finite idle grace period. Avoid destroy/rebind races.
            MAIN.post(()->{try{Shizuku.unbindUserService(args,this,false);}catch(RuntimeException ignored){}});
        }
    }
}
