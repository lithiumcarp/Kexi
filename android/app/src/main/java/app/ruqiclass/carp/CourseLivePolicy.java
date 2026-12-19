package app.ruqiclass.carp;

import java.util.*;

/** Pure helpers for the live card. No Android dependencies or background timers. */
public final class CourseLivePolicy {
    static final long LEAD=15*60_000L, ENDING=5*60_000L, LINGER=30_000L;
    /** Full-width primary text, not the former four-glyph hint column.
     * The OS controls wrapping; never discard building/campus information. */
    static String islandLocation(String value) {
        if(value==null) return "地点未填写";
        String room=value.replace('　',' ').replace(' ',' ').replaceAll("\\s+"," ").trim();
        return room.isEmpty()?"地点未填写":room;
    }
    public static final class Lesson {
        public final String id,key,title,room,teacher;
        public final long start,end;
        public final int color;
        public Lesson(String id,String title,String room,String teacher,long start,long end,int color) {
            this(id,title,room,teacher,start,end,color,null);
        }
        public Lesson(String id,String title,String room,String teacher,long start,long end,int color,String wallTimeIdentity) {
            if(id==null || id.isEmpty() || title==null || title.isEmpty() || end<=start || end-start>86_400_000L)
                throw new IllegalArgumentException("Invalid live lesson");
            this.id=id;this.title=title;this.room=room==null?"":room;this.teacher=teacher==null?"":teacher;
            this.start=start;this.end=end;this.color=color;
            key=wallTimeIdentity==null?id+"|"+start+"|"+end:id+"|"+wallTimeIdentity;
        }
    }
    public static final class Snapshot {
        public final Lesson lesson;
        public final String phase;
        public final long deadline,validUntil;
        public final int progress;
        Snapshot(Lesson lesson,long now) {
            this.lesson=lesson;
            if(now<lesson.start) {
                phase="before"; deadline=lesson.start;validUntil=lesson.start;
                progress=(int)Math.max(0,Math.min(100,(now-(lesson.start-LEAD))*100/LEAD));
            } else if(now<lesson.end) {
                phase=lesson.end-now<=ENDING ? "ending" : "ongoing";
                deadline=lesson.end;validUntil="ending".equals(phase) ? lesson.end : lesson.end-ENDING;
                progress=(int)Math.max(0,Math.min(100,(now-lesson.start)*100/(lesson.end-lesson.start)));
            } else {
                phase="ended";deadline=lesson.end;validUntil=lesson.end+LINGER;progress=100;
            }
        }
        public String stateKey() { return lesson.key+"|"+phase; }
        public String renderKey(boolean localCompat) {
            return stateKey()+"|"+lesson.title+"|"+lesson.room+"|"+lesson.teacher+"|local="+localCompat;
        }
    }
    private static int rank(Lesson lesson,long now,String lastKey) {
        if(lesson.start<=now && now<lesson.end) return 3;
        if(lesson.start-LEAD<=now && now<lesson.start) return 2;
        if(lesson.key.equals(lastKey) && lesson.end<=now && now<lesson.end+LINGER) return 1;
        return 0;
    }
    public static Snapshot select(List<Lesson> lessons,Set<String> dismissed,long now,String lastKey) {
        Lesson best=null;int bestRank=0;
        for(Lesson lesson:lessons) {
            if(dismissed.contains(lesson.key))continue;
            int rank=rank(lesson,now,lastKey);
            if(rank==0)continue;
            if(best==null || rank>bestRank || (rank==bestRank &&
                    (lesson.start<best.start || (lesson.start==best.start && lesson.id.compareTo(best.id)<0)))) {
                best=lesson;bestRank=rank;
            }
        }
        return best==null ? null : new Snapshot(best,now);
    }
    public static Long nextBoundary(List<Lesson> lessons,Set<String> dismissed,long now) {
        Long next=null;
        for(Lesson lesson:lessons) {
            if(dismissed.contains(lesson.key))continue;
            for(long at:new long[]{lesson.start-LEAD,lesson.start,Math.max(lesson.start,lesson.end-ENDING),lesson.end,lesson.end+LINGER})
                if(at>now && (next==null || at<next))next=at;
        }
        return next;
    }
    private CourseLivePolicy() {}
}
