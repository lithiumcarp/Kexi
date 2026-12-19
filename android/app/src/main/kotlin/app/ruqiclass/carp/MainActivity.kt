package app.ruqiclass.carp

import android.app.Activity
import android.Manifest
import android.content.pm.PackageManager
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Rect
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min

class MainActivity : FlutterActivity() {
    private var aiVoiceCapture: AiVoiceCapture? = null
    private var systemSpeech: SystemSpeech? = null
    private var widgetNavigation: MethodChannel? = null
    private var pendingWidgetLaunch: Map<String, String>? = null
    private var aiCredentialVault: AiCredentialVault? = null
    private var csvDocuments: CsvDocuments? = null
    private var pending: MethodChannel.Result? = null
    // Longest edge for the pending pick: avatar 1024 by default, wallpaper asks for more.
    private var pendingMaxEdge = 1024
    private val requestAvatar = 6041
    private val avatarWorker = Executors.newSingleThreadExecutor()
    private var pendingCrop: MethodChannel.Result? = null
    private val storageWorker = Executors.newSingleThreadExecutor()
    private var storageBusy = false
    private var destroyed = false
    private val reminderWorker = Executors.newSingleThreadExecutor()
    private var reminderPermission: MethodChannel.Result? = null
    private val requestReminders = 6042

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val voiceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.ruqiclass.carp/ai-voice-capture")
        aiVoiceCapture = AiVoiceCapture(this, voiceChannel)
        voiceChannel.setMethodCallHandler(aiVoiceCapture!!::handle)
        val speechChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.ruqiclass.carp/system-speech")
        systemSpeech = SystemSpeech(this, speechChannel)
        speechChannel.setMethodCallHandler(systemSpeech!!::handle)
        val homeWidgets = HomeWidgetController(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.ruqiclass.carp/home-widgets")
            .setMethodCallHandler { call, result -> if (!homeWidgets.handle(call, result)) result.notImplemented() }
        pendingWidgetLaunch = widgetLaunch(intent)
        widgetNavigation = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.ruqiclass.carp/widget-navigation").also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "take") { result.success(pendingWidgetLaunch); pendingWidgetLaunch = null }
                else result.notImplemented()
            }
        }
        val aiBackgroundChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.ruqiclass.carp/ai-background")
        aiBackgroundChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    try {
                        AiBackgroundService.onExpired = { runOnUiThread { aiBackgroundChannel.invokeMethod("expired", null) } }
                        AiBackgroundService.onUnavailable = { runOnUiThread { aiBackgroundChannel.invokeMethod("unavailable", null) } }
                        val request = Intent(this, AiBackgroundService::class.java)
                        if (Build.VERSION.SDK_INT >= 26) startForegroundService(request) else startService(request)
                        result.success(true)
                    } catch (_: Exception) { result.success(false) }
                }
                "finish" -> {
                    stopService(Intent(this, AiBackgroundService::class.java))
                    AiBackgroundService.onExpired = null
                    AiBackgroundService.onUnavailable = null
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        aiCredentialVault = AiCredentialVault(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AiCredentialVault.CHANNEL_NAME)
            .setMethodCallHandler(aiCredentialVault!!::handle)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.ruqiclass.carp/ai-time")
            .setMethodCallHandler { call, result ->
                if (call.method == "elapsed") result.success(android.os.SystemClock.elapsedRealtime())
                else result.notImplemented()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.ruqiclass.carp/device")
            .setMethodCallHandler { call, result ->
                if (call.method != "soc") result.notImplemented()
                else {
                    // SOC_MODEL is a part number (SM8350, MT6895) and is often
                    // "unknown" on upgraded phones; return every fallback the
                    // Dart resolver can try (platform, hardware, cpuinfo).
                    val api31 = Build.VERSION.SDK_INT >= 31
                    result.success(mapOf(
                        "manufacturer" to clean(if (api31) Build.SOC_MANUFACTURER else sysProp("ro.soc.manufacturer")),
                        "model" to clean(if (api31) Build.SOC_MODEL else sysProp("ro.soc.model")),
                        "platform" to clean(sysProp("ro.board.platform")),
                        "hardware" to clean(Build.HARDWARE),
                        "board" to clean(Build.BOARD),
                        "cpuinfo" to clean(cpuinfoHardware()),
                        "marketName" to clean(sysProp("ro.product.marketname")).ifEmpty { Build.MODEL ?: "" },
                        "brand" to (Build.BRAND ?: ""),
                        "sdk" to Build.VERSION.SDK_INT
                    ))
                }
            }
        csvDocuments = CsvDocuments(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.ruqiclass.carp/csv")
            .setMethodCallHandler { call, result -> csvDocuments!!.handle(call, result) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.ruqiclass.carp/reminders")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestIslandPermission" -> IslandShizukuClient.requestPermission { granted ->
                        runOnUiThread { if (!destroyed) result.success(granted) }
                    }
                    "openShizuku", "shizukuDownload", "shizukuGuide", "shizukuDeveloperSettings" -> {
                        try {
                            val destination = when (call.method) {
                                "shizukuDownload" -> Intent(Intent.ACTION_VIEW, Uri.parse("https://shizuku.rikka.app/download/"))
                                "shizukuGuide" -> Intent(Intent.ACTION_VIEW, Uri.parse("https://shizuku.rikka.app/zh-hans/guide/setup/"))
                                "shizukuDeveloperSettings" -> Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)
                                else -> packageManager.getLaunchIntentForPackage(IslandShizukuClient.MANAGER)
                                    ?: Intent(Intent.ACTION_VIEW, Uri.parse("https://shizuku.rikka.app/download/"))
                            }
                            startActivity(destination)
                            result.success(null)
                        } catch (_: Exception) {
                            result.error("shizuku_guidance_unavailable", "未能打开页面，请按授权指引手动进入", null)
                        }
                    }
                    "status", "replace", "test", "testDelayed", "cancelDelayedTest", "diagnostics", "acknowledgeCheck", "testLive", "cancelLiveTest", "setLocalIsland", "restoreLocalIsland" -> reminderWorker.execute {
                        try {
                            val reminders = CourseReminders(applicationContext)
                            val value = when (call.method) {
                                "replace" -> reminders.replace(call.arguments as? Map<*, *>
                                    ?: throw IllegalArgumentException("Invalid reminder plan"))
                                "test" -> reminders.test()
                                "testDelayed" -> reminders.testDelayed()
                                "cancelDelayedTest" -> { reminders.cancelDelayedTest(); null }
                                "diagnostics" -> reminders.diagnosticRows()
                                "acknowledgeCheck" -> reminders.acknowledgeCheck()
                                "testLive" -> reminders.testLive()
                                "setLocalIsland" -> reminders.setLocalIsland(call.arguments as? Boolean
                                    ?: throw IllegalArgumentException("Invalid compatibility choice"))
                                "restoreLocalIsland" -> reminders.restoreLocalIsland()
                                "cancelLiveTest" -> { reminders.updateLiveTest(true); null }
                                else -> reminders.status()
                            }
                            runOnUiThread { if (!destroyed) result.success(value) }
                        } catch (_: Exception) {
                            runOnUiThread { if (!destroyed) result.error("reminder_failed", "无法同步本地提醒，请稍后重试", null) }
                        }
                    }
                    "requestPermission" -> {
                        if (reminderPermission != null) {
                            result.error("permission_busy", "正在请求通知权限", null)
                        } else if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                            reminderPermission = result
                            try { requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), requestReminders) }
                            catch (_: Exception) {
                                reminderPermission = null
                                result.error("permission_unavailable", "无法打开通知权限请求，请从系统设置进入课汐", null)
                            }
                        } else result.success(CourseReminders(applicationContext).notificationsAllowed())
                    }
                    "notificationSettings", "exactSettings", "batterySettings", "autostartSettings", "liveSettings", "beforeChannelSettings", "endingChannelSettings", "afterChannelSettings" -> {
                        try {
                            val xiaomi = Build.MANUFACTURER.equals("xiaomi", true) || Build.BRAND.equals("redmi", true) || Build.BRAND.equals("poco", true)
                            val intent = when {
                                call.method == "autostartSettings" && xiaomi ->
                                    Intent().setComponent(android.content.ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"))
                                call.method == "batterySettings" && xiaomi ->
                                    Intent().setComponent(android.content.ComponentName("com.miui.powerkeeper", "com.miui.powerkeeper.ui.HiddenAppsConfigActivity"))
                                        .putExtra("package_name", packageName).putExtra("package_label", "课汐")
                                call.method.endsWith("ChannelSettings") && Build.VERSION.SDK_INT >= 26 -> {
                                    val kind = call.method.removeSuffix("ChannelSettings")
                                    val index = CourseReminders.KINDS.indexOf(kind)
                                    require(index >= 0)
                                    Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                                        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                        .putExtra(Settings.EXTRA_CHANNEL_ID, CourseReminders.CHANNELS[index])
                                }
                                call.method == "liveSettings" && Build.VERSION.SDK_INT >= 36 -> {
                                    val promotion = Intent("android.settings.APP_NOTIFICATION_PROMOTION_SETTINGS")
                                        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                    if (promotion.resolveActivity(packageManager) != null) promotion
                                    else Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                }
                                call.method == "liveSettings" && Build.VERSION.SDK_INT >= 26 ->
                                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                call.method == "notificationSettings" && Build.VERSION.SDK_INT >= 26 ->
                                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                                call.method == "exactSettings" && Build.VERSION.SDK_INT >= 31 ->
                                    Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName"))
                                else -> Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                            }
                            val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                            try {
                                startActivity(if (intent.resolveActivity(packageManager) != null) intent else fallback)
                            } catch (_: Exception) {
                                // OEM pages (MIUI autostart/battery) may be unexported on some builds.
                                startActivity(fallback)
                            }
                            result.success(null)
                        } catch (_: Exception) { result.error("settings_unavailable", "无法打开系统设置，请从系统应用管理进入课汐", null) }
                    }
                    else -> result.notImplemented()
                }
            }
        val storage = AppStorage(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.ruqiclass.carp/storage")
            .setMethodCallHandler { call, result ->
                if (call.method != "read" && call.method != "clearCache") {
                    result.notImplemented()
                } else if (storageBusy) {
                    result.error("storage_busy", "正在处理存储，请稍候", null)
                } else {
                    storageBusy = true
                    storageWorker.execute {
                        try {
                            val value = if (call.method == "read") storage.read() else storage.clearCache()
                            runOnUiThread {
                                storageBusy = false
                                if (!destroyed) result.success(value)
                            }
                        } catch (_: Exception) {
                            runOnUiThread {
                                storageBusy = false
                                if (!destroyed) result.error("storage_failed", "无法读取或清理存储，请稍后重试", null)
                            }
                        }
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.ruqiclass.carp/avatar")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "directory" -> result.success(File(filesDir, "avatars").absolutePath)
                    "crop" -> {
                        if (pendingCrop != null) {
                            result.error("busy", "正在裁切头像，请稍候", null)
                        } else {
                            val bytes = call.argument<ByteArray>("bytes")
                            val left = call.argument<Number>("left")?.toDouble()
                            val top = call.argument<Number>("top")?.toDouble()
                            val side = call.argument<Number>("size")?.toDouble()
                            if (bytes == null || bytes.isEmpty() || bytes.size > 2 * 1024 * 1024 ||
                                left == null || top == null || side == null || !left.isFinite() || !top.isFinite() || !side.isFinite()) {
                                result.error("crop_invalid", "头像裁切范围无效，请重新选择", null)
                            } else {
                                pendingCrop = result
                                avatarWorker.execute {
                                    try {
                                        val cropped = cropAvatar(bytes, left, top, side)
                                        runOnUiThread { if (!destroyed && pendingCrop === result) { pendingCrop = null; result.success(cropped) } }
                                    } catch (_: Exception) {
                                        runOnUiThread { if (!destroyed && pendingCrop === result) { pendingCrop = null; result.error("crop_failed", "头像裁切失败，请重新选择", null) } }
                                    } catch (_: OutOfMemoryError) {
                                        runOnUiThread { if (!destroyed && pendingCrop === result) { pendingCrop = null; result.error("crop_memory", "图片过大，请选择较小的图片", null) } }
                                    }
                                }
                            }
                        }
                    }
                    "pick" -> {
                        if (pending != null) {
                            result.error("busy", "正在选择头像，请稍候", null)
                        } else {
                            pending = result
                            pendingMaxEdge = (call.argument<Number>("maxEdge")?.toInt() ?: 1024).coerceIn(256, 4096)
                            try {
                                val photo = if (Build.VERSION.SDK_INT >= 33)
                                    Intent(MediaStore.ACTION_PICK_IMAGES).apply { type = "image/*" }
                                else null
                                val intent = if (photo != null && photo.resolveActivity(packageManager) != null) photo
                                else Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                    type = "image/*"
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                startActivityForResult(intent, requestAvatar)
                            } catch (error: Exception) {
                                pending = null
                                result.error("picker_unavailable", "无法打开系统图片选择器，请稍后重试", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onResume() {
        super.onResume()
        requestHighRefresh()
        refreshWidgetsIfWallpaperChanged()
        if (!destroyed) reminderWorker.execute { CourseReminders(applicationContext).status() }
    }

    override fun onPause() {
        aiVoiceCapture?.onInactive()
        systemSpeech?.onInactive()
        super.onPause()
    }

    private fun widgetLaunch(value: Intent?): Map<String, String>? {
        if (value?.action != "app.ruqiclass.carp.HOME_WIDGET" || !value.getBooleanExtra("homeWidget", false)) return null
        val table = value.getStringExtra("timetableId") ?: return null
        if (table.isEmpty() || table.length > 256) return null
        return buildMap {
            put("timetableId", table)
            for (key in listOf("courseId", "originId", "date")) {
                val text = value.getStringExtra(key)
                if (text != null && text.length <= 1024) put(key, text)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val launch = widgetLaunch(intent) ?: return
        widgetNavigation?.invokeMethod("open", launch)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (aiVoiceCapture?.onPermissionResult(requestCode, permissions, grantResults) == true) return
        if (requestCode == requestReminders) {
            reminderPermission?.success(CourseReminders(applicationContext).notificationsAllowed())
            reminderPermission = null
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (csvDocuments?.onResult(requestCode, resultCode, data) == true) return
        if (requestCode != requestAvatar) return
        val result = pending ?: return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pending = null
            result.success(null)
            return
        }
        // Decode on a worker, downsample before allocating, and copy only a small JPEG.
        Thread {
            try {
                val bytes = normalizeAvatar(uri, pendingMaxEdge)
                runOnUiThread {
                    if (pending === result) { pending = null; result.success(bytes) }
                }
            } catch (error: Exception) {
                runOnUiThread {
                    if (pending === result) {
                        pending = null
                        result.error("invalid_image", "无法读取这张图片，请选择已下载到本机的有效图片", null)
                    }
                }
            } catch (error: OutOfMemoryError) {
                runOnUiThread {
                    if (pending === result) {
                        pending = null
                        result.error("image_memory", "图片过大，请选择较小的图片", null)
                    }
                }
            }
        }.start()
    }

    private fun normalizeAvatar(uri: Uri, maxEdge: Int = 1024): ByteArray {
        val bitmap = if (Build.VERSION.SDK_INT >= 28) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(contentResolver, uri)) { decoder, info, _ ->
                val width = info.size.width
                val height = info.size.height
                require(width > 0 && height > 0)
                val ratio = min(1.0, maxEdge.toDouble() / max(width, height))
                decoder.setTargetSize(max(1, (width * ratio).toInt()), max(1, (height * ratio).toInt()))
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }
        } else {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            contentResolver.openInputStream(uri).use { BitmapFactory.decodeStream(it, null, bounds) }
            require(bounds.outWidth > 0 && bounds.outHeight > 0)
            val options = BitmapFactory.Options().apply { inSampleSize = 1 }
            while (max(bounds.outWidth, bounds.outHeight) / options.inSampleSize > maxEdge) options.inSampleSize *= 2
            val decoded = contentResolver.openInputStream(uri).use { BitmapFactory.decodeStream(it, null, options) }
                ?: throw IllegalArgumentException("Not an image")
            // Android 24–27 BitmapFactory does not apply EXIF orientation itself.
            val orientation = try {
                contentResolver.openInputStream(uri).use { stream ->
                    if (stream == null) ExifInterface.ORIENTATION_NORMAL
                    else ExifInterface(stream).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
                }
            } catch (_: Exception) { ExifInterface.ORIENTATION_NORMAL }
            val matrix = Matrix()
            when (orientation) {
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.setScale(-1f, 1f)
                ExifInterface.ORIENTATION_ROTATE_180 -> matrix.setRotate(180f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.setScale(1f, -1f)
                ExifInterface.ORIENTATION_TRANSPOSE -> { matrix.setRotate(90f); matrix.postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_ROTATE_90 -> matrix.setRotate(90f)
                ExifInterface.ORIENTATION_TRANSVERSE -> { matrix.setRotate(270f); matrix.postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_ROTATE_270 -> matrix.setRotate(270f)
            }
            if (matrix.isIdentity) decoded else Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, matrix, true).also { if (it !== decoded) decoded.recycle() }
        }
        try {
            // Preserve the complete normalized photograph for user cropping.
            val output = Bitmap.createBitmap(bitmap.width, bitmap.height, Bitmap.Config.ARGB_8888)
            try {
                val canvas = Canvas(output)
                canvas.drawColor(Color.WHITE)
                canvas.drawBitmap(bitmap, 0f, 0f, Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG))
                var quality = 88
                while (true) {
                    val encoded = ByteArrayOutputStream().use { stream ->
                        check(output.compress(Bitmap.CompressFormat.JPEG, quality, stream))
                        stream.toByteArray()
                    }
                    // Large wallpaper picks must fit the 3 MB Dart write limit.
                    if (maxEdge <= 1024 || encoded.size <= 3 * 1024 * 1024 || quality <= 60) return encoded
                    quality -= 10
                }
            } finally { output.recycle() }
        } finally { bitmap.recycle() }
    }

    private fun cropAvatar(bytes: ByteArray, left: Double, top: Double, side: Double): ByteArray {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        require(bounds.outWidth in 1..2048 && bounds.outHeight in 1..2048 && bounds.outWidth.toLong() * bounds.outHeight <= 4194304)
        require(left >= 0 && top >= 0 && side > 0 && side <= min(bounds.outWidth, bounds.outHeight) &&
            left + side <= bounds.outWidth + .001 && top + side <= bounds.outHeight + .001)
        val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: throw IllegalArgumentException("Invalid image")
        try {
            val pixels = max(1, min(side.toInt(), min(bitmap.width, bitmap.height)))
            val x = left.toInt().coerceIn(0, bitmap.width - pixels)
            val y = top.toInt().coerceIn(0, bitmap.height - pixels)
            val output = Bitmap.createBitmap(512, 512, Bitmap.Config.ARGB_8888)
            try {
                val canvas = Canvas(output); canvas.drawColor(Color.WHITE)
                canvas.drawBitmap(bitmap, Rect(x, y, x + pixels, y + pixels), Rect(0, 0, 512, 512), Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG))
                return ByteArrayOutputStream().use { stream ->
                    check(output.compress(Bitmap.CompressFormat.JPEG, 88, stream)); stream.toByteArray()
                }
            } finally { output.recycle() }
        } finally { bitmap.recycle() }
    }

    override fun onDestroy() {
        aiVoiceCapture?.close()
        aiVoiceCapture = null
        systemSpeech?.close()
        systemSpeech = null
        widgetNavigation?.setMethodCallHandler(null)
        widgetNavigation = null
        stopService(Intent(this, AiBackgroundService::class.java))
        AiBackgroundService.onExpired = null
        AiBackgroundService.onUnavailable = null
        aiCredentialVault?.close()
        csvDocuments?.close()
        destroyed = true
        avatarWorker.shutdown()
        pendingCrop?.success(null)
        pendingCrop = null
        storageWorker.shutdown()
        reminderWorker.shutdown()
        reminderPermission?.success(false)
        reminderPermission = null
        pending?.success(null)
        pending = null
        super.onDestroy()
    }

    private fun sysProp(key: String): String = try {
        val c = Class.forName("android.os.SystemProperties")
        (c.getMethod("get", String::class.java, String::class.java).invoke(null, key, "") as String).trim()
    } catch (_: Throwable) { "" }

    private fun cpuinfoHardware(): String = try {
        java.io.File("/proc/cpuinfo").useLines { lines ->
            lines.firstOrNull { it.startsWith("Hardware") }?.substringAfter(':')?.trim().orEmpty()
        }
    } catch (_: Throwable) { "" }

    private fun clean(v: String?): String =
        v?.trim()?.takeUnless { it.isEmpty() || it.equals("unknown", true) }.orEmpty()

    /**
     * HyperOS may cap unknown apps at 60 Hz. Ask for the panel's highest
     * refresh mode at the current resolution (the system may still decide).
     */
    /** Widgets bake bitmaps, so a new wallpaper palette needs one re-render. */
    private fun refreshWidgetsIfWallpaperChanged() {
        if (!HomeWidgetDesign.dynamicEnabled(this)) return
        try {
            val seed = getColor(android.R.color::class.java.getField("system_accent1_600").getInt(null))
            val prefs = HomeWidgetData.prefs(this)
            if (prefs.getInt("dyn_seed", 0) == seed) return
            prefs.edit().putInt("dyn_seed", seed).apply()
            reminderWorker.execute { HomeWidgetRenderer.updateAll(applicationContext) }
        } catch (_: Throwable) {}
    }

    private fun requestHighRefresh() {
        try {
            val display = if (Build.VERSION.SDK_INT >= 30) display else @Suppress("DEPRECATION") windowManager.defaultDisplay
            val current = display?.mode ?: return
            val best = display.supportedModes
                .filter { it.physicalWidth == current.physicalWidth && it.physicalHeight == current.physicalHeight }
                .maxByOrNull { it.refreshRate } ?: return
            if (best.modeId != window.attributes.preferredDisplayModeId) {
                val attrs = window.attributes
                attrs.preferredDisplayModeId = best.modeId
                window.attributes = attrs
            }
        } catch (_: Throwable) {}
    }
}
