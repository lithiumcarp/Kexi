package app.ruqiclass.carp;

import java.util.*;

/** Android independent policy. Once interrupted, an event has no second window. */
public final class ReminderPolicy {
    public static class Event {
        public final String id, kind;
        public final long fire, expires;
        public Event(String id, String kind, long fire, long expires) {
            this.id=id; this.kind=kind; this.fire=fire; this.expires=expires;
        }
    }
    public static final class Window {
        public final Event event;
        public long end;
        Window(Event event) { this.event=event; end=event.expires; }
    }
    private static int priority(String kind) {
        return "before".equals(kind) ? 3 : "ending".equals(kind) ? 2 : 1;
    }
    public static List<Window> windows(List<? extends Event> events, Set<String> allowed) {
        List<Event> sorted=new ArrayList<>();
        for (Event e: events) if (allowed.contains(e.kind) && e.expires>e.fire) sorted.add(e);
        sorted.sort(Comparator.comparingLong((Event e)->e.fire)
            .thenComparing((Event e)->-priority(e.kind)).thenComparing(e->e.id));
        List<Window> result=new ArrayList<>();
        Window active=null;
        for (Event e: sorted) {
            if (active!=null && active.end<=e.fire) active=null;
            if (active!=null) {
                // First deterministic event wins ties; later equal priority also cannot replay.
                if (priority(active.event.kind)>=priority(e.kind)) continue;
                active.end=e.fire;
            }
            active=new Window(e);
            result.add(active);
        }
        return result;
    }
    public static Window at(List<Window> windows, long now) {
        for (Window w: windows) if (w.event.fire<=now && now<w.end) return w;
        return null;
    }
    public static boolean canDeliver(String token, Set<String> consumed) { return !consumed.contains(token); }
    public static boolean shouldConsumeOnReplace(String token, long fire, long now, Set<String> oldEligible) {
        return fire<=now && !oldEligible.contains(token);
    }
    /** Only presentation is shortened. Keep whole Unicode code points and original source data. */
    public static String notificationText(String text,int maximumCodePoints) {
        if(text.codePointCount(0,text.length())<=maximumCodePoints) return text;
        int end=text.offsetByCodePoints(0,maximumCodePoints-1);
        return text.substring(0,end)+"…";
    }
    private ReminderPolicy() {}
}
