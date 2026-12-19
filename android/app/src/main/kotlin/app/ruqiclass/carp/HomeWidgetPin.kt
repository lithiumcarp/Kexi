package app.ruqiclass.carp

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import java.util.UUID

/** A launcher acceptance is a request, never proof that a widget was placed. */
internal object HomeWidgetPin {
    const val ACTION = "app.ruqiclass.carp.WIDGET_PIN_CONFIRMED"
    private val pendingFields = listOf("pin_time_", "pin_table_", "pin_theme_", "pin_size_", "pin_design_", "pin_upcoming_")
    fun provider(size: String): Class<out CourseWidgetProvider> = when(size) {
        "small" -> CourseWidgetSmallProvider::class.java
        "wide" -> CourseWidgetWideProvider::class.java
        "list" -> CourseWidgetListProvider::class.java
        else -> throw IllegalArgumentException("Unknown widget size")
    }
    fun request(context: Context, size: String, table: String, theme: String, design: String, upcoming: Boolean): Boolean {
        if(Build.VERSION.SDK_INT < 26) return false
        val manager = AppWidgetManager.getInstance(context)
        if(!manager.isRequestPinAppWidgetSupported) return false
        val target = provider(size)
        val token = UUID.randomUUID().toString()
        val prefs = HomeWidgetData.prefs(context)
        // Expire abandoned requests without discarding a still-valid callback.
        val now = System.currentTimeMillis()
        prefs.edit().apply {
            prefs.all.keys.filter { it.startsWith("pin_time_") }.forEach { key ->
                if(now - prefs.getLong(key,0) > 24 * 3600_000L) {
                    val old = key.removePrefix("pin_time_")
                    for(prefix in pendingFields) remove(prefix + old)
                }
            }
            putLong("pin_time_$token",now); putString("pin_table_$token",table)
            putString("pin_theme_$token",theme); putString("pin_size_$token",size)
            putString("pin_design_$token",HomeWidgetDesign.design(design))
            putBoolean("pin_upcoming_$token",upcoming)
            putString("pin_last_token",token)
            putString("pin_state","waiting")
        }.commit()
        val intent = Intent(context,target).setAction(ACTION)
            .setData(Uri.parse("ruqiclass-widget://pin/$token"))
        // The launcher fills EXTRA_APPWIDGET_ID into this explicit callback.
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            if(Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
        val callback = PendingIntent.getBroadcast(context,0,intent,flags)
        val accepted = try {
            manager.requestPinAppWidget(ComponentName(context,target),null,callback)
        } catch(error: Exception) {
            discard(context,token); throw error
        }
        if(!accepted) discard(context,token)
        return accepted
    }
    private fun discard(context: Context, token: String) {
        HomeWidgetData.prefs(context).edit().apply {
            for(prefix in pendingFields) remove(prefix + token)
            putString("pin_state","unsupported")
        }.commit()
    }
    fun confirmed(context: Context, intent: Intent) {
        val token = intent.data?.takeIf { it.scheme == "ruqiclass-widget" && it.host == "pin" }?.lastPathSegment ?: return
        val prefs = HomeWidgetData.prefs(context)
        val time = prefs.getLong("pin_time_$token",0)
        if(time == 0L || System.currentTimeMillis() - time > 24 * 3600_000L) return
        val size = prefs.getString("pin_size_$token",null) ?: return
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,AppWidgetManager.INVALID_APPWIDGET_ID)
        val manager = AppWidgetManager.getInstance(context)
        if(id == AppWidgetManager.INVALID_APPWIDGET_ID || manager.getAppWidgetInfo(id)?.provider != ComponentName(context,provider(size))) return
        synchronized(HomeWidgetData.lock) {
            if(!prefs.contains("pin_time_$token")) return
            prefs.edit().apply {
                putString("table_$id",prefs.getString("pin_table_$token",""))
                putString("theme_$id",prefs.getString("pin_theme_$token","app"))
                putString("design_$id",HomeWidgetDesign.design(prefs.getString("pin_design_$token","countdown")))
                putBoolean("upcoming_$id",prefs.getBoolean("pin_upcoming_$token",false))
                for(prefix in pendingFields) remove(prefix + token)
                putString("pin_state","confirmed"); putInt("pin_confirmed_id",id)
                putString("pin_confirmed_token",token)
                putLong("pin_confirmed_at",System.currentTimeMillis())
            }.commit()
        }
        HomeWidgetRenderer.updateAll(context)
    }
}
