package com.shiji.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * 系统重启或应用更新后 AlarmManager 里的闹钟会被清掉；
 * 这里按当前状态重新排一遍（应用进程被拉起来，顺带建好通知渠道）。
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED && action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        val app = context.applicationContext as? ShijiApplication ?: return
        Reminders.createChannels(app)
        Reminders.reschedule(app, app.store.state.value)
    }
}
