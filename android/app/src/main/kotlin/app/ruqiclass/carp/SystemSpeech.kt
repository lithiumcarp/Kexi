package app.ruqiclass.carp

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * R13: the phone's own speech recognizer, used when no 百炼 key is set.
 * Audio never reaches Kexi; the system service (vendor or Google) owns it.
 * Main thread only, as SpeechRecognizer requires.
 */
class SystemSpeech(private val activity: Activity, private val channel: MethodChannel) : AutoCloseable {
    private var recognizer: SpeechRecognizer? = null
    private var session: String? = null
    private var startResult: MethodChannel.Result? = null
    private var stopResult: MethodChannel.Result? = null
    private var closed = false

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (closed) { result.error("speech_closed", "语音输入已关闭", null); return }
        val id = ((call.arguments as? Map<*, *>)?.get("session") as? String)?.takeIf { it.isNotBlank() && it.length <= 256 }
        when (call.method) {
            "available" -> result.success(SpeechRecognizer.isRecognitionAvailable(activity))
            "start" -> start(id, result)
            "stop" -> {
                val r = recognizer
                if (r == null || id != session) { result.success(null); return }
                stopResult?.success(null)
                stopResult = result
                try { r.stopListening() } catch (_: Exception) { finish(); result.success(null); stopResult = null }
            }
            "cancel" -> {
                if (id == session) end()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun start(id: String?, result: MethodChannel.Result) {
        if (id == null) { result.error("speech_invalid", "无法开始语音输入", null); return }
        if (!SpeechRecognizer.isRecognitionAvailable(activity)) {
            result.error("speech_unavailable", "这台手机没有可用的系统语音识别", null); return
        }
        end()
        val r = try { SpeechRecognizer.createSpeechRecognizer(activity) } catch (_: Exception) { null }
        if (r == null) { result.error("speech_unavailable", "这台手机没有可用的系统语音识别", null); return }
        recognizer = r
        session = id
        startResult = result
        r.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) {
                startResult?.success(null); startResult = null
            }
            override fun onBeginningOfSpeech() = Unit
            override fun onRmsChanged(rmsdB: Float) {
                // rmsdB is roughly -2..10; map to 0..1 for the orb.
                emit(id, "level", mapOf("level" to ((rmsdB + 2f) / 12f).coerceIn(0f, 1f).toDouble()))
            }
            override fun onBufferReceived(buffer: ByteArray?) = Unit
            override fun onEndOfSpeech() = Unit
            override fun onError(error: Int) {
                if (session != id) return
                val message = when (error) {
                    SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "没有识别到清晰语音，请再说一次。"
                    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "需要麦克风权限，才能按住说话。"
                    SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "系统语音识别需要联网，请检查网络后重试。"
                    SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "系统语音识别正忙，请稍后重试。"
                    else -> "系统语音识别暂不可用，请稍后重试。"
                }
                startResult?.error("speech_failed", message, null); startResult = null
                emit(id, "error", mapOf("message" to message))
                finish()
            }
            override fun onResults(results: Bundle?) {
                if (session != id) return
                val text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull().orEmpty()
                emit(id, "final", mapOf("text" to text))
                finish()
            }
            override fun onPartialResults(partial: Bundle?) {
                val text = partial?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull().orEmpty()
                if (text.isNotEmpty()) emit(id, "partial", mapOf("text" to text))
            }
            override fun onEvent(eventType: Int, params: Bundle?) = Unit
        })
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, "zh-CN")
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, activity.packageName)
        }
        try { r.startListening(intent) } catch (_: Exception) {
            startResult?.error("speech_failed", "系统语音识别暂不可用，请稍后重试。", null); startResult = null
            end()
        }
    }

    private fun emit(id: String, type: String, extra: Map<String, Any>) {
        if (!closed && session == id) channel.invokeMethod("event", mapOf("session" to id, "type" to type) + extra)
    }

    /** Recognition reached its end: resolve a pending stop, keep the session id for late events. */
    private fun finish() {
        stopResult?.success(null); stopResult = null
        val r = recognizer
        recognizer = null
        try { r?.destroy() } catch (_: Exception) { }
    }

    private fun end() {
        startResult?.error("speech_cancelled", "语音输入已结束，请重试", null); startResult = null
        val r = recognizer
        recognizer = null
        session = null
        try { r?.cancel() } catch (_: Exception) { }
        try { r?.destroy() } catch (_: Exception) { }
        stopResult?.success(null); stopResult = null
    }

    fun onInactive() {
        val id = session ?: return
        if (recognizer == null) return
        emit(id, "interrupted", emptyMap())
        end()
    }

    override fun close() {
        if (closed) return
        end()
        closed = true
    }
}
