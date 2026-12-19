package app.ruqiclass.carp;

public final class ReminderSourceGuardTest {
    private static void check(boolean value, String message) {
        if (!value) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        for (int schema : new int[]{1, 2}) {
            check(ReminderSourceGuard.matches(schema, 7, null, 7, "default"), "legacy default accepted");
            check(!ReminderSourceGuard.matches(schema, 7, null, 7, "other"), "legacy cannot validate named timetable");
            check(!ReminderSourceGuard.matches(schema, 8, null, 7, "default"), "legacy stale revision rejected");
        }
        check(ReminderSourceGuard.matches(3, 7, "school", 7, "school"), "schema 3 matching timetable accepted");
        check(ReminderSourceGuard.matches(3, 7, "default", 7, "default"), "migrated default accepted");
        check(!ReminderSourceGuard.matches(3, 7, "school", 7, "other"), "same revision different timetable rejected");
        check(!ReminderSourceGuard.matches(3, 8, "school", 7, "school"), "same timetable stale revision rejected");
        check(!ReminderSourceGuard.matches(3, 7, null, 7, "default"), "missing active timetable rejected");
        check(!ReminderSourceGuard.matches(3, 7, "", 7, ""), "empty timetable rejected");
        check(!ReminderSourceGuard.matches(3, -1, "school", -1, "school"), "negative revision rejected");
        check(ReminderSourceGuard.query(4).contains("active_timetable"), "schema 4 must check active timetable");
        check(ReminderSourceGuard.matches(4, 7, "school", 7, "school"), "schema 4 matching accepted");
        check(!ReminderSourceGuard.matches(4, 7, "other", 7, "school"), "schema 4 wrong timetable rejected");
        check(!ReminderSourceGuard.matches(4, 8, "school", 7, "school"), "schema 4 stale rejected");
        check(ReminderSourceGuard.query(5).contains("active_timetable"), "schema 5 must check active timetable");
        check(ReminderSourceGuard.matches(5, 7, "school", 7, "school"), "schema 5 matching accepted");
        check(!ReminderSourceGuard.matches(5, 7, "other", 7, "school"), "schema 5 wrong timetable rejected");
        check(!ReminderSourceGuard.matches(5, 8, "school", 7, "school"), "schema 5 stale rejected");
        check(ReminderSourceGuard.query(6).contains("active_timetable"), "schema 6 must check active timetable");
        check(ReminderSourceGuard.matches(6, 7, "school", 7, "school"), "schema 6 matching accepted");
        check(!ReminderSourceGuard.matches(6, 7, "other", 7, "school"), "schema 6 wrong timetable rejected");
        check(!ReminderSourceGuard.matches(6, 8, "school", 7, "school"), "schema 6 stale rejected");
        for (int schema : new int[]{0, 7}) {
            check(!ReminderSourceGuard.matches(schema, 7, "school", 7, "school"), "unknown schema rejected");
            boolean rejected = false;
            try { ReminderSourceGuard.query(schema); }
            catch (IllegalArgumentException expected) { rejected = true; }
            check(rejected, "unknown schema cannot issue query");
        }
        System.out.println("PASS ReminderSourceGuardTest");
    }
}
