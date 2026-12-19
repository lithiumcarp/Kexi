package app.ruqiclass.carp;

import android.app.*;
import android.content.*;
import android.graphics.*;
import android.graphics.drawable.Icon;
import android.net.Uri;
import android.os.*;
import android.provider.Settings;
import org.json.*;
import java.util.*;

/** Public adapters with a separately opted-in Xiaomi local compatibility route. */
public final class CourseLiveNotifications {
    static final String CHANNEL="ruqiclass_live_v1", TAG="live:course", TEST_TAG="live:preview";
    static final String DISMISS="app.ruqiclass.carp.LIVE_DISMISS", TEST="app.ruqiclass.carp.LIVE_TEST";
    static final int ID=7404, TEST_ID=7405;
    private final Context context;
    private final NotificationManager manager;
    private final AlarmManager alarms;
    private final SharedPreferences diagnostics;
    private final XiaomiLocalIslandCompat localIsland;
    private String failure;
    public CourseLiveNotifications(Context context) {
        this.context=context.getApplicationContext();
        manager=(NotificationManager)context.getSystemService(Context.NOTIFICATION_SERVICE);
        alarms=(AlarmManager)context.getSystemService(Context.ALARM_SERVICE);
        diagnostics=context.getSharedPreferences("course_live_status",Context.MODE_PRIVATE);
        localIsland=new XiaomiLocalIslandCompat(context);
        if(Build.VERSION.SDK_INT>=26) {
            NotificationChannel channel=new NotificationChannel(CHANNEL,"课程实时状态",NotificationManager.IMPORTANCE_LOW);
            channel.setDescription("课程倒计时与实时卡片，不响铃、不振动；可独立关闭");
            channel.setSound(null,null);channel.enableVibration(false);channel.setShowBadge(false);
            manager.createNotificationChannel(channel);
        }
    }
    boolean allowed() {
        if(!manager.areNotificationsEnabled())return false;
        if(Build.VERSION.SDK_INT>=33 && context.checkSelfPermission("android.permission.POST_NOTIFICATIONS")!=android.content.pm.PackageManager.PERMISSION_GRANTED)return false;
        if(Build.VERSION.SDK_INT<26)return true;
        NotificationChannel channel=manager.getNotificationChannel(CHANNEL);
        return channel!=null && channel.getImportance()>NotificationManager.IMPORTANCE_NONE;
    }
    private int protocol() {
        try { return Settings.System.getInt(context.getContentResolver(),"notification_focus_protocol",0); }
        catch(RuntimeException ignored) { return 0; }
    }
    private boolean xiaomi() {
        String brand=(Build.MANUFACTURER+" "+Build.BRAND).toLowerCase(Locale.ROOT);
        return brand.contains("xiaomi")||brand.contains("redmi")||brand.contains("poco");
    }
    private boolean oppo() {
        String brand=(Build.MANUFACTURER+" "+Build.BRAND).toLowerCase(Locale.ROOT);
        return brand.contains("oppo")||brand.contains("oneplus")||brand.contains("realme");
    }
    // Documented Xiaomi provider call; false includes unapproved package/signature.
    private boolean focusAllowed() {
        if(!xiaomi() || protocol()<2)return false;
        try {
            Bundle input=new Bundle();input.putString("package",context.getPackageName());
            Bundle result=context.getContentResolver().call(Uri.parse("content://miui.statusbar.notification.public"),"canShowFocus",null,input);
            return result!=null && result.getBoolean("canShowFocus",false);
        } catch(RuntimeException ignored) { return false; }
    }
    private Boolean promotionPermission() {
        if(Build.VERSION.SDK_INT<36)return null;
        try { return (Boolean) NotificationManager.class.getMethod("canPostPromotedNotifications").invoke(manager); }
        catch(ReflectiveOperationException|RuntimeException|LinkageError ignored) { return null; }
    }
    private boolean promotionAllowed() {
        return Boolean.TRUE.equals(promotionPermission());
    }
    Map<String,Object> status() {
        Map<String,Object> status=new HashMap<>();
        Boolean permission=promotionPermission();
        boolean focus=focusAllowed(),promotion=Boolean.TRUE.equals(permission);
        status.put("liveChannelAllowed",allowed());
        if(permission!=null) status.put("livePromotionPermission",permission);
        status.put("liveProtocol",protocol());status.put("liveFocusAllowed",focus);
        status.put("livePromotionAllowed",promotion);status.put("liveAndroid",Build.VERSION.SDK_INT);
        status.put("liveVendor",xiaomi()?"xiaomi":oppo()?"oppo":"android");
        status.putAll(localIsland.status());
        String text;
        if(!allowed())text="课程实时状态通知未获允许，请检查通知权限与通知类别。";
        else if(focus)text="系统焦点通知开关已开"+(protocol()>=3?"（超级岛协议 "+protocol()+"）":"")+"；未经小米审核的应用需开启实验模式，实际呈现以本机为准。";
        else if(xiaomi())text=localIsland.enabled()?
            "本地兼容已开启，将尝试提交小米超级岛模板；请以本机实际显示为准。":
            "当前应用未获小米焦点通知授权，使用系统课程倒计时；可查看下方实验兼容模式。";
        else if(Build.VERSION.SDK_INT>=36)text=promotion?
            (oppo()?"可请求系统实时通知；是否显示为流体云由 ColorOS 决定。":"可请求系统实时通知，最终显示形态由系统决定。"):
            "系统尚未允许提升实时通知，保留普通课程倒计时。";
        else text=oppo()?"此系统使用普通课程倒计时。ColorOS 16 可尝试标准实时通知；更早版本流体云需厂商接入。":
            "此系统使用普通课程倒计时；Android 16 起可尝试标准实时通知。";
        status.put("liveDetail",text);
        status.put("liveError",failure);
        status.put("liveLastResult",diagnostics.getString("lastResult","尚未发送实时卡片"));
        status.put("liveVisible",isVisible(TAG,ID));
        return status;
    }
    Map<String,Object> setLocalIsland(boolean enabled) {return localIsland.setEnabled(enabled);}
    boolean localIslandEnabled() {return localIsland.enabled();}
    Map<String,Object> restoreLocalIsland() {localIsland.restoreIfNeeded();return localIsland.status();}
    static String phase(String phase) {
        switch(phase) { case "before":return "即将上课";case "ending":return "即将下课";case "ended":return "课程已结束";default:return "正在上课"; }
    }
    private String clock(long at) { return new java.text.SimpleDateFormat("HH:mm",Locale.CHINA).format(new Date(at)); }
    private PendingIntent open(String key) {
        Intent intent=context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
        if(intent==null)throw new IllegalStateException("No launcher");
        intent.setData(Uri.parse("ruqiclass://reminder/"+Uri.encode(key)));
        intent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP|Intent.FLAG_ACTIVITY_SINGLE_TOP);
        return PendingIntent.getActivity(context,0,intent,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
    }
    private PendingIntent dismiss(String key,boolean test,boolean explicit,long phaseUntil) {
        Intent intent=new Intent(context,ReminderReceiver.class).setAction(DISMISS)
            .setData(Uri.parse("ruqiclass://live-dismiss/"+Uri.encode(key)+"/"+explicit+"/"+phaseUntil))
            .putExtra("key",key).putExtra("test",test).putExtra("explicit",explicit).putExtra("phaseUntil",phaseUntil);
        return PendingIntent.getBroadcast(context,0,intent,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
    }
    boolean show(CourseLivePolicy.Snapshot snapshot,boolean first,boolean test) {
        if(!allowed())return false;
        long now=System.currentTimeMillis();
        CourseLivePolicy.Lesson lesson=snapshot.lesson;
        long expires=Math.min(snapshot.validUntil,test?lesson.end+10_000:snapshot.validUntil);
        if(now>=expires)return false;
        String state=phase(snapshot.phase), room=CourseLivePolicy.islandLocation(lesson.room);
        String times=clock(lesson.start)+"–"+clock(lesson.end);
        String details=state+" · "+times+(lesson.teacher.isEmpty()?"":"\n"+lesson.teacher);
        if(test)details="演示课程 · "+details;
        PendingIntent unpin=dismiss(lesson.key,test,true,expires);
        PendingIntent deleted=dismiss(lesson.key,test,false,expires);
        Notification.Builder builder=Build.VERSION.SDK_INT>=26?new Notification.Builder(context,CHANNEL):new Notification.Builder(context);
        builder.setSmallIcon(R.drawable.ic_course_reminder).setContentTitle(lesson.title)
            .setContentText(room+" · "+state)
            .setStyle(new Notification.BigTextStyle().bigText(room+"\n"+details))
            .setSubText(test?"课汐 · 实时卡片演示":state)
            .setContentIntent(open(lesson.key)).setDeleteIntent(deleted)
            .setOngoing(!"ended".equals(snapshot.phase)).setAutoCancel(false).setOnlyAlertOnce(true)
            .setColor(0xFF527FAE).setColorized(false).setCategory(Notification.CATEGORY_EVENT)
            .setVisibility(Notification.VISIBILITY_PRIVATE).setShowWhen(false)
            .addAction(new Notification.Action.Builder(Icon.createWithResource(context,R.drawable.ic_course_reminder),"收起本节",unpin).build());
        // Lock-screen privacy: no course name, room or teacher in the redacted version.
        Notification.Builder publicVersion=Build.VERSION.SDK_INT>=26?new Notification.Builder(context,CHANNEL):new Notification.Builder(context);
        builder.setPublicVersion(publicVersion.setSmallIcon(R.drawable.ic_course_reminder).setContentTitle("课汐 · 课程实时状态")
            .setContentText("解锁查看课程").setVisibility(Notification.VISIBILITY_PUBLIC).build());
        if(Build.VERSION.SDK_INT<26)builder.setPriority(Notification.PRIORITY_LOW);
        if(Build.VERSION.SDK_INT>=26)builder.setTimeoutAfter(Math.max(1,expires-now));
        if(!"ended".equals(snapshot.phase))builder.setWhen(snapshot.deadline).setShowWhen(true).setUsesChronometer(true).setChronometerCountDown(true);
        Notification ordinary=builder.build(), rendered=ordinary;
        boolean localAttempt=false;
        String result="已提交系统课程倒计时";
        try {
            boolean official=focusAllowed();
            if(!"ended".equals(snapshot.phase) && (official || (xiaomi() && localIsland.enabled()))) {
                Bundle extras=xiaomiExtras(snapshot,first,now,room,expires,first||!isVisible(test?TEST_TAG:TAG,test?TEST_ID:ID));
                rendered=Notification.Builder.recoverBuilder(context,ordinary).addExtras(extras).build();
                // canShowFocus reflects the user's focus-notification switch,
                // not Xiaomi's whitelist approval (no APP_ID in our manifest).
                // When the experimental mode is on, always use the local path.
                localAttempt=localIsland.enabled()||!official;
                result="已提交小米模板，实际显示由系统决定";
            } else if(!"ended".equals(snapshot.phase) && Build.VERSION.SDK_INT>=36) {
                rendered=prepareAndroid16(ordinary,room,state,snapshot);
                result=promotionAllowed()?"已请求系统实时通知，呈现以系统为准":"已提交实时样式，系统未允许提升";
            }
        } catch(ReflectiveOperationException|RuntimeException|LinkageError|JSONException exception) {
            failure="实时样式暂不可用，已回退系统倒计时";rendered=ordinary;result=failure;
        }
        try {
            if(localAttempt) {
                final Notification candidate=rendered;
                if(localIsland.post(() -> manager.notify(test?TEST_TAG:TAG,test?TEST_ID:ID,candidate)))
                    result="已通过本地兼容提交小米模板，是否显示超级岛请在本机确认";
                else {
                    manager.notify(test?TEST_TAG:TAG,test?TEST_ID:ID,ordinary);
                    result="本地兼容未完成，已回退系统课程倒计时";
                }
            } else manager.notify(test?TEST_TAG:TAG,test?TEST_ID:ID,rendered);
        } catch(RuntimeException|LinkageError exception) {
            if(rendered==ordinary)return false;
            try { manager.notify(test?TEST_TAG:TAG,test?TEST_ID:ID,ordinary);result="实时样式提交失败，已回退系统倒计时"; }
            catch(RuntimeException ignored) { return false; }
        }
        diagnostics.edit().putString("lastResult",result).apply();
        return true;
    }
    /** API36 PUBLIC methods; reflection avoids downloading a second compile SDK. */
    private Notification prepareAndroid16(Notification ordinary,String room,String state,CourseLivePolicy.Snapshot snapshot)
            throws ReflectiveOperationException {
        Notification.Builder builder=Notification.Builder.recoverBuilder(context,ordinary);
        Class<?> styleClass=Class.forName("android.app.Notification$ProgressStyle");
        Object style=styleClass.getConstructor().newInstance();
        styleClass.getMethod("setProgress",int.class).invoke(style,snapshot.progress);
        builder.setStyle((Notification.Style)style).setCategory("progress");
        builder.setContentText(room+" · "+state);
        // AOSP/Pixel: leave shortCriticalText unset so the status chip shows
        // the live chronometer. R13 ColorOS 16 (OPPO/OnePlus/realme): the
        // fluid-cloud capsule reads only shortCriticalText and never falls
        // back to the chronometer (it would show a hard-truncated title), so
        // give it a short static label that changes only at the existing
        // phase boundaries: no extra alarms, no per-minute updates.
        // Not verified on a ColorOS device (research/coloros_fluid_cloud.md).
        Bundle extras=new Bundle();extras.putBoolean("android.requestPromotedOngoing",true);
        if(oppo())extras.putString("android.shortCriticalText",colorOsChip(snapshot));
        return builder.addExtras(extras).build();
    }
    /** ColorOS capsule text: static, at most ~7 chars ("8:00上课", "9:35下课"). */
    private String colorOsChip(CourseLivePolicy.Snapshot snapshot) {
        return "before".equals(snapshot.phase)
            ? clock(snapshot.lesson.start)+"上课"
            : clock(snapshot.lesson.end)+"下课";
    }
    /** At most ~4 CJK chars fit the big island's left area: prefer a room number. */
    static String short4(String text) {
        String t=text==null?"":text.replaceAll("\\s+","");
        java.util.regex.Matcher room=java.util.regex.Pattern.compile("([A-Za-z]?\\d{1,2}-?\\d{2,4}[A-Za-z]?)$").matcher(t);
        if(room.find())return room.group(1);
        return t.codePointCount(0,t.length())<=4?t:t.substring(0,t.offsetByCodePoints(0,4));
    }
    /**
     * Xiaomi focus/island payload, following HyperOS template docs:
     * big island = icon + short text (left) and one timer or time (right);
     * the timer only before class and in the last 5 minutes; a static
     * "HH:mm 下课" during class (a 1:29:59 countdown is too wide); expanded
     * card carries a hint with countdown and the dismiss action; the always-
     * on display shows only the time (privacy). Field set verified against
     * the official template library; exact rendering still needs a device.
     */
    private Bundle xiaomiExtras(CourseLivePolicy.Snapshot snapshot,boolean first,long now,String room,long expires,boolean reopen) throws JSONException {
        CourseLivePolicy.Lesson lesson=snapshot.lesson;
        String phase=snapshot.phase, iconKey="miui.focus.pic_course";
        boolean before="before".equals(phase), ending="ending".equals(phase);
        String startClock=clock(lesson.start), endClock=clock(lesson.end);
        String shortTitle=ReminderPolicy.notificationText(lesson.title,8);
        JSONObject picture=new JSONObject().put("type",1).put("pic",iconKey);
        String left=before&&!lesson.room.isEmpty()?short4(lesson.room):short4(lesson.title);
        JSONObject leftText=new JSONObject().put("title",left).put("showHighlightColor",false);
        if(left.matches("[A-Za-z0-9-]+"))leftText.put("narrowFont",true);
        JSONObject digits;
        // This template's second hint column is narrow and cannot be resized.
        // Reserve the footer for time/action; the address has a full-width
        // primary line in baseInfo instead. Do not invent width/line fields.
        JSONObject hint=new JSONObject().put("type",2)
            .put("actionInfo",new JSONObject().put("action","miui.focus.action_dismiss"));
        if(before||ending) {
            long target=before?lesson.start:lesson.end;
            JSONObject timer=new JSONObject().put("timerType",-1).put("timerWhen",target)
                .put("timerTotal",now).put("timerSystemCurrent",now);
            digits=new JSONObject().put("timerInfo",timer).put("content",before?"上课":"下课").put("showHighlightColor",true);
            hint.put("content",before?"距上课":"距下课").put("timerInfo",timer);
        } else {
            digits=new JSONObject().put("digit",endClock).put("content","下课").put("showHighlightColor",false);
            hint.put("title",endClock).put("content","下课");
        }
        JSONObject big=new JSONObject()
            .put("imageTextInfoLeft",new JSONObject().put("type",1).put("picInfo",picture).put("textInfo",leftText))
            .put("sameWidthDigitInfo",digits);
        int rgb=lesson.color&0xFFFFFF;
        String light=String.format(Locale.ROOT,"#%06X",lighten(rgb,ending?0.45:0.55));
        JSONObject island=new JSONObject().put("islandProperty",1).put("islandOrder",false)
            .put("highlightColor",ending?"#F2B880":light)
            .put("islandTimeout",Math.max(1,(expires-now+999)/1000))
            .put("bigIslandArea",big).put("smallIslandArea",new JSONObject().put("picInfo",picture));
        // Text component 2: content is the small upper line; title is the
        // larger primary line. Keep the whole building + classroom address.
        // Teacher remains available in ordinary expanded notification details.
        JSONObject base=new JSONObject().put("type",2)
            .put("title",CourseLivePolicy.islandLocation(room))
            .put("content",lesson.title+" · 地点");
        String ticker=before?startClock+" 上课 · "+shortTitle:(ending?"即将下课 · ":"上课中 · ")+shortTitle;
        JSONObject focus=new JSONObject().put("protocol",1).put("business","course")
            .put("updatable",true).put("reopen",reopen?"reopen":"close").put("filterWhenNoPermission",false)
            .put("enableFloat",false).put("islandFirstFloat",first&&before)
            .put("timeout",Math.max(1,(expires-now+59_999)/60_000))
            .put("ticker",ticker).put("tickerPic",iconKey)
            .put("aodTitle",before?startClock+" 上课":endClock+" 下课").put("aodPic",iconKey)
            .put("picInfo",new JSONObject().put("type",1))
            .put("baseInfo",base).put("hintInfo",hint);
        if(protocol()>=3)focus.put("param_island",island);
        Bundle pictures=new Bundle();pictures.putParcelable(iconKey,courseIcon(lesson.color));
        Bundle extras=new Bundle();extras.putBundle("miui.focus.pics",pictures);
        Bundle actions=new Bundle();
        actions.putParcelable("miui.focus.action_dismiss",new Notification.Action.Builder(
            Icon.createWithResource(context,R.drawable.ic_course_reminder),"收起本节",
            dismiss(lesson.key,false,true,expires)).build());
        extras.putBundle("miui.focus.actions",actions);
        extras.putString("miui.focus.param",new JSONObject().put("param_v2",focus).toString());
        return extras;
    }
    private static int lighten(int rgb,double amount){
        int r=(rgb>>16)&255,g=(rgb>>8)&255,b=rgb&255;
        r=(int)Math.round(r+(255-r)*amount);g=(int)Math.round(g+(255-g)*amount);b=(int)Math.round(b+(255-b)*amount);
        return (r<<16)|(g<<8)|b;
    }
    /** 128px course-coloured rounded square with a white book glyph (Xiaomi asks >= 88px). */
    private Icon courseIcon(int color) {
        Bitmap bitmap=Bitmap.createBitmap(128,128,Bitmap.Config.ARGB_8888);
        Canvas canvas=new Canvas(bitmap);Paint paint=new Paint(Paint.ANTI_ALIAS_FLAG);
        paint.setColor(color|0xFF000000);canvas.drawRoundRect(4,4,124,124,36,36,paint);
        paint.setColor(Color.WHITE);paint.setStyle(Paint.Style.STROKE);paint.setStrokeWidth(6);paint.setStrokeCap(Paint.Cap.ROUND);
        canvas.drawRoundRect(36,30,92,98,8,8,paint);canvas.drawLine(48,30,48,98,paint);
        canvas.drawLine(60,50,80,50,paint);canvas.drawLine(60,64,80,64,paint);
        return Icon.createWithBitmap(bitmap);
    }
    boolean isVisible(String tag,int id) {
        for(android.service.notification.StatusBarNotification notification:manager.getActiveNotifications())
            if(id==notification.getId() && tag.equals(notification.getTag()))return true;
        return false;
    }
    void cancel() { manager.cancel(TAG,ID); }
    private PendingIntent testAlarm() {
        return PendingIntent.getBroadcast(context,7406,new Intent(context,ReminderReceiver.class).setAction(TEST),PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
    }
    boolean test() {
        if(!allowed())return false;
        long now=System.currentTimeMillis();
        diagnostics.edit().putLong("testStart",now+12_000).putLong("testEnd",now+42_000).commit();
        return updateTest();
    }
    boolean updateTest() {
        long start=diagnostics.getLong("testStart",0),end=diagnostics.getLong("testEnd",0),now=System.currentTimeMillis();
        if(start==0 || now>=end+10_000 || !allowed()) { cancelTest();return false; }
        CourseLivePolicy.Lesson lesson=new CourseLivePolicy.Lesson("preview","示例课程 · 实时演示","教学楼 A505","",start,end,0xFF527FAE);
        CourseLivePolicy.Snapshot snapshot=new CourseLivePolicy.Snapshot(lesson,now);
        boolean sent=show(snapshot,!isVisible(TEST_TAG,TEST_ID),true);
        if(!sent) { cancelTest();return false; }
        long next=now<start?start:now<end?end:end+10_000;
        try {
            if(Build.VERSION.SDK_INT<31 || alarms.canScheduleExactAlarms())alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,next,testAlarm());
            else alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,next,testAlarm());
        } catch(SecurityException ignored) { alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,next,testAlarm()); }
        return true;
    }
    void cancelTest() { alarms.cancel(testAlarm());manager.cancel(TEST_TAG,TEST_ID);diagnostics.edit().remove("testStart").remove("testEnd").apply(); }
}
