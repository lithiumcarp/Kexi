package app.ruqiclass.carp

import android.Manifest
import android.app.Activity
import android.app.Application
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.sqrt

/** Memory-only microphone capture. Construct during configureFlutterEngine, before onResume. */
class AiVoiceCapture(private val activity: Activity, private val channel: MethodChannel) : AutoCloseable {
    companion object {
        const val REQUEST_CODE = 6043
        private const val SAMPLE_RATE = 16000
        private const val CHUNK_BYTES = 3200 // 100 ms, mono PCM16 little endian.
        private const val MAX_BYTES = SAMPLE_RATE * 2 * 30
        private const val MAX_MILLIS = 30000L
        private const val STOP_TIMEOUT_MILLIS = 1500L
    }

    private enum class End { STOP, CANCEL, LIMIT, INTERRUPTED, ERROR }

    private class Capture(val session: String, var startResult: MethodChannel.Result?) {
        val end = AtomicReference<End?>(null)
        val record = AtomicReference<AudioRecord?>(null)
        val recordLock = Any()
        @Volatile var discard = false
        @Volatile var deadline = Long.MAX_VALUE
        @Volatile var watchdog: ScheduledFuture<*>? = null
        var finished = false // UI thread only, like results and active.
        val stopResults = mutableListOf<MethodChannel.Result>()
        var stopTimeout: Runnable? = null
    }

    private val main = Handler(Looper.getMainLooper())
    private val workers = Executors.newCachedThreadPool { task ->
        Thread(task, "ai-voice-capture").apply { isDaemon = true }
    }
    private val timer = Executors.newSingleThreadScheduledExecutor { task ->
        Thread(task, "ai-voice-deadline").apply { isDaemon = true }
    }
    @Volatile private var resumed = false
    @Volatile private var closed = false
    private var active: Capture? = null
    private val retiring = mutableSetOf<Capture>()
    private var permissionResult: MethodChannel.Result? = null
    private val lifecycle = object : Application.ActivityLifecycleCallbacks {
        override fun onActivityCreated(activity: Activity, state: Bundle?) = Unit
        override fun onActivityStarted(activity: Activity) = Unit
        override fun onActivityResumed(activity: Activity) {
            if (activity === this@AiVoiceCapture.activity && !closed) resumed = true
        }
        override fun onActivityPaused(activity: Activity) {
            if (activity === this@AiVoiceCapture.activity) onInactive()
        }
        override fun onActivityStopped(activity: Activity) {
            if (activity === this@AiVoiceCapture.activity) onInactive()
        }
        override fun onActivitySaveInstanceState(activity: Activity, state: Bundle) = Unit
        override fun onActivityDestroyed(activity: Activity) {
            if (activity === this@AiVoiceCapture.activity) close()
        }
    }

    init { activity.application.registerActivityLifecycleCallbacks(lifecycle) }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (closed) {
            result.error("capture_closed", "语音输入已关闭", null)
            return
        }
        when (call.method) {
            "permission" -> permission(result)
            "start" -> {
                val session = sessionArgument(call)
                when {
                    session == null -> result.error("capture_invalid", "无法开始语音输入", null)
                    !foreground() -> result.error("capture_inactive", "请在前台按住说话", null)
                    !hasPermission() -> result.error("capture_permission", "请先允许麦克风权限", null)
                    active != null || retiring.isNotEmpty() -> result.error("capture_busy", "语音输入正在结束，请稍后重试", null)
                    else -> {
                        val capture = Capture(session, result)
                        active = capture
                        workers.execute { record(capture) }
                    }
                }
            }
            "stop" -> {
                val capture = active
                if (capture == null || capture.session != sessionArgument(call)) result.success(null)
                else if (capture.finished) {
                    active = null
                    result.success(null)
                } else {
                    capture.stopResults.add(result)
                    requestEnd(capture, End.STOP)
                    if (capture.stopTimeout == null) {
                        val timeout = Runnable {
                            if (active === capture && !capture.finished) {
                                abandon(capture, End.ERROR, "capture_stop_failed")
                                event(capture.session, "error", "无法结束语音输入，请重试")
                            }
                        }
                        capture.stopTimeout = timeout
                        main.postDelayed(timeout, STOP_TIMEOUT_MILLIS)
                    }
                }
            }
            "cancel" -> {
                active?.takeIf { it.session == sessionArgument(call) }?.let {
                    abandon(it, End.CANCEL, "capture_cancelled")
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun sessionArgument(call: MethodCall): String? =
        ((call.arguments as? Map<*, *>)?.get("session") as? String)?.takeIf { it.isNotBlank() && it.length <= 256 }

    private fun foreground() = resumed && !activity.isFinishing && !activity.isDestroyed && activity.hasWindowFocus()

    private fun hasPermission() = Build.VERSION.SDK_INT < 23 ||
        activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    private fun permission(result: MethodChannel.Result) {
        when {
            hasPermission() -> result.success(mapOf("granted" to true, "prompted" to false))
            permissionResult != null -> result.error("permission_busy", "正在请求麦克风权限", null)
            !foreground() -> result.error("capture_inactive", "请在前台启用麦克风权限", null)
            else -> {
                permissionResult = result
                try { activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST_CODE) }
                catch (_: Exception) {
                    permissionResult = null
                    result.error("permission_unavailable", "无法请求麦克风权限，请稍后重试", null)
                }
            }
        }
    }

    @Suppress("UNUSED_PARAMETER")
    fun onPermissionResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val result = permissionResult
        permissionResult = null
        result?.success(mapOf("granted" to hasPermission(), "prompted" to true))
        return true // Granting permission never starts capture.
    }

    private fun record(capture: Capture) {
        try {
            if (capture.end.get() != null || closed) return
            val minimum = AudioRecord.getMinBufferSize(SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
            check(minimum > 0)
            val recorder = AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, maxOf(minimum, CHUNK_BYTES * 2))
            capture.record.set(recorder)
            check(recorder.state == AudioRecord.STATE_INITIALIZED)
            synchronized(capture.recordLock) {
                // Cancellation sets end before cleanup waits for native startup's lock.
                if (capture.end.get() != null || closed || !resumed) return
                capture.deadline = SystemClock.elapsedRealtime() + MAX_MILLIS
                capture.watchdog = timer.schedule({ requestEnd(capture, End.LIMIT) }, MAX_MILLIS, TimeUnit.MILLISECONDS)
                recorder.startRecording()
                check(recorder.recordingState == AudioRecord.RECORDSTATE_RECORDING)
            }
            main.post {
                if (active === capture && !capture.discard) {
                    capture.startResult?.success(null)
                    capture.startResult = null
                }
            }
            val input = ByteArray(CHUNK_BYTES)
            var chunk = ByteArray(CHUNK_BYTES)
            var pending = 0
            var total = 0
            while (capture.end.get() == null) {
                if (SystemClock.elapsedRealtime() >= capture.deadline || total >= MAX_BYTES) {
                    requestEnd(capture, End.LIMIT)
                    break
                }
                val wanted = minOf(input.size, MAX_BYTES - total)
                val count = if (Build.VERSION.SDK_INT >= 23)
                    recorder.read(input, 0, wanted, AudioRecord.READ_NON_BLOCKING)
                else recorder.read(input, 0, wanted)
                if (capture.discard) break
                if (count < 0) {
                    if (capture.end.get() == null) requestEnd(capture, End.ERROR)
                    break
                }
                // Discard a read crossing the wall deadline; no samples beyond the cap are forwarded.
                if (SystemClock.elapsedRealtime() >= capture.deadline) {
                    requestEnd(capture, End.LIMIT)
                    break
                }
                if (count == 0) {
                    Thread.sleep(8)
                    continue
                }
                val evenCount = minOf(count, wanted) and -2
                var copied = 0
                while (copied < evenCount) {
                    val length = minOf(evenCount - copied, CHUNK_BYTES - pending)
                    input.copyInto(chunk, pending, copied, copied + length)
                    pending += length
                    copied += length
                    total += length
                    if (pending == CHUNK_BYTES) {
                        audio(capture, chunk)
                        chunk = ByteArray(CHUNK_BYTES)
                        pending = 0
                    }
                }
                if (total >= MAX_BYTES) requestEnd(capture, End.LIMIT)
            }
            if (pending > 0 && !capture.discard) audio(capture, chunk.copyOf(pending))
        } catch (_: Exception) {
            capture.end.compareAndSet(null, End.ERROR)
        } finally {
            capture.watchdog?.cancel(false)
            release(capture)
            // FIFO behind all this worker's audio callbacks: stop resolves after the drain.
            main.post { finished(capture) }
        }
    }

    private fun audio(capture: Capture, bytes: ByteArray) {
        if (capture.discard) return
        var squared = 0.0
        for (index in bytes.indices step 2) {
            val sample = ((bytes[index].toInt() and 255) or (bytes[index + 1].toInt() shl 8)).toShort().toInt()
            val normalized = sample / 32768.0
            squared += normalized * normalized
        }
        val level = sqrt(squared / (bytes.size / 2)).coerceIn(0.0, 1.0)
        main.postAtTime(Runnable {
            if (!closed && active === capture && !capture.discard) {
                channel.invokeMethod("event", mapOf("session" to capture.session, "type" to "audio", "bytes" to bytes, "level" to level))
            }
        }, capture, SystemClock.uptimeMillis())
    }

    private fun requestEnd(capture: Capture, reason: End) {
        if (!capture.end.compareAndSet(null, reason)) return
        // stop() may unblock legacy blocking read; never call native stop/release on UI.
        try {
            if (!workers.isShutdown) workers.execute {
                synchronized(capture.recordLock) {
                    try { capture.record.get()?.stop() } catch (_: Exception) { }
                }
            }
        } catch (_: java.util.concurrent.RejectedExecutionException) { /* Capture's finally releases it. */ }
    }

    private fun release(capture: Capture) {
        synchronized(capture.recordLock) {
            val recorder = capture.record.getAndSet(null) ?: return
            try { recorder.stop() } catch (_: Exception) { }
            try { recorder.release() } catch (_: Exception) { }
        }
    }

    private fun finished(capture: Capture) {
        retiring.remove(capture)
        if (active !== capture || capture.discard) return
        capture.finished = true
        capture.stopTimeout?.let { main.removeCallbacks(it) }
        when (capture.end.get()) {
            End.ERROR -> {
                capture.startResult?.error("capture_failed", "无法使用麦克风，请重试", null)
                capture.startResult = null
                event(capture.session, "error", "无法使用麦克风，请重试")
                capture.stopResults.forEach { it.error("capture_failed", "无法使用麦克风，请重试", null) }
                capture.stopResults.clear()
                active = null
            }
            else -> {
                capture.startResult?.success(null)
                capture.startResult = null
                if (capture.end.get() == End.LIMIT) event(capture.session, "limit")
                if (capture.stopResults.isNotEmpty()) {
                    capture.stopResults.forEach { it.success(null) }
                    capture.stopResults.clear()
                    active = null
                }
            }
        }
    }

    private fun abandon(capture: Capture, reason: End, code: String) {
        if (!capture.finished) retiring.add(capture)
        capture.discard = true
        main.removeCallbacksAndMessages(capture) // Drop queued PCM immediately.
        capture.stopTimeout?.let { main.removeCallbacks(it) }
        requestEnd(capture, reason)
        capture.watchdog?.cancel(false)
        capture.startResult?.error(code, "语音输入已结束，请重试", null)
        capture.startResult = null
        capture.stopResults.forEach { it.error(code, "语音输入已结束，请重试", null) }
        capture.stopResults.clear()
        if (active === capture) active = null
    }

    private fun event(session: String, type: String, message: String? = null) {
        if (!closed) channel.invokeMethod("event", mapOf("session" to session, "type" to type).let {
            if (message == null) it else it + ("message" to message)
        })
    }

    fun onInactive() {
        resumed = false
        val capture = active ?: return
        abandon(capture, End.INTERRUPTED, "capture_interrupted")
        event(capture.session, "interrupted")
    }

    override fun close() {
        if (closed) return
        closed = true
        resumed = false
        activity.application.unregisterActivityLifecycleCallbacks(lifecycle)
        active?.let { abandon(it, End.CANCEL, "capture_closed") }
        permissionResult?.error("capture_closed", "语音输入已关闭", null)
        permissionResult = null
        timer.shutdownNow()
        workers.shutdown() // In-flight capture still owns and releases its recorder in finally.
    }
}
