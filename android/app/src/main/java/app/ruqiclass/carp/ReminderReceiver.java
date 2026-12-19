package app.ruqiclass.carp;
import android.content.*;

/** Finite local worker; no service, network, or persistent background loop. */
public final class ReminderReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context,Intent intent) {
        String action=intent.getAction();
        boolean reset=Intent.ACTION_BOOT_COMPLETED.equals(action) || Intent.ACTION_TIME_CHANGED.equals(action)
            || Intent.ACTION_TIMEZONE_CHANGED.equals(action) || Intent.ACTION_MY_PACKAGE_REPLACED.equals(action);
        PendingResult pending=goAsync();
        Context application=context.getApplicationContext();
        new Thread(() -> {
            try {
                CourseReminders reminders=new CourseReminders(application);
                if(CourseReminders.DELAYED_TEST.equals(action))reminders.runDelayedTest();
                else if(CourseLiveNotifications.DISMISS.equals(action)) {
                    // Some ROMs send deleteIntent on automatic timeout as well.
                    // Expired phases are transitions, not a user unpin request.
                    boolean user=intent.getBooleanExtra("explicit",false)
                        || System.currentTimeMillis()<intent.getLongExtra("phaseUntil",0);
                    if(user) {
                        if(intent.getBooleanExtra("test",false))reminders.updateLiveTest(true);
                        else reminders.dismissLive(intent.getStringExtra("key"));
                    }
                } else if(CourseLiveNotifications.TEST.equals(action))reminders.updateLiveTest(false);
                else {
                    reminders.triggered(action,intent.getLongExtra("planned",0));
                    if(reset){reminders.updateLiveTest(true);reminders.cancelDelayedTest();}
                    reminders.environmentChanged(reset);
                }
            }
            finally { pending.finish(); }
        },"course-reminder-receiver").start();
    }
}
