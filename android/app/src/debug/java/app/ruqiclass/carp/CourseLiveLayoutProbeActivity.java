package app.ruqiclass.carp;

import android.app.Activity;
import android.app.Notification;
import android.os.Bundle;
import android.widget.TextView;
import org.json.JSONObject;
import java.io.File;
import java.io.FileOutputStream;
import java.lang.reflect.Method;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Set;

/** Debug-only, DUMP-protected payload probe. Does not publish notifications,
 * change user schedules, request permissions, or start the Shizuku route. */
public final class CourseLiveLayoutProbeActivity extends Activity {
    private static void require(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        TextView view=new TextView(this);setContentView(view);
        JSONObject report=new JSONObject();
        try {
            CourseLiveNotifications notifications=new CourseLiveNotifications(this);
            Method build=CourseLiveNotifications.class.getDeclaredMethod("xiaomiExtras",
                CourseLivePolicy.Snapshot.class,boolean.class,long.class,String.class,long.class,boolean.class);
            build.setAccessible(true);
            long start=System.currentTimeMillis()+120000, end=start+1800000;
            String[] rooms={"7号楼 A605","东校区 · 7号教学楼 A605",
                "大学城校区 · 综合实验楼 B座 1206 多媒体教室","南区综合楼二楼报告厅","实验区🧪第二教学楼","", " \n7号楼　 A605  "};
            int checks=0;
            for(String room:rooms) for(long now:new long[]{start-60000,start+60000,end-60000}) {
                CourseLivePolicy.Lesson lesson=new CourseLivePolicy.Lesson("probe","大学英语（一）1",room,"示例老师",start,end,0xff527fae);
                CourseLivePolicy.Snapshot snapshot=CourseLivePolicy.select(List.of(lesson),Set.of(),now,"");
                Bundle extras=(Bundle)build.invoke(notifications,snapshot,false,now,room,snapshot.validUntil,true);
                JSONObject focus=new JSONObject(extras.getString("miui.focus.param")).getJSONObject("param_v2");
                JSONObject base=focus.getJSONObject("baseInfo"), hint=focus.getJSONObject("hintInfo");
                require(base.getInt("type")==2,"keep supported text component");
                require(base.getString("title").equals(CourseLivePolicy.islandLocation(room)),"full location in primary area");
                require(base.getString("content").contains(lesson.title),"course identity retained");
                require(!hint.has("subTitle")&&!hint.has("subContent"),"no narrow location column");
                require(hint.getJSONObject("actionInfo").getString("action").equals("miui.focus.action_dismiss"),"dismiss reference preserved");
                Bundle actions=extras.getBundle("miui.focus.actions");
                Notification.Action action=actions.getParcelable("miui.focus.action_dismiss");
                require(action!=null&&action.actionIntent!=null,"real dismiss pending intent");
                if(snapshot.phase.equals("before")||snapshot.phase.equals("ending")) {
                    require(hint.getJSONObject("timerInfo").getLong("timerWhen")==snapshot.deadline,"countdown deadline");
                } else require(hint.has("title")&&!hint.has("timerInfo"),"in-class end clock");
                require(focus.getBoolean("updatable")&&!focus.getBoolean("enableFloat"),"no repeated popups");
                checks++;
            }
            report.put("ok",true).put("payloadCases",checks);
        } catch(Throwable error) {
            try { report.put("ok",false).put("error",error.toString()); } catch(Exception ignored) {}
        }
        try(FileOutputStream out=new FileOutputStream(new File(getFilesDir(),"live_location_probe.json"))) {
            out.write(report.toString().getBytes(StandardCharsets.UTF_8));
        } catch(Exception ignored) {}
        view.setText(report.toString());
    }
}
