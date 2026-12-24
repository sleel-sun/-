package com.shiji.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.StrikethroughSpan
import android.view.View
import android.widget.RemoteViews
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * 桌面组件「时迹 · 今日」：展示今天的日程、本月预算余额与待办概览。
 * 数据直接从 AppStore 内存状态计算；状态每次落盘（[AppStore.update] / [AppStore.applyCloudState]）
 * 与进程启动时由 [ShijiWidgets.update] 刷新所有已放置的小组件。
 */
class ShijiWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val state = appStateOf(context) ?: return
        appWidgetIds.forEach { id ->
            appWidgetManager.updateAppWidget(
                id,
                ShijiWidgets.build(context, state, appWidgetManager.getAppWidgetOptions(id)),
            )
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        val state = appStateOf(context) ?: return
        appWidgetManager.updateAppWidget(appWidgetId, ShijiWidgets.build(context, state, newOptions))
    }

    private fun appStateOf(context: Context): AppState? =
        (context.applicationContext as? ShijiApplication)?.store?.state?.value
}

object ShijiWidgets {
    private const val TALL_THRESHOLD_DP = 190

    fun update(context: Context, state: AppState) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        val ids = manager.getAppWidgetIds(ComponentName(context, ShijiWidgetProvider::class.java))
        if (ids.isEmpty()) return
        ids.forEach { id ->
            manager.updateAppWidget(id, build(context, state, manager.getAppWidgetOptions(id)))
        }
    }

    fun build(context: Context, state: AppState, options: Bundle? = null): RemoteViews {
        val now = System.currentTimeMillis()
        val today = todayStr(now)
        val month = monthKey(today)

        val events = state.events
            .filter { it.date == today }
            .sortedWith(compareBy<Event> { !it.allDay }.thenBy { it.start }.thenBy { it.title })
        val expense = state.transactions
            .filter { it.type == "expense" && it.date.startsWith(month) }
            .sumOf { it.amount }
        val budget = state.settings.monthlyBudget
        val remaining = roundMoney(budget - expense)
        val ratio = if (budget > 0) (expense / budget).coerceIn(0.0, 1.0) else 0.0
        val activeProjects = state.projects.count { it.status == "active" }
        val openTasks = state.projects.sumOf { p -> p.tasks.count { !it.done } }

        // 4x2 高度放 2 行日程；拉高到 4x3 及以上时放 4 行。
        val minHeight = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0) ?: 0
        val maxEvents = if (minHeight >= TALL_THRESHOLD_DP) 4 else 2

        val views = RemoteViews(context.packageName, R.layout.widget_shiji)
        views.setTextViewText(R.id.widget_date, "${dayLabel(today)} ${weekdayShort(today)}")

        val rowIds = listOf(
            R.id.widget_event_1,
            R.id.widget_event_2,
            R.id.widget_event_3,
            R.id.widget_event_4,
        )
        if (events.isEmpty()) {
            views.setViewVisibility(rowIds[0], View.VISIBLE)
            views.setTextViewText(rowIds[0], "今天没有安排")
            views.setTextColor(rowIds[0], context.getColor(R.color.widget_muted))
            views.setTextViewText(R.id.widget_more, "")
            views.setViewVisibility(R.id.widget_more, View.GONE)
        } else {
            val shown = events.take(maxEvents)
            rowIds.forEachIndexed { index, id ->
                if (index < shown.size) {
                    views.setViewVisibility(id, View.VISIBLE)
                    views.setTextViewText(id, eventLine(context, shown[index]))
                } else {
                    views.setViewVisibility(id, View.GONE)
                }
            }
            val hidden = events.size - shown.size
            if (hidden > 0) {
                views.setViewVisibility(R.id.widget_more, View.VISIBLE)
                views.setTextViewText(R.id.widget_more, "还有 $hidden 项")
            } else {
                views.setViewVisibility(R.id.widget_more, View.GONE)
            }
        }

        views.setTextViewText(
            R.id.widget_budget,
            if (remaining < 0) "-" + formatMoney(abs(remaining)) else formatMoney(remaining),
        )
        views.setTextColor(
            R.id.widget_budget,
            context.getColor(if (remaining < 0) R.color.widget_cinnabar else R.color.widget_green),
        )
        views.setProgressBar(R.id.widget_progress, 100, (ratio * 100.0).roundToInt(), false)
        views.setTextViewText(R.id.widget_summary, "$activeProjects 个进行中 · $openTasks 件事待办")

        val openApp = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pending = PendingIntent.getActivity(
            context,
            0,
            openApp,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        views.setOnClickPendingIntent(R.id.widget_root, pending)
        return views
    }

    /** 一行日程：时间用松墨绿，已完成加删除线并变浅。 */
    private fun eventLine(context: Context, event: Event): CharSequence {
        val time = if (event.allDay) "全天" else event.start
        val text = "$time  ${event.title}"
        val spannable = SpannableString(text)
        val timeEnd = time.length.coerceAtMost(text.length)
        if (event.done) {
            spannable.setSpan(
                ForegroundColorSpan(context.getColor(R.color.widget_muted)),
                0,
                text.length,
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
            )
            spannable.setSpan(
                StrikethroughSpan(),
                timeEnd,
                text.length,
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
            )
        } else {
            spannable.setSpan(
                ForegroundColorSpan(context.getColor(R.color.widget_green)),
                0,
                timeEnd,
                Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
            )
        }
        return spannable
    }
}
