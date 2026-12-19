package app.ruqiclass.carp;
import java.util.*;

public final class CourseLivePolicyTest {
    static void check(boolean value,String name) { if(!value) throw new AssertionError(name); }
    static final long M=60_000L;
    static CourseLivePolicy.Lesson lesson(String id,long start,long end) {
        return new CourseLivePolicy.Lesson(id,"课程","A505","老师",start,end,0xFF527FAE);
    }
    public static void main(String[] args) {
        check(CourseLivePolicy.islandLocation("教学楼 A505").equals("教学楼 A505"),"preserve building and room in the wide area");
        check(CourseLivePolicy.islandLocation("东校区综合实验教学楼 CA502B").equals("东校区综合实验教学楼 CA502B"),"preserve campus, building and room code");
        check(CourseLivePolicy.islandLocation("东区 302").equals("东区 302"),"short address stays readable");
        check(CourseLivePolicy.islandLocation("南区综合楼二楼报告厅").equals("南区综合楼二楼报告厅"),"preserve floor and venue");
        check(CourseLivePolicy.islandLocation(" \n7号楼　 A605  ").equals("7号楼 A605"),"normalize layout whitespace without dropping location");
        check(CourseLivePolicy.islandLocation("实验区🧪第二教学楼").equals("实验区🧪第二教学楼"),"never split Unicode characters");
        check(CourseLivePolicy.islandLocation(" ").equals("地点未填写"),"missing room is explicit");
        check(CourseLivePolicy.islandLocation(null).equals("地点未填写"),"null location is safe");
        CourseLivePolicy.Lesson a=lesson("school/a",30*M,80*M);
        List<CourseLivePolicy.Lesson> one=List.of(a);
        check(CourseLivePolicy.select(one,Set.of(),14*M,"")==null,"not far future");
        check(CourseLivePolicy.select(one,Set.of(),15*M,"").phase.equals("before"),"15-minute boundary inclusive");
        check(CourseLivePolicy.select(one,Set.of(),15*M,"").validUntil==30*M,"before expires exactly at start");
        check(CourseLivePolicy.select(one,Set.of(),30*M,"").phase.equals("ongoing"),"start boundary");
        check(CourseLivePolicy.select(one,Set.of(),75*M,"").phase.equals("ending"),"last five minutes");
        check(CourseLivePolicy.select(one,Set.of(),75*M,"").validUntil==80*M,"ending expires exactly at end");
        check(CourseLivePolicy.select(one,Set.of(),80*M,"")==null,"no completed catch-up");
        check(CourseLivePolicy.select(one,Set.of(),80*M,a.key).phase.equals("ended"),"finite completion");
        check(CourseLivePolicy.select(one,Set.of(),80*M+30_000,a.key)==null,"exclusive completion expiry");
        check(CourseLivePolicy.select(one,Set.of(a.key),40*M,a.key)==null,"dismissed across phases");
        check(CourseLivePolicy.nextBoundary(one,Set.of(),14*M)==15*M,"lead boundary");
        check(CourseLivePolicy.nextBoundary(one,Set.of(),31*M)==75*M,"no per-second/minute polling");
        check(CourseLivePolicy.nextBoundary(one,Set.of(a.key),31*M)==null,"dismissed no alarms");
        var b=lesson("school/b",70*M,100*M);
        check(CourseLivePolicy.select(List.of(b,a),Set.of(),60*M,"").lesson==a,"current beats upcoming");
        check(CourseLivePolicy.select(List.of(b,a),Set.of(),72*M,"").lesson==a,"stable overlap selection");
        check(CourseLivePolicy.select(List.of(b,a),Set.of(),80*M,a.key).lesson==b,"next active beats completion");
        var adjacent=lesson("school/c",80*M,120*M);
        check(CourseLivePolicy.select(List.of(a,adjacent),Set.of(),80*M,a.key).lesson==adjacent,"adjacent lesson identity");
        check(!lesson("other/a",30*M,80*M).key.equals(a.key),"timetable namespaced");
        check(!lesson("school/a",31*M,81*M).key.equals(a.key),"moved time distinct");
        String local="2026-10-16T08:30:00|2026-10-16T09:15:00";
        var zoneA=new CourseLivePolicy.Lesson("a","课程","","",30*M,80*M,0,local);
        var zoneB=new CourseLivePolicy.Lesson("a","课程","","",90*M,140*M,0,local);
        check(zoneA.key.equals(zoneB.key),"wall-clock identity survives timezone change");
        check(CourseLivePolicy.select(List.of(zoneB),Set.of(zoneA.key),100*M,"")==null,"timezone cannot resurrect dismissed lesson");
        var half=CourseLivePolicy.select(one,Set.of(),55*M,"");
        check(half.progress==50 && half.deadline==80*M,"progress/deadline from true course times");
        check(half.validUntil==75*M,"next phase expiry");
        check(!half.renderKey(false).equals(half.renderKey(true)),"changing compatibility refreshes visible notification");
        check(half.renderKey(false).equals(CourseLivePolicy.select(one,Set.of(),56*M,"").renderKey(false)),"same phase does not repost every second");
        boolean rejected=false;
        try { lesson("bad",30*M,30*M); } catch(IllegalArgumentException expected) { rejected=true; }
        check(rejected,"reject empty duration");
        System.out.println("PASS CourseLivePolicyTest");
    }
}
