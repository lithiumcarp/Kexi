package app.ruqiclass.carp

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

internal object HomeWidgetRenderer {
    /** R13: look a week ahead (matches homeWidgetHorizon in Dart). */
    const val HORIZON=7*24*3600_000L
    const val IDLE="未来 7 天暂无课程"
    fun ids(context: Context): List<Pair<Class<out CourseWidgetProvider>,IntArray>> {
        val manager=AppWidgetManager.getInstance(context)
        return listOf(CourseWidgetSmallProvider::class.java,CourseWidgetWideProvider::class.java,CourseWidgetListProvider::class.java)
            .map { it to manager.getAppWidgetIds(ComponentName(context,it)) }
    }
    fun courses(table: JSONObject,now: Long): List<JSONObject> {
        val source=table.optJSONArray("courses") ?: return emptyList()
        return (0 until source.length()).mapNotNull { i ->
            val course=source.optJSONObject(i) ?: return@mapNotNull null
            val start=runCatching { HomeWidgetData.local(course.getString("startLocal")) }.getOrNull() ?: return@mapNotNull null
            val end=runCatching { HomeWidgetData.local(course.getString("endLocal")) }.getOrNull() ?: return@mapNotNull null
            course.takeIf { end>now && end>start && start<=now+HORIZON }
        }.sortedBy { it.getString("startLocal") }
    }

    fun listCourses(available: List<JSONObject>, upcoming: Boolean): List<JSONObject> {
        if (upcoming || available.isEmpty()) return available
        val firstDay = available.first().getString("startLocal").take(10)
        return available.takeWhile { it.getString("startLocal").startsWith(firstDay) }
    }

    fun upcoming(context: Context, id: Int) = HomeWidgetData.prefs(context).getBoolean("upcoming_$id", false)

    fun time(course: JSONObject)=HomeWidgetDesign.time(course)
    fun day(course: JSONObject,now: Long): String {
        val value=course.optString("startLocal").take(10)
        val fmt=SimpleDateFormat("yyyy-MM-dd",Locale.US).apply { isLenient=false }
        val today=fmt.format(Date(now))
        if(value==today) return "今天"
        // R13: within the week say 明天/后天/周X; the date only beyond that.
        val days=runCatching {
            val utc=SimpleDateFormat("yyyy-MM-dd",Locale.US).apply { isLenient=false;timeZone=java.util.TimeZone.getTimeZone("UTC") }
            (utc.parse(value)!!.time-utc.parse(today)!!.time)/86_400_000L
        }.getOrNull() ?: return value.drop(5).replace("-","月")+"日"
        return when(days) {
            1L -> "明天"
            2L -> "后天"
            in 3L..6L -> runCatching {
                val c=java.util.Calendar.getInstance().apply { time=fmt.parse(value)!! }
                "周"+"日一二三四五六"[c.get(java.util.Calendar.DAY_OF_WEEK)-1]
            }.getOrDefault(value.drop(5).replace("-","月")+"日")
            else -> value.drop(5).replace("-","月").trimStart('0')+"日"
        }
    }
    fun selectedDesign(context: Context,id: Int)=HomeWidgetDesign.design(HomeWidgetData.prefs(context).getString("design_$id","countdown"))
    fun weekLabel(table: JSONObject?,now: Long): String? = runCatching {
        val first=table?.optString("termFirstMondayLocal").orEmpty().take(10)
        val total=table?.optInt("termTotalWeeks",0) ?: 0
        if(first.isEmpty() || total<1)return@runCatching null
        val utc=SimpleDateFormat("yyyy-MM-dd",Locale.US).apply { isLenient=false;timeZone=java.util.TimeZone.getTimeZone("UTC") }
        val today=SimpleDateFormat("yyyy-MM-dd",Locale.US).format(Date(now))
        val days=(utc.parse(today)!!.time-utc.parse(first)!!.time)/86_400_000L
        if(days<0 || days>=total*7L)null else "第 ${days/7+1} 教学周"
    }.getOrNull()
    fun size(provider: Class<out CourseWidgetProvider>)=when(provider) {
        CourseWidgetWideProvider::class.java -> "wide"
        CourseWidgetListProvider::class.java -> "list"
        else -> "small"
    }
    @Synchronized fun updateAll(context: Context,initialId: Int?=null) {
        val manager=AppWidgetManager.getInstance(context)
        val initialProvider=initialId?.let { manager.getAppWidgetInfo(it)?.provider }
        val providers=ids(context).map { (provider,ids) -> provider to
            if(initialId!=null && initialProvider==ComponentName(context,provider) && initialId !in ids) ids+initialId else ids }
        val hasWidgets = providers.any { it.second.isNotEmpty() }
        if (Build.VERSION.SDK_INT >= 31) {
            HomeWidgetColorUpdates.setListening(context.applicationContext, hasWidgets && HomeWidgetDesign.dynamicEnabled(context))
        }
        if (!hasWidgets) { HomeWidgetData.schedule(context,System.currentTimeMillis(),null);return }
        val cache=HomeWidgetData.read(context)
        val valid=cache!=null && HomeWidgetData.matchesDatabase(context,cache)
        val now=System.currentTimeMillis()
        var boundary: Long?=null
        fun mark(value: Long) { if(value>now && (boundary==null || value<boundary!!)) boundary=value }
        for((provider,ids) in providers) for(id in ids) {
            val table=if(valid)HomeWidgetData.table(context,id,cache!!) else null
            val fixed=HomeWidgetData.prefs(context).getString("table_$id","").orEmpty()
            val usable=table!=null && runCatching {
                HomeWidgetData.local(table.getString("validFromLocal"))<=now && HomeWidgetData.local(table.getString("validUntilLocal"))>now
            }.getOrDefault(false)
            val tableId=table?.optString("id") ?: fixed
            val message=when {
                valid && fixed.isNotEmpty() && table==null -> "重新选择绑定课表"
                !usable -> "打开课汐更新课表"
                else -> IDLE
            }
            val available=if(usable)courses(table!!,now).take(48) else emptyList()
            val design=selectedDesign(context,id)
            val kind=size(provider)
            val upcoming = upcoming(context, id)
            val dark=HomeWidgetData.dark(context,id,cache)
            if(usable) {
                mark(HomeWidgetData.local(table!!.getString("validUntilLocal")))
                available.forEach {
                    mark(HomeWidgetData.local(it.getString("startLocal")))
                    mark(HomeWidgetData.local(it.getString("endLocal")))
                    mark(HomeWidgetData.local(it.getString("startLocal"))-HORIZON)
                }
                // RTC is deliberately non-wakeup; no service or exact-alarm permission.
                if (kind == "small" && design != "agenda" && available.firstOrNull()?.let { HomeWidgetDesign.isToday(it, now) } == true) {
                    mark(HomeWidgetDesign.nextCounterChange(available.first(), now))
                }
                // Preserve entry into the 7-day window without reparsing the whole cache.
                val end=SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss",Locale.US).format(Date(now+HORIZON))
                val source=table.optJSONArray("courses")
                if(source!=null) (0 until source.length()).mapNotNull { source.optJSONObject(it)?.optString("startLocal")?.takeIf { value->value>end } }
                    .minOrNull()?.let { value -> runCatching { mark(HomeWidgetData.local(value)-HORIZON) } }
            }
            val options=manager.getAppWidgetOptions(id)
            val minW=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,148).coerceAtLeast(80).toFloat()
            val minH=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,148).coerceAtLeast(80).toFloat()
            val maxW=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH,minW.toInt()).coerceAtLeast(80).toFloat()
            val maxH=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,minH.toInt()).coerceAtLeast(80).toFloat()
            @Suppress("DEPRECATION")
            val exact=if(Build.VERSION.SDK_INT>=31) options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
                ?.filter { it.width.isFinite() && it.height.isFinite() && it.width>=80 && it.height>=80 }?.distinct()?.take(4) else null
            val variants=if(!exact.isNullOrEmpty())exact.size else 2
            fun render(w: Float,h: Float)=render(context,id,kind,design,dark,w,h,available,now,tableId,message,HomeWidgetDesign.edgeBudget(context,variants),weekLabel(table,now),upcoming)
            val result=if(Build.VERSION.SDK_INT>=31 && !exact.isNullOrEmpty()) RemoteViews(exact.associateWith { render(it.width,it.height) })
                else RemoteViews(render(maxW,minH),render(minW,maxH))
            manager.updateAppWidget(id,result)
            if(kind=="list") {
                @Suppress("DEPRECATION")
                manager.notifyAppWidgetViewDataChanged(id,R.id.widget_courses)
            }
        }
        HomeWidgetData.schedule(context,now,boundary)
    }
    fun render(context: Context,id: Int,kind: String,design: String,dark: Boolean,hostWidth: Float,hostHeight: Float,
               available: List<JSONObject>,now: Long,tableId: String,message: String,maxEdge: Int,footer: String?=null,upcoming: Boolean=false): RemoteViews {
        val frame=HomeWidgetDesign.fit(hostWidth,hostHeight,kind)
        val visible = if (kind == "list") listCourses(available, upcoming) else available
        val views=RemoteViews(context.packageName,if(kind=="list")R.layout.widget_list else if(kind=="wide")R.layout.widget_wide else R.layout.widget_small)
        val bitmap=HomeWidgetDesign.draw(context,kind,design,dark,frame.width,frame.height,visible,now,message,kind=="list",maxEdge,footer=footer,upcoming=upcoming)
        views.setImageViewBitmap(R.id.widget_surface,bitmap)
        if(Build.VERSION.SDK_INT>=31) {
            views.setViewLayoutWidth(R.id.widget_card,frame.width,TypedValue.COMPLEX_UNIT_DIP)
            views.setViewLayoutHeight(R.id.widget_card,frame.height,TypedValue.COMPLEX_UNIT_DIP)
        } else {
            fun px(v: Float)=(v*context.resources.displayMetrics.density).toInt()
            val x=px((hostWidth-frame.width)/2);val y=px((hostHeight-frame.height)/2)
            views.setViewPadding(R.id.widget_host,x,y,x,y)
        }
        views.setOnClickPendingIntent(R.id.widget_root,HomeWidgetData.pending(context,id,tableId))
        val first=available.firstOrNull()
        if(kind=="list") {
            val factor=frame.width/310f*context.resources.displayMetrics.density
            // Exactly three regular rows; avoid a stray sliver of the fourth above the footer.
            views.setViewPadding(R.id.widget_list_region,(21*factor).toInt(),(90.2f*factor).toInt(),(21*factor).toInt(),kotlin.math.ceil(49.8f*factor).toInt())
            views.setViewVisibility(R.id.widget_list_region,if(visible.isEmpty())View.GONE else View.VISIBLE)
            views.setContentDescription(R.id.widget_root,if(first==null)message else "课汐，${visible.size} 节课程，轻触查看课表")
            if(visible.isNotEmpty()) {
                val adapter=Intent(context,CourseWidgetListService::class.java).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,id)
                    .setData(android.net.Uri.parse("ruqiclass-widget://list/$id"))
                views.setRemoteAdapter(R.id.widget_courses,adapter)
                val template=HomeWidgetData.launch(context,tableId).setData(android.net.Uri.parse("ruqiclass-widget://row/$id"))
                val flags=PendingIntent.FLAG_UPDATE_CURRENT or if(Build.VERSION.SDK_INT>=31)PendingIntent.FLAG_MUTABLE else 0
                views.setPendingIntentTemplate(R.id.widget_courses,PendingIntent.getActivity(context,id,template,flags))
            }
        } else {
            views.setOnClickPendingIntent(R.id.widget_panel,HomeWidgetData.pending(context,id,tableId,first))
            views.setContentDescription(R.id.widget_panel,first?.let { HomeWidgetDesign.description(it,now) } ?: message)
            val second=available.getOrNull(1)
            val split = kind == "wide" && !HomeWidgetDesign.compact(kind, frame, context.resources.configuration.fontScale) && second != null
            views.setViewVisibility(R.id.widget_next_panel,if(split)View.VISIBLE else View.GONE)
            if(split) {
                views.setOnClickPendingIntent(R.id.widget_next_panel,HomeWidgetData.pending(context,id+1_000_000,tableId,second))
                views.setContentDescription(R.id.widget_next_panel,HomeWidgetDesign.description(second!!,now))
            }
        }
        return views
    }
}
