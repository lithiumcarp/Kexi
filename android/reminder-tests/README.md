# Native reminder verification

These tests use the installed JDK only; they require no Android device, Gradle,
network, or downloaded dependency. From `p0_flutter/android`:

```powershell
javac -encoding UTF-8 -d reminder-tests/out app/src/main/java/app/ruqiclass/carp/ReminderPolicy.java reminder-tests/ReminderPolicyTest.java
java -cp reminder-tests/out app.ruqiclass.carp.ReminderPolicyTest
```

Coverage: priority before > ending > after, permanent truncation after preemption,
disabled category filtering before priority, exclusive expiry, distinct adjacent
occurrences, consumed tokens, and new already-started plans without replay.

`AndroidCompileR.java` is a test-only resource stub for independently compiling
the native Java against an already installed SDK's `android.jar`. It is outside
the application source sets. The full Flutter build must additionally verify
the Kotlin bridge and generated resources. Device checks must separately cover
permission denial, channel blocks, timed delivery, dismissal, expiry, exact alarm
degradation, source revision mismatch, process death, restart, and clock changes.

## Database bridge regression (2.1.9)

The reminder-plan JSON schema (1), course SQLite schema (currently 2), and
preferences SQLite schema (1) are separate contracts. Course schema v2 adds only
period_slots.session. The source guard accepts known course versions 1/2;
revision, preference and invalidation checks remain mandatory.

For each SQLite migration, verify the current signed APK against the actual
migrated database: a valid native plan and a pending AlarmManager event.
Dart tests that mock LocalReminders cannot verify this bridge.
From the app root, artifacts/notification_219_schema_check.py is the regression.
It targets this project's owned read-only emulator-5560 and replaces synthetic
data in that emulator. It must not run against personal data.

artifacts/notification_219_native.py records real-clock before/ending/after
delivery after process death, including screen-off ending delivery.
Injected fault-path broadcasts do not count as timed delivery.

## Multi-timetable source guard (2.2.0)

Course SQLite schema 3 adds a catalog and active identity while retaining the
six native-readable active schedule tables. The native guard reads global
revision and active identity in a single joined query. Schemas 1/2 only accept
the legacy `default` identity. Reminder JSON schema remains 1 and includes
`timetableId`; non-default occurrence IDs are namespaced to avoid shared
consumption tokens between copied timetables.

```powershell
javac -encoding UTF-8 -d reminder-tests/out app/src/main/java/app/ruqiclass/carp/ReminderSourceGuard.java reminder-tests/ReminderSourceGuardTest.java
java -cp reminder-tests/out app.ruqiclass.carp.ReminderSourceGuardTest
```

`artifacts/v220_device.py` verifies a signed APK upgrade and native plan
identity after actual UI switches, on the owned read-only emulator. This is
separate from physical-phone and real-clock notification-delivery testing.

## Schema 4 and reminder recovery (2.5.2)

The active course database is now schema 4. It adds AI action history without
changing the joined revision/active-timetable query. The native source guard
accepts known schemas 1–4, and rejects unknown future versions. Every future
SQLite migration must update and run `test/reminder_native_contract_test.dart`;
that test creates a real database with the Flutter repository, executes the
actual Java guard SQL against it, and checks revision and timetable identity.

`ReminderWakePlanTest.java` covers the 72-hour/128-node bound, deduplication,
future anchor and independent later alarms. JVM tests are necessary but do not
prove delivery. In 2.5.2, the signed APK was also checked on an owned read-only
API 35 emulator: ordinary process reclamation before a real course alarm and
before the one-minute test, with receiver and notification-manager evidence.
Exact-alarm denial was checked to retain inexact scheduling. This does not
validate vendor banner/autostart settings or force-stop delivery.

`tool/reminder_emulator_fixture_test.dart` is an explicit opt-in synthetic-data
generator. Set `REMINDER_FIXTURE_OUT` to an owned test directory and run it with
`flutter test --no-pub`. Never copy fixtures to a personal device or database.

## Schema 6 (课汐 R11)

Course SQLite schema 6 rebuilds `meeting_rules` so `slot_id` may be NULL and
adds optional `start_minute`/`end_minute` (university free-time meetings) plus
`courses.icon_key`. The native source guard still reads only
`metadata.revision` and `active_timetable`, so schema 6 is accepted with the
same query as 3–5; unknown future versions (7+) remain rejected.
