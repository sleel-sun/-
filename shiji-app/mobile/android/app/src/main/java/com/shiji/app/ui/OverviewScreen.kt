package com.shiji.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.ErrorOutline
import androidx.compose.material.icons.rounded.Place
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material.icons.rounded.WbCloudy
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppState
import com.shiji.app.AppStore
import com.shiji.app.Project
import com.shiji.app.ScheduleItem
import com.shiji.app.ShijiType
import com.shiji.app.WeatherLoad
import com.shiji.app.WeatherService
import com.shiji.app.expenseBreakdown
import com.shiji.app.formatMoney
import com.shiji.app.fullDateLabel
import com.shiji.app.monthKey
import com.shiji.app.monthLabel
import com.shiji.app.monthSummary
import com.shiji.app.projectProgress
import com.shiji.app.projectSpent
import com.shiji.app.relativeDayLabel
import com.shiji.app.scheduleOn
import com.shiji.app.scheduleUpcoming
import com.shiji.app.shijiColors
import com.shiji.app.todayStr
import java.time.LocalTime
import kotlin.math.abs
import kotlin.math.roundToInt

@Composable
fun OverviewScreen(
    state: AppState,
    store: AppStore,
    onGoTab: (String) -> Unit,
    onEditEvent: (String) -> Unit,
    onEditTask: (String, String) -> Unit,
    onEditTx: (String) -> Unit,
    onNewEvent: (String?) -> Unit,
    onOpenProject: (String) -> Unit,
    onOpenSettings: () -> Unit,
) {
    val context = LocalContext.current
    val c = shijiColors()
    val today = todayStr()
    val month = monthKey(today)
    val summary = monthSummary(state, month)
    val todayItems = scheduleOn(state, today)
    val upcoming = scheduleUpcoming(state, today).take(5)
    val slices = expenseBreakdown(state.transactions, month, 5)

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

    val overviewProjects = state.projects
        .sortedWith(compareBy<Project>({ when (it.status) { "active" -> 0; "paused" -> 1; else -> 2 } }, { -it.createdAt }))
        .take(4)
    val hour = remember { LocalTime.now().hour }
    val greeting = when (hour) {
        in 5..10 -> "早上好"
        in 11..13 -> "中午好"
        in 14..17 -> "下午好"
        in 18..22 -> "晚上好"
        else -> "夜深了"
    }
    val headline = when {
        todayItems.isEmpty() -> "$greeting，留一点空白。"
        todayItems.all { it.done } -> "$greeting，今天都完成了。"
        else -> "$greeting，慢慢来。"
    }
    val pendingCount = todayItems.count { !it.done }
    val subtitle = buildString {
        append("${todayItems.size} 件安排")
        append(" · ")
        append(if (todayItems.isEmpty()) "暂无待办" else "${pendingCount} 件待完成")
        if (upcoming.isNotEmpty()) append(" · 前方还有 ${upcoming.size} 项")
    }

    // 天气：先用缓存同步出卡片，再后台静默刷新；切回总览时不闪加载态
    val initialPlace = WeatherService.weatherPlace(state.settings)
    val initialCache = remember { WeatherService.loadCache(context)?.takeIf { WeatherService.samePlace(it.place, initialPlace) } }
    var weatherLoad by remember {
        mutableStateOf(initialCache?.let { WeatherLoad(initialPlace, it, null) })
    }
    var weatherLoading by remember { mutableStateOf(initialCache == null) }
    var weatherTick by remember { mutableIntStateOf(0) }
    LaunchedEffect(state.settings.weather, weatherTick) {
        weatherLoading = weatherLoad == null || weatherTick > 0
        weatherLoad = try {
            WeatherService.load(context, state, force = weatherTick > 0)
        } catch (e: Exception) {
            WeatherLoad(
                WeatherService.weatherPlace(state.settings),
                weatherLoad?.cache ?: initialCache,
                e.message ?: "天气加载失败，请稍后再试。",
            )
        }
        weatherLoading = false
    }

    LazyColumn(contentPadding = ContentPadding()) {
        item {
            ScreenHeader(
                kicker = fullDateLabel(today),
                title = headline,
                subtitle = subtitle,
            )
        }
        item {
            BalanceHero(
                summaryExpense = summary.expense,
                summaryIncome = summary.income,
                budget = summary.budget,
                remaining = summary.remaining,
                month = month,
                onClick = { onGoTab("ledger") },
            )
        }
        item {
            SectionHeader(
                index = "01",
                title = "天气",
                trailing = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        TextAction("换城市", onOpenSettings)
                        Spacer(Modifier.width(2.dp))
                        CircleIconButton(
                            icon = Icons.Rounded.Refresh,
                            contentDescription = "刷新天气",
                            onClick = { weatherTick++ },
                            size = 32.dp,
                        )
                    }
                },
            )
        }
        item {
            WeatherCard(
                load = weatherLoad,
                loading = weatherLoading,
                fallbackPlace = WeatherService.weatherPlace(state.settings),
                usingDefaultPlace = state.settings.weather == null,
                onRefresh = { weatherTick++ },
                onOpenSettings = onOpenSettings,
            )
        }
        item {
            SectionHeader(
                index = "02",
                title = "今日安排",
                trailing = { TextAction("查看日历", onClick = { onGoTab("calendar") }) },
            )
        }
        item {
            SectionCard(padding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp, vertical = 6.dp)) {
                if (todayItems.isEmpty()) {
                    EmptyState(
                        icon = Icons.Rounded.CalendarMonth,
                        title = "今天还没有安排",
                        text = "给自己留点白，或记下一件待办。",
                    )
                    Row(Modifier.fillMaxWidth().padding(bottom = 10.dp), horizontalArrangement = Arrangement.Center) {
                        TextAction("＋ 新建日程", onClick = { onNewEvent(today) })
                    }
                } else {
                    todayItems.forEachIndexed { index, item ->
                        if (index > 0) RowDivider()
                        ScheduleRow(
                            item = item,
                            project = state.projects.firstOrNull { it.id == item.projectId },
                            toggleLabel = "标记完成：${item.title}",
                            onClick = { openScheduleItem(item) },
                            onToggle = { toggleScheduleItem(item) },
                        )
                    }
                    RowDivider()
                    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), horizontalArrangement = Arrangement.End) {
                        TextAction("＋ 加一件事", onClick = { onNewEvent(today) })
                    }
                }
            }
        }
        item {
            SectionHeader(
                index = "03",
                title = "即将到来",
                trailing = if (upcoming.isNotEmpty()) {
                    { TextAction("全部安排", onClick = { onGoTab("calendar") }) }
                } else null,
            )
        }
        item {
            SectionCard(padding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp, vertical = 6.dp)) {
                if (upcoming.isEmpty()) {
                    EmptyState(
                        icon = Icons.Rounded.Schedule,
                        title = "前方暂无安排",
                        text = "可以提前为接下来几天做点计划。",
                    )
                } else {
                    upcoming.forEachIndexed { index, item ->
                        if (index > 0) RowDivider()
                        ScheduleRow(
                            item = item,
                            project = state.projects.firstOrNull { it.id == item.projectId },
                            toggleLabel = "标记完成：${item.title}",
                            onClick = { openScheduleItem(item) },
                            onToggle = { toggleScheduleItem(item) },
                            showDate = true,
                        )
                    }
                }
            }
        }
        item {
            SectionHeader(
                index = "04",
                title = "项目进度",
                trailing = { TextAction("全部项目", onClick = { onGoTab("projects") }) },
            )
        }
        item {
            SectionCard(padding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp, vertical = 6.dp)) {
                if (overviewProjects.isEmpty()) {
                    EmptyState(
                        icon = Icons.Rounded.CalendarMonth,
                        title = "还没有项目",
                        text = "把想做的事立成一个项目，拆成任务，再一点点推进。",
                    )
                    Row(Modifier.fillMaxWidth().padding(bottom = 8.dp), horizontalArrangement = Arrangement.Center) {
                        TextAction("去项目页新建", onClick = { onGoTab("projects") })
                    }
                } else {
                    overviewProjects.forEachIndexed { index, project ->
                        if (index > 0) RowDivider()
                        ProjectProgressRow(
                            project = project,
                            spent = projectSpent(project.id, state.transactions),
                            onClick = { onOpenProject(project.id) },
                        )
                    }
                    if (state.projects.size > overviewProjects.size) {
                        RowDivider()
                        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), horizontalArrangement = Arrangement.End) {
                            TextAction("还有 ${state.projects.size - overviewProjects.size} 个项目", onClick = { onGoTab("projects") })
                        }
                    }
                }
            }
        }
        item {
            SectionHeader(
                index = "05",
                title = "支出构成",
                trailing = { TextAction("去账本", onClick = { onGoTab("ledger") }) },
            )
        }
        item {
            SectionCard {
                if (slices.isEmpty()) {
                    EmptyState(
                        icon = Icons.Rounded.WbCloudy,
                        title = "本月还没有支出",
                        text = "记下一笔，看看钱都花在了哪里。",
                    )
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(13.dp)) {
                        slices.forEach { slice ->
                            CategoryBar(
                                name = slice.name,
                                amount = slice.amount,
                                ratio = slice.ratio,
                                color = categoryColor(slice.name),
                            )
                        }
                    }
                    Spacer(Modifier.height(14.dp))
                    RowDivider()
                    Spacer(Modifier.height(10.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            "共 ${formatMoney(summary.expense)} 支出 · ${monthLabel(month)}",
                            fontSize = 11.5.sp,
                            color = c.muted2,
                            modifier = Modifier.weight(1f),
                        )
                        TextAction("记一笔", onClick = { onGoTab("ledger") })
                    }
                }
            }
        }
    }
}

@Composable
private fun ProjectProgressRow(project: Project, spent: Double, onClick: () -> Unit) {
    val c = shijiColors()
    val color = projectColor(project.color)
    val progress = projectProgress(project).coerceIn(0f, 1f)
    val doneCount = project.tasks.count { it.done }
    val over = project.budget > 0 && spent > project.budget
    val (statusText, statusColor, statusBg) = when (project.status) {
        "done" -> Triple("已完成", c.muted, c.bgSoft)
        "paused" -> Triple("已暂停", c.gold, c.gold.copy(alpha = 0.13f))
        else -> Triple("进行中", c.primary, c.primarySoft)
    }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = 12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(8.dp).clip(CircleShape).background(color))
            Spacer(Modifier.width(8.dp))
            Text(
                text = project.name,
                fontFamily = ShijiType.serif,
                fontWeight = FontWeight.Bold,
                fontSize = 15.5.sp,
                color = c.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false),
            )
            Spacer(Modifier.width(8.dp))
            Pill(text = statusText, color = statusColor, background = statusBg)
            Spacer(Modifier.weight(1f))
            Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = c.muted2, modifier = Modifier.size(17.dp))
        }
        Spacer(Modifier.height(10.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier
                    .weight(1f)
                    .height(6.dp)
                    .clip(RoundedCornerShape(3.dp))
                    .background(c.bgSoft),
            ) {
                if (progress > 0f) {
                    Box(
                        Modifier
                            .fillMaxWidth(progress)
                            .height(6.dp)
                            .clip(RoundedCornerShape(3.dp))
                            .background(color),
                    )
                }
            }
            Spacer(Modifier.width(9.dp))
            Text(
                text = "任务 $doneCount/${project.tasks.size}",
                fontSize = 11.5.sp,
                color = c.muted,
                style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
            )
        }
        Spacer(Modifier.height(7.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = if (project.budget > 0) {
                    "已花 ${formatMoney(spent)} / 预算 ${formatMoney(project.budget)}"
                } else {
                    "已花 ${formatMoney(spent)} · 未设预算"
                },
                fontSize = 11.5.sp,
                fontWeight = if (over) FontWeight.SemiBold else FontWeight.Normal,
                color = if (over) c.accent else c.muted2,
                modifier = Modifier.weight(1f),
                style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
            )
            if (over) {
                Text("超预算", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = c.accent)
            }
        }
    }
}

@Composable
private fun BalanceHero(
    summaryExpense: Double,
    summaryIncome: Double,
    budget: Double,
    remaining: Double,
    month: String,
    onClick: () -> Unit,
) {
    val c = shijiColors()
    val ink = c.heroInk
    val balance = summaryIncome - summaryExpense
    val over = budget > 0 && summaryExpense > budget
    val usedRatio = if (budget > 0) (summaryExpense / budget).toFloat().coerceIn(0f, 1f) else 0f
    val usedPct = if (budget > 0) ((summaryExpense / budget) * 100).roundToInt() else null
    val budgetLine = when {
        budget <= 0 -> "未设预算"
        over -> "已超支 ${formatMoney(summaryExpense - budget)}"
        else -> "预算还剩 ${formatMoney(remaining)}"
    }
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(24.dp))
            .background(
                Brush.linearGradient(
                    listOf(c.hero, c.heroSoft),
                ),
            )
            .clickable(onClick = onClick),
    ) {
        // 右上角一点朱砂暖光，避免大色块发闷；按卡片实际尺寸定位，光晕才会落在画面里。
        Box(
            Modifier
                .matchParentSize()
                .drawBehind {
                    val glowCenter = Offset(size.width - 8f, -size.height * 0.08f)
                    val glowRadius = size.width * 0.72f
                    drawCircle(
                        brush = Brush.radialGradient(
                            colors = listOf(
                                c.accent.copy(alpha = 0.25f),
                                c.accent.copy(alpha = 0.08f),
                                Color.Transparent,
                            ),
                            center = glowCenter,
                            radius = glowRadius,
                        ),
                        radius = glowRadius,
                        center = glowCenter,
                    )
                },
        )
        Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 19.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    "本月结余",
                    fontSize = 11.5.sp,
                    letterSpacing = 1.4.sp,
                    fontWeight = FontWeight.Medium,
                    color = ink.copy(alpha = 0.72f),
                )
                Spacer(Modifier.weight(1f))
                Box(
                    Modifier
                        .clip(RoundedCornerShape(100.dp))
                        .background(ink.copy(alpha = 0.12f))
                        .padding(horizontal = 10.dp, vertical = 4.dp),
                ) {
                    Text(monthLabel(month), fontSize = 10.5.sp, color = ink.copy(alpha = 0.86f))
                }
            }
            Spacer(Modifier.height(7.dp))
            Text(
                text = if (balance < 0) "−" + formatMoney(abs(balance)) else formatMoney(balance),
                fontFamily = ShijiType.serif,
                fontWeight = FontWeight.Bold,
                fontSize = 39.sp,
                lineHeight = 46.sp,
                letterSpacing = (-0.6).sp,
                color = ink,
                style = MaterialTheme.typography.headlineLarge.copy(fontFeatureSettings = "tnum"),
            )
            Spacer(Modifier.height(4.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("收入 ${formatMoney(summaryIncome)}", fontSize = 12.sp, color = ink.copy(alpha = 0.76f))
                Box(
                    Modifier
                        .padding(horizontal = 8.dp)
                        .size(3.dp)
                        .clip(CircleShape)
                        .background(ink.copy(alpha = 0.4f)),
                )
                Text("支出 ${formatMoney(summaryExpense)}", fontSize = 12.sp, color = ink.copy(alpha = 0.76f))
            }
            Spacer(Modifier.height(17.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("预算", fontSize = 11.sp, color = ink.copy(alpha = 0.66f))
                Spacer(Modifier.width(10.dp))
                Box(
                    Modifier
                        .weight(1f)
                        .height(5.dp)
                        .clip(RoundedCornerShape(3.dp))
                        .background(ink.copy(alpha = 0.18f)),
                ) {
                    if (usedRatio > 0f) {
                        Box(
                            Modifier
                                .fillMaxWidth(usedRatio)
                                .fillMaxHeight()
                                .clip(RoundedCornerShape(3.dp))
                                .background(if (over) c.red else ink),
                        )
                    }
                }
                Spacer(Modifier.width(10.dp))
                Text(
                    text = usedPct?.let { "$it%" } ?: "—",
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = if (over) c.red else ink,
                    style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                )
            }
            Spacer(Modifier.height(9.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = budgetLine,
                    fontSize = 11.5.sp,
                    color = if (over) c.red else ink.copy(alpha = 0.72f),
                    modifier = Modifier.weight(1f),
                )
                Text("看账本", fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold, color = ink.copy(alpha = 0.9f))
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = ink.copy(alpha = 0.9f), modifier = Modifier.size(15.dp))
            }
        }
    }
}

@Composable
private fun WeatherCard(
    load: WeatherLoad?,
    loading: Boolean,
    fallbackPlace: com.shiji.app.Place,
    usingDefaultPlace: Boolean,
    onRefresh: () -> Unit,
    onOpenSettings: () -> Unit,
) {
    val c = shijiColors()
    val place = load?.place ?: fallbackPlace
    val cache = load?.cache
    val error = load?.error
    SectionCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.Place, contentDescription = null, tint = c.muted2, modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(4.dp))
            Text(place.name, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = c.ink)
            if (usingDefaultPlace) {
                Spacer(Modifier.width(6.dp))
                Pill("默认位置", color = c.muted, background = c.bgSoft)
            }
            if (error != null && cache != null) {
                Spacer(Modifier.width(6.dp))
                Pill("离线数据", color = c.accent, background = c.accentSoft)
            }
            Spacer(Modifier.weight(1f))
            if (cache != null) {
                Text("更新于 ${clockOf(cache.fetchedAt)}", fontSize = 11.sp, color = c.muted2)
            } else if (loading) {
                Text("正在看天…", fontSize = 11.sp, color = c.muted2)
            }
            Spacer(Modifier.width(6.dp))
            if (loading) {
                CircularProgressIndicator(
                    color = c.primary,
                    strokeWidth = 1.8.dp,
                    modifier = Modifier.size(16.dp),
                )
            } else {
                CircleIconButton(
                    icon = Icons.Rounded.Refresh,
                    contentDescription = "刷新天气",
                    onClick = onRefresh,
                    size = 28.dp,
                    tint = c.muted,
                    background = c.bgSoft,
                )
            }
        }
        Spacer(Modifier.height(12.dp))
        when {
            cache != null -> {
                val current = cache.forecast.current
                val iconTint = when {
                    current.icon.startsWith("sun") -> c.gold
                    current.icon.startsWith("moon") -> c.violet
                    current.icon.contains("rain") || current.icon.contains("lightning") -> c.blue
                    else -> c.inkSoft
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconTile(weatherVector(current.icon), tint = iconTint, size = 48.dp)
                    Spacer(Modifier.width(13.dp))
                    Column(Modifier.weight(1f)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(current.label, style = MaterialTheme.typography.titleMedium, color = c.ink)
                            if (current.time != null) {
                                Spacer(Modifier.width(7.dp))
                                Text(current.time.take(5).replace('T', ' '), fontSize = 11.sp, color = c.muted2)
                            }
                        }
                        Spacer(Modifier.height(4.dp))
                        val details = buildList {
                            current.apparent?.let { add("体感 ${tempText(it)}") }
                            current.humidity?.let { add("湿度 ${Math.round(it)}%") }
                            current.wind?.let { add("风 ${Math.round(it)} km/h") }
                        }.joinToString(" · ")
                        Text(
                            details.ifBlank { "今天的天气，慢慢感受。" },
                            style = MaterialTheme.typography.bodySmall,
                            color = c.muted,
                            maxLines = 2,
                        )
                    }
                    Text(
                        tempText(current.temp),
                        fontFamily = ShijiType.serif,
                        fontWeight = FontWeight.Bold,
                        fontSize = 37.sp,
                        color = c.ink,
                        style = MaterialTheme.typography.headlineLarge.copy(fontFeatureSettings = "tnum"),
                    )
                }
                val days = WeatherService.forecastWindow(cache.forecast, todayStr(), 5)
                if (days.isNotEmpty()) {
                    Spacer(Modifier.height(13.dp))
                    RowDivider()
                    Spacer(Modifier.height(11.dp))
                    Row(Modifier.fillMaxWidth()) {
                        days.forEach { day ->
                            Column(
                                modifier = Modifier.weight(1f),
                                horizontalAlignment = Alignment.CenterHorizontally,
                            ) {
                                Text(
                                    relativeDayLabel(day.date),
                                    fontSize = 11.sp,
                                    color = if (day.date == todayStr()) c.primary else c.muted,
                                    fontWeight = if (day.date == todayStr()) FontWeight.SemiBold else FontWeight.Normal,
                                    maxLines = 1,
                                )
                                Spacer(Modifier.height(6.dp))
                                Icon(weatherVector(day.icon), contentDescription = day.label, tint = c.inkSoft, modifier = Modifier.size(20.dp))
                                Spacer(Modifier.height(5.dp))
                                Text(
                                    "${tempText(day.max)} / ${tempText(day.min)}",
                                    fontSize = 11.5.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = c.inkSoft,
                                    style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                                    maxLines = 1,
                                )
                                Text(day.label, fontSize = 9.5.sp, color = c.muted2, maxLines = 1)
                            }
                        }
                    }
                }
                if (error != null) {
                    Spacer(Modifier.height(10.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Rounded.ErrorOutline, contentDescription = null, tint = c.accent, modifier = Modifier.size(13.dp))
                        Spacer(Modifier.width(5.dp))
                        Text(error, fontSize = 11.sp, color = c.accent, modifier = Modifier.weight(1f), lineHeight = 16.sp)
                        TextAction("重试", onRefresh)
                    }
                }
            }
            loading -> {
                Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(color = c.primary, strokeWidth = 2.dp, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(10.dp))
                    Text("正在看天…", style = MaterialTheme.typography.bodyMedium, color = c.muted)
                }
            }
            else -> {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconTile(Icons.Rounded.WbCloudy, tint = c.muted, size = 48.dp)
                    Spacer(Modifier.width(13.dp))
                    Column(Modifier.weight(1f)) {
                        Text("天气暂时没取到", style = MaterialTheme.typography.titleMedium, color = c.ink)
                        Spacer(Modifier.height(3.dp))
                        Text(
                            error ?: "可能是网络不太好，稍后再试试。",
                            style = MaterialTheme.typography.bodySmall,
                            color = c.accent,
                            lineHeight = 17.sp,
                        )
                    }
                }
                Spacer(Modifier.height(12.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    GhostButton(text = "重试", onClick = onRefresh, icon = Icons.Rounded.Refresh)
                    GhostButton(text = "换个城市", onClick = onOpenSettings, icon = Icons.Rounded.Place)
                }
            }
        }
    }
}

@Composable
private fun CategoryBar(name: String, amount: Double, ratio: Float, color: Color) {
    val c = shijiColors()
    Column(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(7.dp).clip(CircleShape).background(color))
            Spacer(Modifier.width(7.dp))
            Text(name, fontSize = 13.sp, fontWeight = FontWeight.Medium, color = c.ink, modifier = Modifier.weight(1f))
            Text(
                formatMoney(amount),
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                color = c.ink,
                style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"),
            )
            Spacer(Modifier.width(8.dp))
            Text(
                "${(ratio * 100).roundToInt()}%",
                fontSize = 11.sp,
                color = c.muted,
                textAlign = TextAlign.End,
                modifier = Modifier.width(36.dp),
                style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
            )
        }
        Spacer(Modifier.height(7.dp))
        Box(
            Modifier
                .fillMaxWidth()
                .height(7.dp)
                .clip(RoundedCornerShape(4.dp))
                .background(c.bgSoft),
        ) {
            if (ratio > 0f) {
                Box(
                    Modifier
                        .fillMaxWidth(ratio.coerceIn(0f, 1f))
                        .fillMaxHeight()
                        .clip(RoundedCornerShape(4.dp))
                        .background(color),
                )
            }
        }
    }
}
