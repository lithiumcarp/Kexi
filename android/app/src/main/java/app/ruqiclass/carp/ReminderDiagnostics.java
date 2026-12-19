package app.ruqiclass.carp;
import android.content.Context;
import android.util.AtomicFile;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** Small local operational log. No course names, rooms, credentials or cloud backup. */
final class ReminderDiagnostics {
    private final AtomicFile file;
    ReminderDiagnostics(Context c){file=new AtomicFile(new File(c.getNoBackupFilesDir(),"reminder_diagnostics_v1.json"));}
    private JSONArray read() throws Exception {
        if(!file.getBaseFile().exists())return new JSONArray();
        try(InputStream input=file.openRead();ByteArrayOutputStream out=new ByteArrayOutputStream()) {
            byte[] b=new byte[2048];int n;while((n=input.read(b))!=-1){out.write(b,0,n);if(out.size()>65536)throw new IOException("Log too large");}
            return new JSONArray(out.toString("UTF-8"));
        }
    }
    void add(String result,Long planned,String detail) {
        try {
            JSONArray old;try{old=read();}catch(Exception ignored){old=new JSONArray();}
            JSONArray rows=new JSONArray();for(int i=Math.max(0,old.length()-49);i<old.length();i++)rows.put(old.get(i));
            JSONObject row=new JSONObject().put("at",System.currentTimeMillis()).put("result",result)
                .put("detail",detail==null?"":detail).put("planned",planned==null?JSONObject.NULL:planned);
            rows.put(row);
            FileOutputStream output=null;
            try{output=file.startWrite();output.write(rows.toString().getBytes(StandardCharsets.UTF_8));file.finishWrite(output);}
            catch(Exception e){if(output!=null)file.failWrite(output);}
        }catch(Exception ignored){/* Logging must never prevent a reminder. */}
    }
    List<Map<String,Object>> rows() {
        List<Map<String,Object>> result=new ArrayList<>();
        try{JSONArray rows=read();for(int i=rows.length()-1;i>=0;i--){JSONObject r=rows.getJSONObject(i);Map<String,Object> item=new HashMap<>();
            item.put("at",r.getLong("at"));item.put("result",r.getString("result"));item.put("detail",r.optString("detail",""));
            item.put("planned",r.isNull("planned")?null:r.getLong("planned"));result.add(item);}}
        catch(Exception ignored){}return result;
    }
}
