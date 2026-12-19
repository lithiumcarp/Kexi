package app.ruqiclass.carp;
import java.util.*;

/** Bounded rolling coverage; neither a timer loop nor a second course resolver. */
final class ReminderWakePlan {
    static final long HORIZON=72*3_600_000L;
    static final int LIMIT=128;
    static List<Long> select(Collection<Long> points,long now,Long anchor) {
        SortedSet<Long> chosen=new TreeSet<>();
        for(Long at:points)if(at!=null && at>now && at-now<=HORIZON)chosen.add(at);
        if(anchor!=null && anchor>now)chosen.add(anchor);
        List<Long> result=new ArrayList<>();
        for(long at:chosen){if(result.size()==LIMIT)break;result.add(at);}
        return result;
    }
    private ReminderWakePlan() {}
}
