package com.shiji.app

import android.content.Intent

/**
 * 桌面长按图标出现的快捷方式（res/xml/shortcuts.xml 静态定义）。
 * 每个快捷方式用独立的 action 拉起 MainActivity，冷启动（onCreate）和热启动（onNewIntent）都从这里解析成 kind。
 */
object Shortcuts {
    const val KEY_EVENT = "event"
    const val KEY_TX = "tx"
    const val KEY_PROJECT = "project"
    const val KEY_NOTE = "note"

    private const val ACTION_PREFIX = "com.shiji.app.action.SHORTCUT_"
    const val ACTION_EVENT = ACTION_PREFIX + "NEW_EVENT"
    const val ACTION_TX = ACTION_PREFIX + "NEW_TX"
    const val ACTION_PROJECT = ACTION_PREFIX + "NEW_PROJECT"
    const val ACTION_NOTE = ACTION_PREFIX + "NEW_NOTE"

    /** 把快捷方式 Intent 解析成 kind；普通启动（MAIN）返回 null。 */
    fun parse(intent: Intent?): String? = when (intent?.action) {
        ACTION_EVENT -> KEY_EVENT
        ACTION_TX -> KEY_TX
        ACTION_PROJECT -> KEY_PROJECT
        ACTION_NOTE -> KEY_NOTE
        else -> null
    }
}
