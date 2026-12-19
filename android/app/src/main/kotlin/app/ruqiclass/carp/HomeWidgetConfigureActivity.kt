package app.ruqiclass.carp

import android.app.Activity
import android.app.AlertDialog
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.WindowInsets
import android.widget.*
import org.json.JSONObject
import java.lang.ref.WeakReference

/** Native configuration remains usable with no Flutter engine or network. */
class HomeWidgetConfigureActivity : Activity() {
    private var pinSize: String?=null
    private var id=AppWidgetManager.INVALID_APPWIDGET_ID
    private var selectedTable=""
    private var selectedTheme="app"
    private var selectedDesign="countdown"
    private var showUpcoming = false
    private var requested=false
    private var receiptAt=0L
    private var polls=0
    private var renderToken=0
    private var requestToken: String?=null
    private var status: TextView?=null
    private var action: Button?=null
    private var preview: ImageView?=null
    private var cache: JSONObject?=null
    private var valid=false
    private val handler=Handler(Looper.getMainLooper())
    private val receipt=object:Runnable {
        override fun run() {
            if(isFinishing || isDestroyed || !requested)return
            val prefs=HomeWidgetData.prefs(this@HomeWidgetConfigureActivity)
            if(prefs.getLong("pin_confirmed_at",0)>receiptAt && prefs.getString("pin_confirmed_token",null)==requestToken) {
                status?.text="已添加到桌面，课表与外观已保存。"
                action?.text="完成";action?.isEnabled=true
                action?.setOnClickListener { finish() }
            } else if(++polls<75)handler.postDelayed(this,800)
            else {
                requested=false;showConfiguration()
                status?.text="桌面尚未确认。可以重试，或长按桌面空白处 → 小组件 → 课汐。"
                action?.text="重新请求添加"
            }
        }
    }
    override fun onCreate(state:Bundle?) {
        super.onCreate(state);setResult(RESULT_CANCELED)
        pinSize=intent.getStringExtra("pinSize")?.takeIf { it in listOf("small","wide","list") }
        id=intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,AppWidgetManager.INVALID_APPWIDGET_ID)
        if(id==AppWidgetManager.INVALID_APPWIDGET_ID && pinSize==null){finish();return}
        val prefs=HomeWidgetData.prefs(this)
        requested=state?.getBoolean("requested") ?: false
        requestToken=state?.getString("requestToken")
        receiptAt=state?.getLong("receiptAt") ?: prefs.getLong("pin_confirmed_at",0)
        selectedTable=state?.getString("table") ?: prefs.getString("table_$id","").orEmpty()
        selectedTheme=state?.getString("theme") ?: intent.getStringExtra("theme") ?: prefs.getString("theme_$id","app").orEmpty()
        if(selectedTheme !in listOf("app","system","light","dark"))selectedTheme="app"
        selectedDesign=HomeWidgetDesign.design(state?.getString("design") ?: intent.getStringExtra("design") ?: prefs.getString("design_$id","countdown"))
        showUpcoming = state?.getBoolean("upcoming")
            ?: if (pinSize != null) intent.getBooleanExtra("upcoming", false) else HomeWidgetRenderer.upcoming(this, id)
        setContentView(TextView(this).apply { text="正在读取桌面课表…";textSize=18f;setPadding(32,48,32,32) })
        val weak=WeakReference(this);val app=applicationContext
        HomeWidgetWork.execute(rejected={finish()}) {
            val data=HomeWidgetData.read(app)
            val usable=data!=null && HomeWidgetData.matchesDatabase(app,data)
            HomeWidgetWork.main { weak.get()?.takeUnless { it.isFinishing || it.isDestroyed }?.apply { cache=data;valid=usable;showConfiguration() } }
        }
    }
    override fun onSaveInstanceState(state:Bundle) {
        super.onSaveInstanceState(state)
        state.putBoolean("requested",requested);state.putLong("receiptAt",receiptAt)
        state.putString("requestToken",requestToken)
        state.putString("table",selectedTable);state.putString("theme",selectedTheme);state.putString("design",selectedDesign)
        state.putBoolean("upcoming",showUpcoming)
    }
    override fun onResume(){super.onResume();handler.removeCallbacks(receipt);if(requested)handler.post(receipt)}
    override fun onPause(){handler.removeCallbacks(receipt);super.onPause()}
    private fun dark():Boolean {
        val value=if(selectedTheme=="app")cache?.optString("appearance","system") else selectedTheme
        return when(value){"dark"->true;"light"->false;else->resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK==Configuration.UI_MODE_NIGHT_YES}
    }
    private fun kind():String=pinSize ?: when(AppWidgetManager.getInstance(this).getAppWidgetInfo(id)?.provider?.className) {
        CourseWidgetWideProvider::class.java.name->"wide";CourseWidgetListProvider::class.java.name->"list";else->"small"
    }
    private fun showConfiguration() {
        val dark=dark();val colors=HomeWidgetDesign.palette("calendar",dark,this)
        val page=Color.parseColor(if(dark)"#172330" else "#F5F7F9")
        window.statusBarColor=page;window.navigationBarColor=page
        if(!dark)window.decorView.systemUiVisibility=View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        else window.decorView.systemUiVisibility=0
        fun dp(v:Int)=(v*resources.displayMetrics.density).toInt()
        fun shape(color:Int,radius:Int)=GradientDrawable().apply{setColor(color);cornerRadius=dp(radius).toFloat()}
        val content=LinearLayout(this).apply{orientation=LinearLayout.VERTICAL;setPadding(dp(22),dp(14),dp(22),dp(32));setBackgroundColor(page)}
        fun label(parent:LinearLayout,value:String,size:Float,weight:Int=400,color:Int=colors.ink):TextView = TextView(this).apply {
            text=value;textSize=size;typeface=HomeWidgetDesign.font(this@HomeWidgetConfigureActivity,weight);setTextColor(color);includeFontPadding=false
            setPadding(0,dp(9),0,dp(7));parent.addView(this,LinearLayout.LayoutParams(-1,-2))
        }
        Button(this).apply { text="返回";isAllCaps=false;textSize=14f;typeface=HomeWidgetDesign.font(this@HomeWidgetConfigureActivity,500);setTextColor(colors.accent);background=shape(colors.bg,22);setOnClickListener{finish()};content.addView(this,LinearLayout.LayoutParams(dp(74),dp(44))) }
        label(content,"桌面小组件",29f,700)
        val type=kind();val previewWidth=minOf(if(type=="small")220 else 330,(resources.configuration.screenWidthDp-68).coerceAtLeast(100))
        val nominal=HomeWidgetDesign.base(type)
        val stage=FrameLayout(this).apply{setPadding(dp(12),dp(18),dp(12),dp(18));background=shape(if(dark)0xff223347.toInt() else 0xffe8eef4.toInt(),28)}
        preview=ImageView(this).apply { scaleType=ImageView.ScaleType.FIT_CENTER;contentDescription="${HomeWidgetDesign.names[HomeWidgetDesign.designs.indexOf(selectedDesign)]}组件预览" }
        stage.addView(preview,FrameLayout.LayoutParams(dp(previewWidth),(dp(previewWidth)*nominal.height/nominal.width).toInt()).apply{gravity=android.view.Gravity.CENTER})
        content.addView(stage,LinearLayout.LayoutParams(-1,-2).apply{topMargin=dp(18);bottomMargin=dp(12)})
        label(content,"组件样式",17f,600)
        val choices=LinearLayout(this).apply{orientation=LinearLayout.HORIZONTAL}
        HomeWidgetDesign.designs.forEachIndexed { index,value ->
            val selected=value==selectedDesign
            Button(this).apply {
                text=HomeWidgetDesign.names[index];isAllCaps=false;textSize=13f;typeface=HomeWidgetDesign.font(this@HomeWidgetConfigureActivity,if(selected)600 else 400)
                setTextColor(if(selected)colors.accent else colors.muted)
                background=shape(if(selected)if(dark)0xff344c66.toInt() else 0xffdfeaf7.toInt() else colors.bg,15)
                isEnabled=!requested;setOnClickListener{selectedDesign=value;showConfiguration()}
                choices.addView(this,LinearLayout.LayoutParams(0,dp(48),1f).apply{if(index>0)marginStart=dp(8)})
            }
        }
        content.addView(choices)
        if (type == "list") {
            label(content,"显示范围",17f,600)
            val ranges = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            listOf(false to "今天优先", true to "未来 7 天").forEachIndexed { index, (range, name) ->
                Button(this).apply {
                    val selected = range == showUpcoming
                    text = name
                    textSize = 14f
                    isAllCaps = false
                    typeface = HomeWidgetDesign.font(this@HomeWidgetConfigureActivity, if (selected) 600 else 400)
                    setTextColor(if (selected) colors.roomInk else colors.ink)
                    background = shape(if (selected) colors.roomSurface else colors.bg, 15)
                    isEnabled = !requested
                    isSelected = selected
                    setOnClickListener { showUpcoming = range; showConfiguration() }
                    ranges.addView(this, LinearLayout.LayoutParams(0,dp(48),1f).apply { if (index > 0) marginStart = dp(8) })
                }
            }
            content.addView(ranges)
        }
        val tableIds=mutableListOf("");val tableNames=mutableListOf("跟随当前课表")
        if(valid)cache?.optJSONArray("tables")?.let { tables -> for(i in 0 until tables.length()){val t=tables.getJSONObject(i);tableIds.add(t.getString("id"));tableNames.add(t.getString("name"))} }
        if(selectedTable !in tableIds){tableIds.add(selectedTable);tableNames.add("原课表已删除，请重新选择")}
        label(content,"绑定课表",17f,600)
        Button(this).apply {
            text=tableNames[tableIds.indexOf(selectedTable)];isAllCaps=false;textSize=15f;setTextColor(colors.ink);typeface=HomeWidgetDesign.font(this@HomeWidgetConfigureActivity,500)
            background=shape(colors.bg,18);isEnabled=!requested
            setOnClickListener { AlertDialog.Builder(this@HomeWidgetConfigureActivity).setTitle("绑定课表").setSingleChoiceItems(tableNames.toTypedArray(),tableIds.indexOf(selectedTable)){ dialog,index -> selectedTable=tableIds[index];dialog.dismiss();showConfiguration() }.setNegativeButton("取消",null).show() }
            content.addView(this,LinearLayout.LayoutParams(-1,dp(54)))
        }
        label(content,"明暗外观",17f,600)
        val themes=listOf("app","system","light","dark");val themeNames=listOf("跟随应用","跟随系统","浅色","深色")
        Button(this).apply {
            text=themeNames[themes.indexOf(selectedTheme)];isAllCaps=false;textSize=15f;setTextColor(colors.ink);typeface=HomeWidgetDesign.font(this@HomeWidgetConfigureActivity,500)
            background=shape(colors.bg,18);isEnabled=!requested
            setOnClickListener { AlertDialog.Builder(this@HomeWidgetConfigureActivity).setTitle("明暗外观").setSingleChoiceItems(themeNames.toTypedArray(),themes.indexOf(selectedTheme)){ dialog,index -> selectedTheme=themes[index];dialog.dismiss();showConfiguration() }.setNegativeButton("取消",null).show() }
            content.addView(this,LinearLayout.LayoutParams(-1,dp(54)))
        }
        if(Build.VERSION.SDK_INT>=31) {
            label(content,"壁纸取色",17f,600)
            val prefs=HomeWidgetData.prefs(this)
            android.widget.Switch(this).apply {
                text="跟随桌面壁纸的颜色";textSize=15f;setTextColor(colors.ink);typeface=HomeWidgetDesign.font(this@HomeWidgetConfigureActivity,500)
                isChecked=prefs.getBoolean("dynamic_color",true);isEnabled=!requested
                setPadding(dp(16),0,dp(16),0);background=shape(colors.bg,18)
                setOnCheckedChangeListener { _,on ->
                    prefs.edit().putBoolean("dynamic_color",on).apply()
                    val app = applicationContext
                    HomeWidgetWork.execute { HomeWidgetRenderer.updateAll(app) }
                    showConfiguration()
                }
                content.addView(this,LinearLayout.LayoutParams(-1,dp(54)))
            }
        }
        status=label(content,if(requested)"等待桌面确认。若取消添加，可以返回后重试。" else if(!valid)"请先打开课汐同步课表，组件将自动更新。" else "",13f,400,colors.muted)
        action=Button(this).apply {
            text=if(requested)"等待桌面确认" else if(pinSize!=null)"确认并添加到桌面" else "保存组件"
            isAllCaps=false;textSize=16f;typeface=HomeWidgetDesign.font(this@HomeWidgetConfigureActivity,600)
            setTextColor(if(dark)Color.parseColor("#172330") else Color.WHITE);background=shape(colors.accent,26);isEnabled=!requested
            setOnClickListener{save()}
        }
        content.addView(action,LinearLayout.LayoutParams(-1,dp(54)).apply{topMargin=dp(12)})
        val scroll=ScrollView(this).apply{isFillViewport=true;addView(content)}
        scroll.setOnApplyWindowInsetsListener { view,insets ->
            if(Build.VERSION.SDK_INT>=30){val bars=insets.getInsets(WindowInsets.Type.systemBars());view.setPadding(bars.left,bars.top,bars.right,bars.bottom)}
            else { @Suppress("DEPRECATION") view.setPadding(insets.systemWindowInsetLeft,insets.systemWindowInsetTop,insets.systemWindowInsetRight,insets.systemWindowInsetBottom) }
            insets
        }
        setContentView(scroll);scroll.requestApplyInsets();renderPreview(type,previewWidth.toFloat())
        if(requested){handler.removeCallbacks(receipt);handler.post(receipt)}
    }
    private fun renderPreview(type:String,width:Float) {
        val token=++renderToken;val weak=WeakReference(this);val app=applicationContext
        val data=cache;val usable=valid;val tableId=selectedTable;val design=selectedDesign;val night=dark();val upcoming=showUpcoming
        HomeWidgetWork.execute {
            if(weak.get()?.renderToken!=token)return@execute
            val now=System.currentTimeMillis()
            val tables=data?.optJSONArray("tables")
            val actualId=tableId.ifBlank{data?.optString("activeId").orEmpty()}
            val table=if(usable && tables!=null)(0 until tables.length()).map{tables.getJSONObject(it)}.firstOrNull{it.optString("id")==actualId} else null
            val current=table!=null && runCatching{HomeWidgetData.local(table.getString("validFromLocal"))<=now && HomeWidgetData.local(table.getString("validUntilLocal"))>now}.getOrDefault(false)
            val available=if(current)HomeWidgetRenderer.courses(table!!,now).take(48) else emptyList()
            val courses=if(type=="list")HomeWidgetRenderer.listCourses(available,upcoming) else available
            val nominal=HomeWidgetDesign.base(type)
            val bitmap=HomeWidgetDesign.draw(app,type,design,night,width,width*nominal.height/nominal.width,courses,now,if(current) null else "打开课汐更新课表",footer=HomeWidgetRenderer.weekLabel(table,now),upcoming=upcoming)
            HomeWidgetWork.main { val activity=weak.get();if(activity!=null && !activity.isFinishing && !activity.isDestroyed && activity.renderToken==token)activity.preview?.setImageBitmap(bitmap) else bitmap.recycle() }
        }
    }
    private fun save() {
        if(requested)return
        if(pinSize!=null) {
            try {
                receiptAt=HomeWidgetData.prefs(this).getLong("pin_confirmed_at",0)
                if(HomeWidgetPin.request(this,pinSize!!,selectedTable,selectedTheme,selectedDesign,showUpcoming)) {
                    requestToken=HomeWidgetData.prefs(this).getString("pin_last_token",null)
                    requested=true;polls=0;showConfiguration()
                } else status?.text="此桌面未接受添加请求。请长按桌面 → 小组件 → 课汐。"
            } catch(_:Exception){status?.text="暂时无法添加。请返回后重试，或从桌面小组件列表添加。"}
            return
        }
        action?.isEnabled=false
        val weak=WeakReference(this);val app=applicationContext
        val table=selectedTable;val theme=selectedTheme;val design=selectedDesign;val widgetId=id;val upcoming=showUpcoming
        HomeWidgetWork.execute(rejected={action?.isEnabled=true}) {
            val result=runCatching {
                check(HomeWidgetData.prefs(app).edit().putString("table_$widgetId",table).putString("theme_$widgetId",theme)
                    .putString("design_$widgetId",design).putBoolean("upcoming_$widgetId",upcoming).commit())
                HomeWidgetRenderer.updateAll(app,widgetId)
            }
            HomeWidgetWork.main { weak.get()?.takeUnless{it.isFinishing || it.isDestroyed}?.apply {
                if(result.isSuccess){setResult(RESULT_OK,Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,widgetId));finish()}
                else {action?.isEnabled=true;status?.text="暂时无法保存，请重试。"}
            } }
        }
    }
}
