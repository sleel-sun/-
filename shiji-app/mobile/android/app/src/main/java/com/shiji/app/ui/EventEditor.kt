package com.shiji.app.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppState
import com.shiji.app.AppStore
import com.shiji.app.Event
import com.shiji.app.REMINDER_OPTIONS
import com.shiji.app.isValidDate
import com.shiji.app.isValidTime
import com.shiji.app.shijiColors
import com.shiji.app.todayStr
import com.shiji.app.uid

/**
 * 新建 / 编辑日程。所有字段先在本机校验，错误显示在对应字段下方；
 * 保存时把提醒分钟数直接映射到 REMINDER_OPTIONS（选「不提醒」即 null）。
 */
@Composable
fun EventEditorSheet(
    eventId: String?,
    initialDate: String?,
    state: AppState,
    store: AppStore,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val c = shijiColors()
    val existing = remember(eventId, state.events) { eventId?.let { id -> state.events.firstOrNull { it.id == id } } }

    var title by remember(eventId, initialDate) { mutableStateOf(existing?.title ?: "") }
    var date by remember(eventId, initialDate) { mutableStateOf(existing?.date ?: initialDate ?: todayStr()) }
    var allDay by remember(eventId, initialDate) { mutableStateOf(existing?.allDay ?: false) }
    var start by remember(eventId, initialDate) { mutableStateOf(existing?.start ?: "09:00") }
    var end by remember(eventId, initialDate) { mutableStateOf(existing?.end ?: "10:00") }
    var reminderIndex by remember(eventId, initialDate) {
        val initial = if (existing != null) existing.reminder else state.settings.defaultReminder
        val found = REMINDER_OPTIONS.indexOfFirst { it.first == initial }
        mutableStateOf(if (found >= 0) found else 0)
    }
    var projectId by remember(eventId, initialDate) { mutableStateOf(existing?.projectId ?: "") }
    var note by remember(eventId, initialDate) { mutableStateOf(existing?.note ?: "") }
    var errors by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var showDelete by remember { mutableStateOf(false) }

    fun submit() {
        val next = mutableMapOf<String, String>()
        val cleanTitle = title.trim()
        if (cleanTitle.isEmpty()) next["title"] = "请填写事项标题。"
        else if (cleanTitle.length > 80) next["title"] = "标题最多 80 个字。"
        if (!isValidDate(date)) next["date"] = "请选择有效日期。"
        if (!allDay) {
            if (!isValidTime(start)) next["start"] = "开始时间格式应为 HH:mm。"
            if (!isValidTime(end)) next["end"] = "结束时间格式应为 HH:mm。"
            if (isValidTime(start) && isValidTime(end) && end <= start) {
                next["end"] = "结束时间需要晚于开始时间。"
            }
        }
        if (note.length > 600) next["note"] = "备注最多 600 个字。"
        errors = next
        if (next.isNotEmpty()) return

        val now = System.currentTimeMillis()
        val realProject = state.projects.firstOrNull { it.id == projectId }?.id
        val record = Event(
            id = existing?.id ?: uid("e"),
            title = cleanTitle,
            date = date,
            start = if (allDay) "00:00" else start,
            end = if (allDay) "23:59" else end,
            allDay = allDay,
            reminder = REMINDER_OPTIONS[reminderIndex].first,
            projectId = realProject,
            note = note.trim(),
            done = existing?.done ?: false,
            completedAt = existing?.completedAt,
            createdAt = existing?.createdAt ?: now,
        )
        store.update { current ->
            if (existing != null) {
                val idx = current.events.indexOfFirst { it.id == existing.id }
                if (idx < 0) return@update current
                val list = current.events.toMutableList()
                list[idx] = record.copy(done = list[idx].done, completedAt = list[idx].completedAt)
                current.copy(events = list)
            } else {
                current.copy(events = current.events + record)
            }
        }
        toast(context, if (existing != null) "事项已更新" else "事项已保存")
        onClose()
    }

    EditorSheet(
        title = if (existing != null) "编辑事项" else "新建事项",
        kicker = "日程",
        onClose = onClose,
        onDelete = if (existing != null) {
            { showDelete = true }
        } else {
            null
        },
        deleteLabel = "删除事项",
    ) {
        ShijiInput(
            value = title,
            onValueChange = {
                title = it.take(81)
                if (errors.containsKey("title")) errors = errors - "title"
            },
            placeholder = "要做什么？",
            modifier = Modifier.fillMaxWidth(),
            isError = errors.containsKey("title"),
            singleLine = true,
        )
        FormError(errors["title"])

        Spacer(Modifier.height(14.dp))
        DateField(
            label = "日期",
            value = date,
            onChange = { picked ->
                date = picked ?: date
                if (errors.containsKey("date")) errors = errors - "date"
            },
            required = true,
        )
        FormError(errors["date"])

        Spacer(Modifier.height(6.dp))
        SwitchRow(
            title = "全天",
            subtitle = "全天事项的提醒时间为当天 09:00",
            checked = allDay,
            onCheckedChange = { allDay = it },
        )

        if (!allDay) {
            Spacer(Modifier.height(8.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                TimePickerField(
                    label = "开始时间",
                    value = start,
                    onChange = {
                        start = it
                        if (errors.containsKey("start")) errors = errors - "start"
                        if (errors.containsKey("end")) errors = errors - "end"
                    },
                    modifier = Modifier.weight(1f),
                )
                TimePickerField(
                    label = "结束时间",
                    value = end,
                    onChange = {
                        end = it
                        if (errors.containsKey("end")) errors = errors - "end"
                    },
                    modifier = Modifier.weight(1f),
                )
            }
            FormError(errors["start"] ?: errors["end"])
        }

        Spacer(Modifier.height(14.dp))
        FormSectionTitle("提醒")
        ChipFlow {
            REMINDER_OPTIONS.forEachIndexed { index, (_, label) ->
                ChoiceChip(
                    text = label,
                    selected = reminderIndex == index,
                    onClick = { reminderIndex = index },
                    tonal = true,
                )
            }
        }

        Spacer(Modifier.height(16.dp))
        FormSectionTitle("关联项目")
        if (state.projects.isEmpty()) {
            HintText("还没有项目。可以先保存事项，之后到「项目」页创建项目再关联。")
        } else {
            ChipFlow {
                ChoiceChip(
                    text = "不关联",
                    selected = projectId.isEmpty(),
                    onClick = { projectId = "" },
                    tonal = true,
                )
                state.projects.forEach { project ->
                    ChoiceChip(
                        text = project.name,
                        selected = projectId == project.id,
                        onClick = { projectId = project.id },
                        dotColor = projectColor(project.color),
                        tonal = true,
                    )
                }
            }
        }

        Spacer(Modifier.height(16.dp))
        FormSectionTitle("备注")
        ShijiInput(
            value = note,
            onValueChange = {
                note = it.take(601)
                if (errors.containsKey("note")) errors = errors - "note"
            },
            placeholder = "补充地点、参会人，或要提前准备的东西（选填）",
            modifier = Modifier.fillMaxWidth(),
            isError = errors.containsKey("note"),
            singleLine = false,
            maxLines = 6,
            minLines = 3,
        )
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            FormError(errors["note"], Modifier.weight(1f))
            Spacer(Modifier.width(8.dp))
            Text("${note.length}/600", fontSize = 11.sp, color = c.muted2, modifier = Modifier.padding(top = 8.dp))
        }

        Spacer(Modifier.height(18.dp))
        FormActions(
            onCancel = onClose,
            onSave = { submit() },
            saveLabel = if (existing != null) "保存修改" else "保存事项",
        )
    }

    if (showDelete && existing != null) {
        ConfirmDialog(
            title = "删除事项？",
            text = "「${existing.title}」将从日程中移除，操作无法撤销。",
            confirmText = "删除",
            onConfirm = {
                showDelete = false
                store.deleteEvent(existing.id)
                toast(context, "事项已删除")
                onClose()
            },
            onDismiss = { showDelete = false },
        )
    }
}

/** 表单里统一的时间选择字段：点开系统 24 小时时间选择器。 */
@Composable
fun TimePickerField(
    label: String,
    value: String,
    onChange: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    Column(modifier) {
        FieldLabel(label)
        PickerField(
            value = value,
            placeholder = "HH:mm",
            icon = Icons.Rounded.Schedule,
            onClick = { showTimePicker(context, value, onChange) },
            modifier = Modifier.fillMaxWidth(),
        )
    }
}
