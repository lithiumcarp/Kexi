package app.ruqiclass.carp;

/**
 * A bounded, compare-and-restore lease on one fixed uid in OEM chain 9.
 * R12b: HyperOS ships chain 9 disabled on many builds, where a per-uid rule
 * has no effect (AOSP: "no effect if the chain is disabled"). The open-source
 * bypasses (IslandRecorder, InstallerX-Revived, Capsulyric, HyperBridge) all
 * enable it first. We do too, but put it back exactly as found: a chain that
 * was off is switched off again after the rule is restored.
 */
final class IslandRuleLease {
    interface Backend {
        boolean chainEnabled() throws Exception;
        void setChainEnabled(boolean value) throws Exception;
        int read() throws Exception;
        void write(int rule) throws Exception;
    }
    interface Scheduler {
        /** Arms independent rollback first; returns a cancellation action. */
        Runnable arm(Runnable rollback,long millis) throws Exception;
    }
    /** prepare() result: xmsf is already denied, so just notify. */
    static final int PASSTHROUGH=-100;
    private final Backend backend;
    private final Scheduler scheduler;
    private boolean prepared, active, chainWasEnabled, chainTouched;
    private int original;
    private Runnable cancel;
    IslandRuleLease(Backend backend,Scheduler scheduler) {this.backend=backend;this.scheduler=scheduler;}
    synchronized int prepare() throws Exception {
        if(prepared||active)throw new IllegalStateException("已有兼容任务，请稍后重试");
        chainWasEnabled=backend.chainEnabled();
        int rule=backend.read();
        if(chainWasEnabled&&rule==2)return PASSTHROUGH;
        if(rule!=0&&rule!=1&&!(rule==2&&!chainWasEnabled))throw new IllegalStateException("本机联网规则无法确认，保留普通课程通知");
        // A stale DENY inside a disabled chain is inert; it stays as found.
        original=rule;prepared=true;chainTouched=false;return rule;
    }
    synchronized void begin() throws Exception {
        if(!prepared||active)throw new IllegalStateException("兼容任务尚未准备好");
        if(backend.chainEnabled()!=chainWasEnabled||backend.read()!=original) {
            prepared=false;throw new IllegalStateException("联网规则已变化，本次操作已取消");
        }
        cancel=scheduler.arm(this::finish,1000);
        active=true;
        try {
            if(!chainWasEnabled) {
                chainTouched=true;backend.setChainEnabled(true);
                if(!backend.chainEnabled())throw new IllegalStateException("系统未启用小米规则链");
            }
            if(original!=2)backend.write(2);
            if(backend.read()!=2)throw new IllegalStateException("系统未确认临时规则");
        } catch(Exception failure) {finish();throw failure;}
    }
    synchronized boolean finish() {
        if(!active) {prepared=false;return true;}
        try {
            int current=backend.read();
            if(current!=original) {
                if(current!=2)return false;
                backend.write(original);
            }
            if(backend.read()!=original)return false;
            if(chainTouched) {
                if(backend.chainEnabled())backend.setChainEnabled(false);
                if(backend.chainEnabled())return false;
            }
            active=false;prepared=false;chainTouched=false;
            if(cancel!=null){cancel.run();cancel=null;}
            return true;
        } catch(Exception failure) {return false;}
    }
    synchronized boolean pending(){return active;}
}
