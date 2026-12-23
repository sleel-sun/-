package com.shiji.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.TaskAlt
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppState
import com.shiji.app.Project
import com.shiji.app.ShijiType
import com.shiji.app.formatDateRange
import com.shiji.app.formatMoney
import com.shiji.app.projectProgress
import com.shiji.app.projectSpent
import com.shiji.app.shijiColors
import kotlin.math.roundToInt

@Composable
fun ProjectsScreen(
    state: AppState,
    onNewProject: () -> Unit,
    onOpenProject: (String) -> Unit,
) {
    val c = shijiColors()
    val active = state.projects.filter { it.status == "active" }
    val paused = state.projects.filter { it.status == "paused" }
    val done = state.projects.filter { it.status == "done" }
    val allTasks = state.projects.sumOf { it.tasks.size }
    val doneTasks = state.projects.sumOf { p -> p.tasks.count { it.done } }
    val totalSpent = state.projects.sumOf { projectSpent(it.id, state.transactions) }
    val totalBudget = state.projects.sumOf { it.budget }
    val groups = listOf(
        Triple("进行中", active, "01"),
        Triple("已暂停", paused, "02"),
        Triple("已完成", done, "03"),
    )

    LazyColumn(contentPadding = ContentPadding()) {
        item {
            ScreenHeader(
                kicker = "PROJECTS",
                title = "项目",
                subtitle = "把想做成的事，拆成一步一步。",
                trailing = { TextAction("＋ 新建", onClick = onNewProject) },
            )
        }
        if (state.projects.isNotEmpty()) {
            item {
                SectionCard(padding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp, vertical = 14.dp)) {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Row(verticalAlignment = Alignment.Bottom) {
                                Text(
                                    text = active.size.toString(),
                                    fontFamily = ShijiType.serif,
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 30.sp,
                                    color = c.primary,
                                )
                                Spacer(Modifier.width(5.dp))
                                Text(
                                    text = "件正在推进",
                                    fontSize = 13.sp,
                                    color = c.inkSoft,
                                    modifier = Modifier.padding(bottom = 4.dp),
                                )
                            }
                            Spacer(Modifier.height(2.dp))
                            Text(
                                text = if (allTasks > 0) "已完成 $doneTasks / $allTasks 个任务" else "还没有拆解任务",
                                fontSize = 12.sp,
                                color = c.muted,
                            )
                        }
                        Column(horizontalAlignment = Alignment.End) {
                            Text(
                                text = formatMoney(totalSpent),
                                fontFamily = ShijiType.sans,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = if (totalBudget > 0 && totalSpent > totalBudget) c.accent else c.ink,
                                style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"),
                            )
                            Spacer(Modifier.height(2.dp))
                            Text(
                                text = if (totalBudget > 0) "预算 ${formatMoney(totalBudget)}" else "累计投入",
                                fontSize = 11.sp,
                                color = c.muted2,
                            )
                        }
                    }
                }
            }
        }
        if (state.projects.isEmpty()) {
            item {
                SectionCard(padding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp, vertical = 8.dp)) {
                    EmptyState(
                        icon = Icons.Rounded.TaskAlt,
                        title = "还没有项目",
                        text = "把想做的事立成一个项目，拆成任务，再一点点推进。",
                    )
                    Row(
                        Modifier.fillMaxWidth().padding(bottom = 14.dp),
                        horizontalArrangement = Arrangement.Center,
                    ) {
                        PrimaryButton(text = "新建第一个项目", onClick = onNewProject)
                    }
                }
            }
        }
        groups.forEach { (title, list, index) ->
            if (list.isNotEmpty()) {
                item(key = "header-$title") {
                    SectionHeader(index = index, title = "$title · ${list.size}")
                }
                items(list, key = { it.id }) { project ->
                    ProjectCard(
                        project = project,
                        state = state,
                        onClick = { onOpenProject(project.id) },
                    )
                }
            }
        }
    }
}

@Composable
private fun ProjectCard(
    project: Project,
    state: AppState,
    onClick: () -> Unit,
) {
    val c = shijiColors()
    val color = projectColor(project.color)
    val spent = projectSpent(project.id, state.transactions)
    val over = project.budget > 0 && spent > project.budget
    val progress = projectProgress(project)
    val doneCount = project.tasks.count { it.done }
    val statusText = when (project.status) {
        "done" -> "已完成"
        "paused" -> "已暂停"
        else -> "进行中"
    }
    val statusColor = when (project.status) {
        "done" -> c.muted
        "paused" -> c.gold
        else -> c.primary
    }
    val statusBg = when (project.status) {
        "done" -> c.bgSoft
        "paused" -> c.gold.copy(alpha = 0.13f)
        else -> c.primarySoft
    }

    SectionCard(
        modifier = Modifier
            .padding(bottom = 10.dp)
            .clip(RoundedCornerShape(16.dp))
            .clickable(onClick = onClick),
        padding = androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp, vertical = 15.dp),
    ) {
        Row(verticalAlignment = Alignment.Top) {
            Box(
                Modifier
                    .padding(top = 5.dp)
                    .width(4.dp)
                    .height(34.dp)
                    .clip(RoundedCornerShape(2.dp))
                    .background(color),
            )
            Spacer(Modifier.width(11.dp))
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = project.name,
                        fontFamily = ShijiType.serif,
                        fontWeight = FontWeight.Bold,
                        fontSize = 17.sp,
                        color = c.ink,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    Spacer(Modifier.width(8.dp))
                    Pill(text = statusText, color = statusColor, background = statusBg)
                }
                if (project.description.isNotBlank()) {
                    Spacer(Modifier.height(5.dp))
                    Text(
                        text = project.description,
                        fontSize = 13.sp,
                        lineHeight = 19.sp,
                        color = c.muted,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                Spacer(Modifier.height(11.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier
                            .weight(1f)
                            .height(6.dp)
                            .clip(RoundedCornerShape(3.dp))
                            .background(c.bgSoft),
                    ) {
                        Box(
                            Modifier
                                .fillMaxWidth(progress.coerceIn(0f, 1f))
                                .height(6.dp)
                                .clip(RoundedCornerShape(3.dp))
                                .background(color),
                        )
                    }
                    Spacer(Modifier.width(9.dp))
                    Text(
                        text = "${(progress * 100).roundToInt()}%",
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = c.inkSoft,
                        style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                    )
                }
                Spacer(Modifier.height(8.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = "任务 $doneCount/${project.tasks.size}",
                        fontSize = 12.sp,
                        color = c.muted,
                    )
                    Spacer(Modifier.width(12.dp))
                    Text(
                        text = if (project.budget > 0) {
                            "已花 ${formatMoney(spent)} / ${formatMoney(project.budget)}"
                        } else {
                            "已花 ${formatMoney(spent)} · 未设预算"
                        },
                        fontSize = 12.sp,
                        color = if (over) c.accent else c.muted,
                        fontWeight = if (over) FontWeight.SemiBold else FontWeight.Normal,
                    )
                }
                Spacer(Modifier.height(5.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = formatDateRange(project.startDate, project.endDate),
                        fontSize = 11.5.sp,
                        color = c.muted2,
                    )
                    if (over) {
                        Spacer(Modifier.width(8.dp))
                        Text("超预算", fontSize = 11.sp, color = c.accent, fontWeight = FontWeight.SemiBold)
                    }
                    Spacer(Modifier.weight(1f))
                    androidx.compose.material3.Icon(
                        imageVector = Icons.Rounded.ChevronRight,
                        contentDescription = "查看项目 ${project.name}",
                        tint = c.muted2,
                        modifier = Modifier.width(17.dp).height(17.dp),
                    )
                }
            }
        }
    }
}
