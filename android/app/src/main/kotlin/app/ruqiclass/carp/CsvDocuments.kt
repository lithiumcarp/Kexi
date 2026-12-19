package app.ruqiclass.carp

import android.app.Activity
import android.content.Intent
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.charset.Charset
import java.nio.charset.CodingErrorAction
import java.util.concurrent.Executors

/** User-selected documents only; no storage permission or retained URI grant. */
class CsvDocuments(private val activity: Activity) {
    private val worker = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    private var template: String? = null
    private var destroyed = false
    companion object { const val PICK = 6043; const val CREATE = 6044; const val LIMIT = 2 * 1024 * 1024 }
    fun handle(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (call.method != "pick" && call.method != "template" && call.method != "export") { result.notImplemented(); return }
        if (pending != null) { result.error("csv_busy", "正在选择或读取文件，请稍候", null); return }
        val saving = call.method != "pick"
        template = if (saving) call.argument<String>("text") else null
        if (saving && (template == null || template!!.toByteArray(Charsets.UTF_8).size + 3 > LIMIT)) { result.error("csv_invalid", "CSV内容无效或超过2MB", null); return }
        val filename = if (call.method == "export") call.argument<String>("name") else "课汐_课程导入模板.csv"
        if (saving && (filename == null || !filename.endsWith(".csv") || filename.contains('/') || filename.contains('\\') || filename.length > 100)) { template = null; result.error("csv_invalid", "CSV文件名无效", null); return }
        pending = result
        try {
            val intent = Intent(if (saving) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                // CSV MIME metadata varies between providers; validate the selected filename and bytes.
                type = if (saving) "text/csv" else "*/*"
                if (saving) putExtra(Intent.EXTRA_TITLE, filename)
                else addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            activity.startActivityForResult(intent, if (saving) CREATE else PICK)
        } catch (_: Exception) { pending = null; template = null; result.error("csv_picker", "无法打开系统文件选择器，请稍后重试", null) }
    }
    fun onResult(code: Int, resultCode: Int, data: Intent?): Boolean {
        if (code != PICK && code != CREATE) return false
        val result = pending ?: return true
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) { pending = null; template = null; result.success(null); return true }
        val content = template
        worker.execute {
            try {
                val value: Any = if (code == CREATE) {
                    val output = activity.contentResolver.openOutputStream(uri, "wt") ?: throw IllegalArgumentException("无法写入所选位置")
                    output.use { it.write(byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte())); it.write(content!!.toByteArray(Charsets.UTF_8)); it.flush() }
                    true
                } else {
                    var name = "所选CSV"
                    activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                        if (it.moveToFirst()) name = it.getString(0) ?: name
                    }
                    val extension = name.substringAfterLast('.', "").lowercase()
                    if (extension !in listOf("csv", "tsv", "txt", "ics", "xlsx")) throw IllegalArgumentException("请选择 CSV、TSV、XLSX 或 ICS 文件；旧式 XLS 请另存为 XLSX")
                    val readLimit = if (extension == "xlsx") 8 * 1024 * 1024 else LIMIT
                    val bytes = activity.contentResolver.openInputStream(uri)?.use { input ->
                        val buffer = ByteArray(8192); val out = ByteArrayOutputStream()
                        while (true) { val count = input.read(buffer); if (count < 0) break; if (out.size() + count > readLimit) throw IllegalArgumentException("文件超过${readLimit / 1024 / 1024}MB，请拆分后导入"); out.write(buffer, 0, count) }
                        out.toByteArray()
                    } ?: throw IllegalArgumentException("无法读取文件，请重新选择")
                    if (bytes.isEmpty()) throw IllegalArgumentException("文件为空，请选择有课程内容的文件")
                    fun decode(charset: Charset) = charset.newDecoder().onMalformedInput(CodingErrorAction.REPORT).onUnmappableCharacter(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(bytes)).toString()
                    var encoding = "UTF-8"
                    val text = when {
                        extension == "xlsx" -> { encoding = "XLSX"; SpreadsheetReader.read(bytes) }
                        bytes.size >= 2 && bytes[0] == 0xFF.toByte() && bytes[1] == 0xFE.toByte() -> { encoding = "UTF-16LE"; decode(Charsets.UTF_16LE) }
                        bytes.size >= 2 && bytes[0] == 0xFE.toByte() && bytes[1] == 0xFF.toByte() -> { encoding = "UTF-16BE"; decode(Charsets.UTF_16BE) }
                        else -> try { decode(Charsets.UTF_8) } catch (_: Exception) { encoding = "GB18030（请核对中文）"; decode(Charset.forName("GB18030")) }
                    }
                    if (text.contains('\u0000')) throw IllegalArgumentException("文件包含空字符或不是可识别的文本，请重新导出CSV UTF-8、XLSX或ICS")
                    mapOf("name" to name, "text" to text, "encoding" to encoding)
                }
                activity.runOnUiThread { if (!destroyed && pending === result) { pending = null; template = null; result.success(value) } }
            } catch (error: Exception) {
                val message = if (error is IllegalArgumentException) error.message else "读取或保存失败，请检查文件是否损坏并重新选择"
                activity.runOnUiThread { if (!destroyed && pending === result) { pending = null; template = null; result.error("csv_failed", message, null) } }
            }
        }
        return true
    }
    fun close() { destroyed = true; pending?.success(null); pending = null; template = null; worker.shutdown() }
}
