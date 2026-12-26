package com.shiji.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** 到点由 AlarmManager 触发，展示系统通知（不依赖 Activity 存活）。 */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Reminders.ACTION_REMINDER) return
        val eventId = intent.getStringExtra(Reminders.EXTRA_EVENT_ID).orEmpty()
        val rawDate = intent.getStringExtra(Reminders.EXTRA_DATE).orEmpty()
        val timeText = intent.getStringExtra(Reminders.EXTRA_TIME).orEmpty()
        val title = intent.getStringExtra(Reminders.EXTRA_TITLE).orEmpty()
        val note = intent.getStringExtra(Reminders.EXTRA_NOTE).orEmpty()
        val sound = intent.getBooleanExtra(Reminders.EXTRA_SOUND, true)
        val at = intent.getLongExtra(Reminders.EXTRA_AT, 0L)

        val dateText = if (isValidDate(rawDate)) dayLabel(rawDate) else rawDate
        val timeLine = listOf(dateText, timeText).filter { it.isNotBlank() }.joinToString(" · ")
        val notificationId = "$eventId@$rawDate@$timeText".hashCode()
        // 先记已触发：之后重排（含打开 App 时的补发）不会再把同一条提醒弹第二遍。
        Reminders.markFired(context.applicationContext, eventId, at)
        ReminderNotifier.notify(
            context = context.applicationContext,
            notificationId = notificationId,
            title = title.ifBlank { "日程提醒" },
            timeText = timeLine,
            note = note,
            sound = sound,
        )
    }
}
