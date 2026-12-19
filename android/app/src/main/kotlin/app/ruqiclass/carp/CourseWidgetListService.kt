package app.ruqiclass.carp

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import org.json.JSONObject

class CourseWidgetListService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = HomeWidgetListFactory(applicationContext,
        intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,AppWidgetManager.INVALID_APPWIDGET_ID))
}

private class HomeWidgetListFactory(private val context: Context, private val id: Int) : RemoteViewsService.RemoteViewsFactory {
    private var rows = emptyList<JSONObject>()
    private var tableId = ""
    private var dark = false
    override fun onCreate() { onDataSetChanged() }
    override fun onDataSetChanged() {
        rows = emptyList()
        val cache = HomeWidgetData.read(context) ?: return
        if(!HomeWidgetData.matchesDatabase(context,cache)) return
        val table = HomeWidgetData.table(context,id,cache) ?: return
        val now = System.currentTimeMillis()
        if(HomeWidgetData.local(table.getString("validUntilLocal")) <= now || HomeWidgetData.local(table.getString("validFromLocal")) > now) return
        tableId = table.getString("id")
        dark = HomeWidgetData.dark(context,id,cache)
        rows = HomeWidgetRenderer.listCourses(HomeWidgetRenderer.courses(table, now).take(48), HomeWidgetRenderer.upcoming(context, id))
    }
    override fun onDestroy() { rows = emptyList() }
    override fun getCount() = rows.size
    override fun getViewAt(position: Int): RemoteViews? {
        val row = rows.getOrNull(position) ?: return null
        val cache = HomeWidgetData.read(context) ?: return null
        if(!HomeWidgetData.matchesDatabase(context,cache)) return null
        val now = System.currentTimeMillis()
        val views = RemoteViews(context.packageName,R.layout.widget_row)
        val design=HomeWidgetRenderer.selectedDesign(context,id)
        val options=AppWidgetManager.getInstance(context).getAppWidgetOptions(id)
        val w=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,310).coerceAtLeast(80).toFloat()
        val h=options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,310).coerceAtLeast(80).toFloat()
        val frame=HomeWidgetDesign.fit(w,h,"list")
        views.setImageViewBitmap(R.id.widget_row,HomeWidgetDesign.rowBitmap(context,row,design,dark,frame.width*268/310,now))
        views.setContentDescription(R.id.widget_row,HomeWidgetDesign.description(row,now))
        views.setOnClickFillInIntent(R.id.widget_row,Intent().putExtra("homeWidget",true).putExtra("timetableId",tableId)
            .putExtra("courseId",row.getString("courseId")).putExtra("originId",row.getString("originId"))
            .putExtra("date",row.getString("startLocal").take(10)))
        return views
    }
    override fun getLoadingView(): RemoteViews? = null
    override fun getViewTypeCount() = 1
    override fun getItemId(position: Int): Long = rows.getOrNull(position)?.optString("originId")?.hashCode()?.toLong() ?: position.toLong()
    override fun hasStableIds() = false
}
