package com.shiji.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccountBalanceWallet
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppState
import com.shiji.app.AppStore
import com.shiji.app.LunarEngine
import com.shiji.app.ScheduleItem
import com.shiji.app.ShijiType
import com.shiji.app.formatMoney
import com.shiji.app.fullDateLabel
import com.shiji.app.monthDays
import com.shiji.app.monthKey
import com.shiji.app.monthLabel
import com.shiji.app.parseDate
import com.shiji.app.relativeDayLabel
import com.shiji.app.scheduleOn
import com.shiji.app.shijiColors
import com.shiji.app.shiftMonth
import com.shiji.app.todayStr
import com.shiji.app.transactionsForDate

@Composable
fun CalendarScreen(
    state: AppState,
    store: AppStore,
    onNewEvent: (String) -> Unit,
    onEditEvent: (String) -> Unit,
    onEditTask: (String, String) -> Unit,
    onNewTx: (String) -> Unit,
    onEditTx: (String) -> Unit,
) {
    val c = shijiColors()
    val today = remember { todayStr() }
    var month by rememberSaveable { mutableStateOf(monthKey(today)) }
    var selected by rememberSaveable { mutableStateOf(today) }
    val gridDays = remember(month) { monthDays(month) }
    val scheduleByDate = remember(state.events, state.projects, gridDays) {
        gridDays.associate { (date, _) -> date to scheduleOn(state, date) }
    }
    val monthEventCount = gridDays.sumOf { (date, inMonth) ->
        if (inMonth) scheduleByDate[date].orEmpty().size else 0
    }
    val selectedItems = scheduleOn(state, selected)
    val selectedTx = transactionsForDate(state.transactions, selected)
    val txExpense = selectedTx.filter { it.type == "expense" }.sumOf { it.amount }
    val txIncome = selectedTx.filter { it.type == "income" }.sumOf { it.amount }

    fun openScheduleItem(item: ScheduleItem) {
        if (item.isTask) {
            val pid = item.projectId
            val tid = item.taskId
            if (pid != null && tid != null) onEditTask(pid, tid)
        } else {
            onEditEvent(item.eventId ?: item.id)
        }
    }

    fun toggleScheduleItem(item: ScheduleItem) {
        if (item.isTask) {
            val pid = item.projectId
            val tid = item.taskId
            if (pid != null && tid != null) store.toggleTask(pid, tid)
        } else {
            store.toggleEvent(item.eventId ?: item.id)
        }
    }

    fun moveMonth(delta: Int) {
        val next = shiftMonth(month, delta)
        month = next
        selected = if (monthKey(today) == next) today else "$next-01"
    }

    LazyColumn(contentPadding = ContentPadding()) {
        item {
            ScreenHeader(
                kicker = "CALENDAR",
                title = "日历",
                subtitle = "把要做的事，放进具体的日子里。",
                trailing = {
                    if (month != monthKey(today) || selected != today) {
                        TextAction("回到今天", onClick = {
                            month = monthKey(today)
                            selected = today
                        })
                    }
                },
            )
        }
        item {
            SectionCard(
                modifier = Modifier,
                padding = PaddingValues(horizontal = 10.dp, vertical = 12.dp),
            ) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = monthLabel(month),
                            fontFamily = ShijiType.serif,
                            fontWeight = FontWeight.Bold,
                            fontSize = 21.sp,
                            color = c.ink,
                        )
                        Spacer(Modifier.height(2.dp))
                        Text(
                            text = "本月 $monthEventCount 项安排",
                            fontSize = 11.sp,
                            color = c.muted,
                        )
                    }
                    CircleIconButton(
                        icon = Icons.Rounded.ChevronLeft,
                        contentDescription = "上个月",
                        onClick = { moveMonth(-1) },
                        size = 34.dp,
                    )
                    Spacer(Modifier.width(6.dp))
                    CircleIconButton(
                        icon = Icons.Rounded.ChevronRight,
                        contentDescription = "下个月",
                        onClick = { moveMonth(1) },
                        size = 34.dp,
                    )
                }
                Spacer(Modifier.height(12.dp))
                Row(Modifier.fillMaxWidth().padding(horizontal = 2.dp)) {
                    listOf("一", "二", "三", "四", "五", "六", "日").forEachIndexed { index, label ->
                        Text(
                            text = label,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Medium,
                            color = if (index >= 5) c.accent.copy(alpha = 0.75f) else c.muted,
                            textAlign = TextAlign.Center,
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
                Spacer(Modifier.height(6.dp))
                monthDays(month).chunked(7).forEach { week ->
                    Row(Modifier.fillMaxWidth()) {
                        week.forEach { (date, inMonth) ->
                            val isSelected = date == selected
                            val isToday = date == today
                            val dayItems = scheduleByDate[date].orEmpty()
                            val day = parseDate(date)?.dayOfMonth ?: 0
                            val brief = remember(date) { LunarEngine.dayBrief(date) }
                            val lunarLabel = brief?.shortLabel.orEmpty()
                            val lunarHighlight = brief != null && (
                                brief.term.isNotEmpty() ||
                                    brief.holiday != null ||
                                    brief.festivals.isNotEmpty()
                                )
                            val lunarColor = (if (lunarHighlight) c.accent else c.muted)
                                .copy(alpha = if (inMonth) 1f else 0.45f)
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(64.dp)
                                    .clip(RoundedCornerShape(12.dp))
                                    .clickable {
                                        selected = date
                                        if (!inMonth) month = monthKey(date)
                                    },
                            ) {
                                Column(
                                    modifier = Modifier
                                        .align(Alignment.Center)
                                        .padding(top = 7.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(32.dp)
                                            .clip(CircleShape)
                                            .background(if (isSelected) c.primary else Color.Transparent)
                                            .then(
                                                if (isToday && !isSelected) Modifier.border(1.dp, c.primary, CircleShape)
                                                else Modifier,
                                            ),
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        Text(
                                            text = day.toString(),
                                            fontSize = 13.sp,
                                            fontWeight = if (isSelected || isToday) FontWeight.Bold else FontWeight.Normal,
                                            color = when {
                                                isSelected -> c.primaryInk
                                                !inMonth -> c.muted2.copy(alpha = 0.5f)
                                                isToday -> c.primary
                                                else -> c.ink
                                            },
                                            style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                                        )
                                    }
                                    Spacer(Modifier.height(2.dp))
                                    Text(
                                        text = lunarLabel,
                                        fontSize = 8.sp,
                                        lineHeight = 10.sp,
                                        fontWeight = if (lunarHighlight) FontWeight.Medium else FontWeight.Normal,
                                        color = lunarColor,
                                        maxLines = 1,
                                        softWrap = false,
                                        overflow = TextOverflow.Ellipsis,
                                        textAlign = TextAlign.Center,
                                        modifier = Modifier.fillMaxWidth().padding(horizontal = 1.dp),
                                    )
                                    Spacer(Modifier.height(2.dp))
                                    Row(horizontalArrangement = Arrangement.spacedBy(2.dp), modifier = Modifier.height(4.dp)) {
                                        dayItems.take(3).forEach { ev ->
                                            val dotColor = when {
                                                ev.done -> c.muted2.copy(alpha = 0.45f)
                                                isSelected -> c.primaryInk
                                                ev.projectId != null -> {
                                                    val p = state.projects.firstOrNull { it.id == ev.projectId }
                                                    p?.let { projectColor(it.color) } ?: c.accent
                                                }
                                                else -> c.accent
                                            }
                                            Box(Modifier.size(4.dp).clip(CircleShape).background(dotColor.copy(alpha = if (inMonth) 1f else 0.4f)))
                                        }
                                    }
                                }
                                val badge = brief?.badge.orEmpty()
                                if (badge.isNotEmpty()) {
                                    Text(
                                        text = badge,
                                        fontSize = 8.sp,
                                        lineHeight = 10.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = if (badge == "休") c.accent else c.muted2,
                                        modifier = Modifier
                                            .align(Alignment.TopEnd)
                                            .padding(top = 2.dp, end = 3.dp),
                                    )
                                }
                            }
                        }
                    }
                }
                if (monthEventCount == 0) {
                    Spacer(Modifier.height(4.dp))
                    Text(
                        "这个月还没有安排，点选一天开始计划吧。",
                        fontSize = 11.5.sp,
                        color = c.muted2,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.fillMaxWidth().padding(top = 6.dp, bottom = 2.dp),
                    )
                }
            }
        }
        item {
            SectionHeader(
                index = "01",
                title = "当天安排",
                trailing = { TextAction("＋ 新建日程", onClick = { onNewEvent(selected) }) },
            )
        }
        item {
            SectionCard(padding = PaddingValues(horizontal = 16.dp, vertical = 6.dp)) {
                Row(Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = relativeDayLabel(selected, today),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = c.accent,
                    )
                    Spacer(Modifier.width(7.dp))
                    Text(fullDateLabel(selected), fontSize = 11.5.sp, color = c.muted)
                    Spacer(Modifier.weight(1f))
                    Text("${selectedItems.size} 项", fontSize = 11.sp, color = c.muted2)
                }
                if (selectedItems.isEmpty()) {
                    EmptyState(
                        icon = Icons.Rounded.CalendarMonth,
                        title = "这一天还没有安排",
                        text = "点右上角「＋ 新建日程」，给这天留个念想。",
                    )
                    Row(Modifier.fillMaxWidth().padding(bottom = 10.dp), horizontalArrangement = Arrangement.Center) {
                        TextAction("＋ 新建日程", onClick = { onNewEvent(selected) })
                    }
                } else {
                    selectedItems.forEachIndexed { index, item ->
                        if (index > 0) RowDivider()
                        ScheduleRow(
                            item = item,
                            project = state.projects.firstOrNull { it.id == item.projectId },
                            toggleLabel = "标记完成：${item.title}",
                            onClick = { openScheduleItem(item) },
                            onToggle = { toggleScheduleItem(item) },
                        )
                    }
                    Spacer(Modifier.height(2.dp))
                }
            }
        }
        item {
            SectionHeader(
                index = "02",
                title = "黄历",
            )
        }
        item {
            LunarAlmanacCard(date = selected)
        }
        item {
            SectionHeader(
                index = "03",
                title = "当天账目",
                trailing = { TextAction("＋ 记一笔", onClick = { onNewTx(selected) }) },
            )
        }
        item {
            SectionCard(padding = PaddingValues(horizontal = 16.dp, vertical = 6.dp)) {
                if (selectedTx.isEmpty()) {
                    EmptyState(
                        icon = Icons.Rounded.AccountBalanceWallet,
                        title = "当天没有账目",
                        text = "花了什么、赚了什么，记下来就不容易忘。",
                    )
                    Row(Modifier.fillMaxWidth().padding(bottom = 10.dp), horizontalArrangement = Arrangement.Center) {
                        TextAction("＋ 记一笔", onClick = { onNewTx(selected) })
                    }
                } else {
                    Row(Modifier.fillMaxWidth().padding(top = 9.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("支出 ${formatMoney(txExpense)}", fontSize = 12.sp, color = c.inkSoft)
                        Spacer(Modifier.width(12.dp))
                        Text("收入 ${formatMoney(txIncome)}", fontSize = 12.sp, color = c.green)
                        Spacer(Modifier.weight(1f))
                        Text("${selectedTx.size} 笔", fontSize = 11.sp, color = c.muted2)
                    }
                    selectedTx.forEachIndexed { index, tx ->
                        if (index > 0) RowDivider()
                        TransactionRow(
                            tx = tx,
                            project = state.projects.firstOrNull { it.id == tx.projectId },
                            onClick = { onEditTx(tx.id) },
                        )
                    }
                    Spacer(Modifier.height(2.dp))
                }
            }
        }
    }
}
