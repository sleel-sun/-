package com.shiji.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccountBalanceWallet
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.PieChart
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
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
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppState
import com.shiji.app.MonthSummary
import com.shiji.app.Project
import com.shiji.app.ShijiType
import com.shiji.app.Transaction
import com.shiji.app.formatMoney
import com.shiji.app.fullDateLabel
import com.shiji.app.monthKey
import com.shiji.app.monthLabel
import com.shiji.app.monthSummary
import com.shiji.app.relativeDayLabel
import com.shiji.app.roundMoney
import com.shiji.app.shiftMonth
import com.shiji.app.shijiColors
import com.shiji.app.todayStr
import kotlin.math.roundToInt

private data class DonutSliceUi(
    val name: String,
    val amount: Double,
    val ratio: Float,
    val color: Color,
)

@Composable
fun LedgerScreen(
    state: AppState,
    onNewTx: () -> Unit,
    onEditTx: (String) -> Unit,
) {
    val c = shijiColors()
    val today = remember { todayStr() }
    val currentMonth = monthKey(today)
    var month by rememberSaveable { mutableStateOf(currentMonth) }
    var search by rememberSaveable { mutableStateOf("") }
    var projectFilter by rememberSaveable { mutableStateOf<String?>(null) }
    var showReimbursement by remember { mutableStateOf(false) }
    val effectiveProject = state.projects.firstOrNull { it.id == projectFilter }?.id
    val monthTx = state.transactions.filter { monthKey(it.date) == month }
    val summary = monthSummary(state, month)
    val query = search.trim()
    val projectNameOf: (String?) -> String? = { id ->
        id?.let { pid -> state.projects.firstOrNull { it.id == pid }?.name }
    }
    val filtered = monthTx.filter { tx ->
        val byProject = effectiveProject == null || tx.projectId == effectiveProject
        val byQuery = query.isEmpty() ||
            tx.note.contains(query, ignoreCase = true) ||
            tx.category.contains(query, ignoreCase = true) ||
            tx.date.contains(query) ||
            formatMoney(tx.amount).contains(query) ||
            tx.tags.any { it.contains(query, ignoreCase = true) } ||
            projectNameOf(tx.projectId)?.contains(query, ignoreCase = true) == true
        byProject && byQuery
    }.sortedWith(compareByDescending<Transaction> { it.date }.thenByDescending { it.createdAt })
    val hasFilter = query.isNotEmpty() || effectiveProject != null
    val filteredGroups = filtered.groupBy { it.date }.entries.sortedByDescending { it.key }

    LazyColumn(contentPadding = ContentPadding()) {
        item {
            ScreenHeader(
                kicker = "LEDGER",
                title = "账本",
                subtitle = "钱花在哪里，日子就有迹可循。",
                trailing = {
                    TextAction("报销明细", onClick = { showReimbursement = true })
                    TextAction("＋ 记一笔", onClick = onNewTx)
                },
            )
        }
        item {
            // 月份切换
            Row(
                Modifier.fillMaxWidth().padding(bottom = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                CircleIconButton(
                    icon = Icons.Rounded.ChevronLeft,
                    contentDescription = "上个月",
                    onClick = { month = shiftMonth(month, -1) },
                    size = 36.dp,
                )
                Spacer(Modifier.width(9.dp))
                Text(
                    text = monthLabel(month),
                    fontFamily = ShijiType.serif,
                    fontWeight = FontWeight.Bold,
                    fontSize = 19.sp,
                    color = c.ink,
                )
                Spacer(Modifier.width(9.dp))
                if (month != currentMonth) {
                    Text(
                        text = "回到本月",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = c.primary,
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .clickable { month = currentMonth }
                            .padding(horizontal = 6.dp, vertical = 5.dp),
                    )
                }
                Spacer(Modifier.weight(1f))
                Text(
                    text = "${monthTx.size} 笔",
                    fontSize = 11.5.sp,
                    color = c.muted2,
                    modifier = Modifier.padding(end = 4.dp),
                )
                CircleIconButton(
                    icon = Icons.Rounded.ChevronRight,
                    contentDescription = "下个月",
                    onClick = { month = shiftMonth(month, 1) },
                    size = 36.dp,
                )
            }
        }
        item {
            LedgerSummaryCard(summary = summary)
        }
        item {
            // 搜索与项目筛选
            Spacer(Modifier.height(16.dp))
            ShijiInput(
                value = search,
                onValueChange = { search = it },
                placeholder = "搜索分类、备注或金额",
                trailing = {
                    if (search.isNotEmpty()) {
                        IconButton(onClick = { search = "" }, modifier = Modifier.size(36.dp)) {
                            Icon(Icons.Rounded.Close, contentDescription = "清除搜索", tint = c.muted2, modifier = Modifier.size(17.dp))
                        }
                    } else {
                        Icon(Icons.Rounded.Search, contentDescription = null, tint = c.muted2, modifier = Modifier.size(18.dp))
                    }
                },
            )
            if (state.projects.isNotEmpty()) {
                Spacer(Modifier.height(10.dp))
                Row(
                    Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    ProjectFilterChip(
                        label = "全部项目",
                        selected = effectiveProject == null,
                        onClick = { projectFilter = null },
                    )
                    state.projects.forEach { p ->
                        ProjectFilterChip(
                            label = p.name,
                            selected = effectiveProject == p.id,
                            color = projectColor(p.color),
                            onClick = { projectFilter = if (projectFilter == p.id) null else p.id },
                        )
                    }
                    Spacer(Modifier.width(4.dp))
                }
            }
            if (hasFilter) {
                Row(
                    Modifier.fillMaxWidth().padding(top = 6.dp, start = 2.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "筛选出 ${filtered.size} 笔",
                        fontSize = 11.5.sp,
                        color = c.muted,
                        modifier = Modifier.weight(1f),
                    )
                    TextAction("清除筛选", onClick = {
                        search = ""
                        projectFilter = null
                    })
                }
            }
        }
        if (filtered.any { it.type == "expense" }) {
            item {
                SectionHeader(index = "01", title = "支出构成")
            }
            item {
                DonutCard(
                    expenses = filtered.filter { it.type == "expense" },
                    total = roundMoney(filtered.filter { it.type == "expense" }.sumOf { it.amount }),
                )
            }
        }
        item {
            SectionHeader(
                index = if (filtered.any { it.type == "expense" }) "02" else "01",
                title = "账目明细",
                trailing = {
                    if (filtered.isNotEmpty()) {
                        Text("${filtered.size} 笔", fontSize = 11.5.sp, color = c.muted2)
                    }
                },
            )
        }
        if (filtered.isEmpty()) {
            item {
                SectionCard(padding = PaddingValues(horizontal = 16.dp, vertical = 6.dp)) {
                    EmptyState(
                        icon = if (hasFilter) Icons.Rounded.Search else Icons.Rounded.AccountBalanceWallet,
                        title = if (hasFilter) "没有匹配的账目" else "这个月还没有账目",
                        text = if (hasFilter) {
                            "换个关键词或项目筛选试试，也可以清除筛选看全部。"
                        } else {
                            "花了什么、赚了什么，记下来就不容易忘。"
                        },
                    )
                    Row(
                        Modifier.fillMaxWidth().padding(bottom = 12.dp),
                        horizontalArrangement = Arrangement.Center,
                    ) {
                        if (hasFilter) {
                            GhostButton(
                                text = "清除筛选",
                                onClick = {
                                    search = ""
                                    projectFilter = null
                                },
                            )
                        } else {
                            PrimaryButton(
                                text = "记下第一笔",
                                onClick = onNewTx,
                                modifier = Modifier.width(200.dp),
                            )
                        }
                    }
                }
            }
        }
        filteredGroups.forEach { (date, list) ->
            item(key = "date-h-$date") {
                Row(
                    Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 7.dp, start = 4.dp, end = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = relativeDayLabel(date, today),
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = c.inkSoft,
                    )
                    Spacer(Modifier.width(7.dp))
                    Text(fullDateLabel(date), fontSize = 11.5.sp, color = c.muted2)
                    Spacer(Modifier.weight(1f))
                    val dayExpense = list.filter { it.type == "expense" }.sumOf { it.amount }
                    val dayIncome = list.filter { it.type == "income" }.sumOf { it.amount }
                    val parts = buildList {
                        if (dayExpense > 0) add("支出 ${formatMoney(dayExpense)}")
                        if (dayIncome > 0) add("收入 ${formatMoney(dayIncome)}")
                    }
                    if (parts.isNotEmpty()) {
                        Text(
                            text = parts.joinToString(" · "),
                            fontSize = 11.sp,
                            color = c.muted2,
                            style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                        )
                    }
                }
            }
            item(key = "date-c-$date") {
                SectionCard(padding = PaddingValues(horizontal = 12.dp, vertical = 4.dp)) {
                    list.sortedByDescending { it.createdAt }.forEachIndexed { index, tx ->
                        if (index > 0) RowDivider()
                        TransactionRow(
                            tx = tx,
                            project = state.projects.firstOrNull { it.id == tx.projectId },
                            onClick = { onEditTx(tx.id) },
                        )
                    }
                }
                Spacer(Modifier.height(4.dp))
            }
        }
    }

    if (showReimbursement) {
        ReimbursementSheet(
            transactions = state.transactions,
            projects = state.projects,
            month = month,
            today = today,
            onDismiss = { showReimbursement = false },
        )
    }
}

@Composable
private fun LedgerSummaryCard(summary: MonthSummary) {
    val c = shijiColors()
    val budgetProgress = if (summary.budget > 0) (summary.expense / summary.budget).toFloat().coerceIn(0f, 1f) else 0f
    SectionCard(padding = PaddingValues(horizontal = 16.dp, vertical = 15.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f)) {
                Text(
                    text = "本月支出",
                    fontSize = 11.sp,
                    letterSpacing = 0.8.sp,
                    color = c.muted,
                )
                Spacer(Modifier.height(3.dp))
                Text(
                    text = formatMoney(summary.expense),
                    fontFamily = ShijiType.serif,
                    fontWeight = FontWeight.Bold,
                    fontSize = 30.sp,
                    color = c.ink,
                    style = MaterialTheme.typography.headlineMedium.copy(fontFeatureSettings = "tnum"),
                )
            }
            Column(horizontalAlignment = Alignment.End) {
                Text("本月收入", fontSize = 11.sp, color = c.muted)
                Spacer(Modifier.height(4.dp))
                Text(
                    text = formatMoney(summary.income),
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = c.green,
                    style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"),
                )
                Spacer(Modifier.height(4.dp))
                Box(
                    Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .background(c.primarySoft)
                        .padding(horizontal = 7.dp, vertical = 3.dp),
                ) {
                    Text(
                        text = "${summary.expense + summary.income} 流水",
                        fontSize = 10.sp,
                        color = c.primary,
                        fontWeight = FontWeight.Medium,
                    )
                }
            }
        }
        Spacer(Modifier.height(13.dp))
        Box(Modifier.fillMaxWidth().height(1.dp).background(c.line))
        Spacer(Modifier.height(11.dp))
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(
                    text = when {
                        summary.budget <= 0 -> "还没有设置月度预算"
                        summary.overBudget -> "已超出预算"
                        else -> "预算剩余"
                    },
                    fontSize = 11.5.sp,
                    color = c.muted,
                )
                Spacer(Modifier.height(2.dp))
                Text(
                    text = when {
                        summary.budget <= 0 -> "到设置里填一个数，花钱更有数。"
                        summary.overBudget -> "超支 ${formatMoney(-summary.remaining)}"
                        else -> formatMoney(summary.remaining)
                    },
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = if (summary.overBudget) c.accent else c.ink,
                    style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"),
                )
            }
            if (summary.budget > 0) {
                Column(horizontalAlignment = Alignment.End) {
                    Text(
                        text = "预算 ${formatMoney(summary.budget)}",
                        fontSize = 11.sp,
                        color = c.muted2,
                        style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                    )
                    Spacer(Modifier.height(5.dp))
                    Box(
                        Modifier
                            .width(112.dp)
                            .height(6.dp)
                            .clip(RoundedCornerShape(3.dp))
                            .background(c.bgSoft),
                    ) {
                        if (budgetProgress > 0f) {
                            Box(
                                Modifier
                                    .fillMaxWidth(budgetProgress)
                                    .height(6.dp)
                                    .clip(RoundedCornerShape(3.dp))
                                    .background(if (summary.overBudget) c.accent else c.primary),
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ProjectFilterChip(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    color: Color? = null,
) {
    val c = shijiColors()
    Surface(
        onClick = onClick,
        shape = RoundedCornerShape(50),
        color = if (selected) c.primary else c.surface.copy(alpha = 0.92f),
        border = BorderStroke(1.dp, if (selected) c.primary else c.line),
    ) {
        Row(
            Modifier.padding(horizontal = 11.dp, vertical = 7.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (color != null) {
                Box(
                    Modifier
                        .size(7.dp)
                        .clip(CircleShape)
                        .background(if (selected) c.primaryInk.copy(alpha = 0.9f) else color),
                )
                Spacer(Modifier.width(6.dp))
            }
            Text(
                text = label,
                fontSize = 12.sp,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                color = if (selected) c.primaryInk else c.inkSoft,
                maxLines = 1,
            )
        }
    }
}

@Composable
private fun DonutCard(expenses: List<Transaction>, total: Double) {
    val c = shijiColors()
    val grouped = expenses.groupBy { it.category }
        .map { (name, list) -> name to roundMoney(list.sumOf { it.amount }) }
        .sortedWith(compareByDescending<Pair<String, Double>> { it.second }.thenBy { it.first })
    val merged: List<Pair<String, Double>> = if (grouped.size > 5) {
        grouped.take(4) + ("其他" to roundMoney(grouped.drop(4).sumOf { it.second }))
    } else {
        grouped
    }
    val slices = merged.map { (name, amount) ->
        DonutSliceUi(
            name = name,
            amount = amount,
            ratio = if (total > 0) (amount / total).toFloat() else 0f,
            color = categoryColor(name),
        )
    }
    SectionCard(padding = PaddingValues(horizontal = 16.dp, vertical = 16.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(148.dp), contentAlignment = Alignment.Center) {
                Canvas(Modifier.size(148.dp)) {
                    val stroke = 19.dp.toPx()
                    drawArc(
                        color = c.bgSoft,
                        startAngle = -90f,
                        sweepAngle = 360f,
                        useCenter = false,
                        style = Stroke(width = stroke),
                    )
                    var startAngle = -90f
                    val gap = if (slices.size > 1) 2.4f else 0f
                    slices.forEach { slice ->
                        val fullSweep = slice.ratio * 360f
                        val sweep = if (slices.size > 1) (fullSweep - gap).coerceAtLeast(0.8f) else 360f
                        drawArc(
                            color = slice.color,
                            startAngle = startAngle + gap / 2f,
                            sweepAngle = sweep.coerceAtMost(360f),
                            useCenter = false,
                            style = Stroke(width = stroke, cap = StrokeCap.Butt),
                        )
                        startAngle += fullSweep
                    }
                }
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(
                        text = formatMoney(total),
                        fontFamily = ShijiType.serif,
                        fontWeight = FontWeight.Bold,
                        fontSize = 15.sp,
                        color = c.ink,
                        maxLines = 1,
                        style = MaterialTheme.typography.titleMedium.copy(fontFeatureSettings = "tnum"),
                    )
                    Spacer(Modifier.height(2.dp))
                    Text("总支出", fontSize = 10.sp, color = c.muted2, letterSpacing = 0.5.sp)
                }
            }
            Spacer(Modifier.width(16.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                slices.forEach { slice ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            Modifier
                                .size(8.dp)
                                .clip(CircleShape)
                                .background(slice.color),
                        )
                        Spacer(Modifier.width(7.dp))
                        Text(
                            text = slice.name,
                            fontSize = 12.sp,
                            color = c.inkSoft,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            text = formatMoney(slice.amount),
                            fontSize = 11.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = c.ink,
                            style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                        )
                        Spacer(Modifier.width(5.dp))
                        Text(
                            text = "${(slice.ratio * 100).roundToInt()}%",
                            fontSize = 10.5.sp,
                            color = c.muted2,
                            textAlign = TextAlign.End,
                            modifier = Modifier.width(32.dp),
                        )
                    }
                }
            }
        }
    }
}
