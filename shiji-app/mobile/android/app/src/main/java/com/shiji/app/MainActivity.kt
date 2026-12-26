package com.shiji.app

import android.Manifest
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.core.view.WindowCompat
import com.shiji.app.ui.AssistantScreen
import com.shiji.app.ui.CalendarScreen
import com.shiji.app.ui.EventEditorSheet
import com.shiji.app.ui.KnowledgeScreen
import com.shiji.app.ui.LedgerScreen
import com.shiji.app.ui.NoteDetailScreen
import com.shiji.app.ui.NoteEditorSheet
import com.shiji.app.ui.OverviewScreen
import com.shiji.app.ui.ProjectDetailScreen
import com.shiji.app.ui.ProjectEditorSheet
import com.shiji.app.ui.ProjectsScreen
import com.shiji.app.ui.QuickAddSheet
import com.shiji.app.ui.SettingsScreen
import com.shiji.app.ui.ShijiScaffold
import com.shiji.app.ui.TaskEditorSheet
import com.shiji.app.ui.TransactionEditorSheet
import com.shiji.app.ui.toast
import kotlinx.coroutines.launch

/**
 * 单 Activity Compose 容器：
 *  - 顶栏 + 底栏 5 个 tab（总览/日历/项目/账本/知识）+ 底栏上方 FAB 快捷新建；
 *  - 全屏叠层（助手、设置、项目详情、笔记详情）用可保存的字符串栈管理，返回键逐层关闭；
 *  - 各类编辑表单是底部 ModalBottomSheet，浮在当前页面与叠层之上；
 *  - 主题完全由 state.settings.theme 决定，切换后 ShijiTheme 与系统栏图标即时更新。
 */
class MainActivity : ComponentActivity() {
    // 桌面长按快捷方式触发的动作；AppRoot 消费后置空。
    private val pendingShortcut = mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // 冷启动：从桌面快捷方式拉起时 action 是 SHORTCUT_*，读完就把 intent 还原成 MAIN，
        // 避免配置变化/进程恢复重放同一个快捷方式。
        pendingShortcut.value = Shortcuts.parse(intent)
        if (pendingShortcut.value != null) setIntent(Intent(Intent.ACTION_MAIN))

        val store = (application as ShijiApplication).store
        // 默认开启「系统通知」：Android 13+ 首次启动主动申请通知权限，否则提醒根本弹不出来。
        if (android.os.Build.VERSION.SDK_INT >= 33 &&
            store.state.value.settings.desktopNotify &&
            !RemindersPermission.canPost(this)
        ) {
            requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_REQUEST)
        }
        setContent {
            val state by store.state.collectAsState()
            val dark = state.settings.theme == "dark"
            LaunchedEffect(dark) {
                val controller = WindowCompat.getInsetsController(this@MainActivity.window, this@MainActivity.window.decorView)
                controller.isAppearanceLightStatusBars = !dark
                controller.isAppearanceLightNavigationBars = !dark
            }
            ShijiTheme(dark = dark) {
                AppRoot(state = state, store = store, pendingShortcut = pendingShortcut)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // 热启动：App 已在后台/前台时点桌面快捷方式，系统走 onNewIntent（launchMode=singleTask）。
        Shortcuts.parse(intent)?.let { pendingShortcut.value = it }
        setIntent(Intent(Intent.ACTION_MAIN))
        // 点通知或桌面入口回到 App：提醒视为已读，角标清零。
        Reminders.cancelActiveNotifications(this)
    }

    override fun onStart() {
        super.onStart()
        // 从后台回到前台：提醒视为已读，角标清零。冷启动已在 Application 里清过，这次跳过。
        val app = application as ShijiApplication
        if (app.remindersClearedAtLaunch) {
            app.remindersClearedAtLaunch = false
        } else {
            Reminders.cancelActiveNotifications(this)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_REQUEST) {
            // 授权后重排一次，把已经到点的提醒补发出来。
            val store = (application as ShijiApplication).store
            Reminders.reschedule(this, store.state.value)
        }
    }

    companion object {
        private const val NOTIFICATION_REQUEST = 1001
    }
}

/** 全屏叠层路由的字符串编码（可安全保存到 Bundle；id 为 p_/n_ 前缀的十六进制串）。 */
private const val ROUTE_ASSISTANT = "assistant"
private const val ROUTE_SETTINGS = "settings"
private const val PREFIX_PROJECT = "project:"
private const val PREFIX_NOTE = "note:"

@Composable
private fun AppRoot(state: AppState, store: AppStore, pendingShortcut: MutableState<String?>) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    fun refreshCurrentLocation() {
        scope.launch {
            val located = WeatherService.locate(context) ?: return@launch
            val existing = store.state.value.settings.weather
            val keepCity = existing != null &&
                existing.auto &&
                existing.name != WeatherService.CURRENT_PLACE_NAME &&
                WeatherService.samePlace(existing, located)
            val place = if (keepCity && existing != null) located.copy(name = existing.name) else located
            store.update { s -> s.copy(settings = s.settings.copy(weather = place)) }
            if (keepCity) return@launch
            // 逆地理编码放在后台补全城市名：天气卡片先出，再静默把「当前位置」换成城市名。
            val city = WeatherService.reverseGeocodeCity(context, place.latitude, place.longitude) ?: return@launch
            store.update { s ->
                val saved = s.settings.weather
                if (saved != null && WeatherService.samePlace(saved, place)) {
                    s.copy(settings = s.settings.copy(weather = saved.copy(name = city, auto = true)))
                } else {
                    s
                }
            }
        }
    }

    // 首次打开且还没设置城市（或正在跟随「当前位置」）时，用设备定位显示当地天气。
    // 系统定位权限只自动询问一次；已授权时每次启动静默刷新当前位置。用户已选城市的则不动。
    val weatherLocationLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { result ->
        if (result.values.any { it }) {
            refreshCurrentLocation()
        } else {
            toast(context, "未允许定位，天气按默认城市显示")
        }
    }
    LaunchedEffect(Unit) {
        val saved = store.state.value.settings.weather
        val following = saved == null || saved.name == WeatherService.CURRENT_PLACE_NAME || saved.auto
        if (!following) return@LaunchedEffect
        if (WeatherService.hasLocationPermission(context)) {
            refreshCurrentLocation()
        } else if (!WeatherService.autoLocateAsked(context)) {
            WeatherService.markAutoLocateAsked(context)
            weatherLocationLauncher.launch(
                arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION),
            )
        }
    }

    var tab by rememberSaveable { mutableStateOf("overview") }

    // 全屏叠层栈：以 "|" 拼接的简单栈，最后一个元素是当前可见页面。
    var stack by rememberSaveable { mutableStateOf("") }
    val routes = remember(stack) {
        if (stack.isEmpty()) emptyList() else stack.split("|").filter { it.isNotEmpty() }
    }
    val top = routes.lastOrNull()

    fun push(route: String) {
        stack = if (stack.isEmpty()) route else "$stack|$route"
    }

    fun pop() {
        stack = stack.substringBeforeLast("|", "")
    }

    // 底部表单状态
    var quickAddOpen by rememberSaveable { mutableStateOf(false) }

    var eventOpen by rememberSaveable { mutableStateOf(false) }
    var eventId by rememberSaveable { mutableStateOf<String?>(null) }
    var eventDate by rememberSaveable { mutableStateOf<String?>(null) }

    var txOpen by rememberSaveable { mutableStateOf(false) }
    var txId by rememberSaveable { mutableStateOf<String?>(null) }
    var txDate by rememberSaveable { mutableStateOf<String?>(null) }

    var projectOpen by rememberSaveable { mutableStateOf(false) }
    var projectId by rememberSaveable { mutableStateOf<String?>(null) }

    var taskOpen by rememberSaveable { mutableStateOf(false) }
    var taskProjectId by rememberSaveable { mutableStateOf<String?>(null) }
    var taskId by rememberSaveable { mutableStateOf<String?>(null) }

    var noteOpen by rememberSaveable { mutableStateOf(false) }
    var noteId by rememberSaveable { mutableStateOf<String?>(null) }

    fun openEvent(id: String?, date: String?) {
        eventId = id
        eventDate = date
        eventOpen = true
    }

    fun openTx(id: String?, date: String?) {
        txId = id
        txDate = date
        txOpen = true
    }

    fun openProject(id: String?) {
        projectId = id
        projectOpen = true
    }

    fun openTask(pid: String, tid: String?) {
        taskProjectId = pid
        taskId = tid
        taskOpen = true
    }

    fun openNote(id: String?) {
        noteId = id
        noteOpen = true
    }

    // 桌面快捷方式（长按图标）：消费一次即清空，按 kind 打开对应新建表单。
    val shortcut = pendingShortcut.value
    LaunchedEffect(shortcut) {
        if (shortcut == null) return@LaunchedEffect
        pendingShortcut.value = null
        quickAddOpen = false
        when (shortcut) {
            Shortcuts.KEY_EVENT -> openEvent(null, todayStr())
            Shortcuts.KEY_TX -> openTx(null, todayStr())
            Shortcuts.KEY_PROJECT -> openProject(null)
            Shortcuts.KEY_NOTE -> openNote(null)
        }
    }

    val sheetOpen = quickAddOpen || eventOpen || txOpen || projectOpen || taskOpen || noteOpen

    BackHandler(enabled = routes.isNotEmpty() && !sheetOpen) {
        pop()
    }

    Box(Modifier.fillMaxSize()) {
        // 主界面：5 个 tab
        ShijiScaffold(
            tab = tab,
            onTab = { tab = it },
            onAssistant = { push(ROUTE_ASSISTANT) },
            onSettings = { push(ROUTE_SETTINGS) },
            onFab = { quickAddOpen = true },
        ) {
            when (tab) {
                "calendar" -> CalendarScreen(
                    state = state,
                    store = store,
                    onNewEvent = { date -> openEvent(null, date) },
                    onEditEvent = { id -> openEvent(id, null) },
                    onNewTx = { date -> openTx(null, date) },
                    onEditTx = { id -> openTx(id, null) },
                )

                "projects" -> ProjectsScreen(
                    state = state,
                    onNewProject = { openProject(null) },
                    onOpenProject = { id -> push("$PREFIX_PROJECT$id") },
                )

                "ledger" -> LedgerScreen(
                    state = state,
                    onNewTx = { openTx(null, todayStr()) },
                    onEditTx = { id -> openTx(id, null) },
                )

                "knowledge" -> KnowledgeScreen(
                    state = state,
                    store = store,
                    onNewNote = { openNote(null) },
                    onOpenNote = { id -> push("$PREFIX_NOTE$id") },
                    onEditNote = { id -> openNote(id) },
                )

                else -> OverviewScreen(
                    state = state,
                    store = store,
                    onGoTab = { tab = it },
                    onEditEvent = { id -> openEvent(id, null) },
                    onEditTx = { id -> openTx(id, null) },
                    onNewEvent = { date -> openEvent(null, date) },
                    onOpenProject = { id -> push("$PREFIX_PROJECT$id") },
                    onOpenSettings = { push(ROUTE_SETTINGS) },
                )
            }
        }

        // 全屏叠层：后压入的覆盖先压入的
        when {
            top == ROUTE_ASSISTANT -> AssistantScreen(
                state = state,
                store = store,
                onBack = { pop() },
                onOpenSettings = { push(ROUTE_SETTINGS) },
            )

            top == ROUTE_SETTINGS -> SettingsScreen(
                state = state,
                store = store,
                onBack = { pop() },
            )

            top != null && top.startsWith(PREFIX_PROJECT) -> {
                val pid = top.removePrefix(PREFIX_PROJECT)
                ProjectDetailScreen(
                    state = state,
                    store = store,
                    projectId = pid,
                    onBack = { pop() },
                    onEditProject = { openProject(pid) },
                    onAddTask = { openTask(pid, null) },
                    onEditTask = { tid -> openTask(pid, tid) },
                    onDeleted = {
                        pop()
                        toast(context, "项目已删除")
                    },
                )
            }

            top != null && top.startsWith(PREFIX_NOTE) -> {
                val nid = top.removePrefix(PREFIX_NOTE)
                NoteDetailScreen(
                    state = state,
                    store = store,
                    noteId = nid,
                    onBack = { pop() },
                    onEditNote = { id -> openNote(id) },
                    onDeleted = { pop() },
                    onOpenProject = { pid -> push("$PREFIX_PROJECT$pid") },
                )
            }
        }

        // 底部表单（编辑/新建）
        if (eventOpen) {
            EventEditorSheet(
                eventId = eventId,
                initialDate = eventDate,
                state = state,
                store = store,
                onClose = {
                    eventOpen = false
                    eventId = null
                    eventDate = null
                },
            )
        }

        if (txOpen) {
            TransactionEditorSheet(
                txId = txId,
                initialDate = txDate,
                state = state,
                store = store,
                onClose = {
                    txOpen = false
                    txId = null
                    txDate = null
                },
            )
        }

        if (projectOpen) {
            ProjectEditorSheet(
                projectId = projectId,
                state = state,
                store = store,
                onClose = {
                    projectOpen = false
                    projectId = null
                },
                onDeleted = {
                    val deletedId = projectId
                    projectOpen = false
                    projectId = null
                    if (deletedId != null) {
                        // 若详情页正显示被删项目，一并从叠层栈移除，回到列表。
                        stack = routes.filterNot { it == "$PREFIX_PROJECT$deletedId" }.joinToString("|")
                    }
                },
            )
        }

        val currentTaskProject = taskProjectId
        if (taskOpen && currentTaskProject != null) {
            TaskEditorSheet(
                projectId = currentTaskProject,
                taskId = taskId,
                state = state,
                store = store,
                onClose = {
                    taskOpen = false
                    taskProjectId = null
                    taskId = null
                },
            )
        }

        if (noteOpen) {
            NoteEditorSheet(
                noteId = noteId,
                state = state,
                store = store,
                onClose = {
                    noteOpen = false
                    noteId = null
                },
            )
        }

        // FAB 快捷新建
        if (quickAddOpen) {
            QuickAddSheet(
                onDismiss = { quickAddOpen = false },
                onPick = { kind ->
                    quickAddOpen = false
                    when (kind) {
                        "event" -> openEvent(null, todayStr())
                        "tx" -> openTx(null, todayStr())
                        "project" -> openProject(null)
                        "note" -> openNote(null)
                    }
                },
            )
        }
    }
}
