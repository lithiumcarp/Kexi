package app.ruqiclass.carp

import android.util.Xml
import org.json.JSONArray
import org.json.JSONObject
import org.xmlpull.v1.XmlPullParser
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.StringReader
import java.math.BigDecimal
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.Locale
import java.util.TimeZone
import java.util.zip.ZipInputStream
import kotlin.math.roundToLong

/** Reads static XLSX values only. Never extracts paths, executes formulas or loads external resources. */
internal object SpreadsheetReader {
    private const val MAX_EXPANDED = 24 * 1024 * 1024
    private const val MAX_INPUT = 8 * 1024 * 1024
    private const val MAX_JSON = 8 * 1024 * 1024
    private const val MAX_ROWS = 1000
    private const val MAX_COLS = 80
    private const val MAX_CELLS = 64000
    private fun xml(text: String, visit: (XmlPullParser) -> Unit) {
        require(!text.contains("<!DOCTYPE", true) && !text.contains("<!ENTITY", true)) { "工作簿包含不支持的 XML 定义" }
        val parser = Xml.newPullParser()
        parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, true)
        // KXml rejects setting PROCESS_DOCDECL even to false. The lexical gate
        // above rejects declarations before any parser input is installed.
        parser.setInput(StringReader(text))
        while (parser.eventType != XmlPullParser.END_DOCUMENT) { visit(parser); parser.next() }
    }
    private fun attr(p: XmlPullParser, name: String): String? {
        for (i in 0 until p.attributeCount) if (p.getAttributeName(i) == name) return p.getAttributeValue(i)
        return null
    }
    fun read(bytes: ByteArray): String {
        require(bytes.size <= MAX_INPUT) { "XLSX文件超过8MB，请拆分后导入" }
        val files = mutableMapOf<String, String>()
        var expanded = 0; var entries = 0
        ZipInputStream(ByteArrayInputStream(bytes)).use { zip ->
            while (true) {
                val entry = zip.nextEntry ?: break
                require(++entries <= 256) { "工作簿文件过多，请另存为精简的 XLSX" }
                val wanted = entry.name == "xl/workbook.xml" || entry.name == "xl/_rels/workbook.xml.rels" ||
                    entry.name == "xl/sharedStrings.xml" || entry.name == "xl/styles.xml" ||
                    entry.name.matches(Regex("xl/worksheets/[^/]+\\.xml"))
                val output = if (wanted) ByteArrayOutputStream() else null
                val buffer = ByteArray(8192)
                while (true) {
                    val n = zip.read(buffer); if (n < 0) break
                    expanded += n
                    require(expanded <= MAX_EXPANDED) { "工作簿解压后超过24MB，请拆分后导入" }
                    output?.write(buffer, 0, n)
                }
                if (wanted) {
                    require(!files.containsKey(entry.name)) { "工作簿包含重复文件" }
                    files[entry.name] = output!!.toString("UTF-8")
                }
            }
        }
        val workbook = files["xl/workbook.xml"] ?: throw IllegalArgumentException("不是有效的 XLSX 工作簿")
        val relationships = mutableMapOf<String, String>()
        xml(files["xl/_rels/workbook.xml.rels"] ?: "<Relationships/>") { p ->
            if (p.eventType == XmlPullParser.START_TAG && p.name == "Relationship") {
                val target = attr(p, "Target").orEmpty()
                if (attr(p, "TargetMode") != "External") {
                    val path = if (target.startsWith('/')) target.removePrefix("/") else "xl/$target"
                    val id = attr(p, "Id").orEmpty()
                    require(id.isNotEmpty() && !relationships.containsKey(id)) { "工作簿关系标识重复或缺失" }
                    if (!path.contains("..")) relationships[id] = path
                }
            }
        }
        val names = mutableListOf<Pair<String, String>>()
        var date1904 = false
        xml(workbook) { p ->
            if (p.eventType == XmlPullParser.START_TAG) {
                if (p.name == "workbookPr") date1904 = attr(p, "date1904") in listOf("1", "true")
                if (p.name == "sheet") {
                    require(names.size < 20) { "工作簿最多支持20个工作表" }
                    val target = relationships[attr(p, "id")] ?: ""
                    names.add(attr(p, "name").orEmpty() to target)
                }
            }
        }
        val strings = mutableListOf<String>(); var text = StringBuilder(); var inString = false; var inText = false
        files["xl/sharedStrings.xml"]?.let { shared -> xml(shared) { p ->
            when (p.eventType) {
                XmlPullParser.START_TAG -> { if (p.name == "si") { inString = true; text = StringBuilder() }; if (p.name == "t" && inString) inText = true }
                XmlPullParser.TEXT -> if (inText) { text.append(p.text); require(text.length <= 8192) { "工作簿单元格文字过长" } }
                XmlPullParser.END_TAG -> { if (p.name == "t") inText = false; if (p.name == "si") { require(strings.size < 50000) { "工作簿文字项过多" }; strings.add(text.toString()); inString = false } }
            }
        } }
        val formats = mutableMapOf<Int, String>(); val styles = mutableListOf<Int>(); var inXfs = false
        files["xl/styles.xml"]?.let { styleXml -> xml(styleXml) { p ->
            if (p.eventType == XmlPullParser.START_TAG) {
                if (p.name == "numFmt") formats[attr(p, "numFmtId")?.toIntOrNull() ?: -1] = attr(p, "formatCode").orEmpty()
                if (p.name == "cellXfs") inXfs = true
                if (p.name == "xf" && inXfs) styles.add(attr(p, "numFmtId")?.toIntOrNull() ?: 0)
            } else if (p.eventType == XmlPullParser.END_TAG && p.name == "cellXfs") inXfs = false
        } }
        fun display(number: String, style: Int): String {
            if (number.isEmpty()) return number
            fun error(message: String) = "【单元格错误：$message；原值$number】"
            val decimal = try { BigDecimal(number) } catch (_: NumberFormatException) { return error("数值无效") }
            if (decimal.precision() > 512 || decimal.scale() !in -128..128) return error("数值精度或范围超过限制")
            if (style < 0 || (styles.isNotEmpty() && style >= styles.size) || (styles.isEmpty() && style != 0)) return error("单元格样式引用无效")
            val value = decimal.toDouble()
            val id = styles.getOrNull(style) ?: 0
            val originalFormat = formats[id].orEmpty().replace(Regex("\"[^\"]*\"|\\\\."), "").lowercase(Locale.ROOT)
            if (id in 45..47 || Regex("\\[[hms]+\\]").containsMatchIn(originalFormat)) return error("累计时长不能作为一天内的上课钟点")
            val fmt = originalFormat.replace(Regex("\\[[^]]*\\]"), "")
            val hasDate = id in 14..17 || id == 22 || fmt.contains('y') || fmt.contains('d')
            val hasTime = id in 18..22 || fmt.contains('h') || fmt.contains('s')
            if (!hasDate && !hasTime) return decimal.stripTrailingZeros().toPlainString()
            if (!value.isFinite() || value < 0 || value > 2958465) return error("日期或时间序号超出支持范围")
            val wholeDays = kotlin.math.floor(value).toLong()
            val exactSeconds = (value - wholeDays) * 86400
            val seconds = exactSeconds.roundToLong()
            if (kotlin.math.abs(exactSeconds - seconds) > 0.001) return error("时间精度不足整秒，需要核对")
            if (hasDate && !hasTime && seconds != 0L) return error("日期含隐藏的钟点，需要核对")
            if (hasTime && !hasDate && wholeDays != 0L) return error("钟点含日期或累计天数，需要核对")
            if (hasDate && !date1904 && wholeDays == 60L) return error("1900-02-29是Excel的虚构日期")
            val days = (if(date1904) wholeDays else if(wholeDays<60) wholeDays-1 else wholeDays-2) + seconds/86400
            val calendar = GregorianCalendar(TimeZone.getTimeZone("UTC"), Locale.ROOT).apply {
                clear(); set(if(date1904) 1904 else 1900, Calendar.JANUARY, 1); add(Calendar.DAY_OF_MONTH, days.toInt())
            }
            val date = String.format(Locale.ROOT,"%04d-%02d-%02d",calendar.get(Calendar.YEAR),calendar.get(Calendar.MONTH)+1,calendar.get(Calendar.DAY_OF_MONTH))
            val sec = seconds % 86400
            val clock = String.format(Locale.ROOT,"%02d:%02d",sec / 3600, sec / 60 % 60) + if (sec % 60 == 0L) "" else String.format(Locale.ROOT,":%02d",sec % 60)
            return if (hasDate && hasTime) "$date $clock" else if (hasDate) date.toString() else clock
        }
        val sheets = JSONArray()
        var totalCells = 0
        for ((name, target) in names) {
            val sheetXml = files[target] ?: throw IllegalArgumentException("无法读取工作表：$name")
            val cells = sortedMapOf<Int, MutableMap<Int, String>>()
            val merges = JSONArray()
            var row = 0; var column = 0; var cellRow = 0; var type = ""; var style = 0; var inCell = false
            var value = StringBuilder(); var inline = StringBuilder(); var inValue = false; var inInline = false; var formula = false
            xml(sheetXml) { p ->
                when (p.eventType) {
                    XmlPullParser.START_TAG -> when (p.name) {
                        "row" -> { val nextRow = attr(p, "r")?.toIntOrNull() ?: row+1; require(nextRow > row && nextRow <= MAX_ROWS) { "工作表行号重复、顺序无效或超过1000行" }; row=nextRow; column = 0 }
                        "c" -> {
                            require(!inCell && row>0) { "单元格结构无效" }; inCell=true
                            val reference = attr(p, "r").orEmpty()
                            require(reference.isEmpty() || reference.matches(Regex("[A-Za-z]{1,3}[1-9][0-9]{0,3}"))) { "单元格坐标格式无效" }
                            val letters = reference.takeWhile { it.isLetter() }
                            column = if (letters.isEmpty()) column + 1 else letters.fold(0) { acc, c -> acc * 26 + c.uppercaseChar().code - 'A'.code + 1 }
                            cellRow = reference.drop(letters.length).toIntOrNull() ?: row
                            require(column in 1..MAX_COLS && cellRow == row) { "工作表最多支持1000行、80列，单元格行号须与所在行一致" }
                            type = attr(p, "t").orEmpty(); style = attr(p, "s")?.toIntOrNull() ?: 0
                            value = StringBuilder(); inline = StringBuilder(); formula = false; inValue=false; inInline=false
                        }
                        "v" -> inValue = true
                        "t" -> inInline = true
                        "f" -> formula = true
                        "mergeCell" -> { require(merges.length() < 2000) { "合并单元格超过2000处" }; merges.put(attr(p, "ref").orEmpty()) }
                    }
                    XmlPullParser.TEXT -> { if (inValue) value.append(p.text); if (inInline) inline.append(p.text); require(value.length + inline.length <= 8192) { "单元格内容过长" } }
                    XmlPullParser.END_TAG -> when (p.name) {
                        "v" -> inValue = false
                        "t" -> inInline = false
                        "c" -> {
                            val raw = value.toString()
                            val result = when {
                                formula && raw.isEmpty() -> "【公式没有静态值，请另存为数值】"
                                type == "s" -> strings.getOrNull(raw.toIntOrNull() ?: -1) ?: throw IllegalArgumentException("工作簿文字引用无效")
                                type == "inlineStr" -> inline.toString()
                                type == "e" -> "【单元格错误：$raw】"
                                type == "b" -> when(raw) { "1" -> "TRUE"; "0" -> "FALSE"; else -> "【单元格错误：布尔值无效；原值$raw】" }
                                type in listOf("str", "d") -> raw
                                type == "" || type == "n" -> display(raw, style)
                                else -> "【单元格错误：不支持的类型$type；原值$raw】"
                            }
                            val destination=cells.getOrPut(cellRow) { mutableMapOf() }
                            require(!destination.containsKey(column)) { "单元格坐标重复，不能覆盖源数据" }
                            destination[column] = result; inCell=false
                        }
                    }
                }
            }
            val rows = JSONArray(); val width = cells.values.maxOfOrNull { it.keys.maxOrNull() ?: 0 } ?: 0
            totalCells += (cells.keys.maxOrNull() ?: 0) * width
            require(totalCells <= MAX_CELLS) { "工作簿展开后超过64000个单元格，请拆分后导入" }
            for (r in 1..(cells.keys.maxOrNull() ?: 0)) {
                val values = JSONArray(); for (c in 1..width) values.put(cells[r]?.get(c).orEmpty()); rows.put(values)
            }
            sheets.put(JSONObject().put("name", name).put("rows", rows).put("merges", merges))
        }
        require(sheets.length() > 0) { "工作簿没有工作表" }
        val result = JSONObject().put("sheets", sheets).toString()
        require(result.toByteArray(Charsets.UTF_8).size <= MAX_JSON) { "工作簿表格数据超过8MB，请拆分后导入" }
        return result
    }
}
