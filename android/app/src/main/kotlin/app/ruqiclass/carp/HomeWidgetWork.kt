package app.ruqiclass.carp

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/** One application worker, bounded backlog, idle thread expires. No Activity retained. */
internal object HomeWidgetWork {
    private val main = Handler(Looper.getMainLooper())
    private val executor = ThreadPoolExecutor(1, 1, 30, TimeUnit.SECONDS,
        ArrayBlockingQueue<Runnable>(64), { task -> Thread(task, "home-widget-cache") },
        ThreadPoolExecutor.AbortPolicy()).apply { allowCoreThreadTimeOut(true) }

    fun main(block: () -> Unit) { main.post(block) }

    fun execute(rejected: () -> Unit = {}, block: () -> Unit) {
        try { executor.execute(block) }
        catch (_: RejectedExecutionException) { rejected() }
    }

    fun result(result: MethodChannel.Result, block: () -> Any?) {
        execute(rejected = { main.post { result.error("home_widget_busy", "Widget refresh queue is busy", null) } }) {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (error: Exception) {
                main.post { result.error("home_widget", error.message, null) }
            }
        }
    }
}
