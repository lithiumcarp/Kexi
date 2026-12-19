package app.ruqiclass.carp

import android.annotation.TargetApi
import android.app.WallpaperManager
import android.content.Context
import android.os.Handler
import android.os.Looper

/** Updates painted widgets after Android has applied the wallpaper tones. */
@TargetApi(31)
internal object HomeWidgetColorUpdates {
    private val handler = Handler(Looper.getMainLooper())
    private var listener: WallpaperManager.OnColorsChangedListener? = null
    private var refresh: Runnable? = null

    fun setListening(context: Context, enabled: Boolean) {
        handler.post {
            val manager = WallpaperManager.getInstance(context)
            if (enabled && listener == null) {
                val update = Runnable { HomeWidgetWork.execute { HomeWidgetRenderer.updateAll(context) } }
                val callback = WallpaperManager.OnColorsChangedListener { _, which ->
                    if ((which and WallpaperManager.FLAG_SYSTEM) != 0) {
                        handler.removeCallbacks(update)
                        handler.postDelayed(update, 650)
                    }
                }
                runCatching { manager.addOnColorsChangedListener(callback, handler) }
                    .onSuccess {
                        refresh = update
                        listener = callback
                    }
            } else if (!enabled) {
                refresh?.let { handler.removeCallbacks(it) }
                listener?.let { runCatching { manager.removeOnColorsChangedListener(it) } }
                refresh = null
                listener = null
            }
        }
    }
}
