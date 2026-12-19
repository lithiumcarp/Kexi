package app.ruqiclass.carp;

import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.database.sqlite.SQLiteDatabase;
import android.database.Cursor;
import android.os.Build;
import android.os.PowerManager;
import android.util.AtomicFile;
import android.text.TextUtils;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.*;

/** Local derived plan only. All entry points share one lock, including broadcasts. */
public final class CourseReminders {
    static final Object LOCK=new Object();
    static final String ACTION="app.ruqiclass.carp.REMINDER_ALARM";
    static final String DELAYED_TEST="app.ruqiclass.carp.REMINDER_DELAYED_TEST";
    static final String[] KINDS={"before","ending","after"};
    static final String[] CHANNELS={"ruqiclass_before_v1","ruqiclass_ending_v1","ruqiclass_after_v1"};
    private final Context context;
    private final NotificationManager notifications;
    private final AlarmManager alarms;
    private final AtomicFile file;
    private final CourseLiveNotifications live;
    private final ReminderDiagnostics diagnostics;
    private final ReminderAlarmScheduler scheduler;
    private final SharedPreferences runtime;
    private String liveError;
    private String error;
    private boolean sourceValid;
    private boolean exactUsed;
    private Long nextAt;
    private int eventCount;

    private static final class CourseEvent extends ReminderPolicy.Event {
        final String token, title, body;
        final long deadline;
        CourseEvent(JSONObject value) throws Exception {
            super(value.getString("id"),value.getString("kind"),local(value.getString("fireLocal")),local(value.getString("expiresLocal")));
            String origin=value.getString("originId");
            if (!Arrays.asList(KINDS).contains(kind) || !id.equals(origin+"::"+kind) || origin.isEmpty() || expires<=fire)
                throw new IllegalArgumentException("Invalid reminder event");
            token=id+"|"+value.getString("fireLocal");
            title=ReminderPolicy.notificationText(value.getString("title"),200);
            body=ReminderPolicy.notificationText(value.getString("body"),2000);
            deadline=local(value.getString("deadlineLocal"));
        }
    }
    public CourseReminders(Context context) {
        this.context=context.getApplicationContext();
        notifications=(NotificationManager)context.getSystemService(Context.NOTIFICATION_SERVICE);
        alarms=(AlarmManager)context.getSystemService(Context.ALARM_SERVICE);
        file=new AtomicFile(new File(context.getNoBackupFilesDir(),"course_reminders_v1.json"));
        live=new CourseLiveNotifications(context);
        diagnostics=new ReminderDiagnostics(this.context);
        scheduler=new ReminderAlarmScheduler(this.context,diagnostics);
        runtime=this.context.getSharedPreferences(ReminderAlarmScheduler.PREFS,0);
        channels();
    }
    private void channels() {
        if (Build.VERSION.SDK_INT<26) return;
        String[] names={"课前提醒","下课倒计时","课后预告"};
        for (int i=0;i<3;i++) {
            // Android preserves any existing channel's importance and user
            // choices. HIGH is the default only when the channel is first made.
            NotificationChannel channel=new NotificationChannel(CHANNELS[i],names[i], i==2 ? NotificationManager.IMPORTANCE_LOW : NotificationManager.IMPORTANCE_HIGH);
            channel.setDescription("课汐本地课程提醒，可在应用设置中独立关闭");
            notifications.createNotificationChannel(channel);
        }
    }
    public boolean notificationsAllowed() {
        return notifications.areNotificationsEnabled() && (Build.VERSION.SDK_INT<33 || context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)==PackageManager.PERMISSION_GRANTED);
    }
    private boolean channelAllowed(int i) {
        if (Build.VERSION.SDK_INT<26) return true;
        NotificationChannel c=notifications.getNotificationChannel(CHANNELS[i]);
        return c!=null && c.getImportance()!=NotificationManager.IMPORTANCE_NONE;
    }
    private boolean exactAllowed() { return Build.VERSION.SDK_INT<31 || alarms.canScheduleExactAlarms(); }
    private int channelImportance(int i) {
        if(Build.VERSION.SDK_INT<26)return 4;
        NotificationChannel c=notifications.getNotificationChannel(CHANNELS[i]);return c==null?0:c.getImportance();
    }
    private static long local(String value) throws Exception {
        if (!value.matches("\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}")) throw new IllegalArgumentException("Invalid local datetime");
        SimpleDateFormat format=new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss",Locale.US);
        format.setLenient(false); format.setTimeZone(TimeZone.getDefault());
        Date date=format.parse(value);
        if (date==null) throw new IllegalArgumentException("Invalid date");
        return date.getTime();
    }
    private JSONObject read() throws Exception {
        if (!file.getBaseFile().exists()) return null;
        try (InputStream input=file.openRead(); ByteArrayOutputStream output=new ByteArrayOutputStream()) {
            byte[] buffer=new byte[4096]; int size;
            while ((size=input.read(buffer))!=-1) { output.write(buffer,0,size); if(output.size()>16000000) throw new IOException("Plan too large"); }
            return new JSONObject(output.toString("UTF-8"));
        }
    }
    private void write(JSONObject state) throws Exception {
        compactConsumption(state);
        byte[] bytes=state.toString().getBytes(StandardCharsets.UTF_8);
        if(bytes.length>16000000) throw new IOException("Plan too large");
        FileOutputStream output=null;
        try { output=file.startWrite(); output.write(bytes); file.finishWrite(output); }
        catch (Exception exception) { if(output!=null) file.failWrite(output); throw exception; }
    }
    private List<CourseEvent> events(JSONObject state) throws Exception {
        if (state.getInt("schema")!=1 || state.getLong("revision")<0) throw new IllegalArgumentException("Unsupported reminder schema");
        if (state.optString("timetableId","default").isEmpty()) throw new IllegalArgumentException("Invalid timetable identity");
        JSONArray array=state.getJSONArray("events");
        if (array.length()>20000) throw new IllegalArgumentException("Too many reminders");
        List<CourseEvent> result=new ArrayList<>(); Set<String> unique=new HashSet<>();
        for(int i=0;i<array.length();i++) { CourseEvent e=new CourseEvent(array.getJSONObject(i)); if(!unique.add(e.id)) throw new IllegalArgumentException("Duplicate reminder identity"); result.add(e); }
        return result;
    }
    private Set<String> consumed(JSONObject state) {
        Set<String> result=new HashSet<>(); JSONArray array=state.optJSONArray("_consumed");
        if(array!=null) for(int i=0;i<array.length();i++) result.add(array.optString(i));
        return result;
    }
    private static String tokenLocal(String token) { return token.substring(token.lastIndexOf('|')+1); }
    private static boolean consumedThrough(JSONObject state,String token) {
        String through=state.optString("_consumedThroughLocal","");
        return !through.isEmpty() && tokenLocal(token).compareTo(through)<=0;
    }
    private static void compactConsumption(JSONObject state) throws Exception {
        JSONArray array=state.optJSONArray("_consumed");
        if(array==null) return;
        String through=state.optString("_consumedThroughLocal","");
        List<String> tokens=new ArrayList<>();
        for(int i=0;i<array.length();i++) {
            String token=array.getString(i);
            if(through.isEmpty() || tokenLocal(token).compareTo(through)>0) tokens.add(token);
        }
        if(tokens.size()>20000) {
            tokens.sort(Comparator.comparing(CourseReminders::tokenLocal).thenComparing(x->x));
            through=tokenLocal(tokens.get(tokens.size()-20000-1));
        }
        JSONArray kept=new JSONArray();
        for(String token:tokens) if(through.isEmpty() || tokenLocal(token).compareTo(through)>0) kept.put(token);
        state.put("_consumed",kept); state.put("_consumedThroughLocal",through);
    }
    private Set<String> allowed(JSONObject state) throws Exception {
        Set<String> result=new HashSet<>();
        if (state==null || !state.getBoolean("enabled") || !notificationsAllowed()) return result;
        for(int i=0;i<3;i++) if(state.getBoolean(KINDS[i]) && channelAllowed(i)) result.add(KINDS[i]);
        return result;
    }
    private boolean source(JSONObject state) {
        if(state==null) { error="等待应用同步本地课表"; return false; }
        try {
            try(SQLiteDatabase db=SQLiteDatabase.openDatabase(context.getDatabasePath("ruqiclass.db").getPath(),null,SQLiteDatabase.OPEN_READONLY)) {
                int schema=db.getVersion();
                // Read revision and active timetable together to avoid accepting a
                // plan from another timetable while an atomic switch commits.
                try(Cursor row=db.rawQuery(ReminderSourceGuard.query(schema),null)) {
                    if(!row.moveToFirst() || !ReminderSourceGuard.matches(schema,row.getLong(0),
                            ReminderSourceGuard.hasTimetable(schema) ? row.getString(1) : null,state.getLong("revision"),
                            state.optString("timetableId","default"))) throw new IOException("schedule source");
                }
            }
            try(SQLiteDatabase db=SQLiteDatabase.openDatabase(context.getDatabasePath("ruqiclass_preferences.db").getPath(),null,SQLiteDatabase.OPEN_READONLY)) {
                if(db.getVersion()!=1) throw new IOException("preferences schema");
                try(Cursor row=db.rawQuery("SELECT value FROM preferences WHERE id=1",null)) {
                    JSONObject prefs=row.moveToFirst() ? new JSONObject(row.getString(0)) : new JSONObject();
                    if(prefs.optBoolean("remindersEnabled",false)!=state.getBoolean("enabled")) throw new IOException("enabled");
                    String[] keys={"remindBefore","remindEnding","remindAfter"};
                    for(int i=0;i<3;i++) if(prefs.optBoolean(keys[i],true)!=state.getBoolean(KINDS[i])) throw new IOException("category");
                    if(state.has("liveCourses") && prefs.optBoolean("liveActivities",true)!=state.optBoolean("liveEnabled",false)) throw new IOException("live setting");
                }
            }
            if(state.optBoolean("_invalidated",false)) { error="课表或提醒设置已变化，等待应用重新同步"; return false; }
            return true;
        } catch(Exception exception) { error="课表或提醒设置已变化，等待应用重新同步"; return false; }
    }
    public Map<String,Object> replace(Map<?,?> input) throws Exception {
        synchronized(LOCK) {
            JSONObject replacement=new JSONObject();
            for(String key:new String[]{"schema","revision","enabled","before","ending","after"}) replacement.put(key,input.get(key));
            replacement.put("timetableId",input.containsKey("timetableId") ? input.get("timetableId") : "default");
            Object raw=input.get("events");
            if(!(raw instanceof List)) throw new IllegalArgumentException("Invalid reminder events");
            JSONArray array=new JSONArray();
            for(Object e:(List<?>)raw) { if(!(e instanceof Map)) throw new IllegalArgumentException("Invalid event"); array.put(new JSONObject((Map<?,?>)e)); }
            replacement.put("events",array);
            replacement.put("liveEnabled",Boolean.TRUE.equals(input.get("liveEnabled")));
            Object rawLive=input.get("liveCourses");
            if(rawLive instanceof List) {
                JSONArray lessons=new JSONArray();
                for(Object row:(List<?>)rawLive) {
                    if(!(row instanceof Map))throw new IllegalArgumentException("Invalid live lesson");
                    lessons.put(new JSONObject((Map<?,?>)row));
                }
                replacement.put("liveCourses",lessons);
                liveLessons(replacement);
            }
            List<CourseEvent> proposed=events(replacement);
            JSONObject old=null;
            try { old=read(); } catch(Exception ignored) { cancelAll(); }
            Set<String> used=old==null ? new HashSet<>() : consumed(old);
            if(old!=null) replacement.put("_consumedThroughLocal",old.optString("_consumedThroughLocal",""));
            Set<String> eligible=new HashSet<>();
            String active=old==null ? "" : old.optString("_active","");
            if(old!=null && !old.optBoolean("_invalidated",false)) {
                Set<String> oldAllowed=allowed(old);
                for(CourseEvent e:events(old)) if(oldAllowed.contains(e.kind)) eligible.add(e.token);
            }
            long now=System.currentTimeMillis();
            Set<String> newAllowed=allowed(replacement);
            for(CourseEvent e:proposed) if(consumedThrough(replacement,e.token) || ReminderPolicy.shouldConsumeOnReplace(e.token,e.fire,now,eligible) || (!newAllowed.contains(e.kind) && e.fire<=now)) used.add(e.token);
            replacement.put("_consumed",new JSONArray(used)); replacement.put("_active",active);
            if(old!=null) replacement.put("_channelSignature",old.optString("_channelSignature",""));
            if(old!=null) {
                replacement.put("_liveDismissed",old.optJSONArray("_liveDismissed"));
                replacement.put("_liveLastSession",old.optString("_liveLastSession",""));
                replacement.put("_liveFrame",old.optString("_liveFrame",""));
            }
            if(old!=null && old.optBoolean("enabled",false) && !replacement.optBoolean("enabled",false))cancelDelayedTest();
            // Persist before scheduling; failure leaves the original plan for safe source validation.
            write(replacement);
            return reconcile(false);
        }
    }
    public Map<String,Object> status() { synchronized(LOCK) { return reconcile(false); } }
    public void environmentChanged(boolean resetActive) { synchronized(LOCK) { reconcile(resetActive); } }
    private Map<String,Object> reconcile(boolean resetActive) {
        error=null; liveError=null; sourceValid=false; nextAt=null; eventCount=0; exactUsed=exactAllowed();
        try {
            JSONObject state=read();
            List<CourseEvent> all=state==null ? Collections.emptyList() : events(state);
            sourceValid=source(state);
            if(!sourceValid) {
                cancelAll();
                if(state==null || !state.optBoolean("_invalidated",false))diagnostics.add("source_blocked",null,"课表版本或设置未通过校验");
                if(state!=null) { state.put("_invalidated",true); state.put("_active",""); write(state); }
                return report(state);
            }
            Set<String> allowed=allowed(state), used=consumed(state);
            for(CourseEvent e:all) if(consumedThrough(state,e.token)) used.add(e.token);
            String active=state.optString("_active","");
            String signature=TextUtils.join(",",new TreeSet<>(allowed));
            boolean changed=!signature.equals(state.optString("_channelSignature",signature));
            long now=System.currentTimeMillis();
            if(resetActive) { cancelNotifications();live.cancel();state.put("_liveFrame","");active=""; }
            if(changed || resetActive) for(CourseEvent e:all) if(e.fire<=now && !e.token.equals(active)) used.add(e.token);
            List<ReminderPolicy.Window> windows=ReminderPolicy.windows(all,allowed);
            ReminderPolicy.Window current=ReminderPolicy.at(windows,now);
            CourseEvent visible=current==null ? null : (CourseEvent)current.event;
            // Consume all elapsed alternatives, including suppressed/filtered events.
            for(CourseEvent e:all) if(e.fire<=now && (visible==null || !e.token.equals(visible.token))) used.add(e.token);
            boolean continuing=visible!=null && active.equals(visible.token) && isVisible(visible.token);
            boolean deliver=visible!=null && ReminderPolicy.canDeliver(visible.token,used);
            if(!continuing && !active.isEmpty()) cancelNotifications();
            String newActive=(continuing || deliver) ? visible.token : "";
            if(deliver) used.add(visible.token);
            state.put("_active",newActive); state.put("_consumed",new JSONArray(used)); state.put("_channelSignature",signature);
            // Commit consumption before notification; crashes can lose a reminder but cannot replay it.
            write(state);
            // Recheck after disk work, immediately before posting a derived course notification.
            if(!source(state)) {
                sourceValid=false; state.put("_invalidated",true); state.put("_active","");
                write(state); cancelAll(); return report(state);
            }
            if(continuing || deliver) {
                try { boolean submitted=show(visible,current.end,continuing);if(deliver)diagnostics.add(submitted?"posted":"expired",visible.fire,visible.kind); }
                catch(RuntimeException failure){error="通知未能提交系统，请检查通知设置";diagnostics.add("post_failed",visible.fire,visible.kind);}
            }
            for(ReminderPolicy.Window window:windows) {
                CourseEvent e=(CourseEvent)window.event;
                if(e.fire>now && !used.contains(e.token)) { eventCount++; if(nextAt==null || e.fire<nextAt) nextAt=e.fire; }
            }
            Long wake=nextAt;
            if(!newActive.isEmpty() && (wake==null || current.end<wake)) wake=current.end;
            // Rendering is isolated: a vendor failure cannot suppress ordinary reminders.
            try {
                Long liveWake=reconcileLive(state,now);
                if(liveWake!=null && (wake==null || liveWake<wake))wake=liveWake;
                write(state);
            } catch(Exception|LinkageError exception) {
                liveError="课程实时状态暂不可用，普通提醒继续工作";
                live.cancel();
            }
            List<Long> points=new ArrayList<>();
            for(ReminderPolicy.Window window:windows) {
                CourseEvent e=(CourseEvent)window.event;
                if(e.fire>now && !used.contains(e.token)){points.add(e.fire);points.add(window.end);}
            }
            try {
                if(state.optBoolean("enabled",false) && state.optBoolean("liveEnabled",false) && live.allowed()) {
                    Set<String> dismissed=liveDismissed(state);
                    for(CourseLivePolicy.Lesson lesson:liveLessons(state))if(!dismissed.contains(lesson.key))
                        for(long at:new long[]{lesson.start-CourseLivePolicy.LEAD,lesson.start,Math.max(lesson.start,lesson.end-CourseLivePolicy.ENDING),lesson.end,lesson.end+CourseLivePolicy.LINGER})points.add(at);
                }
            } catch(Exception|LinkageError exception) {
                liveError="课程实时状态暂不可用，普通提醒继续工作";
            }
            scheduler.replace(ReminderWakePlan.select(points,now,wake),exactAllowed());
            exactUsed=scheduler.exactUsed;
            if(scheduler.error!=null)error=scheduler.error;
            return report(state);
        } catch(Exception exception) {
            error="无法校对本地提醒，请返回应用重新同步";
            cancelAll();
            return report(null);
        }
    }
    private Map<String,Object> report(JSONObject state) {
        PowerManager power=(PowerManager)context.getSystemService(Context.POWER_SERVICE);
        Map<String,Object> result=new HashMap<>();
        result.put("supported",true); result.put("notificationsAllowed",notificationsAllowed());
        result.put("exactAlarmsAllowed",exactAllowed()); result.put("powerSave",power.isPowerSaveMode());
        result.put("batteryOptimized",!power.isIgnoringBatteryOptimizations(context.getPackageName()));
        result.put("beforeChannelAllowed",channelAllowed(0)); result.put("endingChannelAllowed",channelAllowed(1)); result.put("afterChannelAllowed",channelAllowed(2));
        for(int i=0;i<3;i++)result.put(KINDS[i]+"ChannelImportance",channelImportance(i));
        result.put("sourceValid",sourceValid); result.put("eventCount",eventCount); result.put("nextAt",nextAt);
        boolean on=state!=null && state.optBoolean("enabled",false) && sourceValid && notificationsAllowed();
        result.put("mode",on ? (exactUsed ? "exact" : "inexact") : "off"); result.put("error",error);
        result.putAll(live.status());
        result.put("registeredWakeCount",scheduler.count());
        result.put("pendingTestAt",runtime.getLong("testAt",0));
        result.put("manufacturer",Build.MANUFACTURER.toLowerCase(Locale.ROOT));
        result.put("doNotDisturb",notifications.getCurrentInterruptionFilter()!=NotificationManager.INTERRUPTION_FILTER_ALL);
        String fingerprint="2|"+notificationsAllowed()+"|"+exactAllowed()+"|"+channelImportance(0)+"|"+channelImportance(1)+"|"+channelImportance(2)
            +"|"+sourceValid+"|"+power.isIgnoringBatteryOptimizations(context.getPackageName());
        result.put("checkNeeded",state!=null && state.optBoolean("enabled",false) && !fingerprint.equals(runtime.getString("reviewed","")));
        result.put("checkFingerprint",fingerprint);
        if(liveError!=null)result.put("liveError",liveError);
        return result;
    }
    private PendingIntent content(String token) {
        Intent intent=context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
        if(intent==null) throw new IllegalStateException("No launcher");
        intent.setData(android.net.Uri.parse("ruqiclass://reminder/"+android.net.Uri.encode(token)));
        intent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP|Intent.FLAG_ACTIVITY_SINGLE_TOP);
        return PendingIntent.getActivity(context,0,intent,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
    }
    private boolean show(CourseEvent e,long end,boolean continuing) {
        long now=System.currentTimeMillis(); if(end<=now || !notificationsAllowed()) return false;
        int index=Arrays.asList(KINDS).indexOf(e.kind);
        Notification.Builder builder=Build.VERSION.SDK_INT>=26 ? new Notification.Builder(context,CHANNELS[index]) : new Notification.Builder(context);
        builder.setSmallIcon(R.drawable.ic_course_reminder).setContentTitle(e.title).setContentText(e.body)
            .setStyle(new Notification.BigTextStyle().bigText(e.body)).setContentIntent(content(e.token))
            .setAutoCancel(true).setOnlyAlertOnce(true).setCategory(Notification.CATEGORY_EVENT)
            .setVisibility(Notification.VISIBILITY_PRIVATE).setShowWhen(false);
        if(Build.VERSION.SDK_INT<26) builder.setPriority(index==2 ? Notification.PRIORITY_LOW : Notification.PRIORITY_HIGH).setDefaults(index==2?0:Notification.DEFAULT_SOUND);
        if(Build.VERSION.SDK_INT>=26) builder.setTimeoutAfter(Math.max(1,end-now));
        if("ending".equals(e.kind)) builder.setWhen(e.deadline).setShowWhen(true).setUsesChronometer(true).setChronometerCountDown(true);
        // Same stable tag silently refreshes a visible event; independent origins cannot collide.
        notifications.notify("course:"+e.token,7402,builder.build());
        return true;
    }
    private void cancelNotifications() {
        for(android.service.notification.StatusBarNotification n:notifications.getActiveNotifications())
            if(n.getTag()!=null && n.getTag().startsWith("course:")) notifications.cancel(n.getTag(),n.getId());
    }
    private boolean isVisible(String token) {
        for(android.service.notification.StatusBarNotification n:notifications.getActiveNotifications())
            if(("course:"+token).equals(n.getTag())) return true;
        return false;
    }
    private void cancelAll() { scheduler.clear(); cancelNotifications();live.cancel(); }
    private List<CourseLivePolicy.Lesson> liveLessons(JSONObject state) throws Exception {
        JSONArray rows=state.optJSONArray("liveCourses");
        if(rows==null)return Collections.emptyList();
        if(rows.length()>10000)throw new IllegalArgumentException("Too many live lessons");
        List<CourseLivePolicy.Lesson> result=new ArrayList<>();Set<String> ids=new HashSet<>();
        for(int i=0;i<rows.length();i++) {
            JSONObject row=rows.getJSONObject(i);
            String id=row.getString("originId");
            if(!ids.add(id))throw new IllegalArgumentException("Duplicate live lesson");
            result.add(new CourseLivePolicy.Lesson(id,
                ReminderPolicy.notificationText(row.getString("title"),120),
                ReminderPolicy.notificationText(row.optString("room",""),160),
                ReminderPolicy.notificationText(row.optString("teacher",""),100),
                local(row.getString("startLocal")),local(row.getString("endLocal")),
                (int)row.optLong("color",0xFF527FAEL),row.getString("startLocal")+"|"+row.getString("endLocal")));
        }
        return result;
    }
    private Set<String> liveDismissed(JSONObject state) {
        Set<String> result=new HashSet<>();JSONArray rows=state.optJSONArray("_liveDismissed");
        if(rows!=null)for(int i=0;i<rows.length();i++)result.add(rows.optString(i));
        return result;
    }
    private Long reconcileLive(JSONObject state,long now) throws Exception {
        if(!state.optBoolean("enabled",false)||!state.optBoolean("liveEnabled",false)||!live.allowed()) {
            live.cancel();state.put("_liveFrame","");state.put("_liveLastSession","");return null;
        }
        List<CourseLivePolicy.Lesson> lessons=liveLessons(state);
        Set<String> dismissed=liveDismissed(state),valid=new HashSet<>();
        for(CourseLivePolicy.Lesson lesson:lessons)if(lesson.end+CourseLivePolicy.LINGER>now)valid.add(lesson.key);
        dismissed.retainAll(valid);state.put("_liveDismissed",new JSONArray(dismissed));
        String last=state.optString("_liveLastSession","");
        CourseLivePolicy.Snapshot snapshot=CourseLivePolicy.select(lessons,dismissed,now,last);
        if(snapshot==null) { live.cancel();state.put("_liveFrame","");state.put("_liveLastSession",""); }
        else {
            CourseLivePolicy.Lesson lesson=snapshot.lesson;
            String frame=snapshot.renderKey(live.localIslandEnabled());
            if(!frame.equals(state.optString("_liveFrame",""))||!live.isVisible(CourseLiveNotifications.TAG,CourseLiveNotifications.ID)) {
                if(live.show(snapshot,!lesson.key.equals(last),false)) {
                    state.put("_liveFrame",snapshot.renderKey(live.localIslandEnabled()));state.put("_liveLastSession",lesson.key);
                } else liveError="实时卡片未能发送，请检查系统通知设置";
            }
        }
        return CourseLivePolicy.nextBoundary(lessons,dismissed,now);
    }
    public void dismissLive(String key) {
        synchronized(LOCK) {
            try {
                JSONObject state=read();if(state==null)return;
                boolean valid=false;
                for(CourseLivePolicy.Lesson lesson:liveLessons(state))if(lesson.key.equals(key)){valid=true;break;}
                if(!valid)return;
                Set<String> dismissed=liveDismissed(state);dismissed.add(key);
                state.put("_liveDismissed",new JSONArray(dismissed));state.put("_liveFrame","");
                write(state);live.cancel();reconcile(false);
            } catch(Exception ignored) { live.cancel(); }
        }
    }
    public boolean testLive() { synchronized(LOCK) { return live.test(); } }
    public Map<String,Object> setLocalIsland(boolean enabled) { synchronized(LOCK) {live.setLocalIsland(enabled);live.cancelTest();return status();} }
    public Map<String,Object> restoreLocalIsland() { synchronized(LOCK) {live.restoreLocalIsland();return status();} }
    public void updateLiveTest(boolean cancel) { synchronized(LOCK) { if(cancel)live.cancelTest();else live.updateTest(); } }
    public boolean test() {
        synchronized(LOCK) {
            if(!notificationsAllowed() || !channelAllowed(0)) return false;
            Notification.Builder builder=Build.VERSION.SDK_INT>=26 ? new Notification.Builder(context,CHANNELS[0]) : new Notification.Builder(context);
            builder.setSmallIcon(R.drawable.ic_course_reminder).setContentTitle("课汐 · 测试通知")
                .setContentText("这是手动测试通知，课程定时提醒请以实际课表为准")
                .setContentIntent(content("test")).setAutoCancel(true);
            if(Build.VERSION.SDK_INT>=26) builder.setTimeoutAfter(120000);
            if(Build.VERSION.SDK_INT<26)builder.setPriority(Notification.PRIORITY_HIGH).setDefaults(Notification.DEFAULT_SOUND);
            notifications.notify("test:course",7403,builder.build());diagnostics.add("test_posted",null,"即时显示测试");return true;
        }
    }
    public Map<String,Object> acknowledgeCheck(){synchronized(LOCK){Map<String,Object> status=status();if(!runtime.edit().putString("reviewed",(String)status.get("checkFingerprint")).commit())throw new IllegalStateException("Cannot save review");return status();}}
    public List<Map<String,Object>> diagnosticRows(){synchronized(LOCK){return diagnostics.rows();}}
    public void triggered(String action,long planned){synchronized(LOCK){diagnostics.add("triggered",planned>0?planned:null,ACTION.equals(action)?"系统闹钟唤醒":"系统环境变化");}}
    private PendingIntent delayedIntent(){return PendingIntent.getBroadcast(context,7501,new Intent(context,ReminderReceiver.class).setAction(DELAYED_TEST),PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);}
    private void scheduleTestAt(long at){
        PendingIntent p=delayedIntent();
        if(exactAllowed()){try{alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,p);return;}catch(SecurityException ignored){}}
        alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,p);
    }
    public boolean testDelayed(){synchronized(LOCK){
        try {
            if(!notificationsAllowed()||!channelAllowed(0)||!source(read()))return false;
            long at=System.currentTimeMillis()+60_000;
            if(!runtime.edit().putLong("testAt",at).commit())return false;
            scheduleTestAt(at);diagnostics.add("test_scheduled",at,exactAllowed()?"精确测试":"非精确测试，可能延迟");return true;
        }catch(Exception failure){cancelDelayedTest();diagnostics.add("test_failed",null,"无法登记后台测试");return false;}
    }}
    public void cancelDelayedTest(){synchronized(LOCK){alarms.cancel(delayedIntent());runtime.edit().remove("testAt").commit();}}
    public void runDelayedTest(){synchronized(LOCK){
        long at=runtime.getLong("testAt",0),now=System.currentTimeMillis();if(at==0)return;
        diagnostics.add("test_triggered",at,"系统后台测试唤醒");
        if(now<at){scheduleTestAt(at);return;}
        cancelDelayedTest();
        if(now-at>5*60_000){diagnostics.add("test_expired",at,"系统延迟过久，已跳过");return;}
        try{
            if(!source(read())||!notificationsAllowed()||!channelAllowed(0)){diagnostics.add("test_blocked",at,"课表校验或通知权限未通过");return;}
            Notification.Builder b=Build.VERSION.SDK_INT>=26?new Notification.Builder(context,CHANNELS[0]):new Notification.Builder(context);
            b.setSmallIcon(R.drawable.ic_course_reminder).setContentTitle("课汐 · 后台提醒测试")
                .setContentText("系统已触发定时测试，请确认是否看到了横幅或锁屏通知。")
                .setContentIntent(content("delayed-test")).setAutoCancel(true);
            if(Build.VERSION.SDK_INT>=26)b.setTimeoutAfter(120_000);else b.setPriority(Notification.PRIORITY_HIGH).setDefaults(Notification.DEFAULT_SOUND);
            notifications.notify("test:course-delayed",7502,b.build());diagnostics.add("test_posted",at,"后台测试已提交系统");
        }catch(Exception failure){diagnostics.add("test_failed",at,"后台测试未能提交系统");}
    }}
}
