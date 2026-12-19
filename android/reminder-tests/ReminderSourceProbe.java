package app.ruqiclass.carp;
/** Host bridge used by Flutter's real SQLite schema contract test. */
public final class ReminderSourceProbe {
    public static void main(String[] a) {
        int schema=Integer.parseInt(a[1]);
        if("query".equals(a[0]))System.out.println(ReminderSourceGuard.query(schema));
        else System.out.println(ReminderSourceGuard.matches(schema,Long.parseLong(a[2]),a[3],Long.parseLong(a[4]),a[5]));
    }
}
