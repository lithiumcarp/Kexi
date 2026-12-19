package app.ruqiclass.carp;
import java.util.*;
public final class ReminderPolicyTest {
    static ReminderPolicy.Event e(String id, String kind, long s, long end) { return new ReminderPolicy.Event(id, kind, s, end); }
    static void check(boolean v, String m) { if (!v) throw new AssertionError(m); }
    public static void main(String[] args) {
        List<ReminderPolicy.Event> overlapping = Arrays.asList(e("a", "after", 10, 50), e("e", "ending", 20, 30), e("b", "before", 25, 40));
        List<ReminderPolicy.Window> w = ReminderPolicy.windows(overlapping, new HashSet<>(Arrays.asList("before", "ending", "after")));
        check(w.size()==3 && w.get(0).end==20 && w.get(1).end==25, "preemption truncates");
        check(ReminderPolicy.at(w,41)==null && ReminderPolicy.at(w,40)==null, "preempted cannot resume, exclusive expiry");
        check(ReminderPolicy.at(w,25).event.id.equals("b"), "before wins");
        w=ReminderPolicy.windows(overlapping,new HashSet<>(Arrays.asList("ending","after")));
        check(ReminderPolicy.at(w,26).event.id.equals("e") && ReminderPolicy.at(w,31)==null,"filter first; no resume");
        w=ReminderPolicy.windows(Arrays.asList(e("h","before",10,40),e("l","after",20,60)),new HashSet<>(Arrays.asList("before","after")));
        check(w.size()==1 && ReminderPolicy.at(w,45)==null,"suppressed never backfills");
        w=ReminderPolicy.windows(Arrays.asList(e("one","before",10,20),e("two","before",20,30)),Collections.singleton("before"));
        check(ReminderPolicy.at(w,20).event.id.equals("two"),"independent adjacent origins");
        check(!ReminderPolicy.canDeliver("t",Collections.singleton("t")),"consumed cannot replay");
        check(ReminderPolicy.shouldConsumeOnReplace("new",10,15,Collections.emptySet()),"new past token consumed");
        check(!ReminderPolicy.shouldConsumeOnReplace("old",10,15,Collections.singleton("old")),"existing delayed eligible");
        check(ReminderPolicy.shouldConsumeOnReplace("new",15,15,Collections.emptySet()),"enable at fire no backfill");
        String longText="课程".repeat(150);
        String clipped=ReminderPolicy.notificationText(longText,200);
        check(clipped.length()==200 && clipped.endsWith("…") && longText.length()==300,"truncate notification text only");
        check(ReminderPolicy.notificationText("短课程",200).equals("短课程"),"preserve short notification text");
        check(ReminderPolicy.notificationText("😀😀😀",2).equals("😀…"),"do not split surrogate pairs");
        System.out.println("PASS ReminderPolicyTest");
    }
}
