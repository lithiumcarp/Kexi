package app.ruqiclass.carp

import android.content.Context
import android.graphics.*
import android.os.Build
import android.text.TextPaint
import android.text.TextUtils
import android.text.StaticLayout
import android.text.Layout
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** Modern refinement / 04. One painter for launcher, configuration and app preview. */
internal object HomeWidgetDesign {
    val designs = listOf("calendar", "countdown", "agenda")
    val names = listOf("日历留白", "时间优先", "课程清单")
    fun design(value: String?) = value?.takeIf { it in designs } ?: "countdown"
    data class Frame(val width: Float, val height: Float)
    fun fit(width: Float, height: Float, size: String): Frame {
        val w = width.takeIf { it.isFinite() && it > 0 } ?: 148f
        val h = height.takeIf { it.isFinite() && it > 0 } ?: 148f
        val ratio = if (size == "wide") 310f / 148f else 1f
        val cardWidth = min(w, h * ratio)
        return Frame(cardWidth, cardWidth / ratio)
    }
    fun base(size: String) = if (size == "small") Frame(148f,148f) else if (size == "wide") Frame(310f,148f) else Frame(310f,310f)
    fun edgeBudget(context: Context, variants: Int = 1): Int {
        val d = context.resources.displayMetrics
        // All exact-size variants together stay below one screen's ARGB budget.
        return min(768f, sqrt(d.widthPixels.toFloat() * d.heightPixels / variants.coerceAtLeast(1))).roundToInt().coerceAtLeast(128)
    }
    data class Palette(
        val bg: Int, val ink: Int, val muted: Int, val accent: Int, val line: Int,
        val roomSurface: Int, val roomInk: Int, val activeSurface: Int,
    )

    fun dynamicEnabled(context: Context) = Build.VERSION.SDK_INT >= 31 &&
        HomeWidgetData.prefs(context).getBoolean("dynamic_color", true)
    fun palette(design: String, dark: Boolean, context: Context?): Palette {
        if (context != null && dynamicEnabled(context)) runCatching { return dynamicPalette(context, design, dark) }
        return palette(design, dark)
    }
    @android.annotation.TargetApi(31)
    private fun dynamicPalette(context: Context, design: String, dark: Boolean): Palette {
        fun tone(light: Int, night: Int) = context.getColor(if (dark) night else light)
        val roomSurface = tone(android.R.color.system_accent1_100, android.R.color.system_accent1_700)
        val activeSurface = tone(android.R.color.system_accent1_50, android.R.color.system_accent1_800)
        val bg = when (design) {
            "countdown" -> tone(android.R.color.system_accent2_50, android.R.color.system_accent2_900)
            "agenda" -> tone(android.R.color.system_accent2_10, android.R.color.system_neutral2_900)
            else -> tone(android.R.color.system_neutral1_10, android.R.color.system_neutral1_900)
        }
        val ink = tone(android.R.color.system_neutral1_900, android.R.color.system_neutral1_50)
        val muted = tone(android.R.color.system_neutral2_700, android.R.color.system_neutral2_200)
        val accent = tone(android.R.color.system_accent1_800, android.R.color.system_accent1_100)
        val roomInk = tone(android.R.color.system_accent1_900, android.R.color.system_accent1_50)
        val line = tone(android.R.color.system_neutral2_100, android.R.color.system_neutral2_700)
        return Palette(bg, ink, muted, accent, line, roomSurface, roomInk, activeSurface)
    }
    fun palette(design: String, dark: Boolean): Palette {
        fun c(value: String) = Color.parseColor(value)
        return when {
            design == "countdown" && dark -> Palette(c("#293F58"),c("#E1EDFF"),c("#C4D2E1"),c("#BDD8FF"),c("#46617E"),c("#405B77"),c("#E5F2FF"),c("#314963"))
            design == "countdown" -> Palette(c("#E8F0FB"),c("#20344C"),c("#4C6175"),c("#315B88"),c("#C8D9EF"),c("#D6E5F5"),c("#234E77"),c("#DCE9F8"))
            dark -> Palette(c("#223043"),c("#F1F5F9"),c("#B9C7D5"),c("#B8D6F7"),c("#3B4B5D"),c("#405B77"),c("#E5F2FF"),c("#314963"))
            else -> Palette(c("#F3F7FB"),c("#202C38"),c("#526578"),c("#315E89"),c("#DCE4EC"),c("#D6E5F5"),c("#234E77"),c("#DDE9F8"))
        }
    }
    private val fonts = mutableMapOf<Int, Typeface>()
    private var sharedFont: java.nio.ByteBuffer? = null
    private fun fontData(context: Context): java.nio.ByteBuffer {
        sharedFont?.let { return it }
        val buffer=context.assets.open("flutter_assets/assets/fonts/MiSansVF.ttf").use { input ->
            val length=input.available();check(length in 1..32*1024*1024)
            java.nio.ByteBuffer.allocateDirect(length).apply {
                val block=ByteArray(16*1024)
                while(true){val read=input.read(block);if(read<0)break;put(block,0,read)}
                flip()
            }.asReadOnlyBuffer()
        }
        sharedFont=buffer;return buffer
    }
    private object Font29 {
        fun create(buffer: java.nio.ByteBuffer,axis: Int): Typeface {
            val f=android.graphics.fonts.Font.Builder(buffer.duplicate()).setWeight(axis)
                .setFontVariationSettings("'wght' $axis").build()
            return Typeface.CustomFallbackBuilder(android.graphics.fonts.FontFamily.Builder(f).build())
                .setStyle(android.graphics.fonts.FontStyle(axis,android.graphics.fonts.FontStyle.FONT_SLANT_UPRIGHT))
                .setSystemFallback("sans-serif").build()
        }
    }
    private fun systemFont(weight: Int): Typeface =
        if (Build.VERSION.SDK_INT >= 28) Typeface.create(Typeface.DEFAULT, weight, false)
        else Typeface.create(
            if (weight in 500..600) "sans-serif-medium" else "sans-serif",
            if (weight >= 700) Typeface.BOLD else Typeface.NORMAL,
        )

    @Synchronized fun font(context: Context, weight: Int): Typeface = fonts.getOrPut(weight) {
        val path = "flutter_assets/assets/fonts/MiSansVF.ttf"
        val axis = when (weight) {
            300 -> 250
            500 -> 400
            600 -> 520
            700 -> 640
            800 -> 760
            else -> 330
        }
        runCatching {
            if (Build.VERSION.SDK_INT >= 29) Font29.create(fontData(context),axis)
            else if (Build.VERSION.SDK_INT >= 26) {
                Typeface.Builder(context.assets,path).setFontVariationSettings("'wght' $axis").build()
            } else systemFont(weight)
        }.getOrElse { systemFont(weight) }
    }
    private fun date(now: Long, pattern: String) = SimpleDateFormat(pattern,Locale.SIMPLIFIED_CHINESE).format(Date(now))
    fun time(course: JSONObject) = course.optString("startLocal").drop(11).take(5) + "–" + course.optString("endLocal").drop(11).take(5)
    private val roomCode = Regex("""(?i)(?:[A-Z][ -]?)?[0-9]{2,5}[A-Z]?$""")

    fun room(course: JSONObject) = course.optString("room").trim().ifBlank { "地点未填写" }
    fun isToday(course: JSONObject, now: Long) = course.optString("startLocal").take(10) == date(now,"yyyy-MM-dd")
    fun running(course: JSONObject, now: Long) = HomeWidgetData.local(course.getString("startLocal")) <= now
    fun status(course: JSONObject, now: Long) = if (running(course,now)) "正在上课" else "下一节"
    fun description(course: JSONObject, now: Long) = "${course.optString("title")}，${HomeWidgetRenderer.day(course,now)}，${time(course)}，${room(course)}"
    fun countdown(course: JSONObject, now: Long): Pair<String,String> {
        val target = HomeWidgetData.local(course.getString(if(running(course,now)) "endLocal" else "startLocal"))
        val minutes = ceil((target-now).coerceAtLeast(1)/60_000.0).toInt().coerceAtLeast(1)
        // R13: the 7-day horizon reads in days past 48 hours, not "120 小时".
        return if (minutes >= 2880) (minutes/1440).toString() to "天"
            else if (minutes >= 60) (minutes/60).toString() to "小时" else minutes.toString() to "分钟"
    }
    fun nextCounterChange(course: JSONObject,now: Long): Long {
        val target=HomeWidgetData.local(course.getString(if(running(course,now))"endLocal" else "startLocal"))
        val minutes=ceil((target-now).coerceAtLeast(1)/60_000.0).toLong().coerceAtLeast(1)
        val next=if(minutes>=2880)target-((minutes/1440)*1440-1)*60_000L
            else if(minutes>=60)target-((minutes/60)*60-1)*60_000L else target-(minutes-1)*60_000L
        return maxOf(now+1_000L,next)
    }
    fun demo(now: Long = demoNow()): List<JSONObject> {
        val day = date(now,"yyyy-MM-dd")
        return listOf(arrayOf("经济数学","09:20","10:00","7号楼 A505"),arrayOf("微观经济学","10:15","10:55","7号楼 A605"),arrayOf("大学英语","11:05","11:45","7号楼 A602"))
            .mapIndexed { i,r -> JSONObject().put("title",r[0]).put("startLocal","${day}T${r[1]}:00").put("endLocal","${day}T${r[2]}:00").put("room",r[3]).put("color",listOf(0xff3d6698L,0xffa78c61L,0xff7f9e8cL)[i]) }
    }
    fun demoNow(): Long = HomeWidgetData.local("2026-10-24T09:02:00")

    fun compact(size: String, frame: Frame, fontScale: Float) =
        fontScale > 1.25f || frame.width < if (size == "wide") 260f else 132f

    fun draw(context: Context, size: String, design: String, dark: Boolean, width: Float, height: Float,
             courses: List<JSONObject>, now: Long, message: String? = null, shell: Boolean = false,
             maxEdge: Int = edgeBudget(context), fontScale: Float = context.resources.configuration.fontScale,
             footer: String? = null, upcoming: Boolean = false): Bitmap {
        val frame = fit(width,height,size)
        val nominal = base(size)
        val scale = min(context.resources.displayMetrics.density,maxEdge / maxOf(frame.width,frame.height))
        val pixelsW = (frame.width*scale).roundToInt().coerceAtLeast(1)
        val pixelsH = (frame.height*scale).roundToInt().coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(pixelsW,pixelsH,Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.scale(pixelsW/nominal.width,pixelsH/nominal.height)
        val palette = palette(design,dark,context)
        val pen = Pen(context,canvas,palette)
        val radius = if(size == "list") 31f else 27f
        val bounds = RectF(0f,0f,nominal.width,nominal.height)
        val path = Path().apply { addRoundRect(bounds,radius,radius,Path.Direction.CW) }
        canvas.drawPath(path,Paint(Paint.ANTI_ALIAS_FLAG).apply { color=palette.bg })
        canvas.save(); canvas.clipPath(path)
        if(design == "countdown") {
            canvas.drawRect(bounds,Paint().apply { shader=LinearGradient(0f,0f,nominal.width,nominal.height,
                if(dark) 0x07ffffff else 0x26ffffff,Color.TRANSPARENT,Shader.TileMode.CLAMP) })
        }
        val first = courses.firstOrNull()
        when {
            first == null -> pen.empty(size,message)
            size != "list" && compact(size, frame, fontScale) -> pen.accessible(size, first, now)
            size == "list" -> {
                pen.largeHead(courses, now, footer, upcoming)
                if(!shell) courses.take(3).forEachIndexed { i,c ->
                    canvas.save();canvas.translate(21f,90.2f+i*56.7f);pen.row(c,now,268f,56.7f);canvas.restore()
                }
            }
            size == "wide" -> pen.wide(courses, now)
            else -> pen.small(design,courses,now)
        }
        canvas.restore()
        return bitmap
    }

    fun rowBitmap(context: Context, course: JSONObject, design: String, dark: Boolean, widthDp: Float, now: Long): Bitmap {
        val nominalHeight = if(context.resources.configuration.fontScale > 1.25f) 74f else 56.7f
        val pixels = (widthDp*context.resources.displayMetrics.density).roundToInt().coerceIn(1,768)
        val bitmap = Bitmap.createBitmap(pixels,(pixels*nominalHeight/268f).roundToInt().coerceAtLeast(1),Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap);canvas.scale(pixels/268f,pixels/268f)
        Pen(context,canvas,palette(design,dark,context)).row(course,now,268f,nominalHeight)
        return bitmap
    }

    private class Pen(val context: Context,val canvas: Canvas,val p: Palette) {
        private val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG)
        private fun setup(size: Float,weight: Int,color: Int,tabular: Boolean=false): TextPaint = paint.apply {
            textSize=size;typeface=font(context,weight);this.color=color;style=Paint.Style.FILL;shader=null
            fontFeatureSettings=if(tabular) "tnum" else "pnum"
        }
        fun text(value: String,x: Float,y: Float,size: Float=11f,weight: Int=400,color: Int=p.ink,width: Float=1000f,line: Float=1.35f,tabular: Boolean=false) {
            val t=setup(size,weight,color,tabular)
            val label=TextUtils.ellipsize(value,t,width.coerceAtLeast(1f),TextUtils.TruncateAt.END).toString()
            val f=t.fontMetrics;val baseline=y+(size*line-(f.descent-f.ascent))/2-f.ascent
            if(tabular && weight==700 && size>=26 && label.all { it in '0'..'9' }) {
                val tracking=if(size>=48)-.045f else -.035f
                var cursor=x
                for(ch in label) { val s=ch.toString();canvas.drawText(s,cursor,baseline,t);cursor+=t.measureText(s)+size*tracking }
            } else canvas.drawText(label,x,baseline,t)
        }
        fun numberWidth(value: String,size: Float): Float = setup(size,700,p.ink,true).measureText(value)+(value.length-1)*size*(if(size>=48)-.045f else -.035f)
        fun right(value: String,edge: Float,y: Float,size: Float=9.5f,weight: Int=400,color: Int=p.muted,width: Float=100f) {
            val t=setup(size,weight,color);val s=TextUtils.ellipsize(value,t,width,TextUtils.TruncateAt.END).toString()
            text(s,edge-t.measureText(s),y,size,weight,color,width)
        }
        fun line(x: Float,y: Float,width: Float) { canvas.drawRect(x,y,x+width,y+.65f,Paint(Paint.ANTI_ALIAS_FLAG).apply{color=p.line}) }
        fun pin(x: Float,y: Float,size: Float=12f) {
            val q=Paint(Paint.ANTI_ALIAS_FLAG).apply { color=p.accent;style=Paint.Style.STROKE;strokeWidth=1.6f;strokeCap=Paint.Cap.ROUND;strokeJoin=Paint.Join.ROUND }
            canvas.save();canvas.translate(x,y);canvas.scale(size/24,size/24)
            val path=Path().apply { moveTo(19f,10f);cubicTo(19f,15f,12f,20f,12f,20f);cubicTo(12f,20f,5f,15f,5f,10f);cubicTo(5f,.7f,19f,.7f,19f,10f) }
            q.strokeWidth=3.2f;canvas.drawPath(path,q);canvas.drawCircle(12f,10f,2f,q);canvas.restore()
        }
        fun paragraph(value: String, x: Float, y: Float, width: Float, size: Float,
                      maxHeight: Float = 44f, centerVertically: Boolean = false): Float {
            val title = value.ifBlank { "未命名课程" }
            fun measure(fs: Float, lines: Int) = StaticLayout.Builder.obtain(
                title, 0, title.length, setup(fs, 800, p.ink), width.toInt().coerceAtLeast(1)
            )
                .setAlignment(Layout.Alignment.ALIGN_NORMAL).setIncludePad(false)
                .setLineSpacing(0f, 1f).setMaxLines(lines).setEllipsize(TextUtils.TruncateAt.END).build()
            var fs = size
            var layout = measure(fs, 2)
            while (layout.height > maxHeight && fs > min(16f, size)) {
                fs -= .5f
                layout = measure(fs, 2)
            }
            if (layout.height > maxHeight) layout = measure(fs, 1)
            val top = if (centerVertically) y + (maxHeight - layout.height).coerceAtLeast(0f) / 2f else y
            canvas.save();canvas.translate(x,top);layout.draw(canvas);canvas.restore()
            return top + layout.height
        }
        fun location(c: JSONObject, x: Float, y: Float, width: Float, pill: Boolean = true) {
            val value = c.optString("room").trim().replace(Regex("[\\s\\u00A0\\u3000]+"), " ")
            if (value.isEmpty()) {
                text("地点未填写", x, y + 2f, 10f, 400, p.muted, width)
                return
            }
            val match = roomCode.find(value)
            val code = match?.value ?: value
            val building = if (match == null) "" else value.substring(0, match.range.first).trim()
            val left = if (pill) 6f else 0f
            val icon = 9.5f
            val start = x + left + icon + 4f
            val budget = (width - 2 * left - icon - 4f).coerceAtLeast(1f)
            val strong = setup(12.5f, 800, p.roomInk, true)
            if (match == null && strong.measureText(code) > budget) {
                val block = StaticLayout.Builder.obtain(code, 0, code.length, strong, budget.toInt().coerceAtLeast(1))
                    .setIncludePad(false).setMaxLines(2).setEllipsize(TextUtils.TruncateAt.END)
                    .build()
                if (pill) rounded(x, y, width, 30f, 7f, p.roomSurface)
                pin(x + left, y + 3f, icon)
                canvas.save()
                canvas.translate(start, y + 1f)
                block.draw(canvas)
                canvas.restore()
                return
            }
            val label = TextUtils.ellipsize(code, strong, budget, TextUtils.TruncateAt.START).toString()
            val roomWidth = strong.measureText(label)
            val gap = 4f
            val buildingPaint = setup(10.5f, 500, p.roomInk)
            val available = (budget - roomWidth - gap).coerceAtLeast(0f)
            if (building.isNotEmpty() && buildingPaint.measureText(building) > available) {
                if (pill) rounded(x, y, width, 29f, 7f, p.roomSurface)
                pin(x + left, y + 8f, icon)
                text(building, start, y + 1f, 10.5f, 500, p.roomInk, budget)
                text(label, start, y + 13f, 12.5f, 800, p.roomInk, budget, tabular = true)
                return
            }
            val prefix = if (available >= 16f) {
                TextUtils.ellipsize(building, buildingPaint, available, TextUtils.TruncateAt.END).toString()
            } else ""
            val prefixWidth = if (prefix.isEmpty()) 0f else buildingPaint.measureText(prefix) + gap
            if (pill) rounded(x, y, 2 * left + icon + 4f + prefixWidth + roomWidth, 19f, 7f, p.roomSurface)
            pin(x + left, y + 4.5f, icon)
            if (prefix.isNotEmpty()) text(prefix, start, y + 2.3f, 10.5f, 500, p.roomInk)
            text(label, start + prefixWidth, y + .9f, 12.5f, 800, p.roomInk, tabular = true)
        }

        private fun rounded(x: Float, y: Float, width: Float, height: Float, radius: Float, color: Int) {
            val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color }
            canvas.drawRoundRect(x, y, x + width, y + height, radius, radius, fill)
        }

        fun courseTime(c: JSONObject, now: Long) =
            if (isToday(c, now)) time(c) else "${HomeWidgetRenderer.day(c, now)} ${time(c)}"

        fun small(design: String, courses: List<JSONObject>, now: Long) {
            val course = courses.first()
            val ongoing = running(course, now)
            val status = status(course, now)
            val day = HomeWidgetRenderer.day(course, now)
            text(status, 15f, 15f, 10.5f, 600, p.accent, 57f)
            right(if (design == "calendar" && isToday(course, now)) date(now, "M月d日") else day,
                133f, 15f, width = 56f)
            val titleBottom = paragraph(course.optString("title"), 15f, 33f, 118f, 21f, maxHeight = 42f)
            val timing = (titleBottom + 5f).coerceIn(65f, 79f)
            text(time(course), 15f, timing, 11f, 600, p.muted, 118f, tabular = true)
            location(course, 15f, timing + 16f, 118f)
            if (design == "agenda") {
                courses.getOrNull(1)?.let {
                    text("${it.optString("startLocal").drop(11).take(5)}  ${it.optString("title")}",
                        15f, 129f, 9.5f, 500, p.accent, 118f, tabular = true)
                }
            } else if (isToday(course, now)) {
                val (value, unit) = countdown(course, now)
                val number = setup(12f, 800, p.accent, true).measureText(value)
                text(value, 15f, 127f, 12f, 800, p.accent, tabular = true)
                text("${unit}后${if (ongoing) "下课" else "上课"}",
                    19f + number, 129f, 10f, 500, p.accent, 114f - number)
            }
        }

        fun wide(courses: List<JSONObject>, now: Long) {
            val visible = courses.take(2)
            if (visible.size == 2) lineVertical(155f, 23f, 102f)
            visible.forEachIndexed { index, course ->
                val x = if (index == 0) 12f else 159f
                val cardWidth = if (visible.size == 1) 286f else 139f
                val contentX = x + 12f
                val width = cardWidth - 24f
                if (running(course, now)) rounded(x, 12f, cardWidth, 124f, 17f, p.activeSurface)
                val status = when {
                    running(course, now) -> "正在上课"
                    index == 0 -> "下一节"
                    else -> "随后"
                }
                text(status, contentX, 23f, 10.5f, 600, p.accent, width * .53f)
                right(HomeWidgetRenderer.day(course, now), x + cardWidth - 12f, 23f,
                    width = width * .45f)
                paragraph(course.optString("title"), contentX, 36f, width, 21f,
                    maxHeight = 42f, centerVertically = true)
                text(time(course), contentX, 80f, 11f, 600, p.muted, width, tabular = true)
                location(course, contentX, 98f, width)
            }
        }

        private fun lineVertical(x: Float, y: Float, height: Float) {
            canvas.drawRect(x, y, x + .65f, y + height, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = p.line
            })
        }

        fun largeHead(courses: List<JSONObject>, now: Long, footer: String?, upcoming: Boolean) {
            val first = courses.first()
            val nextDay = !upcoming && !isToday(first, now)
            val heading = when {
                upcoming -> "接下来的课"
                nextDay -> "下一上课日"
                else -> "今天剩余"
            }
            text(heading, 21f, 26f, 20f, 700, p.ink, 185f)
            right("${courses.size} 节", 289f, 31f, 12f, 700, p.accent, 66f)
            if (nextDay) {
                val start = HomeWidgetData.local(first.getString("startLocal"))
                text(date(start, "M月d日 · EEEE"), 21f, 57f, 11f, 500, p.muted, 235f)
            } else if (footer != null) {
                text(footer, 21f, 277f, 10f, 500, p.muted, 170f)
            }
        }

        fun row(c: JSONObject, now: Long, width: Float, height: Float) {
            val large = height > 60
            val active = running(c, now)
            line(0f, 0f, width)
            text(c.optString("startLocal").drop(11).take(5), 0f, 9f, 11.5f, 600,
                if (active) p.accent else p.ink, 54f, tabular = true)
            val end = if (isToday(c, now)) c.optString("endLocal").drop(11).take(5) else HomeWidgetRenderer.day(c, now)
            text(end, 0f, 29f, 10f, 400, p.muted, 54f, tabular = true)
            val titleWidth = width - 64f - if (active) 43f else 0f
            if (large) {
                paragraph(c.optString("title"), 64f, 6f, titleWidth, 20f, maxHeight = 35f)
            } else {
                text(c.optString("title").ifBlank { "未命名课程" }, 64f, 5f, 17f, 800, p.ink, titleWidth)
            }
            if (active) right("上课中", width, 11f, 9.5f, 600, p.accent, 40f)
            location(c, 64f, if (large) 41f else 27f, width - 64f, pill = false)
        }

        fun empty(size: String, message: String?) {
            val frame = base(size)
            val pad = if (size == "list") 21f else 15f
            val valid = message == null || message == HomeWidgetRenderer.IDLE
            val title = when {
                valid -> HomeWidgetRenderer.IDLE
                message == "重新选择绑定课表" -> "重新绑定课表"
                else -> "课表待更新"
            }
            val fs = if (size == "small") 16f else 22f
            val width = frame.width - 2 * pad
            val y = (frame.height - if (valid) 58f else 45f) / 2
            if (valid) {
                paragraph(title, pad, y, width, fs, maxHeight = 58f, centerVertically = true)
            } else {
                paragraph(title, pad, y, width, fs)
            }
            if (!valid && message != null && message != title) {
                text(message, pad, y + 29f, 10.5f, 500, p.muted, width)
            }
        }

        fun accessible(size: String, c: JSONObject, now: Long) {
            val width = base(size).width - 30f
            text(status(c, now), 15f, 14f, 12f, 600, p.accent, width)
            paragraph(c.optString("title"), 15f, 35f, width, if (size == "wide") 23f else 20f, maxHeight = 43f)
            text(courseTime(c, now), 15f, 81f, 11.5f, 500, p.muted, width, tabular = true)
            location(c, 15f, 101f, width)
        }

    }
}
