package app.ruqiclass.carp

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import android.util.AtomicFile
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Locale

/** Resolved local cache only: never creates a Flutter engine or performs network I/O. */
class HomeWidgetController(context: Context) {
    private val context = context.applicationContext
    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        try {
            when (call.method) {
                "publish" -> HomeWidgetWork.result(result) {
                    val input = JSONObject(call.arguments as Map<*, *>)
                    require(input.getInt("schema") == 1)
                    val bytes = input.toString().toByteArray(Charsets.UTF_8)
                    require(bytes.size <= 8 * 1024 * 1024) { "Widget cache exceeds limit" }
                    val tables = input.getJSONArray("tables")
                    require(tables.length() <= 64)
                    var count = 0
                    for (i in 0 until tables.length()) count += tables.getJSONObject(i).getJSONArray("courses").length()
                    require(count <= 8192)
                    // Both the publish transaction and each render check database truth.
                    synchronized(HomeWidgetData.lock) {
                        require(HomeWidgetData.matchesDatabase(context, input)) { "Stale widget revision" }
                        val file = HomeWidgetData.file(context)
                        val stream = file.startWrite()
                        try { stream.write(bytes); file.finishWrite(stream) }
                        catch (error: Exception) { file.failWrite(stream); throw error }
                    }
                    HomeWidgetRenderer.updateAll(context)
                    null
                }
                "invalidate" -> HomeWidgetWork.result(result) {
                    synchronized(HomeWidgetData.lock) { HomeWidgetData.file(context).delete() }
                    HomeWidgetRenderer.updateAll(context)
                    null
                }
                "status" -> HomeWidgetWork.result(result) { mapOf(
                    "pinSupported" to (Build.VERSION.SDK_INT >= 26 && AppWidgetManager.getInstance(context).isRequestPinAppWidgetSupported),
                    "count" to HomeWidgetRenderer.ids(context).sumOf { it.second.size },
                    "pinState" to HomeWidgetData.prefs(context).getString("pin_state","idle"),
                    "pinConfirmedAt" to HomeWidgetData.prefs(context).getLong("pin_confirmed_at",0)
                ) }
                "preview" -> HomeWidgetWork.result(result) {
                    val size = call.argument<String>("size") ?: "small"
                    require(size in listOf("small","wide","list"))
                    val design = HomeWidgetDesign.design(call.argument<String>("design"))
                    val dark = call.argument<Boolean>("dark") ?: false
                    val upcoming = call.argument<Boolean>("upcoming") ?: false
                    val width = (call.argument<Number>("width")?.toFloat() ?: if(size=="small")220f else 360f).coerceIn(80f,640f)
                    val base = HomeWidgetDesign.base(size)
                    val bitmap = HomeWidgetDesign.draw(context,size,design,dark,width,width*base.height/base.width,
                        HomeWidgetDesign.demo(),HomeWidgetDesign.demoNow(),fontScale=1f,footer="第 7 教学周",upcoming=upcoming)
                    try { java.io.ByteArrayOutputStream().use { stream -> bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG,100,stream);stream.toByteArray() } }
                    finally { bitmap.recycle() }
                }
                "pin" -> {
                    val size = call.argument<String>("size") ?: ""
                    HomeWidgetPin.provider(size) // Validate before opening configuration.
                    val manager = AppWidgetManager.getInstance(context)
                    val supported = Build.VERSION.SDK_INT >= 26 && manager.isRequestPinAppWidgetSupported
                    if(supported) context.startActivity(Intent(context,HomeWidgetConfigureActivity::class.java)
                        .putExtra("pinSize",size)
                        .putExtra("design",HomeWidgetDesign.design(call.argument<String>("design")))
                        .putExtra("theme",call.argument<String>("theme")?.takeIf { it in listOf("app","system","light","dark") } ?: "app")
                        .putExtra("upcoming",call.argument<Boolean>("upcoming") ?: false)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(supported)
                }
                else -> return false
            }
        } catch (error: Exception) { result.error("home_widget", error.message, null) }
        return true
    }
}

internal object HomeWidgetData {
    val lock = Any()
    fun file(context: Context) = AtomicFile(File(context.noBackupFilesDir, "home_widgets_v1.json"))
    fun prefs(context: Context) = context.getSharedPreferences("home_widget_settings_v1", Context.MODE_PRIVATE)
    fun read(context: Context): JSONObject? = synchronized(lock) {
        try { JSONObject(String(file(context).readFully(), Charsets.UTF_8)) }
        catch (_: Exception) { null }
    }
    fun local(value: String): Long = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US)
        .apply { isLenient = false }.parse(value)!!.time
    fun matchesDatabase(context: Context, cache: JSONObject): Boolean {
        return try {
            val database = context.getDatabasePath("ruqiclass.db")
            if (!database.exists()) return false
            SQLiteDatabase.openDatabase(database.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                db.rawQuery("SELECT revision FROM metadata WHERE id=1", null).use { rows ->
                    if (!rows.moveToFirst() || rows.getLong(0) != cache.getLong("revision")) return false
                }
                db.rawQuery("SELECT timetable_id FROM active_timetable WHERE singleton=1", null).use { rows ->
                    if (!rows.moveToFirst() || rows.getString(0) != cache.getString("activeId")) return false
                }
                val actual = mutableSetOf<String>()
                db.rawQuery("SELECT id FROM timetables", null).use { rows -> while(rows.moveToNext()) actual.add(rows.getString(0)) }
                val tables = cache.getJSONArray("tables")
                val cached = (0 until tables.length()).map { tables.getJSONObject(it).getString("id") }.toSet()
                actual == cached
            }
        } catch (_: Exception) { false }
    }
    fun table(context: Context, id: Int, cache: JSONObject): JSONObject? {
        val fixed = prefs(context).getString("table_$id", "") ?: ""
        val tableId = fixed.ifEmpty { cache.optString("activeId") }
        val tables = cache.getJSONArray("tables")
        return (0 until tables.length()).map { tables.getJSONObject(it) }.firstOrNull { it.optString("id") == tableId }
    }
    fun dark(context: Context, id: Int, cache: JSONObject?): Boolean {
        val setting = prefs(context).getString("theme_$id", "app")
        val theme = if (setting == "app") cache?.optString("appearance", "system") else setting
        return when (theme) {
            "dark" -> true
            "light" -> false
            else -> context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        }
    }
    fun launch(context: Context, tableId: String = "", course: JSONObject? = null): Intent =
        Intent(context, MainActivity::class.java).apply {
            action = "app.ruqiclass.carp.HOME_WIDGET"
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("homeWidget", true)
            putExtra("timetableId", tableId)
            course?.let {
                putExtra("courseId", it.optString("courseId")); putExtra("originId", it.optString("originId"))
                putExtra("date", it.optString("startLocal").take(10))
            }
        }
    fun pending(context: Context, id: Int, tableId: String, course: JSONObject? = null): PendingIntent {
        val intent = launch(context, tableId, course).apply {
            data = android.net.Uri.Builder().scheme("ruqiclass-widget").authority("open")
                .appendPath(id.toString()).appendQueryParameter("table", tableId)
                .appendQueryParameter("origin", course?.optString("originId") ?: "").build()
        }
        return PendingIntent.getActivity(context, id, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }
    fun schedule(context: Context, now: Long, boundary: Long?) {
        val alarm = context.getSystemService(AlarmManager::class.java)
        val pending = PendingIntent.getBroadcast(context, 263, Intent(context, HomeWidgetRefreshReceiver::class.java)
            .setAction("app.ruqiclass.carp.WIDGET_REFRESH"), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        if (HomeWidgetRenderer.ids(context).all { it.second.isEmpty() }) { alarm.cancel(pending); return }
        val latest = now + 30 * 60_000L
        val next = if (boundary != null && boundary > now && boundary < latest) boundary else latest
        alarm.set(AlarmManager.RTC, next, pending)
    }
}
