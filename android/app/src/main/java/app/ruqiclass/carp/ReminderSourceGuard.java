package app.ruqiclass.carp;

/** Compares a derived reminder plan with one atomic read of its schedule source. */
final class ReminderSourceGuard {
    private ReminderSourceGuard() {}

    static String query(int schema) {
        if (schema == 1 || schema == 2) return "SELECT revision FROM metadata WHERE id=1";
        if (hasTimetable(schema)) return "SELECT m.revision,a.timetable_id FROM metadata m JOIN active_timetable a ON a.singleton=1 WHERE m.id=1";
        throw new IllegalArgumentException("Unsupported schedule schema");
    }

    static boolean matches(int schema, long revision, String timetableId,
                           long expectedRevision, String expectedTimetableId) {
        if (revision < 0 || revision != expectedRevision || expectedTimetableId == null || expectedTimetableId.isEmpty()) return false;
        if (schema == 1 || schema == 2) return "default".equals(expectedTimetableId);
        return hasTimetable(schema) && expectedTimetableId.equals(timetableId);
    }
    static boolean hasTimetable(int schema) { return schema >= 3 && schema <= 6; }
}
