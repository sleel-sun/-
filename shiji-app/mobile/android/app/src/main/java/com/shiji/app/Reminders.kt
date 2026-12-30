package com.shiji.app

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import androidx.compose.ui.graphics.toArgb
import org.json.JSONArray

/** 提醒的 AlarmManager 重排与通知渠道常量（渠道在 ShijiApplication 里创建）。 */
object Reminders {
    const val ACTION_REMINDER = "com.shiji.app.action.REMINDER"
    // 渠道 id 换新：Android 的提示音只在首次创建渠道时生效，沿用旧 id 会让升级用户听不到新声音。
    const val CHANNEL_SOUND = "shiji_reminders_chime"
    const val CHANNEL_SILENT = "shiji_reminders_silent"

    const val EXTRA_EVENT_ID = "eventId"
    const val EXTRA_TITLE = "title"
    const val EXTRA_DATE = "date"
    const val EXTRA_TIME = "time"
    const val EXTRA_NOTE = "note"
    const val EXTRA_SOUND = "sound"
    const val EXTRA_AT = "at"

    private const val PREFS = "shiji_reminders"
    private const val KEY_CODES = "scheduled_codes"
    private const val KEY_FIRED = "fired_v1"
    private const val FIRED_KEEP_MS = 30L * 24 * 60 * 60 * 1000

    fun createChannels(context: Context) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val sound = NotificationChannel(
            CHANNEL_SOUND,
            "日程提醒",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "日程与任务的提醒通知"
            setSound(
                Uri.parse("android.resource://${context.packageName}/${R.raw.shiji_reminder}"),
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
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

    private fun readFired(context: Context): MutableMap<String, Long> {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_FIRED, null)
            ?: return mutableMapOf()
        val out = mutableMapOf<String, Long>()
        try {
            val obj = org.json.JSONObject(raw)
            val keys = obj.keys()
            while (keys.hasNext()) {
                val k = keys.next()
                val v = obj.optLong(k, 0L)
                if (v > 0L) out[k] = v
            }
        } catch (_: Exception) {
            return mutableMapOf()
        }
        return out
    }

    private fun writeFired(context: Context, fired: Map<String, Long>) {
        val obj = org.json.JSONObject()
        for ((k, v) in fired) obj.put(k, v)
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString(KEY_FIRED, obj.toString()).apply()
    }

    private fun isReminderChannel(channelId: String?): Boolean =
        channelId == CHANNEL_SOUND || channelId == CHANNEL_SILENT

    /**
     * 通知栏里仍然存在的提醒通知数量（= 未读提醒数，桌面图标角标按它显示）。
     * excludeId 用于排除即将被同 id 覆盖的那一条。
     */
    fun activeCount(context: Context, excludeId: Int? = null): Int {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return 0
        return try {
            manager.activeNotifications.count { sbn ->
                isReminderChannel(sbn.notification.channelId) && sbn.id != excludeId
            }
        } catch (_: Exception) {
            0
        }
    }

    /**
     * 打开 App 即视为已读：清掉通知栏里的提醒通知，桌面图标角标随之清零。
     * 只动提醒渠道的通知，不碰其他通知。
     */
    fun cancelActiveNotifications(context: Context) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        try {
            manager.activeNotifications
                .filter { isReminderChannel(it.notification.channelId) }
                .forEach { manager.cancel(it.id) }
        } catch (_: Exception) {
            // 读取活动通知失败时忽略（角标保持原样）。
        }
    }

    /**
     * 记录闹钟已经触发过的提醒：AlarmManager 触发的通知不经过 reschedule，
     * 不记的话下次重排会把同一条提醒再补发一遍，角标也会多数一条。
     */
    fun markFired(context: Context, eventId: String, at: Long) {
        if (eventId.isBlank() || at <= 0L) return
        val app = context.applicationContext
        val fired = readFired(app)
        fired["$eventId|$at"] = System.currentTimeMillis()
        writeFired(app, fired)
    }

    private fun eventEndAt(event: Event): Long? {
        if (event.allDay) {
            val base = localMillis(event.date, "23:59") ?: return null
            return base + 59_999L
        }
        val end = if (isValidTime(event.end)) event.end else "23:59"
        return localMillis(event.date, end)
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
        val fired = readFired(app).filterValues { it > now - FIRED_KEEP_MS }.toMutableMap()
        var firedChanged = false

        state.events
            .asSequence()
            .filter { !it.done && it.reminder != null }
            .sortedWith(compareBy<Event> { it.date }.thenBy { it.start }.thenBy { it.id })
            .forEach { event ->
                val at = reminderAt(event) ?: return@forEach
                val endAt = eventEndAt(event) ?: return@forEach
                if (now > endAt) return@forEach
                if (at <= now) {
                    // 提醒时间已过但日程还没结束：立刻补发一次（和网页端一致），每条只补一次。
                    val key = "${event.id}|$at"
                    if (fired.containsKey(key)) return@forEach
                    if (RemindersPermission.canPost(app)) {
                        fired[key] = now
                        firedChanged = true
                        val dateText = if (isValidDate(event.date)) dayLabel(event.date) else event.date
                        val timeText = listOf(dateText, eventTimeText(event))
                            .filter { it.isNotBlank() }
                            .joinToString(" · ")
                        ReminderNotifier.notify(
                            context = app,
                            notificationId = key.hashCode(),
                            title = event.title.ifBlank { "日程提醒" },
                            timeText = timeText,
                            note = event.note.take(160),
                            sound = sound,
                        )
                    }
                    return@forEach
                }
                val code = stableCode(event.id, at, used)
                val intent = baseIntent(app).apply {
                    putExtra(EXTRA_EVENT_ID, event.id)
                    putExtra(EXTRA_TITLE, event.title)
                    putExtra(EXTRA_DATE, event.date)
                    putExtra(EXTRA_TIME, eventTimeText(event))
                    putExtra(EXTRA_NOTE, event.note.take(160))
                    putExtra(EXTRA_SOUND, sound)
                    putExtra(EXTRA_AT, at)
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
        if (firedChanged) writeFired(app, fired)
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
        // 桌面图标角标：这一条加上通知栏里已有的提醒 = 当前未读提醒数。
        val unread = Reminders.activeCount(context, notificationId) + 1
        val builder = androidx.core.app.NotificationCompat.Builder(context, channelId)
            .setSmallIcon(R.drawable.ic_stat_shiji)
            .setColor(BrandGreen.toArgb())
            .setContentTitle(title.ifBlank { "日程提醒" })
            .setContentText(text)
            .setStyle(androidx.core.app.NotificationCompat.BigTextStyle().bigText(text))
            .setSubText("时迹")
            .setCategory(androidx.core.app.NotificationCompat.CATEGORY_REMINDER)
            .setPriority(androidx.core.app.NotificationCompat.PRIORITY_HIGH)
            .setNumber(unread)
            .setBadgeIconType(androidx.core.app.NotificationCompat.BADGE_ICON_SMALL)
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
