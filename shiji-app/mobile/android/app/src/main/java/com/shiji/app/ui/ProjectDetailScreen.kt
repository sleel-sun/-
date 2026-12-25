package com.shiji.app.ui

import android.Manifest
import android.graphics.Paint
import android.graphics.Typeface
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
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
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Event
import androidx.compose.material.icons.rounded.TaskAlt
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppState
import com.shiji.app.AppStore
import com.shiji.app.GanttLayout
import com.shiji.app.NaviApp
import com.shiji.app.PROJECT_LOCATION_NAME_MAX
import com.shiji.app.Project
import com.shiji.app.ProjectLocateResult
import com.shiji.app.ProjectLocation
import com.shiji.app.ProjectLocationMessages
import com.shiji.app.ShijiType
import com.shiji.app.Task
import com.shiji.app.buildGanttLayout
import com.shiji.app.capturedTimeText
import com.shiji.app.coordinateText
import com.shiji.app.diffDays
import com.shiji.app.displayTitle
import com.shiji.app.formatDateRange
import com.shiji.app.formatMoney
import com.shiji.app.ganttExportFilename
import com.shiji.app.ganttPngBytes
import com.shiji.app.hasGanttSchedule
import com.shiji.app.hasProjectLocationPermission
import com.shiji.app.locateCurrentProjectPosition
import com.shiji.app.openNavigation
import com.shiji.app.projectProgress
import com.shiji.app.projectSpent
import com.shiji.app.relativeDayLabel
import com.shiji.app.reverseGeocodeProjectLocation
import com.shiji.app.shijiColors
import com.shiji.app.todayStr
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.max
import kotlin.math.roundToInt

@Composable
fun ProjectDetailScreen(
    state: AppState,
    store: AppStore,
    projectId: String,
    onBack: () -> Unit,
    onEditProject: () -> Unit,
    onAddTask: () -> Unit,
    onEditTask: (String) -> Unit,
    onDeleted: () -> Unit,
) {
    val c = shijiColors()
    val project = state.projects.firstOrNull { it.id == projectId }
    var confirmDeleteProject by remember { mutableStateOf(false) }
    var pendingDeleteTask by remember { mutableStateOf<Task?>(null) }

    if (project == null) {
        PaperBackdrop(Modifier.fillMaxSize()) {
            Column(Modifier.fillMaxSize()) {
                OverlayTopBar(title = "项目", kicker = "PROJECT", onBack = onBack)
                EmptyState(
                    icon = Icons.Rounded.TaskAlt,
                    title = "项目不存在",
                    text = "它可能已经被删除，回到项目列表看看其他事吧。",
                    modifier = Modifier.fillMaxWidth().padding(top = 40.dp),
                )
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
                    PrimaryButton(text = "返回项目列表", onClick = onBack)
                }
            }
        }
        return
    }

    val today = remember { todayStr() }
    val spent = projectSpent(project.id, state.transactions)
    val over = project.budget > 0 && spent > project.budget
    val statusText = when (project.status) {
        "done" -> "已完成"
        "paused" -> "已暂停"
        else -> "进行中"
    }

    PaperBackdrop(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            OverlayTopBar(
                title = project.name,
                kicker = "PROJECT",
                onBack = onBack,
                actions = {
                    CircleIconButton(
                        icon = Icons.Rounded.Edit,
                        contentDescription = "编辑项目",
                        onClick = onEditProject,
                        size = 38.dp,
                    )
                    Spacer(Modifier.width(6.dp))
                    CircleIconButton(
                        icon = Icons.Rounded.DeleteOutline,
                        contentDescription = "删除项目",
                        onClick = { confirmDeleteProject = true },
                        tint = c.accent,
                        size = 38.dp,
                    )
                },
            )
            LazyColumn(
                modifier = Modifier.weight(1f),
                contentPadding = PaddingValues(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 36.dp),
                verticalArrangement = Arrangement.spacedBy(0.dp),
            ) {
                item { ProjectHero(project, spent, statusText) }
                item {
                    SectionHeader(
                        index = "01",
                        title = "任务清单",
                        trailing = { TextAction("＋ 添加任务", onClick = onAddTask) },
                    )
                }
                item {
                    SectionCard(padding = PaddingValues(horizontal = 10.dp, vertical = 6.dp)) {
                        if (project.tasks.isEmpty()) {
                            EmptyState(
                                icon = Icons.Rounded.TaskAlt,
                                title = "还没有任务",
                                text = "把项目拆成能动手的小步骤，进度就会自己长出来。",
                            )
                            Row(
                                Modifier.fillMaxWidth().padding(bottom = 12.dp),
                                horizontalArrangement = Arrangement.Center,
                            ) {
                                PrimaryButton(text = "添加第一个任务", onClick = onAddTask)
                            }
                        } else {
                            project.tasks.forEachIndexed { index, task ->
                                if (index > 0) {
                                    Box(
                                        Modifier
                                            .fillMaxWidth()
                                            .padding(horizontal = 10.dp)
                                            .height(1.dp)
                                            .background(c.line),
                                    )
                                }
                                TaskRow(
                                    task = task,
                                    onToggle = { store.toggleTask(project.id, task.id) },
                                    onEdit = { onEditTask(task.id) },
                                    onDelete = { pendingDeleteTask = task },
                                )
                            }
                            Spacer(Modifier.height(4.dp))
                        }
                    }
                }
                item {
                    SectionHeader(
                        index = "02",
                        title = "甘特图",
                        trailing = { GanttExportButton(project = project, today = today) },
                    )
                }
                item {
                    SectionCard(padding = PaddingValues(horizontal = 0.dp, vertical = 0.dp)) {
                        GanttCard(project = project, onAddTask = onAddTask)
                    }
                }
                item {
                    SectionHeader(index = "03", title = "项目信息")
                }
                item {
                    SectionCard(padding = PaddingValues(horizontal = 16.dp, vertical = 10.dp)) {
                        KeyValueRow("状态", statusText, valueColor = if (project.status == "done") c.muted else c.primary)
                        KeyValueRow("起止日期", formatDateRange(project.startDate, project.endDate))
                        KeyValueRow("预算", if (project.budget > 0) formatMoney(project.budget) else "未设预算")
                        KeyValueRow("已花费", formatMoney(spent), valueColor = if (over) c.accent else null)
                        KeyValueRow(
                            "任务进度",
                            "完成 ${project.tasks.count { it.done }} / ${project.tasks.size}",
                        )
                        KeyValueRow("创建于", dateTimeOf(project.createdAt))
                        if (project.description.isNotBlank()) {
                            Spacer(Modifier.height(6.dp))
                            Box(Modifier.fillMaxWidth().height(1.dp).background(c.line))
                            Spacer(Modifier.height(10.dp))
                            Text(
                                text = project.description,
                                fontSize = 13.5.sp,
                                lineHeight = 21.sp,
                                color = c.inkSoft,
                            )
                            Spacer(Modifier.height(8.dp))
                        }
                    }
                }
                item {
                    SectionHeader(index = "04", title = "项目位置")
                }
                item {
                    SectionCard(padding = PaddingValues(horizontal = 16.dp, vertical = 14.dp)) {
                        ProjectLocationSection(project = project, store = store)
                    }
                }
                item {
                    Spacer(Modifier.height(18.dp))
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        GhostButton(
                            text = "删除项目",
                            onClick = { confirmDeleteProject = true },
                            danger = true,
                            modifier = Modifier.weight(1f),
                        )
                        PrimaryButton(
                            text = "编辑项目",
                            onClick = onEditProject,
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
            }
        }
    }

    if (confirmDeleteProject) {
        ConfirmDialog(
            title = "删除项目？",
            text = "「${project.name}」和它下面的 ${project.tasks.size} 个任务会一起删除，相关账目与日程会保留但不再关联项目。这一步无法撤销。",
            confirmText = "删除项目",
            destructive = true,
            onConfirm = {
                confirmDeleteProject = false
                store.update { s ->
                    s.copy(
                        projects = s.projects.filter { it.id != project.id },
                        events = s.events.map { if (it.projectId == project.id) it.copy(projectId = null) else it },
                        transactions = s.transactions.map { if (it.projectId == project.id) it.copy(projectId = null) else it },
                        notes = s.notes.map { if (it.projectId == project.id) it.copy(projectId = "") else it },
                    )
                }
                onDeleted()
            },
            onDismiss = { confirmDeleteProject = false },
        )
    }

    pendingDeleteTask?.let { task ->
        ConfirmDialog(
            title = "删除任务？",
            text = "「${task.title}」会从项目里移除，这一步无法撤销。",
            confirmText = "删除任务",
            destructive = true,
            onConfirm = {
                pendingDeleteTask = null
                store.update { s ->
                    s.copy(
                        projects = s.projects.map { p ->
                            if (p.id == project.id) p.copy(tasks = p.tasks.filter { it.id != task.id }) else p
                        },
                    )
                }
            },
            onDismiss = { pendingDeleteTask = null },
        )
    }
}

/**
 * 项目详情「项目位置」：获取当前实时位置、编辑位置名称、选择地图导航、重新定位与清除。
 * 所有修改立即写回 store（项目详情即时保存）；回写前按项目 id 重新定位，避免写入已删除/已切换的项目。
 */
@Composable
private fun ProjectLocationSection(project: Project, store: AppStore) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val c = shijiColors()
    val location = project.location
    var locating by remember(project.id) { mutableStateOf(false) }
    var showNaviPicker by remember(project.id) { mutableStateOf(false) }
    var nameInput by remember(project.id, location?.capturedAt, location?.longitude) {
        mutableStateOf(location?.address ?: "")
    }

    // 逆地理编码异步回填后同步输入框；用户已手填名称时不覆盖。
    LaunchedEffect(project.id, location?.latitude, location?.longitude, location?.address) {
        val stored = location?.address.orEmpty()
        if (stored.isNotEmpty() && nameInput.isBlank()) nameInput = stored
    }

    fun storedLocation(): ProjectLocation? =
        store.state.value.projects.firstOrNull { it.id == project.id }?.location

    fun updateLocation(next: ProjectLocation?) {
        store.update { s ->
            s.copy(projects = s.projects.map { p -> if (p.id == project.id) p.copy(location = next) else p })
        }
    }

    fun saveName(): Boolean {
        val current = storedLocation() ?: return false
        val clean = nameInput.trim().take(PROJECT_LOCATION_NAME_MAX)
        if (clean == current.address) return false
        updateLocation(current.copy(address = clean))
        if (nameInput != clean) nameInput = clean
        return true
    }

    fun beginLocate() {
        if (locating) return
        locating = true
        scope.launch {
            when (val result = locateCurrentProjectPosition(context)) {
                is ProjectLocateResult.Success -> {
                    updateLocation(
                        ProjectLocation(
                            latitude = result.latitude,
                            longitude = result.longitude,
                            address = "",
                            capturedAt = System.currentTimeMillis(),
                        ),
                    )
                    locating = false
                    // 逆地理编码在 IO 线程，失败留空，不阻塞定位结果展示。
                    val address = reverseGeocodeProjectLocation(context, result.latitude, result.longitude)
                    if (address.isNotBlank()) {
                        val latest = storedLocation()
                        if (latest != null &&
                            latest.latitude == result.latitude &&
                            latest.longitude == result.longitude &&
                            latest.address.isBlank()
                        ) {
                            updateLocation(latest.copy(address = address))
                        }
                    }
                }
                is ProjectLocateResult.Failure -> {
                    locating = false
                    toast(context, result.message)
                }
            }
        }
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { result ->
        val granted = result[Manifest.permission.ACCESS_FINE_LOCATION] == true ||
            result[Manifest.permission.ACCESS_COARSE_LOCATION] == true ||
            hasProjectLocationPermission(context)
        if (granted) beginLocate() else toast(context, ProjectLocationMessages.PERMISSION_DENIED)
    }

    fun requestLocate() {
        if (locating) return
        if (hasProjectLocationPermission(context)) {
            beginLocate()
        } else {
            permissionLauncher.launch(
                arrayOf(
                    Manifest.permission.ACCESS_FINE_LOCATION,
                    Manifest.permission.ACCESS_COARSE_LOCATION,
                ),
            )
        }
    }

    Column(Modifier.fillMaxWidth()) {
        if (location == null) {
            Text(
                text = "记录项目所在地，之后可以直接选择地图应用导航前往。",
                fontSize = 12.5.sp,
                lineHeight = 19.sp,
                color = c.muted,
            )
            Spacer(Modifier.height(12.dp))
            PrimaryButton(
                text = if (locating) "正在定位…" else "获取当前实时位置",
                onClick = { requestLocate() },
                enabled = !locating,
            )
        } else {
            Text(
                text = location.displayTitle(),
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                color = c.ink,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(4.dp))
            Text(
                text = "坐标 ${location.coordinateText()}",
                fontSize = 12.sp,
                color = c.muted,
                style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
            )
            val timeText = location.capturedTimeText()
            if (timeText.isNotEmpty()) {
                Spacer(Modifier.height(2.dp))
                Text(
                    text = "定位时间 $timeText",
                    fontSize = 12.sp,
                    color = c.muted2,
                    style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                )
            }
            Spacer(Modifier.height(12.dp))
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                FieldLabel("位置名称（可选）", modifier = Modifier.weight(1f))
                TextAction(
                    text = "保存名称",
                    onClick = {
                        if (saveName()) toast(context, "位置名称已保存")
                    },
                )
            }
            ShijiInput(
                value = nameInput,
                onValueChange = { value -> nameInput = value.take(PROJECT_LOCATION_NAME_MAX) },
                placeholder = "例如：客户公司、施工现场",
                modifier = Modifier.onFocusChanged { state -> if (!state.isFocused) saveName() },
                singleLine = true,
            )
            Spacer(Modifier.height(14.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                PrimaryButton(
                    text = "选择导航",
                    onClick = {
                        saveName()
                        showNaviPicker = true
                    },
                    modifier = Modifier.weight(1.15f),
                )
                GhostButton(
                    text = if (locating) "正在定位…" else "重新定位",
                    onClick = { requestLocate() },
                    enabled = !locating,
                    modifier = Modifier.weight(1f),
                )
            }
            Spacer(Modifier.height(8.dp))
            GhostButton(
                text = "清除",
                onClick = {
                    updateLocation(null)
                    nameInput = ""
                    showNaviPicker = false
                    toast(context, "已清除项目位置")
                },
                enabled = !locating,
                danger = true,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }

    if (showNaviPicker && location != null) {
        AlertDialog(
            onDismissRequest = { showNaviPicker = false },
            containerColor = c.surface,
            titleContentColor = c.ink,
            textContentColor = c.inkSoft,
            shape = RoundedCornerShape(22.dp),
            title = { Text("选择导航", style = MaterialTheme.typography.titleLarge, color = c.ink) },
            text = {
                Column(Modifier.fillMaxWidth()) {
                    Text(
                        text = "将前往：${location.displayTitle()}",
                        fontSize = 12.sp,
                        lineHeight = 18.sp,
                        color = c.muted,
                    )
                    Spacer(Modifier.height(8.dp))
                    NaviApp.values().forEachIndexed { index, app ->
                        if (index > 0) {
                            Box(Modifier.fillMaxWidth().height(1.dp).background(c.line))
                        }
                        Text(
                            text = app.label,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.Medium,
                            color = c.ink,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .clickable {
                                    showNaviPicker = false
                                    val target = storedLocation() ?: return@clickable
                                    if (!openNavigation(context, app, target)) {
                                        toast(context, ProjectLocationMessages.NO_MAP_APP)
                                    }
                                }
                                .padding(horizontal = 6.dp, vertical = 13.dp),
                        )
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { showNaviPicker = false }) {
                    Text("取消", color = c.muted)
                }
            },
        )
    }
}

@Composable
private fun GanttExportButton(project: Project, today: String) {
    val context = LocalContext.current
    val c = shijiColors()
    val scope = rememberCoroutineScope()
    var exporting by remember { mutableStateOf(false) }
    var pendingPng by remember { mutableStateOf<ByteArray?>(null) }

    val savePng = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("image/png")) { uri ->
        val bytes = pendingPng
        pendingPng = null
        if (uri == null || bytes == null) {
            exporting = false
        } else {
            scope.launch {
                val ok = withContext(Dispatchers.IO) {
                    try {
                        val output = context.contentResolver.openOutputStream(uri)
                        if (output == null) {
                            false
                        } else {
                            output.use { it.write(bytes) }
                            true
                        }
                    } catch (_: Exception) {
                        false
                    }
                }
                exporting = false
                if (ok) {
                    toast(context, "项目甘特图已导出（PNG）")
                } else {
                    toast(context, "导出失败，请重试")
                }
            }
        }
    }

    fun exportGantt() {
        if (exporting) return
        if (!hasGanttSchedule(project)) {
            toast(context, "项目还没有排期，先填写项目周期或任务日期")
            return
        }
        exporting = true
        scope.launch {
            val bytes = withContext(Dispatchers.Default) {
                try {
                    ganttPngBytes(project, today)
                } catch (_: Exception) {
                    null
                } catch (_: OutOfMemoryError) {
                    null
                }
            }
            if (bytes == null) {
                exporting = false
                toast(context, "导出失败，请重试")
                return@launch
            }
            pendingPng = bytes
            savePng.launch(ganttExportFilename(project, today))
        }
    }

    TextAction(
        text = if (exporting) "导出中…" else "导出甘特图",
        onClick = { exportGantt() },
        color = if (exporting) c.muted else null,
    )
}

@Composable
private fun ProjectHero(project: Project, spent: Double, statusText: String) {
    val c = shijiColors()
    val progress = projectProgress(project).coerceIn(0f, 1f)
    val over = project.budget > 0 && spent > project.budget
    val done = project.tasks.count { it.done }
    val projectColor = projectColor(project.color)

    Box(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(20.dp))
            .background(c.primary)
            .padding(horizontal = 20.dp, vertical = 18.dp),
    ) {
        // 右上柔光，给深色卡一点呼吸。
        Box(
            Modifier
                .align(Alignment.TopEnd)
                .size(150.dp)
                .clip(CircleShape)
                .background(projectColor.copy(alpha = 0.28f)),
        )
        Column(Modifier.fillMaxWidth()) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = "项目进度",
                    fontSize = 11.sp,
                    letterSpacing = 1.2.sp,
                    color = c.primaryInk.copy(alpha = 0.72f),
                    modifier = Modifier.weight(1f),
                )
                Box(
                    Modifier
                        .clip(RoundedCornerShape(20.dp))
                        .background(c.primaryInk.copy(alpha = 0.14f))
                        .padding(horizontal = 9.dp, vertical = 4.dp),
                ) {
                    Text(statusText, fontSize = 11.sp, fontWeight = FontWeight.Medium, color = c.primaryInk)
                }
            }
            Spacer(Modifier.height(10.dp))
            Row(verticalAlignment = Alignment.Bottom) {
                Text(
                    text = "${(progress * 100).roundToInt()}%",
                    fontFamily = ShijiType.serif,
                    fontWeight = FontWeight.Bold,
                    fontSize = 38.sp,
                    color = c.primaryInk,
                    style = MaterialTheme.typography.displaySmall.copy(fontFeatureSettings = "tnum"),
                )
                Spacer(Modifier.width(9.dp))
                Text(
                    text = "完成 $done / ${project.tasks.size} 个任务",
                    fontSize = 12.sp,
                    color = c.primaryInk.copy(alpha = 0.78f),
                    modifier = Modifier.padding(bottom = 7.dp),
                )
            }
            Spacer(Modifier.height(12.dp))
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(7.dp)
                    .clip(RoundedCornerShape(4.dp))
                    .background(c.primaryInk.copy(alpha = 0.18f)),
            ) {
                if (progress > 0f) {
                    Box(
                        Modifier
                            .fillMaxWidth(progress)
                            .height(7.dp)
                            .clip(RoundedCornerShape(4.dp))
                            .background(c.primaryInk),
                    )
                }
            }
            Spacer(Modifier.height(13.dp))
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = formatDateRange(project.startDate, project.endDate),
                    fontSize = 11.5.sp,
                    color = c.primaryInk.copy(alpha = 0.72f),
                    modifier = Modifier.weight(1f),
                )
                Text(
                    text = "已花 ${formatMoney(spent)}",
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = c.primaryInk,
                    style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                )
                Text(
                    text = if (project.budget > 0) " / ${formatMoney(project.budget)}" else " · 未设预算",
                    fontSize = 11.5.sp,
                    color = if (over) Color(0xFFFFD9CE) else c.primaryInk.copy(alpha = 0.72f),
                    style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = "tnum"),
                )
            }
            if (over) {
                Spacer(Modifier.height(7.dp))
                Text(
                    text = "已超出预算 ${formatMoney(spent - project.budget)}，留意一下支出节奏。",
                    fontSize = 11.5.sp,
                    color = Color(0xFFFFD9CE),
                )
            }
        }
    }
    Spacer(Modifier.height(4.dp))
}

@Composable
private fun TaskRow(
    task: Task,
    onToggle: () -> Unit,
    onEdit: () -> Unit,
    onDelete: () -> Unit,
) {
    val c = shijiColors()
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onEdit)
            .padding(start = 6.dp, end = 0.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier
                .size(34.dp)
                .clip(CircleShape)
                .clickable(onClick = onToggle),
            contentAlignment = Alignment.Center,
        ) {
            Box(
                Modifier
                    .size(21.dp)
                    .clip(CircleShape)
                    .background(if (task.done) c.primary else Color.Transparent)
                    .border(1.4.dp, if (task.done) c.primary else c.lineStrong, CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                if (task.done) {
                    Icon(
                        imageVector = Icons.Rounded.Check,
                        contentDescription = "取消完成：${task.title}",
                        tint = c.primaryInk,
                        modifier = Modifier.size(13.dp),
                    )
                }
            }
        }
        Spacer(Modifier.width(6.dp))
        Column(Modifier.weight(1f)) {
            Text(
                text = task.title,
                fontSize = 14.sp,
                fontWeight = FontWeight.Medium,
                color = if (task.done) c.muted else c.ink,
                textDecoration = if (task.done) TextDecoration.LineThrough else null,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(2.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                val start = task.startDate ?: task.endDate
                val end = task.endDate ?: task.startDate
                Text(
                    text = if (start != null && end != null) formatDateRange(start, end) else "未排期",
                    fontSize = 11.sp,
                    color = c.muted2,
                )
                if (task.done && task.completedAt != null) {
                    Spacer(Modifier.width(8.dp))
                    Box(Modifier.size(2.5.dp).clip(CircleShape).background(c.muted2))
                    Spacer(Modifier.width(8.dp))
                    Text(
                        text = "完成于 ${clockOf(task.completedAt)}",
                        fontSize = 11.sp,
                        color = c.green,
                    )
                }
                if (task.startDate != null && task.startDate == todayStr()) {
                    Spacer(Modifier.width(8.dp))
                    Text("今天开始", fontSize = 10.5.sp, color = c.accent, fontWeight = FontWeight.SemiBold)
                }
            }
        }
        IconButton(onClick = onEdit, modifier = Modifier.size(34.dp)) {
            Icon(
                imageVector = Icons.Rounded.Edit,
                contentDescription = "编辑任务：${task.title}",
                tint = c.muted2,
                modifier = Modifier.size(16.dp),
            )
        }
        IconButton(onClick = onDelete, modifier = Modifier.size(34.dp)) {
            Icon(
                imageVector = Icons.Rounded.DeleteOutline,
                contentDescription = "删除任务：${task.title}",
                tint = c.muted2,
                modifier = Modifier.size(17.dp),
            )
        }
    }
}

@Composable
private fun GanttCard(project: Project, onAddTask: () -> Unit) {
    val c = shijiColors()
    val today = remember { todayStr() }
    val layout = remember(project, today) { buildGanttLayout(listOf(project), today) }
    val scroll = rememberScrollState()
    val density = LocalDensity.current
    val tasks = project.tasks
    val chartHeight = 42.dp + 38.dp + (tasks.size * 34).dp + 14.dp
    val projectColor = projectColor(project.color)
    val labelWidth = 98.dp
    val dayWidth = 30.dp

    LaunchedEffect(layout.start, layout.end) {
        val target = with(density) { (layout.todayOffset * 30).dp.toPx() - 90.dp.toPx() }
        scroll.scrollTo(target.coerceAtLeast(0f).toInt())
    }

    Column(Modifier.fillMaxWidth()) {
        Box(Modifier.fillMaxWidth().height(chartHeight)) {
            Row(Modifier.fillMaxWidth().height(chartHeight)) {
                // 固定左侧标签列
                Column(Modifier.width(labelWidth).fillMaxHeight()) {
                    Box(Modifier.height(42.dp).fillMaxWidth(), contentAlignment = Alignment.CenterStart) {
                        Text(
                            text = "时间线",
                            fontSize = 10.sp,
                            color = c.muted2,
                            letterSpacing = 0.6.sp,
                            modifier = Modifier.padding(start = 14.dp),
                        )
                    }
                    Row(
                        Modifier.height(38.dp).fillMaxWidth().padding(start = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            Modifier
                                .width(3.dp)
                                .height(17.dp)
                                .clip(RoundedCornerShape(2.dp))
                                .background(projectColor),
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            text = project.name,
                            fontSize = 11.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = c.ink,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    tasks.forEach { task ->
                        Box(
                            Modifier.height(34.dp).fillMaxWidth().padding(start = 21.dp, end = 4.dp),
                            contentAlignment = Alignment.CenterStart,
                        ) {
                            Text(
                                text = task.title,
                                fontSize = 11.sp,
                                color = if (task.done) c.muted2 else c.inkSoft,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                    Spacer(Modifier.height(14.dp))
                }
                // 可横向滚动的时间轴
                Box(
                    Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .horizontalScroll(scroll),
                ) {
                    Canvas(
                        Modifier
                            .width((layout.totalDays * 30).dp)
                            .height(chartHeight),
                    ) {
                        val dw = dayWidth.toPx()
                        val headerH = 42.dp.toPx()
                        val projectRowH = 38.dp.toPx()
                        val taskRowH = 34.dp.toPx()
                        val totalH = size.height
                        val labelColor = c.muted2.toArgb()
                        val inkColor = c.ink.toArgb()
                        val accentColor = c.accent.toArgb()
                        val gridColor = c.line.toArgb()
                        val strongGrid = c.lineStrong.toArgb()
                        val bgColor = c.bgSoft.toArgb()

                        // 图表底与表头底
                        drawRect(Color(bgColor).copy(alpha = 0.35f), topLeft = Offset.Zero, size = Size(size.width, totalH))
                        drawRect(Color(bgColor), topLeft = Offset.Zero, size = Size(size.width, headerH))

                        // 按月分隔 + 月名
                        val monthPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                            color = inkColor
                            textSize = 11.sp.toPx()
                            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                        }
                        val dayPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                            color = labelColor
                            textSize = 9.5.sp.toPx()
                            textAlign = Paint.Align.CENTER
                            typeface = Typeface.create("sans-serif", Typeface.NORMAL)
                        }
                        val todayPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                            color = accentColor
                            textSize = 9.5.sp.toPx()
                            textAlign = Paint.Align.CENTER
                            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                        }
                        val native = drawContext.canvas.nativeCanvas

                        layout.months.forEachIndexed { index, month ->
                            val x = month.startIndex * dw
                            if (index > 0) {
                                drawLine(
                                    color = Color(strongGrid),
                                    start = Offset(x, 0f),
                                    end = Offset(x, totalH),
                                    strokeWidth = 1.dp.toPx(),
                                )
                            }
                            native.drawText(month.label, x + 6.dp.toPx(), 15.dp.toPx(), monthPaint)
                        }

                        layout.days.forEach { day ->
                            val x = day.index * dw
                            val centerX = x + dw / 2f
                            if (day.index > 0 && day.dayOfWeek == 0) {
                                drawLine(
                                    color = Color(gridColor),
                                    start = Offset(x, headerH),
                                    end = Offset(x, totalH),
                                    strokeWidth = 1.dp.toPx(),
                                )
                            } else if (day.index > 0) {
                                drawLine(
                                    color = Color(gridColor).copy(alpha = 0.45f),
                                    start = Offset(x, headerH),
                                    end = Offset(x, totalH),
                                    strokeWidth = 0.6.dp.toPx(),
                                )
                            }
                            if (day.isToday) {
                                drawRect(
                                    color = c.accentSoft,
                                    topLeft = Offset(x, 22.dp.toPx()),
                                    size = Size(dw, 18.dp.toPx()),
                                )
                            }
                            dayPaint.color = when {
                                day.isToday -> accentColor
                                day.isWeekend -> c.accent.copy(alpha = 0.7f).toArgb()
                                else -> labelColor
                            }
                            native.drawText(day.day.toString(), centerX, 35.dp.toPx(), dayPaint)
                        }
                        drawLine(
                            color = Color(strongGrid),
                            start = Offset(0f, headerH),
                            end = Offset(size.width, headerH),
                            strokeWidth = 1.dp.toPx(),
                        )

                        fun visibleBarSpan(start: String, end: String): Pair<Float, Float>? {
                            if (start > layout.end || end < layout.start) return null
                            val s = max(0L, diffDays(layout.start, start)).toInt()
                            val e = diffDays(layout.start, end).coerceIn(0, (layout.totalDays - 1).toLong()).toInt()
                            if (e < s) return null
                            val l = s * dw + 3.dp.toPx()
                            val r = (e + 1) * dw - 3.dp.toPx()
                            return l to max(8.dp.toPx(), r - l)
                        }

                        // 项目条：淡色底 + 按进度填充
                        val pStart = project.startDate
                        val pEnd = project.endDate
                        val pTop = headerH + (projectRowH - 14.dp.toPx()) / 2f
                        visibleBarSpan(pStart, pEnd)?.let { (left, width) ->
                            drawRoundRect(
                                color = projectColor.copy(alpha = 0.24f),
                                topLeft = Offset(left, pTop),
                                size = Size(width, 14.dp.toPx()),
                                cornerRadius = CornerRadius(7.dp.toPx(), 7.dp.toPx()),
                            )
                            val progress = projectProgress(project).coerceIn(0f, 1f)
                            if (progress > 0f) {
                                drawRoundRect(
                                    color = projectColor,
                                    topLeft = Offset(left, pTop),
                                    size = Size(width * progress, 14.dp.toPx()),
                                    cornerRadius = CornerRadius(7.dp.toPx(), 7.dp.toPx()),
                                )
                            }
                        }

                        // 任务条
                        tasks.forEachIndexed { index, task ->
                            val s = task.startDate
                            val e = task.endDate
                            if (s != null && e != null) {
                                val top = headerH + projectRowH + index * taskRowH + (taskRowH - 12.dp.toPx()) / 2f
                                visibleBarSpan(s, e)?.let { (left, width) ->
                                    drawRoundRect(
                                        color = projectColor.copy(alpha = if (task.done) 0.26f else 0.62f),
                                        topLeft = Offset(left, top),
                                        size = Size(width, 12.dp.toPx()),
                                        cornerRadius = CornerRadius(6.dp.toPx(), 6.dp.toPx()),
                                    )
                                    if (task.done) {
                                        drawCircle(
                                            color = projectColor.copy(alpha = 0.55f),
                                            radius = 3.dp.toPx(),
                                            center = Offset(left + 6.dp.toPx(), top + 6.dp.toPx()),
                                        )
                                    }
                                }
                            }
                        }

                        // 今天竖线与标签
                        val todayX = layout.todayOffset * dw + dw / 2f
                        drawLine(
                            color = c.accent,
                            start = Offset(todayX, 0f),
                            end = Offset(todayX, totalH),
                            strokeWidth = 1.5.dp.toPx(),
                            cap = StrokeCap.Round,
                        )
                        drawRoundRect(
                            color = c.accent,
                            topLeft = Offset(todayX - 14.dp.toPx(), 2.dp.toPx()),
                            size = Size(28.dp.toPx(), 16.dp.toPx()),
                            cornerRadius = CornerRadius(8.dp.toPx(), 8.dp.toPx()),
                        )
                        native.drawText("今天", todayX, 13.5.dp.toPx(), todayPaint)
                    }
                }
            }
        }

        // 图例与说明
        Row(
            Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(8.dp).clip(CircleShape).background(projectColor))
            Spacer(Modifier.width(5.dp))
            Text("项目", fontSize = 10.5.sp, color = c.muted)
            Spacer(Modifier.width(12.dp))
            Box(Modifier.size(8.dp).clip(CircleShape).background(projectColor.copy(alpha = 0.5f)))
            Spacer(Modifier.width(5.dp))
            Text("任务", fontSize = 10.5.sp, color = c.muted)
            Spacer(Modifier.width(12.dp))
            Box(Modifier.width(1.5.dp).height(10.dp).background(c.accent))
            Spacer(Modifier.width(5.dp))
            Text("今天", fontSize = 10.5.sp, color = c.muted)
            Spacer(Modifier.weight(1f))
            Text("左右滑动", fontSize = 10.sp, color = c.muted2)
        }
        if (tasks.none { it.startDate != null || it.endDate != null }) {
            Row(
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp)
                    .padding(bottom = 14.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(c.accentSoft.copy(alpha = 0.55f))
                    .clickable(onClick = onAddTask)
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(
                    imageVector = Icons.Rounded.Event,
                    contentDescription = null,
                    tint = c.accent,
                    modifier = Modifier.size(15.dp),
                )
                Spacer(Modifier.width(7.dp))
                Text(
                    text = "给任务填上起止日期，就会在时间线上出现。点这里添加。",
                    fontSize = 11.5.sp,
                    color = c.accent,
                    modifier = Modifier.weight(1f),
                )
                Icon(
                    imageVector = Icons.Rounded.Add,
                    contentDescription = null,
                    tint = c.accent,
                    modifier = Modifier.size(15.dp),
                )
            }
        }
    }
}
