package app.ruqiclass.carp

import android.appwidget.AppWidgetManager
import android.content.Context
import android.graphics.*
import android.widget.RemoteViews
import org.json.JSONObject

/** The same P2 palette exported by Flutter, rendered once as a small local bitmap. */
internal object HomeWidgetStyle {
    data class Colors(val surface: Int,val inset: Int,val ink: Int,val muted: Int,val primary: Int,val line: Int,val background: Int)
    fun colors(cache: JSONObject?, dark: Boolean): Colors {
        val p = cache?.optJSONObject("palettes")?.optJSONObject(if(dark) "dark" else "light")
        fun value(key: String, light: String, night: String) = p?.optLong(key)?.takeIf { it != 0L }?.toInt() ?: Color.parseColor(if(dark) night else light)
        return Colors(value("surface","#FFFFFF","#252B30"),value("inset","#F4F6F8","#20262B"),
            value("ink","#1B1F22","#F0F2F3"),value("muted","#505C68","#B1BAC3"),
            value("primary","#3A658F","#A7C2DD"),value("line","#D9DFE5","#35414B"),value("background","#F6F8FB","#181D22"))
    }
    fun surface(context: Context, views: RemoteViews, colors: Colors, widthDp: Float, heightDp: Float) {
        // Aspect-preserving texture: the old height clamp stretched the corners.
        val scale = minOf(context.resources.displayMetrics.density, 256f/maxOf(widthDp,heightDp))
        val width=(widthDp*scale).toInt().coerceAtLeast(1)
        val height=(heightDp*scale).toInt().coerceAtLeast(1)
        val bitmap=Bitmap.createBitmap(width,height,Bitmap.Config.ARGB_8888)
        val canvas=Canvas(bitmap)
        val radius=minOf(28f,minOf(widthDp,heightDp)*.18f)*scale
        val bounds=RectF(0f,0f,width.toFloat(),height.toFloat())
        val paint=Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader=LinearGradient(0f,0f,0f,height.toFloat(),colors.surface,colors.inset,Shader.TileMode.CLAMP)
        }
        canvas.drawRoundRect(bounds,radius,radius,paint)
        // A quiet filled surface avoids a competing outline at the launcher clip.
        views.setImageViewBitmap(R.id.widget_surface,bitmap)
    }
}
