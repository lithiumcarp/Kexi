package app.ruqiclass.carp;
import java.util.*;

/** Pure fake firewall. This test never changes an Android/network setting. */
public final class IslandRuleLeaseTest {
    static int checks;
    static void check(boolean yes) { checks++; if(!yes)throw new AssertionError("check "+checks); }
    static final class Fake implements IslandRuleLease.Backend, IslandRuleLease.Scheduler {
        int rule=1, writes; boolean chain=true, failRead, failWriteAfter, ignoreWrite;
        Runnable deadline; final List<String> calls=new ArrayList<>();
        public boolean chainEnabled(){return chain;}
        public void setChainEnabled(boolean v){calls.add("chain:"+v);chain=v;}
        public int read() throws Exception {if(failRead)throw new Exception("read");return rule;}
        public void write(int value) throws Exception {
            calls.add("write:"+value);writes++;
            if(!ignoreWrite)rule=value;
            if(failWriteAfter && value==2)throw new Exception("after apply");
        }
        public Runnable arm(Runnable task,long millis) {
            check(millis==1000);calls.add("arm");deadline=task;return ()->calls.add("cancel");
        }
    }
    static boolean rejected(IslandRuleLease lease) {try{lease.prepare();return false;}catch(Exception expected){return true;}}
    public static void main(String[] args) throws Exception {
        Fake f=new Fake();IslandRuleLease lease=new IslandRuleLease(f,f);
        check(lease.prepare()==1);lease.begin();check(f.rule==2);check(lease.pending());
        check(f.calls.indexOf("arm")<f.calls.indexOf("write:2"));check(lease.finish());check(f.rule==1);check(!lease.pending());
        check(lease.finish());check(f.writes==2);
        for(int original:new int[]{0,1}) {
            Fake a=new Fake();a.rule=original;IslandRuleLease l=new IslandRuleLease(a,a);
            check(l.prepare()==original);l.begin();a.deadline.run();check(a.rule==original);check(!l.pending());
        }
        // Chain off: enabled for the lease, then switched back off after restore.
        Fake off=new Fake();off.chain=false;IslandRuleLease o=new IslandRuleLease(off,off);
        check(o.prepare()==1);o.begin();check(off.chain);check(off.rule==2);
        check(o.finish());check(!off.chain);check(off.rule==1);check(!o.pending());
        Fake offDeadline=new Fake();offDeadline.chain=false;IslandRuleLease od=new IslandRuleLease(offDeadline,offDeadline);
        od.prepare();od.begin();offDeadline.deadline.run();check(!offDeadline.chain);check(offDeadline.rule==1);
        // Already denied in an active chain: pass through, touch nothing.
        Fake denied=new Fake();denied.rule=2;check(new IslandRuleLease(denied,denied).prepare()==IslandRuleLease.PASSTHROUGH);check(denied.writes==0);
        Fake unknown=new Fake();unknown.rule=7;check(rejected(new IslandRuleLease(unknown,unknown)));check(unknown.writes==0);
        Fake write=new Fake();write.failWriteAfter=true;IslandRuleLease w=new IslandRuleLease(write,write);w.prepare();
        try {w.begin();throw new AssertionError();}catch(Exception expected){}
        check(write.rule==1);check(!w.pending());
        Fake read=new Fake();IslandRuleLease r=new IslandRuleLease(read,read);r.prepare();r.begin();read.failRead=true;
        check(!r.finish());check(r.pending());read.failRead=false;check(r.finish());check(read.rule==1);
        Fake ignored=new Fake();IslandRuleLease i=new IslandRuleLease(ignored,ignored);i.prepare();ignored.ignoreWrite=true;
        try{i.begin();throw new AssertionError();}catch(Exception expected){}check(!i.pending());
        Fake race=new Fake();IslandRuleLease c=new IslandRuleLease(race,race);c.prepare();race.rule=2;
        try{c.begin();throw new AssertionError();}catch(Exception expected){}check(race.writes==0);
        Fake busy=new Fake();IslandRuleLease b=new IslandRuleLease(busy,busy);b.prepare();check(rejected(b));
        System.out.println("PASS IslandRuleLease "+checks+" checks");
    }
}
