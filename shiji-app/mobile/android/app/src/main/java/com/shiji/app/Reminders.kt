package com.shiji.app

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray

/** 提醒的 AlarmManager 重排与通知渠道常量（渠道在 ShijiApplication 里创建）。 */
object Reminders {
    const val ACTION_REMINDER = "com.shiji.app.action.REMINDER"
    const val CHANNEL_SOUND = "shiji_reminders_sound"
    const val CHANNEL_SILENT = "shiji_reminders_silent"

    const val EXTRA_EVENT_ID = "eventId"
    const val EXTRA_TITLE = "title"
    const val EXTRA_DATE = "date"
    const val EXTRA_TIME = "time"
    const val EXTRA_NOTE = "note"
    const val EXTRA_SOUND = "sound"

    private const val PREFS = "shiji_reminders"
    private const val KEY_CODES = "scheduled_codes"

    fun createChannels(context: Context) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val sound = NotificationChannel(
            CHANNEL_SOUND,
            "日程提醒",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "日程与任务的提醒通知"
            enableVibration(true)
        }
        val silent = NotificationChannel(
            CHANNEL_SILENT,
            "日程提醒（静音）",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "日程与任务的静默提醒通知（不响铃、不振动）"
            setSound(null, null)
            enableVibration(false)
            enableLights(false)
        }
        manager.createNotificationChannel(sound)
        manager.createNotificationChannel(silent)
    }

    private fun readCodes(context: Context): List<Int> {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_CODES, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).mapNotNull { i ->
                val v = arr.optInt(i, Int.MIN_VALUE)
                if (v == Int.MIN_VALUE) null else v
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun writeCodes(context: Context, codes: List<Int>) {
        val arr = JSONArray()
        codes.forEach { arr.put(it) }
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY_CODES, arr.toString()).apply()
    }

    private fun baseIntent(context: Context): Intent =
        Intent(context, ReminderReceiver::class.java).setAction(ACTION_REMINDER)

    private fun cancelAll(context: Context, alarmManager: AlarmManager) {
        for (code in readCodes(context)) {
            val pi = PendingIntent.getBroadcast(
                context,
                code,
                baseIntent(context),
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )
            if (pi != null) {
                try {
                    alarmManager.cancel(pi)
                } catch (_: Exception) {
                    // 忽略：系统可能已清除。
                }
                pi.cancel()
            }
        }
    }

    private fun stableCode(eventId: String, at: Long, used: MutableSet<Int>): Int {
        var code = "$eventId@$at".hashCode()
        var guard = 0
        while (!used.add(code) && guard < 64) {
            code = 31 * code + 1
            guard += 1
        }
        return code
    }

    private fun eventTimeText(event: Event): String =
        if (event.allDay) "全天" else "${event.start}–${event.end}"

    /**
     * 重排全部提醒：先取消上次安排的全部 alarm，再按当前状态为未来未完成日程排程。
     * 每次启动、状态变更（编辑/完成/删除/设置/同步）都会调用。
     */
    @SuppressLint("MissingPermission") // 精确闹钟前已检查 canScheduleExactAlarms()，并捕获 SecurityException 降级。
    fun reschedule(context: Context, state: AppState) {
        val app = context.applicationContext
        val alarmManager = app.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        cancelAll(app, alarmManager)

        if (!state.settings.desktopNotify) {
            writeCodes(app, emptyList())
            return
        }
        val now = System.currentTimeMillis()
        val used = mutableSetOf<Int>()
        val scheduled = mutableListOf<Int>()
        val sound = state.settings.reminderSound

        state.events
            .asSequence()
            .filter { !it.done && it.reminder != null }
            .sortedWith(compareBy<Event> { it.date }.thenBy { it.start }.thenBy { it.id })
            .forEach { event ->
                val at = reminderAt(event) ?: return@forEach
                if (at <= now) return@forEach
                val code = stableCode(event.id, at, used)
                val intent = baseIntent(app).apply {
                    putExtra(EXTRA_EVENT_ID, event.id)
                    putExtra(EXTRA_TITLE, event.title)
                    putExtra(EXTRA_DATE, event.date)
                    putExtra(EXTRA_TIME, eventTimeText(event))
                    putExtra(EXTRA_NOTE, event.note.take(160))
                    putExtra(EXTRA_SOUND, sound)
                }
                val pendingIntent = PendingIntent.getBroadcast(
                    app,
                    code,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                val ok = try {
                    val canExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()
                    if (canExact) {
                        alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pendingIntent)
                    } else {
                        alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pendingIntent)
                    }
                    true
                } catch (_: SecurityException) {
                    try {
                        alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pendingIntent)
                        true
                    } catch (_: Exception) {
                        false
                    }
                } catch (_: Exception) {
                    false
                }
                if (ok) scheduled.add(code)
            }
        writeCodes(app, scheduled)
    }

    /** 下一次会触发的提醒时间（用于设置页提示/调试；无则 null）。 */
    fun nextReminderAt(state: AppState, now: Long = System.currentTimeMillis()): Long? {
        if (!state.settings.desktopNotify) return null
        return state.events
            .asSequence()
            .filter { !it.done && it.reminder != null }
            .mapNotNull { reminderAt(it) }
            .filter { it > now }
            .minOrNull()
    }
}

/** 通知展示辅助（Receiver 与测试共用）。 */
object ReminderNotifier {
    fun notify(context: Context, notificationId: Int, title: String, timeText: String, note: String, sound: Boolean) {
        if (!RemindersPermission.canPost(context)) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val channelId = if (sound) Reminders.CHANNEL_SOUND else Reminders.CHANNEL_SILENT
        if (manager.getNotificationChannel(channelId) == null) Reminders.createChannels(context)
        val open = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val contentIntent = PendingIntent.getActivity(
            context,
            notificationId,
            open,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val text = if (note.isNotBlank()) "$timeText · $note" else timeText
        val builder = androidx.core.app.NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.drawable.ic_stat_shiji)
            .setColor(0xFF1D5648.toInt())
            .setContentTitle(title.ifBlank { "日程提醒" })
            .setContentText(text)
            .setStyle(androidx.core.app.NotificationCompat.BigTextStyle().bigText(text))
            .setSubText("时迹")
            .setCategory(androidx.core.app.NotificationCompat.CATEGORY_REMINDER)
            .setPriority(androidx.core.app.NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(contentIntent)
            .setAutoCancel(true)
            .setSilent(!sound)
        try {
            androidx.core.app.NotificationManagerCompat.from(context).notify(notificationId, builder.build())
        } catch (_: SecurityException) {
            // 权限被撤销时忽略。
        }
    }
}

object RemindersPermission {
    fun canPost(context: Context): Boolean {
        if (Build.VERSION.SDK_INT >= 33) {
            return androidx.core.content.ContextCompat.checkSelfPermission(
                context,
                android.Manifest.permission.POST_NOTIFICATIONS,
            ) == android.content.pm.PackageManager.PERMISSION_GRANTED
        }
        return androidx.core.app.NotificationManagerCompat.from(context).areNotificationsEnabled()
    }
}
