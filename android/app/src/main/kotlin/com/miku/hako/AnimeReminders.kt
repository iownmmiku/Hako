package com.miku.hako

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/**
 * 追番提醒。Dart 侧算好接下来一段时间的播出时间交过来，这里存下来，
 * 用系统闹钟定最近的一条，到点弹通知再定下一条。全程不联网，也不常驻后台。
 * 用的是不精确闹钟，省电模式下系统可能推迟几分钟到十几分钟。
 */
internal object AnimeReminders {
    const val EXTRA_SUBJECT = "openSubject"
    const val EXTRA_TITLE = "openSubjectTitle"
    private const val CHANNEL = "anime_reminder"
    private const val ITEMS = "items"

    /** 手机关机太久错过的提醒，只补一天之内的。 */
    private const val EXPIRE = 24 * 60 * 60 * 1000L

    private fun prefs(context: Context) = context.getSharedPreferences("anime_reminders", Context.MODE_PRIVATE)

    private fun load(context: Context): List<JSONObject> = runCatching {
        val items = JSONArray(prefs(context).getString(ITEMS, "[]"))
        List(items.length()) { items.getJSONObject(it) }
    }.getOrDefault(emptyList())

    private fun save(context: Context, items: List<JSONObject>) {
        // 广播接收器返回后进程随时可能被回收，所以等它写完。
        prefs(context).edit().putString(ITEMS, JSONArray(items).toString()).commit()
    }

    @Synchronized
    fun replace(context: Context, items: List<Map<String, Any>>) {
        // 新的安排只有将来的，先把到点了、闹钟还没响的弹出来。
        if (items.isNotEmpty()) fire(context)
        save(context, items.map { JSONObject(it) }.sortedBy { it.getLong("at") })
        arm(context)
    }

    /** 弹出到点的提醒，再定下一条。同一部番只弹最新的一条。 */
    @Synchronized
    fun fire(context: Context) {
        val now = System.currentTimeMillis()
        val (due, later) = load(context).partition { it.getLong("at") <= now }
        if (due.isNotEmpty()) save(context, later)
        due.filter { now - it.getLong("at") < EXPIRE }
            .associateBy { it.getString("id") }
            .values.forEach { show(context, it) }
        arm(context)
    }

    private fun arm(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val intent = PendingIntent.getBroadcast(
            context, 0, Intent(context, AnimeReminderReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val next = load(context).firstOrNull()
        if (next == null) {
            alarms.cancel(intent)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.getLong("at"), intent)
        }
    }

    fun allowed(context: Context): Boolean =
        context.getSystemService(NotificationManager::class.java)?.areNotificationsEnabled() == true

    private fun show(context: Context, item: JSONObject) {
        if (!allowed(context)) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val subject = item.getString("id")
        // CLEAR_TOP：正在看视频时回到已有的主界面，而不是再开一个。
        val open = Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(EXTRA_SUBJECT, subject)
            .putExtra(EXTRA_TITLE, item.optString("name"))
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "追番更新", NotificationManager.IMPORTANCE_DEFAULT)
            )
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val notification = builder
            .setSmallIcon(R.drawable.ic_stat_anime)
            .setContentTitle(item.getString("title"))
            .setContentText(item.getString("text"))
            .setWhen(item.getLong("at"))
            .setShowWhen(true)
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setContentIntent(
                PendingIntent.getActivity(
                    context, subject.hashCode(), open,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            )
            .build()
        manager.notify(subject, 0, notification)
    }
}

/** 闹钟到点；手机重启或应用更新后系统会清掉闹钟，也在这里补上。 */
class AnimeReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        AnimeReminders.fire(context.applicationContext)
    }
}
