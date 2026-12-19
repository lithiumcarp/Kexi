package app.ruqiclass.carp;
import java.util.*;
public final class ReminderWakePlanTest {
    static void check(boolean value,String message) { if(!value)throw new AssertionError(message); }
    public static void main(String[] args) {
        long now=1_000_000, hour=3_600_000;
        List<Long> result=ReminderWakePlan.select(Arrays.asList(now-1,now,now+1,now+1,now+72*hour,now+73*hour),now,null);
        check(result.equals(Arrays.asList(now+1,now+72*hour)),"past excluded, exact horizon included, duplicates merged");
        check(ReminderWakePlan.select(Collections.emptyList(),now,now+100*hour).equals(Arrays.asList(now+100*hour)),"long gap retains future anchor");
        List<Long> many=new ArrayList<>();for(int i=200;i>0;i--)many.add(now+i);
        result=ReminderWakePlan.select(many,now,now+1);
        check(result.size()==128 && result.get(0)==now+1 && result.get(127)==now+128,"bounded earliest nodes");
        check(ReminderWakePlan.select(Collections.emptyList(),now,null).isEmpty(),"disabled/empty has no wakeups");
        check(ReminderWakePlan.select(Arrays.asList(now+300,now+600),now+350,now+600).equals(Arrays.asList(now+600)),"missed first node cannot remove later node");
        System.out.println("PASS ReminderWakePlanTest");
    }
}
