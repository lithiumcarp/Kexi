package app.ruqiclass.carp;
import android.app.Activity;
import android.os.Bundle;
import android.widget.TextView;
import java.io.File;
import org.json.JSONObject;

/** Debug only, DUMP-protected. Checks real SDK/Binder setup; never calls begin(). */
public final class IslandProbeActivity extends Activity {
    @Override public void onCreate(Bundle saved){super.onCreate(saved);
        TextView text=new TextView(this);text.setText("Checking native Shizuku service");setContentView(text);
        new Thread(()->{
            JSONObject report=new JSONObject();IslandShizukuClient.Session session=null;
            try {
                report.put("authorized",IslandShizukuClient.authorized());
                session=IslandShizukuClient.connect(getApplicationContext());
                Bundle info=session.guard.inspect();report.put("guardIpc",true);
                report.put("ok",info.getBoolean("ok"));report.put("reason",info.getString("reason"));
                report.put("pending",info.getBoolean("pending"));
            }catch(Exception e){try{report.put("error",e.getClass().getSimpleName()+": "+e.getMessage());}catch(Exception ignored){}}
            finally{if(session!=null)session.close(true);}
            try(java.io.FileOutputStream out=new java.io.FileOutputStream(new File(getFilesDir(),"island281_probe.json"))){out.write(report.toString().getBytes(java.nio.charset.StandardCharsets.UTF_8));}catch(Exception ignored){}
            runOnUiThread(()->text.setText(report.toString()));
        },"island-probe").start();
    }
}
