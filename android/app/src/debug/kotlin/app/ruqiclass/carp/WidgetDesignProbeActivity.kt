package app.ruqiclass.carp

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Bundle
import android.view.View
import android.widget.FrameLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** Debug APK only. Synthetic local fixtures; never compiled into the release. */
class WidgetDesignProbeActivity:Activity() {
    override fun onCreate(state:Bundle?) {
        super.onCreate(state)
        val result=TextView(this).apply { text="Rendering widget checks…";textSize=20f;setPadding(24,48,24,24) }
        setContentView(ScrollView(this).apply{addView(result)})
        val app=applicationContext
        HomeWidgetWork.execute {
            val folder=File(app.filesDir,"widget268").apply{mkdirs()}
            val report=JSONObject();val cases=JSONArray();val now=HomeWidgetDesign.demoNow()
            fun save(bitmap:Bitmap,name:String) {
                File(folder,"$name.png").outputStream().use{bitmap.compress(Bitmap.CompressFormat.PNG,100,it)}
                check(android.graphics.Color.alpha(bitmap.getPixel(0,0))==0){"Opaque top-left: $name"}
                check(android.graphics.Color.alpha(bitmap.getPixel(bitmap.width-1,0))==0){"Opaque top-right: $name"}
                check(android.graphics.Color.alpha(bitmap.getPixel(0,bitmap.height-1))==0){"Opaque bottom-left: $name"}
                check(android.graphics.Color.alpha(bitmap.getPixel(bitmap.width-1,bitmap.height-1))==0){"Opaque bottom-right: $name"}
                cases.put(JSONObject().put("name",name).put("width",bitmap.width).put("height",bitmap.height).put("bytes",bitmap.byteCount))
                bitmap.recycle()
            }
            try {
                val fixture = HomeWidgetDesign.demo(now)
                fixture.first().put("room","东校区综合实验教学楼北区A505")
                val tomorrow = JSONObject(fixture.last().toString())
                    .put("startLocal","2026-10-25T09:20:00").put("endLocal","2026-10-25T10:00:00")
                check(HomeWidgetRenderer.listCourses(fixture + tomorrow,false) == fixture)
                check(HomeWidgetRenderer.listCourses(fixture + tomorrow,true).size == 4)
                check(HomeWidgetRenderer.listCourses(listOf(tomorrow),false) == listOf(tomorrow))
                for (dark in listOf(false,true)) {
                    val palette = HomeWidgetDesign.palette("countdown",dark,app)
                    fun contrast(a: Int,b: Int): Double {
                        val first = android.graphics.Color.luminance(a).toDouble() + .05
                        val second = android.graphics.Color.luminance(b).toDouble() + .05
                        return maxOf(first,second)/minOf(first,second)
                    }
                    check(contrast(palette.roomInk,palette.roomSurface) >= 4.5)
                    check(contrast(palette.ink,palette.bg) >= 4.5)
                }
                report.put("scopeAndContrast","PASS")
                for(kind in listOf("small","wide","list")) for(design in HomeWidgetDesign.designs) for(dark in listOf(false,true)) {
                    val b=HomeWidgetDesign.base(kind)
                    save(HomeWidgetDesign.draw(app,kind,design,dark,b.width,b.height,HomeWidgetDesign.demo(now),now,fontScale=1f,footer="第 7 教学周"),"$design-$kind-${if(dark)"dark" else "light"}")
                }
                for (kind in listOf("small","wide","list")) {
                    val b = HomeWidgetDesign.base(kind)
                    save(HomeWidgetDesign.draw(app,kind,"countdown",true,b.width,b.height,fixture,now,fontScale=1f,
                        footer="第 7 教学周"),"long-location-$kind")
                }
                for(design in HomeWidgetDesign.designs) {
                    val long=HomeWidgetDesign.demo(now)
                    long.first().put("title","思想道德与法治（专业基础课程）").put("room","七号教学楼东区 A505")
                    save(HomeWidgetDesign.draw(app,"small",design,false,148f,148f,long,now,fontScale=1f),"$design-long")
                    save(HomeWidgetDesign.draw(app,"small",design,true,148f,148f,long,now,fontScale=2f),"$design-large-text")
                    save(HomeWidgetDesign.draw(app,"small",design,false,148f,148f,emptyList(),now,fontScale=1f),"$design-empty")
                    val missing=HomeWidgetDesign.demo(now)
                    missing.first().put("title","早读").put("room","")
                    save(HomeWidgetDesign.draw(app,"small",design,false,148f,148f,missing,now,fontScale=1f),"$design-no-room")
                    val tomorrow=now+14*3600000L
                    val course=JSONObject().put("title","早读").put("room","7号教学楼东区 A505")
                      .put("startLocal",java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss",java.util.Locale.CHINA).format(java.util.Date(tomorrow)))
                      .put("endLocal",java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss",java.util.Locale.CHINA).format(java.util.Date(tomorrow+1800000)))
                    save(HomeWidgetDesign.draw(app,"small",design,false,148f,148f,listOf(course),now,fontScale=1f),"$design-14-hours")
                }
                for(kind in listOf("small","wide","list")) for(w in listOf(110f,148f,220f,340f,500f)) for(h in listOf(90f,148f,250f,390f,620f)) {
                    val f=HomeWidgetDesign.fit(w,h,kind);val ratio=if(kind=="wide")310f/148f else 1f
                    check(f.width<=w+.01f && f.height<=h+.01f){"Host overflow"}
                    check(kotlin.math.abs(f.width/f.height-ratio)<.0001f){"Stretched card"}
                }
                for(design in HomeWidgetDesign.designs) {
                    save(HomeWidgetDesign.draw(app,"small",design,false,110f,110f,HomeWidgetDesign.demo(now),now,fontScale=1f),"$design-narrow")
                }
                report.put("geometryCases",75).put("cases",cases).put("status","PASS")
            } catch(error:Throwable){report.put("status","FAIL").put("error",error.toString())}
            File(folder,"render-report.json").writeText(report.toString(2))
            HomeWidgetWork.main {
                try {
                    for(kind in listOf("small","wide")) for(host in listOf(220f to 330f,330f to 220f)) {
                        val rv=HomeWidgetRenderer.render(this,-268,kind,"countdown",false,host.first,host.second,HomeWidgetDesign.demo(now),now,"synthetic","",768)
                        val view=rv.apply(this,FrameLayout(this))
                        if (kind == "wide") {
                            val frame = HomeWidgetDesign.fit(host.first,host.second,kind)
                            val next = view.findViewById<View>(R.id.widget_next_panel)
                            check((next.visibility == View.VISIBLE) == !HomeWidgetDesign.compact(kind,frame,resources.configuration.fontScale))
                        }
                        val density=resources.displayMetrics.density
                        val w=(host.first*density).toInt();val h=(host.second*density).toInt()
                        view.measure(View.MeasureSpec.makeMeasureSpec(w,View.MeasureSpec.EXACTLY),View.MeasureSpec.makeMeasureSpec(h,View.MeasureSpec.EXACTLY));view.layout(0,0,w,h)
                        val bitmap=Bitmap.createBitmap(w,h,Bitmap.Config.ARGB_8888);view.draw(Canvas(bitmap))
                        File(folder,"host-$kind-${host.first.toInt()}x${host.second.toInt()}.png").outputStream().use{bitmap.compress(Bitmap.CompressFormat.PNG,100,it)}
                        bitmap.recycle()
                    }
                    report.put("remoteViews","PASS")
                } catch(error:Throwable){report.put("remoteViews","FAIL").put("remoteViewsError",error.toString())}
                File(folder,"render-report.json").writeText(report.toString(2));result.text=report.toString(2)
            }
        }
    }
}
