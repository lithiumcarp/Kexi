package app.ruqiclass.carp

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.os.Build
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

open class CourseWidgetProvider : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        val app = context.applicationContext
        HomeWidgetWork.execute(rejected = { pending.finish() }) {
            try {
                if(intent.action == HomeWidgetPin.ACTION) HomeWidgetPin.confirmed(app,intent)
                else super.onReceive(app, intent)
            }
            finally { pending.finish() }
        }
    }
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = HomeWidgetRenderer.updateAll(context)
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) = HomeWidgetRenderer.updateAll(context)
    override fun onDeleted(context: Context, ids: IntArray) {
        HomeWidgetData.prefs(context).edit().apply { for (id in ids) { remove("table_$id"); remove("theme_$id"); remove("design_$id"); remove("upcoming_$id") } }.apply()
        HomeWidgetRenderer.updateAll(context)
    }
    override fun onDisabled(context: Context) = HomeWidgetRenderer.updateAll(context)
    override fun onRestored(context: Context, oldIds: IntArray, newIds: IntArray) {
        val prefs = HomeWidgetData.prefs(context)
        prefs.edit().apply {
            for (i in oldIds.indices) {
                putString("table_${newIds[i]}", prefs.getString("table_${oldIds[i]}", ""))
                putString("theme_${newIds[i]}", prefs.getString("theme_${oldIds[i]}", "app"))
                putString("design_${newIds[i]}", HomeWidgetDesign.design(prefs.getString("design_${oldIds[i]}", "countdown")))
                putBoolean("upcoming_${newIds[i]}", HomeWidgetRenderer.upcoming(context,oldIds[i]))
                remove("table_${oldIds[i]}"); remove("theme_${oldIds[i]}"); remove("design_${oldIds[i]}"); remove("upcoming_${oldIds[i]}")
            }
        }.apply()
        HomeWidgetRenderer.updateAll(context)
    }
}
class CourseWidgetSmallProvider : CourseWidgetProvider()
class CourseWidgetWideProvider : CourseWidgetProvider()
class CourseWidgetListProvider : CourseWidgetProvider()

class HomeWidgetRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        HomeWidgetWork.execute(rejected = { pending.finish() }) {
            try { HomeWidgetRenderer.updateAll(context.applicationContext) }
            finally { pending.finish() }
        }
    }
}

