package com.shiji.app

import android.app.Application

/**
 * 应用入口：持有全局唯一的 AppStore，并在进程启动时创建通知渠道、重排日程提醒。
 * 通知渠道必须在任何通知发出前创建（提醒由 AlarmManager + ReminderReceiver 发送）。
 */
class ShijiApplication : Application() {
    val store: AppStore by lazy(LazyThreadSafetyMode.SYNCHRONIZED) { AppStore(this) }

    /** 进程启动时已经清过一次提醒通知；MainActivity 首次 onStart 不再重复清，避免把刚补发的提醒清掉。 */
    var remindersClearedAtLaunch: Boolean = true

    override fun onCreate() {
        super.onCreate()
        // 农历 / 节气 / 节假日 / 黄历数据：进程启动时加载一次，供日历与黄历卡片使用。
        LunarEngine.init(this)
        Reminders.createChannels(this)
        // 冷启动即视为已读：先清掉上次留下的提醒通知（桌面图标角标随之清零），再按当前状态重排。
        Reminders.cancelActiveNotifications(this)
        // 设备重启、应用被系统回收后，AlarmManager 中的闹钟可能已经失效；启动时按当前状态重排。
        Reminders.reschedule(this, store.state.value)
        // 桌面组件：进程启动时同步一次（AppStore 已从磁盘恢复最新状态）。
        ShijiWidgets.update(this, store.state.value)
    }
}
