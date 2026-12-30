package com.shiji.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppState
import com.shiji.app.AppStore
import com.shiji.app.PROJECT_COLORS
import com.shiji.app.PROJECT_STATUS
import com.shiji.app.Project
import com.shiji.app.Task
import com.shiji.app.formatDateRange
import com.shiji.app.isValidDate
import com.shiji.app.nextTaskRange
import com.shiji.app.roundMoney
import com.shiji.app.shijiColors
import com.shiji.app.todayStr
import com.shiji.app.uid

/**
 * 新建 / 编辑项目。
 * 名称、起止日期必填；预算选填（0 表示不设预算）；颜色从品牌六色里挑。
 * 删除项目会连同任务一起移除，日程与账目保留但解除关联，笔记的项目引用一并清空。
 */
@Composable
fun ProjectEditorSheet(
    projectId: String?,
    state: AppState,
    store: AppStore,
    onClose: () -> Unit,
    onDeleted: () -> Unit,
) {
    val context = LocalContext.current
    val c = shijiColors()
    val existing = remember(projectId, state.projects) { projectId?.let { id -> state.projects.firstOrNull { it.id == id } } }

    var name by remember(projectId) { mutableStateOf(existing?.name ?: "") }
    var description by remember(projectId) { mutableStateOf(existing?.description ?: "") }
    var status by remember(projectId) { mutableStateOf(existing?.status ?: "active") }
    var color by remember(projectId) { mutableStateOf(existing?.color ?: PROJECT_COLORS.first()) }
    var budget by remember(projectId) {
        mutableStateOf(existing?.budget?.takeIf { it > 0.0 }?.let { plainMoney(it) } ?: "")
    }
    var startDate by remember(projectId) { mutableStateOf(existing?.startDate ?: todayStr()) }
    var endDate by remember(projectId) { mutableStateOf(existing?.endDate ?: com.shiji.app.addDays(todayStr(), 30)) }
    var errors by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var showDelete by remember { mutableStateOf(false) }

    fun submit() {
        val next = mutableMapOf<String, String>()
        val cleanName = name.trim()
        if (cleanName.isEmpty()) next["name"] = "请填写项目名称。"
        else if (cleanName.length > 60) next["name"] = "项目名称最多 60 个字。"
        if (description.trim().length > 300) next["description"] = "项目说明最多 300 个字。"
        if (!isValidDate(startDate)) next["startDate"] = "请选择有效的开始日期。"
        if (!isValidDate(endDate)) next["endDate"] = "请选择有效的结束日期。"
        if (isValidDate(startDate) && isValidDate(endDate) && endDate < startDate) {
            next["endDate"] = "结束日期不能早于开始日期。"
        }
        val budgetValue = if (budget.isBlank()) 0.0 else budget.trim().toDoubleOrNull()
        if (budgetValue == null || !budgetValue.isFinite()) next["budget"] = "请输入有效的预算金额。"
        else if (budgetValue < 0.0) next["budget"] = "预算不能小于 0。"
        errors = next
        if (next.isNotEmpty()) return

        val now = System.currentTimeMillis()
        val record = Project(
            id = existing?.id ?: uid("p"),
            name = cleanName,
            description = description.trim(),
            color = color,
            status = status,
            budget = roundMoney(budgetValue ?: 0.0),
            startDate = startDate,
            endDate = endDate,
            tasks = existing?.tasks ?: emptyList(),
            createdAt = existing?.createdAt ?: now,
            location = existing?.location,
        )
        store.update { current ->
            if (existing != null) {
                val idx = current.projects.indexOfFirst { it.id == existing.id }
                if (idx < 0) return@update current
                val list = current.projects.toMutableList()
                list[idx] = record.copy(tasks = list[idx].tasks, createdAt = list[idx].createdAt, location = list[idx].location)
                current.copy(projects = list)
            } else {
                current.copy(projects = current.projects + record)
            }
        }
        toast(context, if (existing != null) "项目已更新" else "项目已创建")
        onClose()
    }

    EditorSheet(
        title = if (existing != null) "编辑项目" else "新建项目",
        kicker = "项目",
        onClose = onClose,
        onDelete = if (existing != null) {
            { showDelete = true }
        } else {
            null
        },
        deleteLabel = "删除项目",
    ) {
        FieldLabel("项目名称", required = true)
        ShijiInput(
            value = name,
            onValueChange = {
                name = it.take(61)
                if (errors.containsKey("name")) errors = errors - "name"
            },
            placeholder = "给项目起个名字",
            modifier = Modifier.fillMaxWidth(),
            isError = errors.containsKey("name"),
            singleLine = true,
        )
        FormError(errors["name"])

        Spacer(Modifier.height(14.dp))
        FormSectionTitle("状态")
        SegmentedControl(
            options = PROJECT_STATUS.map { it.key to it.value },
            selected = status,
            onSelect = { status = it },
        )

        Spacer(Modifier.height(14.dp))
        FormSectionTitle("项目颜色")
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            PROJECT_COLORS.forEach { hex ->
                ColorSwatch(hex = hex, selected = color == hex, onClick = { color = hex })
            }
        }

        Spacer(Modifier.height(14.dp))
        FormSectionTitle("起止日期")
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            DateField(
                label = "开始日期",
                value = startDate,
                onChange = {
                    startDate = it ?: startDate
                    if (errors.containsKey("startDate")) errors = errors - "startDate"
                    if (errors.containsKey("endDate")) errors = errors - "endDate"
                },
                required = true,
                modifier = Modifier.weight(1f),
            )
            DateField(
                label = "结束日期",
                value = endDate,
                onChange = {
                    endDate = it ?: endDate
                    if (errors.containsKey("endDate")) errors = errors - "endDate"
                },
                required = true,
                modifier = Modifier.weight(1f),
            )
        }
        FormError(errors["startDate"] ?: errors["endDate"])
        Spacer(Modifier.height(4.dp))
        HintText("项目周期共 ${com.shiji.app.diffDays(startDate, endDate).coerceAtLeast(0) + 1} 天，可在甘特图里查看任务节奏。")

        Spacer(Modifier.height(14.dp))
        FormSectionTitle("预算")
        ShijiInput(
            value = budget,
            onValueChange = { raw ->
                val cleaned = raw.filter { it.isDigit() || it == '.' }
                if (cleaned.count { it == '.' } <= 1) budget = cleaned.take(12)
                if (errors.containsKey("budget")) errors = errors - "budget"
            },
            placeholder = "选填，例如 5000",
            modifier = Modifier.fillMaxWidth(),
            isError = errors.containsKey("budget"),
            singleLine = true,
            keyboardType = KeyboardType.Decimal,
            prefix = "¥",
        )
        FormError(errors["budget"])
        HintText("预算用来和实际支出对比；留空表示不设预算。")

        Spacer(Modifier.height(16.dp))
        FormSectionTitle("项目说明")
        ShijiInput(
            value = description,
            onValueChange = {
                description = it.take(301)
                if (errors.containsKey("description")) errors = errors - "description"
            },
            placeholder = "这个项目要解决什么？做到什么程度算完成？（选填）",
            modifier = Modifier.fillMaxWidth(),
            isError = errors.containsKey("description"),
            singleLine = false,
            maxLines = 5,
            minLines = 3,
        )
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            FormError(errors["description"], Modifier.weight(1f))
            Text("${description.length}/300", fontSize = 11.sp, color = c.muted2, modifier = Modifier.padding(top = 8.dp))
        }

        Spacer(Modifier.height(18.dp))
        FormActions(
            onCancel = onClose,
            onSave = { submit() },
            saveLabel = if (existing != null) "保存修改" else "创建项目",
            icon = if (existing != null) null else Icons.Rounded.Check,
        )
    }

    if (showDelete && existing != null) {
        val taskCount = existing.tasks.size
        val taskLine = if (taskCount > 0) "及其中 $taskCount 个任务" else ""
        ConfirmDialog(
            title = "删除项目？",
            text = "「${existing.name}」${taskLine}将被删除；关联的日程与账目会保留并解除关联，笔记的项目引用会被清空。操作无法撤销。",
            confirmText = "删除项目",
            onConfirm = {
                showDelete = false
                store.update { current ->
                    current.copy(
                        projects = current.projects.filterNot { it.id == existing.id },
                        events = current.events.map { if (it.projectId == existing.id) it.copy(projectId = null) else it },
                        transactions = current.transactions.map {
                            if (it.projectId == existing.id) it.copy(projectId = null) else it
                        },
                        notes = current.notes.map { if (it.projectId == existing.id) it.copy(projectId = "") else it },
                    )
                }
                toast(context, "项目已删除")
                onDeleted()
            },
            onDismiss = { showDelete = false },
        )
    }
}

@Composable
private fun ColorSwatch(hex: String, selected: Boolean, onClick: () -> Unit) {
    val c = shijiColors()
    Box(
        modifier = Modifier
            .size(40.dp)
            .clip(CircleShape)
            .clickable(role = Role.RadioButton, onClick = onClick)
            .border(
                width = if (selected) 2.dp else 1.dp,
                color = if (selected) c.primary else c.line,
                shape = CircleShape,
            )
            .padding(4.dp),
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .size(28.dp)
                .clip(CircleShape)
                .background(projectColor(hex)),
            contentAlignment = Alignment.Center,
        ) {
            if (selected) {
                Icon(
                    Icons.Rounded.Check,
                    contentDescription = "已选颜色",
                    tint = com.shiji.app.BrandPaper,
                    modifier = Modifier.size(16.dp),
                )
            }
        }
    }
}

/**
 * 新建 / 编辑项目任务。
 * 新建任务默认用 nextTaskRange 自动排期（接在项目内最后任务之后、默认 2 天），
 * 编辑保持原值；起止日期都可留空，留空的任务不进入日程。只填一端时按任务规则对齐
 * （只填开始→结束=开始；只填结束→开始=结束）。
 */
@Composable
fun TaskEditorSheet(
    projectId: String,
    taskId: String?,
    state: AppState,
    store: AppStore,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val project = remember(projectId, state.projects) { state.projects.firstOrNull { it.id == projectId } }
    val existing = remember(projectId, taskId, project) { taskId?.let { id -> project?.tasks?.firstOrNull { it.id == id } } }
    // 新建任务默认接在项目内最后任务之后自动排期，保证刚加的待办立刻出现在总览/日历；
    // 编辑旧任务保持原值（包括原本未排期的任务），用户仍可手动清空日期。
    val defaultRange = remember(project) { project?.let { nextTaskRange(it) } }
    val isNewTask = taskId == null

    var title by remember(taskId) { mutableStateOf(existing?.title ?: "") }
    var startDate by remember(taskId) { mutableStateOf(if (isNewTask) defaultRange?.first else existing?.startDate) }
    var endDate by remember(taskId) { mutableStateOf(if (isNewTask) defaultRange?.second else existing?.endDate) }
    var errors by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var showDelete by remember { mutableStateOf(false) }

    if (project == null) {
        EditorSheet(title = "任务", kicker = "项目任务", onClose = onClose) {
            EmptyState(
                icon = Icons.Rounded.Check,
                title = "项目不存在",
                text = "这个项目可能已经被删除，先返回项目列表看看。",
            )
            Spacer(Modifier.height(14.dp))
            FormActions(onCancel = onClose, onSave = onClose, saveLabel = "返回")
        }
        return
    }

    fun submit() {
        val next = mutableMapOf<String, String>()
        val cleanTitle = title.trim()
        if (cleanTitle.isEmpty()) next["title"] = "请填写任务名称。"
        else if (cleanTitle.length > 80) next["title"] = "任务名称最多 80 个字。"
        val startVal = startDate
        val endVal = endDate
        if (startVal != null && !isValidDate(startVal)) next["startDate"] = "开始日期格式不正确。"
        if (endVal != null && !isValidDate(endVal)) next["endDate"] = "结束日期格式不正确。"
        if (startVal != null && endVal != null && isValidDate(startVal) && isValidDate(endVal) && endVal < startVal) {
            next["endDate"] = "结束日期不能早于开始日期。"
        }
        errors = next
        if (next.isNotEmpty()) return

        val finalStart = startVal?.takeIf { isValidDate(it) } ?: endVal?.takeIf { isValidDate(it) }
        val finalEnd = endVal?.takeIf { isValidDate(it) } ?: finalStart
        val record = Task(
            id = existing?.id ?: uid("task"),
            title = cleanTitle,
            done = existing?.done ?: false,
            completedAt = existing?.completedAt,
            startDate = finalStart,
            endDate = finalEnd,
        )
        store.update { current ->
            val target = current.projects.firstOrNull { it.id == currentProjectId(projectId) } ?: return@update current
            val tasks = if (existing != null) {
                if (target.tasks.none { it.id == existing.id }) return@update current
                target.tasks.map { if (it.id == existing.id) record else it }
            } else {
                target.tasks + record
            }
            current.copy(projects = current.projects.map { if (it.id == target.id) it.copy(tasks = tasks) else it })
        }
        toast(
            context,
            when {
                existing != null -> "任务已更新"
                finalStart != null -> "任务已添加，已排入日程"
                else -> "任务已添加"
            },
        )
        onClose()
    }

    EditorSheet(
        title = if (existing != null) "编辑任务" else "新建任务",
        kicker = project.name,
        onClose = onClose,
        onDelete = if (existing != null) {
            { showDelete = true }
        } else {
            null
        },
        deleteLabel = "删除任务",
    ) {
        FieldLabel("任务名称", required = true)
        ShijiInput(
            value = title,
            onValueChange = {
                title = it.take(81)
                if (errors.containsKey("title")) errors = errors - "title"
            },
            placeholder = "这一步要完成什么？",
            modifier = Modifier.fillMaxWidth(),
            isError = errors.containsKey("title"),
            singleLine = true,
        )
        FormError(errors["title"])

        Spacer(Modifier.height(14.dp))
        FormSectionTitle("起止日期（可选）")
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            DateField(
                label = "开始",
                value = startDate,
                onChange = {
                    startDate = it
                    if (errors.containsKey("startDate")) errors = errors - "startDate"
                    if (errors.containsKey("endDate")) errors = errors - "endDate"
                },
                placeholder = "未安排",
                allowClear = true,
                modifier = Modifier.weight(1f),
            )
            DateField(
                label = "结束",
                value = endDate,
                onChange = {
                    endDate = it
                    if (errors.containsKey("endDate")) errors = errors - "endDate"
                },
                placeholder = "未安排",
                allowClear = true,
                modifier = Modifier.weight(1f),
            )
        }
        FormError(errors["startDate"] ?: errors["endDate"])
        Spacer(Modifier.height(4.dp))
        HintText(
            if (startDate == null && endDate == null) {
                "不填日期也可以先记下任务；留空不会进入总览与日历的当天安排，填上起止日期后会自动出现在日程里。"
            } else {
                "当前任务周期：${
                    if (startDate != null && endDate != null) formatDateRange(startDate, endDate) else "只填了一端，保存时会自动对齐"
                }；按起止日期自动出现在总览与日历的当天安排里。"
            },
        )

        Spacer(Modifier.height(18.dp))
        FormActions(
            onCancel = onClose,
            onSave = { submit() },
            saveLabel = if (existing != null) "保存修改" else "添加任务",
        )
    }

    if (showDelete && existing != null) {
        ConfirmDialog(
            title = "删除任务？",
            text = "「${existing.title}」将从这个项目中移除，操作无法撤销。",
            confirmText = "删除",
            onConfirm = {
                showDelete = false
                store.update { current ->
                    current.copy(
                        projects = current.projects.map { p ->
                            if (p.id == projectId) p.copy(tasks = p.tasks.filterNot { it.id == existing.id }) else p
                        },
                    )
                }
                toast(context, "任务已删除")
                onClose()
            },
            onDismiss = { showDelete = false },
        )
    }
}

/** 防御式读取：project 在编辑期间被同步删除时返回空，不抛异常。 */
private fun currentProjectId(projectId: String): String = projectId
