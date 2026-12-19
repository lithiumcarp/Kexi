package app.ruqiclass.carp;

/** Finite transaction; the caller serializes this with notification/recovery work. */
final class IslandLocalTransaction {
    interface Operations {
        boolean recover();
        boolean prepare();
        void block() throws Exception;
        void post() throws Exception;
        void waitWindow() throws Exception;
        boolean restore();
        void failed();
    }
    static boolean run(Operations ops) {
        if(!ops.recover() || !ops.prepare()) { ops.failed();return false; }
        boolean posted=false, restored=false, interrupted=false;
        try {
            // prepare() must persist recovery intent BEFORE even attempting block().
            ops.block();
            ops.post();
            ops.waitWindow();
            posted=true;
        } catch(InterruptedException exception) {
            interrupted=true;
        } catch(Exception|LinkageError exception) {
            // Ordinary notification fallback belongs to the caller.
        } finally {
            interrupted=Thread.interrupted() || interrupted;
            try { restored=ops.restore(); }
            finally { if(interrupted)Thread.currentThread().interrupt(); }
        }
        if(!posted || !restored)ops.failed();
        return posted && restored;
    }
}
