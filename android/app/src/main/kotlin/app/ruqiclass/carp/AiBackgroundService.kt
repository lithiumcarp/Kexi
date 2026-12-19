package app.ruqiclass.carp

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager

/** Finite, user-initiated network fetch. No sticky restart or boot receiver. */
class AiBackgroundService : Service() {
    companion object {
        const val CHANNEL = "kexi_ai_task"
        const val ID = 25401
        var onExpired: (() -> Unit)? = null
        var onUnavailable: (() -> Unit)? = null
    }
    private val handler = Handler(Looper.getMainLooper())
    private var wake: PowerManager.WakeLock? = null
    private val expire = Runnable { onExpired?.invoke(); stopSelf() }

    override fun onCreate() {
        super.onCreate()
        try {
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(CHANNEL, "AI 后台任务", NotificationManager.IMPORTANCE_LOW).apply {
                description = "仅在助手处理当前请求时显示，结束后自动关闭"
                setShowBadge(false)
            })
        }
        val open = PendingIntent.getActivity(this, ID, Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        val notification = builder.setSmallIcon(R.drawable.ic_course_reminder)
            .setContentTitle("课汐助手正在处理")
            .setContentText("可返回应用查看，完成后自动结束后台任务")
            .setContentIntent(open).setOngoing(true).setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_PROGRESS).build()
        if (Build.VERSION.SDK_INT >= 29) startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        else startForeground(ID, notification)
        wake = (getSystemService(POWER_SERVICE) as PowerManager).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "kexi:ai-request").apply {
            setReferenceCounted(false)
            acquire(10 * 60 * 1000L)
        }
        handler.postDelayed(expire, 10 * 60 * 1000L)
        } catch (_: RuntimeException) {
            // Platform FGS limits/permissions must never crash the Flutter app.
            onUnavailable?.invoke()
            stopSelf()
        }
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_NOT_STICKY
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onTimeout(startId: Int, fgsType: Int) { onExpired?.invoke(); stopSelf() }
    override fun onDestroy() {
        handler.removeCallbacks(expire)
        wake?.let { if (it.isHeld) it.release() }
        wake = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }
}
