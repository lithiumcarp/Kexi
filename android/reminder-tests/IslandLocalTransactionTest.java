package app.ruqiclass.carp;

import java.util.*;

/** No Android dependency: verifies recovery ordering and fallback decisions. */
public final class IslandLocalTransactionTest {
    static int checks;
    static void check(boolean value) { checks++; if(!value)throw new AssertionError("Check "+checks); }
    static final class Fake implements IslandLocalTransaction.Operations {
        final List<String> calls=new ArrayList<>();
        boolean recovered=true, prepared=true, restored=true;
        String fail="";
        void step(String value) throws Exception {
            calls.add(value);
            if(fail.equals(value))throw new Exception(value);
            if(fail.equals("interrupt") && value.equals("wait"))throw new InterruptedException();
        }
        public boolean recover() { calls.add("recover");return recovered; }
        public boolean prepare() { calls.add("prepare");return prepared; }
        public void block() throws Exception {step("block");}
        public void post() throws Exception {step("post");}
        public void waitWindow() throws Exception {step("wait");}
        public boolean restore() {calls.add("restore");return restored;}
        public void failed() {calls.add("failed");}
    }
    public static void main(String[] args) {
        Fake good=new Fake();
        check(IslandLocalTransaction.run(good));
        check(good.calls.equals(Arrays.asList("recover","prepare","block","post","wait","restore")));
        for(String failure:Arrays.asList("block","post","wait")) {
            Fake f=new Fake();f.fail=failure;
            check(!IslandLocalTransaction.run(f));
            check(f.calls.indexOf("restore")>f.calls.indexOf(failure));
            check(f.calls.get(f.calls.size()-1).equals("failed"));
        }
        Fake old=new Fake();old.recovered=false;
        check(!IslandLocalTransaction.run(old));check(!old.calls.contains("prepare"));check(!old.calls.contains("block"));
        Fake noGuard=new Fake();noGuard.prepared=false;
        check(!IslandLocalTransaction.run(noGuard));check(!noGuard.calls.contains("block"));check(!noGuard.calls.contains("post"));
        Fake noRestore=new Fake();noRestore.restored=false;
        check(!IslandLocalTransaction.run(noRestore));check(noRestore.calls.contains("failed"));
        Fake interrupted=new Fake();interrupted.fail="interrupt";
        check(!IslandLocalTransaction.run(interrupted));check(interrupted.calls.contains("restore"));
        check(Thread.interrupted());check(!Thread.currentThread().isInterrupted());
        System.out.println("PASS IslandLocalTransaction: "+checks+" checks");
    }
}
