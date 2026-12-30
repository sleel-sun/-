package com.shiji.app.ui

import android.content.Context
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppStore
import com.shiji.app.Event
import com.shiji.app.Project
import com.shiji.app.ScheduleItem
import com.shiji.app.Transaction
import com.shiji.app.reminderText
import com.shiji.app.relativeDayLabel
import com.shiji.app.shijiColors
import com.shiji.app.formatMoney

fun toast(context: Context, message: String) {
    Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
}

/** 完成/取消完成日程：完成时记 completedAt，取消时清空。 */
fun AppStore.toggleEvent(eventId: String) {
    update { s ->
        s.copy(events = s.events.map { e ->
            if (e.id == eventId) {
                val nextDone = !e.done
                e.copy(done = nextDone, completedAt = if (nextDone) System.currentTimeMillis() else null)
            } else e
        })
    }
}

/** 完成/取消完成任务：完成时记 completedAt，取消时清空。 */
fun AppStore.toggleTask(projectId: String, taskId: String) {
    update { s ->
        s.copy(projects = s.projects.map { p ->
            if (p.id != projectId) p else p.copy(tasks = p.tasks.map { t ->
                if (t.id == taskId) {
                    val nextDone = !t.done
                    t.copy(done = nextDone, completedAt = if (nextDone) System.currentTimeMillis() else null)
                } else t
            })
        })
    }
}

fun AppStore.deleteEvent(eventId: String) {
    update { s -> s.copy(events = s.events.filterNot { it.id == eventId }) }
}

fun AppStore.deleteTransaction(txId: String) {
    update { s -> s.copy(transactions = s.transactions.filterNot { it.id == txId }) }
}

fun AppStore.deleteNote(noteId: String) {
    update { s -> s.copy(notes = s.notes.filterNot { it.id == noteId }) }
}

@Composable
fun EventRow(
    event: Event,
    project: Project?,
    toggleLabel: String,
    onClick: () -> Unit,
    onToggle: () -> Unit,
    modifier: Modifier = Modifier,
    showDate: Boolean = false,
) {
    val c = shijiColors()
    Row(
        modifier = modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 10.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Box(
            modifier = Modifier
                .padding(top = 2.dp)
                .size(23.dp)
                .clip(CircleShape)
                .then(
                    if (event.done) Modifier.background(c.primary)
                    else Modifier.border(1.5.dp, c.lineStrong, CircleShape),
                )
                .clickable(onClick = onToggle),
            contentAlignment = Alignment.Center,
        ) {
            if (event.done) {
                Icon(Icons.Rounded.Check, contentDescription = "取消完成", tint = c.primaryInk, modifier = Modifier.size(14.dp))
            }
        }
        Spacer(Modifier.width(10.dp))
        Text(
            text = if (event.allDay) "全天" else event.start,
            fontSize = 12.5.sp,
            fontWeight = FontWeight.SemiBold,
            color = if (event.done) c.muted2 else if (event.allDay) c.accent else c.primary,
            style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
            modifier = Modifier.width(46.dp).padding(top = 2.dp),
        )
        Column(Modifier.weight(1f)) {
            Text(
                text = event.title,
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = FontWeight.SemiBold,
                color = if (event.done) c.muted else c.ink,
                textDecoration = if (event.done) TextDecoration.LineThrough else null,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            val extras = buildList {
                if (!event.allDay) add("${event.start}–${event.end}")
                if (event.note.isNotBlank()) add(event.note)
                if (project != null) add(project.name)
                val r = reminderText(event.reminder)
                if (!event.done && event.reminder != null) add(r)
                if (showDate) add(relativeDayLabel(event.date))
            }
            if (extras.isNotEmpty()) {
                Row(Modifier.padding(top = 3.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (project != null) {
                        val pc = projectColor(project.color)
                        Box(Modifier.size(6.dp).clip(CircleShape).background(pc))
                        Spacer(Modifier.width(4.dp))
                    }
                    Text(
                        text = extras.joinToString(" · "),
                        style = MaterialTheme.typography.bodySmall,
                        color = c.muted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
        if (event.reminder != null && !event.done) {
            Icon(
                Icons.Rounded.Schedule,
                contentDescription = reminderText(event.reminder),
                tint = c.muted2,
                modifier = Modifier.padding(start = 6.dp, top = 3.dp).size(14.dp),
            )
        }
    }
}

/** 将日程条目还原为事件（仅事件分支复用 EventRow，保证既有事件外观不变）。 */
private fun ScheduleItem.toEvent(): Event = Event(
    id = eventId ?: id,
    title = title,
    date = date,
    start = start,
    end = end,
    allDay = allDay,
    reminder = reminder,
    projectId = projectId,
    note = note,
    done = done,
    completedAt = completedAt,
    createdAt = createdAt,
)

/**
 * 统一日程行：事件交给 EventRow（外观与行为不变）；项目待办时间位显示「待办」、
 * 元信息显示项目名、没有提醒图标，勾选切换任务完成状态、点击进入任务编辑。
 */
@Composable
fun ScheduleRow(
    item: ScheduleItem,
    project: Project?,
    toggleLabel: String,
    onClick: () -> Unit,
    onToggle: () -> Unit,
    modifier: Modifier = Modifier,
    showDate: Boolean = false,
) {
    if (item.isEvent) {
        EventRow(
            event = item.toEvent(),
            project = project,
            toggleLabel = toggleLabel,
            onClick = onClick,
            onToggle = onToggle,
            modifier = modifier,
            showDate = showDate,
        )
    } else {
        val c = shijiColors()
        Row(
            modifier = modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 10.dp),
            verticalAlignment = Alignment.Top,
        ) {
            Box(
                modifier = Modifier
                    .padding(top = 2.dp)
                    .size(23.dp)
                    .clip(CircleShape)
                    .then(
                        if (item.done) Modifier.background(c.primary)
                        else Modifier.border(1.5.dp, c.lineStrong, CircleShape),
                    )
                    .clickable(onClick = onToggle),
                contentAlignment = Alignment.Center,
            ) {
                if (item.done) {
                    Icon(Icons.Rounded.Check, contentDescription = "取消完成", tint = c.primaryInk, modifier = Modifier.size(14.dp))
                }
            }
            Spacer(Modifier.width(10.dp))
            Text(
                text = "待办",
                fontSize = 12.5.sp,
                fontWeight = FontWeight.SemiBold,
                color = if (item.done) c.muted2 else c.accent,
                style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                modifier = Modifier.width(46.dp).padding(top = 2.dp),
            )
            Column(Modifier.weight(1f)) {
                Text(
                    text = item.title,
                    style = MaterialTheme.typography.bodyLarge,
                    fontWeight = FontWeight.SemiBold,
                    color = if (item.done) c.muted else c.ink,
                    textDecoration = if (item.done) TextDecoration.LineThrough else null,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                val extras = buildList {
                    if (project != null) add(project.name)
                    if (showDate) add(relativeDayLabel(item.date))
                }
                if (extras.isNotEmpty()) {
                    Row(Modifier.padding(top = 3.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (project != null) {
                            val pc = projectColor(project.color)
                            Box(Modifier.size(6.dp).clip(CircleShape).background(pc))
                            Spacer(Modifier.width(4.dp))
                        }
                        Text(
                            text = extras.joinToString(" · "),
                            style = MaterialTheme.typography.bodySmall,
                            color = c.muted,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TransactionRow(
    tx: Transaction,
    project: Project?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = shijiColors()
    val tint = categoryColor(tx.category)
    val income = tx.type == "income"
    Row(
        modifier = modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconTile(categoryIcon(tx.category), tint = tint, size = 38.dp)
        Spacer(Modifier.width(11.dp))
        Column(Modifier.weight(1f)) {
            Text(
                text = tx.note.ifBlank { tx.category },
                style = MaterialTheme.typography.bodyMedium,
                fontWeight = FontWeight.SemiBold,
                color = c.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(2.dp))
            val sub = buildList {
                if (tx.note.isNotBlank()) add(tx.category)
                if (project != null) add(project.name)
            }.joinToString(" · ").ifBlank { if (tx.note.isNotBlank()) tx.category else "未关联项目" }
            Text(
                text = sub,
                style = MaterialTheme.typography.bodySmall,
                color = c.muted,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (tx.tags.isNotEmpty()) {
                Spacer(Modifier.height(5.dp))
                FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(5.dp),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    tx.tags.take(3).forEach { tag -> TagPill("#$tag") }
                    if (tx.tags.size > 3) TagPill("+${tx.tags.size - 3}")
                }
            }
        }
        Spacer(Modifier.width(8.dp))
        Text(
            text = (if (income) "+" else "−") + formatMoney(tx.amount),
            fontSize = 15.sp,
            fontWeight = FontWeight.SemiBold,
            color = if (income) c.green else c.ink,
            style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = "tnum"),
        )
    }
}

/** 细分割线，用于卡片内列表行之间。 */
@Composable
fun RowDivider(modifier: Modifier = Modifier) {
    val c = shijiColors()
    Box(modifier.fillMaxWidth().padding(vertical = 1.dp).height(1.dp).background(c.line.copy(alpha = 0.7f)))
}
