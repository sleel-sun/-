package com.shiji.app.ui

import android.Manifest
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings as AndroidSettings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.CloudDone
import androidx.compose.material.icons.rounded.DarkMode
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.ErrorOutline
import androidx.compose.material.icons.rounded.FileDownload
import androidx.compose.material.icons.rounded.FileUpload
import androidx.compose.material.icons.rounded.LightMode
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material.icons.rounded.MyLocation
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Logout
import androidx.compose.material.icons.rounded.NotificationsActive
import androidx.compose.material.icons.rounded.Palette
import androidx.compose.material.icons.rounded.RestartAlt
import androidx.compose.material.icons.rounded.Storage
import androidx.compose.material.icons.rounded.Sync
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material.icons.rounded.VisibilityOff
import androidx.compose.material.icons.rounded.WarningAmber
import androidx.compose.material.icons.rounded.WbSunny
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AI_DEFAULT_BASE_URL
import com.shiji.app.AI_DEFAULT_MODEL
import com.shiji.app.AiClient
import com.shiji.app.AiMessage
import com.shiji.app.AiSettings
import com.shiji.app.ApiException
import com.shiji.app.AppState
import com.shiji.app.AppStore
import com.shiji.app.DEFAULT_PLACE_NAME
import com.shiji.app.REMINDER_OPTIONS
import com.shiji.app.RemindersPermission
import com.shiji.app.ShijiColors
import com.shiji.app.SyncSession
import com.shiji.app.WeatherService
import com.shiji.app.WeatherException
import com.shiji.app.roundMoney
import com.shiji.app.shijiColors
import com.shiji.app.shijiPalette
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import java.io.ByteArrayOutputStream

/**
 * 设置与数据：外观、日程提醒、天气、AI 助手、账号同步、备份与清空。
 * 所有改动都在本机立即生效并写入 state；API Key 与天气位置只留在本机。
 */
@Composable
fun SettingsScreen(
    state: AppState,
    store: AppStore,
    onBack: () -> Unit,
) {
    val c = shijiColors()
    val session by store.session.collectAsState()

    PaperBackdrop(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().statusBarsPadding()) {
            OverlayTopBar(title = "设置与数据", kicker = "时迹", onBack = onBack)
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 20.dp)
                    .navigationBarsPadding()
                    .padding(bottom = OverlayBottomPadding()),
            ) {
                AppearanceSection(store = store, theme = state.settings.theme)
                ScheduleSection(state = state, store = store)
                WeatherSection(state = state, store = store)
                AiSection(state = state, store = store)
                SyncSection(state = state, store = store, session = session)
                DataSection(state = state, store = store)

                Spacer(Modifier.height(28.dp))
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    SealMark(size = 22.dp)
                    Spacer(Modifier.width(8.dp))
                    Text(
                        text = "时迹 2.0.1 · 把日子过成自己的样子",
                        fontSize = 11.sp,
                        color = c.muted2,
                        letterSpacing = 0.3.sp,
                    )
                }
                Spacer(Modifier.height(8.dp))
            }
        }
    }
}

/* ---------- 外观 ---------- */

@Composable
private fun AppearanceSection(store: AppStore, theme: String) {
    val c = shijiColors()
    val current = if (theme == "dark") "dark" else "light"

    SectionHeader(
        index = "01",
        title = "外观",
        trailing = { Icon(Icons.Rounded.Palette, contentDescription = null, tint = c.muted2, modifier = Modifier.size(16.dp)) },
    )
    SectionCard {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            ThemeOptionCard(
                label = "浅色 · 清岚",
                caption = "米白纸面 · 墨绿主色\n白天清爽柔和",
                icon = Icons.Rounded.LightMode,
                palette = shijiPalette("light"),
                selected = current == "light",
                onClick = { store.update { it.copy(settings = it.settings.copy(theme = "light")) } },
                modifier = Modifier.weight(1f),
            )
            ThemeOptionCard(
                label = "深色 · 夜岚",
                caption = "低亮墨绿底\n夜间专注不刺眼",
                icon = Icons.Rounded.DarkMode,
                palette = shijiPalette("dark"),
                selected = current == "dark",
                onClick = { store.update { it.copy(settings = it.settings.copy(theme = "dark")) } },
                modifier = Modifier.weight(1f),
            )
        }
        Spacer(Modifier.height(12.dp))
        HintText("点选即生效并保存；主题只由这里决定，不跟随系统深浅色自动切换。")
    }
}

/** 外观主题卡片：半幅宽，缩略图始终展示该选项自己的配色，不随当前主题变化。 */
@Composable
private fun ThemeOptionCard(
    label: String,
    caption: String,
    icon: ImageVector,
    palette: ShijiColors,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = shijiColors()
    val shape = RoundedCornerShape(16.dp)
    Column(
        modifier = modifier
            .clip(shape)
            .background(if (selected) c.primarySoft else c.surface)
            .border(if (selected) 1.5.dp else 1.dp, if (selected) c.primary else c.line, shape)
            .selectable(selected = selected, onClick = onClick, role = Role.RadioButton)
            .padding(10.dp),
    ) {
        // 缩略预览：底 → 顶栏（品牌方块 + 墨线 + 陶色圆点）→ 卡片 → 双色进度条
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .height(86.dp)
                .clip(RoundedCornerShape(11.dp))
                .background(palette.bg)
                .padding(9.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier
                        .size(12.dp)
                        .clip(RoundedCornerShape(3.dp))
                        .background(palette.primary),
                )
                Spacer(Modifier.width(5.dp))
                Box(
                    Modifier
                        .width(28.dp)
                        .height(3.dp)
                        .clip(RoundedCornerShape(2.dp))
                        .background(palette.ink.copy(alpha = 0.55f)),
                )
                Spacer(Modifier.weight(1f))
                Box(
                    Modifier
                        .size(7.dp)
                        .clip(CircleShape)
                        .background(palette.accent),
                )
            }
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .clip(RoundedCornerShape(8.dp))
                    .background(palette.surface)
                    .border(1.dp, palette.line, RoundedCornerShape(8.dp))
                    .padding(horizontal = 7.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier
                            .width(24.dp)
                            .height(6.dp)
                            .clip(RoundedCornerShape(3.dp))
                            .background(palette.primary),
                    )
                    Spacer(Modifier.width(5.dp))
                    Box(
                        Modifier
                            .width(34.dp)
                            .height(4.dp)
                            .clip(RoundedCornerShape(2.dp))
                            .background(palette.bgSoft),
                    )
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                Box(
                    Modifier
                        .weight(1f)
                        .height(5.dp)
                        .clip(RoundedCornerShape(3.dp))
                        .background(palette.primary),
                )
                Box(
                    Modifier
                        .weight(1f)
                        .height(5.dp)
                        .clip(RoundedCornerShape(3.dp))
                        .background(palette.surface),
                )
            }
        }
        Spacer(Modifier.height(9.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(
                icon,
                contentDescription = null,
                tint = if (selected) c.primary else c.muted,
                modifier = Modifier.size(16.dp),
            )
            Spacer(Modifier.width(5.dp))
            Text(
                text = label,
                fontSize = 13.5.sp,
                fontWeight = FontWeight.SemiBold,
                color = if (selected) c.primary else c.ink,
                maxLines = 1,
                modifier = Modifier.weight(1f),
            )
            if (selected) {
                Icon(
                    Icons.Rounded.CheckCircle,
                    contentDescription = "已选中",
                    tint = c.primary,
                    modifier = Modifier.size(17.dp),
                )
            } else {
                Box(
                    Modifier
                        .size(16.dp)
                        .border(1.2.dp, c.lineStrong, CircleShape),
                )
            }
        }
        Spacer(Modifier.height(4.dp))
        Text(
            text = caption,
            fontSize = 10.5.sp,
            lineHeight = 15.sp,
            color = c.muted,
            modifier = Modifier.padding(start = 21.dp),
        )
        Spacer(Modifier.height(2.dp))
    }
}

/* ---------- 日程与提醒 ---------- */

@Composable
private fun ScheduleSection(state: AppState, store: AppStore) {
    val c = shijiColors()
    val context = LocalContext.current

    var budgetInput by remember(state.settings.monthlyBudget) {
        mutableStateOf(plainMoney(state.settings.monthlyBudget))
    }
    var budgetError by remember { mutableStateOf<String?>(null) }
    var budgetSaved by remember { mutableStateOf(false) }
    var canPost by remember { mutableStateOf(RemindersPermission.canPost(context)) }

    // 从系统设置返回后自动刷新权限状态（只在设置页可见时轮询）。
    LaunchedEffect(Unit) {
        while (true) {
            canPost = RemindersPermission.canPost(context)
            delay(1200)
        }
    }

    val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        canPost = RemindersPermission.canPost(context)
        toast(
            context,
            if (granted) "已获得通知权限，提醒会正常送达。" else "未获得通知权限，请在系统设置中允许「时迹」发送通知。",
        )
    }

    SectionHeader(
        index = "02",
        title = "日程与提醒",
        trailing = { Icon(Icons.Rounded.NotificationsActive, contentDescription = null, tint = c.muted2, modifier = Modifier.size(16.dp)) },
    )
    SectionCard {
        FieldLabel("月度预算")
        Spacer(Modifier.height(6.dp))
        ShijiInput(
            value = budgetInput,
            onValueChange = { input ->
                budgetInput = input.filter { it.isDigit() || it == '.' }
                budgetError = null
                budgetSaved = false
            },
            placeholder = "6500",
            prefix = "¥",
            keyboardType = KeyboardType.Decimal,
            isError = budgetError != null,
        )
        FormError(budgetError)
        if (budgetSaved) {
            Spacer(Modifier.height(2.dp))
            StatusNote("月度预算已保存。")
        }
        Spacer(Modifier.height(8.dp))
        PrimaryButton(
            text = "保存预算",
            icon = Icons.Rounded.CheckCircle,
            onClick = {
                val raw = budgetInput.trim()
                val value = if (raw.isEmpty()) 0.0 else raw.toDoubleOrNull()
                if (value == null || !value.isFinite() || value < 0.0 || value > 999_999_999.99) {
                    budgetError = "预算需为 0 到 999,999,999.99 之间的数字。"
                    budgetSaved = false
                } else {
                    budgetError = null
                    budgetSaved = true
                    store.update { it.copy(settings = it.settings.copy(monthlyBudget = roundMoney(value))) }
                    toast(context, "月度预算已保存")
                }
            },
        )
        Spacer(Modifier.height(6.dp))
        HintText("预算只用于总览与账本的进度提示；填 0 表示不设预算，超支时金额会用朱砂色标出。")

        SettingsDivider()

        FieldLabel("默认提醒")
        Spacer(Modifier.height(8.dp))
        ChipFlow {
            REMINDER_OPTIONS.forEach { (minutes, label) ->
                ChoiceChip(
                    text = label,
                    selected = state.settings.defaultReminder == minutes,
                    onClick = {
                        store.update { it.copy(settings = it.settings.copy(defaultReminder = minutes)) }
                    },
                    tonal = true,
                )
            }
        }
        Spacer(Modifier.height(6.dp))
        HintText("只影响新建日程时的默认选项；已有日程各自保留原来的提醒。")

        SettingsDivider()

        SwitchRow(
            title = "系统通知",
            subtitle = "日程到点时用系统通知提醒，需要通知权限。",
            checked = state.settings.desktopNotify,
            onCheckedChange = { checked ->
                if (!checked) {
                    store.update { it.copy(settings = it.settings.copy(desktopNotify = false)) }
                    toast(context, "系统通知已关闭")
                } else {
                    store.update { it.copy(settings = it.settings.copy(desktopNotify = true)) }
                    if (!RemindersPermission.canPost(context)) {
                        if (Build.VERSION.SDK_INT >= 33) {
                            permissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                        } else {
                            toast(context, "系统通知权限未开启，请在系统设置中允许「时迹」发送通知。")
                            openNotificationSettings(context)
                        }
                    } else {
                        toast(context, "系统通知已开启")
                    }
                }
            },
        )

        if (state.settings.desktopNotify && !canPost) {
            Spacer(Modifier.height(2.dp))
            Surface(
                modifier = Modifier.fillMaxWidth(),
                shape = RoundedCornerShape(12.dp),
                color = c.accentSoft,
                border = BorderStroke(1.dp, c.accent.copy(alpha = 0.18f)),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 11.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Rounded.WarningAmber, contentDescription = null, tint = c.accent, modifier = Modifier.size(17.dp))
                    Spacer(Modifier.width(8.dp))
                    Column(Modifier.weight(1f)) {
                        Text("通知权限未开启", fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = c.ink)
                        Spacer(Modifier.height(2.dp))
                        Text(
                            "提醒暂时无法弹出，请到系统设置里允许「时迹」发送通知。",
                            fontSize = 11.5.sp,
                            lineHeight = 17.sp,
                            color = c.inkSoft,
                        )
                    }
                    Spacer(Modifier.width(6.dp))
                    TextAction(text = "去设置", onClick = { openNotificationSettings(context) })
                }
            }
        }

        SwitchRow(
            title = "「落印」提示音",
            subtitle = if (state.settings.desktopNotify) "提醒通知到达时播放品牌提示音。" else "开启系统通知后可设置品牌提示音。",
            checked = state.settings.reminderSound,
            enabled = state.settings.desktopNotify,
            onCheckedChange = { checked ->
                store.update { it.copy(settings = it.settings.copy(reminderSound = checked)) }
            },
        )
    }
}

/* ---------- 天气 ---------- */

@Composable
private fun WeatherSection(state: AppState, store: AppStore) {
    val c = shijiColors()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val place = WeatherService.weatherPlace(state.settings)

    var cityInput by remember(state.settings.weather) {
        mutableStateOf(state.settings.weather?.name ?: DEFAULT_PLACE_NAME)
    }
    var busy by remember { mutableStateOf(false) }
    var locating by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var saved by remember { mutableStateOf(false) }

    val locateNow: () -> Unit = {
        if (!busy && !locating) {
            locating = true
            error = null
            saved = false
            scope.launch {
                try {
                    val found = WeatherService.locate(context)
                    if (found != null) {
                        val existing = store.state.value.settings.weather
                        val keepCity = existing != null &&
                            existing.auto &&
                            existing.name != WeatherService.CURRENT_PLACE_NAME &&
                            WeatherService.samePlace(existing, found)
                        val place = if (keepCity && existing != null) found.copy(name = existing.name) else found
                        store.update { it.copy(settings = it.settings.copy(weather = place)) }
                        cityInput = place.name
                        saved = true
                        if (!keepCity) {
                            val city = WeatherService.reverseGeocodeCity(context, place.latitude, place.longitude)
                            if (city != null) {
                                store.update { s ->
                                    val cur = s.settings.weather
                                    if (cur != null && WeatherService.samePlace(cur, place)) {
                                        s.copy(settings = s.settings.copy(weather = cur.copy(name = city, auto = true)))
                                    } else {
                                        s
                                    }
                                }
                                cityInput = city
                            }
                        }
                        val name = store.state.value.settings.weather?.name
                        toast(context, if (!name.isNullOrBlank() && name != WeatherService.CURRENT_PLACE_NAME) "已定位到$name" else "已切换到当前位置")
                    } else {
                        error = "暂时无法获取当前位置，请检查系统定位服务。"
                    }
                } catch (_: Exception) {
                    error = "暂时无法获取当前位置，请检查系统定位服务。"
                } finally {
                    locating = false
                }
            }
        }
    }
    val locationLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { result ->
        if (result.values.any { it }) {
            locateNow()
        } else {
            error = "未允许定位权限，可在系统设置里开启后重试。"
            saved = false
        }
    }

    SectionHeader(
        index = "03",
        title = "天气",
        trailing = { Icon(Icons.Rounded.WbSunny, contentDescription = null, tint = c.muted2, modifier = Modifier.size(16.dp)) },
    )
    SectionCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconTile(icon = Icons.Rounded.LocationOn, tint = c.primary, size = 38.dp)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text("当前城市", fontSize = 11.5.sp, color = c.muted)
                Spacer(Modifier.height(2.dp))
                Text(
                    text = if (state.settings.weather == null) "${place.name}（默认）" else place.name,
                    fontSize = 14.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = c.ink,
                    maxLines = 1,
                )
            }
            if (state.settings.weather != null) {
                TextAction(
                    text = "恢复默认北京",
                    onClick = {
                        if (!busy) {
                            store.update { it.copy(settings = it.settings.copy(weather = null)) }
                            cityInput = DEFAULT_PLACE_NAME
                            error = null
                            saved = false
                            toast(context, "已恢复默认城市：北京")
                        }
                    },
                )
            } else {
                Pill(text = "默认", color = c.muted, background = c.bgSoft)
            }
        }

        SettingsDivider()

        FieldLabel("查询并保存城市")
        Spacer(Modifier.height(6.dp))
        ShijiInput(
            value = cityInput,
            onValueChange = {
                cityInput = it
                error = null
                saved = false
            },
            placeholder = "输入城市名，例如：杭州",
            isError = error != null,
        )
        FormError(error)
        if (saved) {
            Spacer(Modifier.height(2.dp))
            StatusNote("已保存城市并开始使用当地天气。")
        }
        Spacer(Modifier.height(8.dp))
        PrimaryButton(
            text = if (busy) "正在查询…" else "查询并保存",
            icon = Icons.Rounded.LocationOn,
            enabled = !busy && !locating,
            onClick = {
                if (busy || locating) return@PrimaryButton
                val name = cityInput.trim()
                if (name.length > 40) {
                    error = "城市名称最多 40 个字。"
                    saved = false
                    return@PrimaryButton
                }
                if (name.isEmpty()) {
                    store.update { it.copy(settings = it.settings.copy(weather = null)) }
                    cityInput = DEFAULT_PLACE_NAME
                    error = null
                    saved = false
                    toast(context, "已恢复默认城市：北京")
                    return@PrimaryButton
                }
                busy = true
                error = null
                saved = false
                scope.launch {
                    try {
                        val found = WeatherService.geocodePlace(name)
                        if (found == null) {
                            error = "没有找到这个城市，请换个名称试试（例如：北京）。"
                        } else {
                            store.update { it.copy(settings = it.settings.copy(weather = found)) }
                            cityInput = found.name
                            saved = true
                            toast(context, "天气城市已更新为「${found.name}」")
                        }
                    } catch (e: WeatherException) {
                        error = e.message?.takeIf { it.isNotBlank() } ?: "暂时无法查询城市位置，请检查网络后再试。"
                    } catch (_: Exception) {
                        error = "暂时无法查询城市位置，请检查网络后再试。"
                    } finally {
                        busy = false
                    }
                }
            },
        )
        Spacer(Modifier.height(8.dp))
        GhostButton(
            text = if (locating) "正在定位…" else "使用当前位置",
            icon = Icons.Rounded.MyLocation,
            enabled = !busy && !locating,
            modifier = Modifier.fillMaxWidth(),
            onClick = {
                if (busy || locating) return@GhostButton
                if (WeatherService.hasLocationPermission(context)) {
                    locateNow()
                } else {
                    locationLauncher.launch(
                        arrayOf(
                            Manifest.permission.ACCESS_FINE_LOCATION,
                            Manifest.permission.ACCESS_COARSE_LOCATION,
                        ),
                    )
                }
            },
        )
        Spacer(Modifier.height(6.dp))
        HintText("保存后会按城市名查询位置并刷新天气；填「北京」或留空保存即恢复默认。「使用当前位置」按设备定位显示当地天气，首次打开且未设置城市时也会自动定位一次。天气数据来自 Open-Meteo。")
    }
}

/* ---------- AI 助手 ---------- */

@Composable
private fun AiSection(state: AppState, store: AppStore) {
    val c = shijiColors()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val savedAi = state.settings.ai

    var baseUrl by remember(savedAi) { mutableStateOf(savedAi.baseUrl) }
    var model by remember(savedAi) { mutableStateOf(savedAi.model) }
    var apiKey by remember(savedAi) { mutableStateOf(savedAi.apiKey) }
    var showKey by remember { mutableStateOf(false) }

    var baseError by remember { mutableStateOf<String?>(null) }
    var modelError by remember { mutableStateOf<String?>(null) }
    var keyError by remember { mutableStateOf<String?>(null) }

    var testing by remember { mutableStateOf(false) }
    var testOk by remember { mutableStateOf(false) }
    var testResult by remember { mutableStateOf<String?>(null) }

    fun validateForSave(): Boolean {
        val base = baseUrl.trim()
        val m = model.trim()
        val key = apiKey.trim()
        var b: String? = null
        var me: String? = null
        var k: String? = null
        if (base.isNotEmpty() && !Regex("^https?://", RegexOption.IGNORE_CASE).containsMatchIn(base)) {
            b = "接口地址需要以 http:// 或 https:// 开头。"
        } else if (base.length > 300) {
            b = "接口地址最多 300 个字符。"
        } else if (key.isNotEmpty() && base.isEmpty()) {
            b = "填写 API Key 时也需要填写接口地址。"
        }
        if (m.length > 80) {
            me = "模型名称最多 80 个字符。"
        } else if (base.isNotEmpty() && m.isEmpty()) {
            me = "请填写模型名称。"
        } else if (base.isEmpty() && m.isNotEmpty()) {
            if (b == null) b = "填写模型时也需要填写接口地址。"
        }
        if (key.length > 300) k = "API Key 最多 300 个字符。"
        baseError = b
        modelError = me
        keyError = k
        return b == null && me == null && k == null
    }

    fun validateForTest(): Boolean {
        val base = baseUrl.trim()
        val m = model.trim()
        val key = apiKey.trim()
        var b: String? = null
        var me: String? = null
        var k: String? = null
        if (base.isEmpty()) {
            b = "请先填写接口地址。"
        } else if (!Regex("^https?://", RegexOption.IGNORE_CASE).containsMatchIn(base)) {
            b = "接口地址需要以 http:// 或 https:// 开头。"
        } else if (base.length > 300) {
            b = "接口地址最多 300 个字符。"
        }
        if (m.isEmpty()) {
            me = "请填写模型名称。"
        } else if (m.length > 80) {
            me = "模型名称最多 80 个字符。"
        }
        if (key.length > 300) k = "API Key 最多 300 个字符。"
        baseError = b
        modelError = me
        keyError = k
        return b == null && me == null && k == null
    }

    SectionHeader(
        index = "04",
        title = "AI 助手",
        trailing = { Icon(Icons.Rounded.AutoAwesome, contentDescription = null, tint = c.muted2, modifier = Modifier.size(16.dp)) },
    )
    SectionCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconTile(icon = Icons.Rounded.AutoAwesome, tint = c.accent, size = 38.dp)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text = if (savedAi.configured) "AI 助手已配置" else "尚未配置 AI 助手",
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = c.ink,
                )
                Spacer(Modifier.height(2.dp))
                Text(
                    text = if (savedAi.configured) "${savedAi.model} · ${savedAi.baseUrl}" else "填写接口地址与模型后，即可在助手页对话与解读笔记。",
                    fontSize = 11.5.sp,
                    color = c.muted,
                    maxLines = 2,
                )
            }
            Spacer(Modifier.width(8.dp))
            Pill(
                text = if (savedAi.configured) "已配置" else "未配置",
                color = if (savedAi.configured) c.primary else c.muted,
                background = if (savedAi.configured) c.primarySoft else c.bgSoft,
            )
        }

        SettingsDivider()

        FieldLabel("接口地址")
        Spacer(Modifier.height(6.dp))
        ShijiInput(
            value = baseUrl,
            onValueChange = {
                baseUrl = it
                baseError = null
                testResult = null
            },
            placeholder = AI_DEFAULT_BASE_URL,
            keyboardType = KeyboardType.Uri,
            singleLine = true,
            isError = baseError != null,
        )
        FormError(baseError)

        Spacer(Modifier.height(10.dp))
        FieldLabel("模型")
        Spacer(Modifier.height(6.dp))
        ShijiInput(
            value = model,
            onValueChange = {
                model = it
                modelError = null
                testResult = null
            },
            placeholder = AI_DEFAULT_MODEL,
            singleLine = true,
            isError = modelError != null,
        )
        FormError(modelError)

        Spacer(Modifier.height(10.dp))
        FieldLabel("API Key")
        Spacer(Modifier.height(6.dp))
        ShijiInput(
            value = apiKey,
            onValueChange = {
                apiKey = it
                keyError = null
                testResult = null
            },
            placeholder = "sk-…（可选，只保存在本机）",
            keyboardType = KeyboardType.Password,
            singleLine = true,
            visualTransformation = if (showKey) VisualTransformation.None else PasswordTransformation(),
            isError = keyError != null,
            trailing = {
                IconButton(onClick = { showKey = !showKey }) {
                    Icon(
                        imageVector = if (showKey) Icons.Rounded.VisibilityOff else Icons.Rounded.Visibility,
                        contentDescription = if (showKey) "隐藏 API Key" else "显示 API Key",
                        tint = c.muted,
                        modifier = Modifier.size(19.dp),
                    )
                }
            },
        )
        FormError(keyError)

        Spacer(Modifier.height(6.dp))
        HintText("支持 OpenAI 兼容的 /chat/completions 接口；接口地址与模型留空表示不使用 AI。API Key 只保存在本机，不参与同步。")

        if (testResult != null) {
            Spacer(Modifier.height(10.dp))
            StatusNote(testResult ?: "", ok = testOk)
        }

        Spacer(Modifier.height(12.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            GhostButton(
                text = if (testing) "正在测试…" else "测试连接",
                icon = Icons.Rounded.Sync,
                enabled = !testing,
                onClick = {
                    if (testing) return@GhostButton
                    testResult = null
                    if (!validateForTest()) return@GhostButton
                    testing = true
                    val base = baseUrl.trim()
                    val m = model.trim()
                    val key = apiKey.trim()
                    scope.launch {
                        try {
                            val reply = withTimeout(25_000L) {
                                AiClient.complete(base, key, m, listOf(AiMessage("user", "ping")))
                            }
                            testOk = true
                            val preview = reply.replace(Regex("\\s+"), " ").trim().take(40).ifBlank { "（空回复）" }
                            testResult = "连接成功：$preview"
                            toast(context, "AI 接口连接成功")
                        } catch (_: TimeoutCancellationException) {
                            testOk = false
                            testResult = "连接超时（25 秒），请检查接口地址和网络后再试。"
                        } catch (e: ApiException) {
                            testOk = false
                            testResult = "连接失败：${e.message?.takeIf { it.isNotBlank() } ?: "请检查接口地址与网络。"}"
                        } catch (_: Exception) {
                            testOk = false
                            testResult = "连接失败：请检查接口地址与网络。"
                        } finally {
                            testing = false
                        }
                    }
                },
                modifier = Modifier.weight(1f),
            )
            PrimaryButton(
                text = if (savedAi.configured) "保存 AI 配置" else "保存并启用",
                icon = Icons.Rounded.CheckCircle,
                enabled = !testing,
                onClick = {
                    testResult = null
                    if (!validateForSave()) return@PrimaryButton
                    val next = AiSettings(
                        baseUrl = baseUrl.trim().trimEnd('/'),
                        model = model.trim(),
                        apiKey = apiKey.trim(),
                    )
                    store.update { it.copy(settings = it.settings.copy(ai = next)) }
                    toast(context, if (next.configured) "AI 配置已保存" else "已清除 AI 配置")
                },
                modifier = Modifier.weight(1f),
            )
        }
    }
}

/* ---------- 账号与同步 ---------- */

@Composable
private fun SyncSection(state: AppState, store: AppStore, session: SyncSession) {
    val c = shijiColors()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var serverUrl by rememberSaveable { mutableStateOf(session.serverUrl) }
    var username by rememberSaveable { mutableStateOf(session.username) }
    var password by rememberSaveable { mutableStateOf("") }
    var showPassword by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    var confirmLogout by remember { mutableStateOf(false) }

    fun submit(register: Boolean) {
        if (busy) return
        error = null
        message = null
        busy = true
        val server = serverUrl
        val name = username
        val pass = password
        scope.launch {
            val result = store.authenticate(register, server, name, pass)
            busy = false
            if (result.ok) {
                password = ""
                message = result.message
                toast(context, result.message)
            } else {
                error = result.message
                toast(context, result.message)
            }
        }
    }

    fun syncNow() {
        if (busy) return
        error = null
        message = null
        busy = true
        scope.launch {
            val result = store.syncNow()
            busy = false
            if (result.ok) {
                message = result.message
                toast(context, result.message)
            } else {
                error = result.message
                toast(context, result.message)
            }
        }
    }

    SectionHeader(
        index = "05",
        title = "账号与同步",
        trailing = { Icon(Icons.Rounded.Sync, contentDescription = null, tint = c.muted2, modifier = Modifier.size(16.dp)) },
    )

    if (session.loggedIn) {
        SectionCard {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconTile(icon = Icons.Rounded.CloudDone, tint = c.primary, size = 38.dp)
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text("已连接云端", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = c.ink)
                    Spacer(Modifier.height(2.dp))
                    Text("项目、日程、账目、笔记与设置按修订号合并同步，删除也会同步。", fontSize = 11.5.sp, lineHeight = 17.sp, color = c.muted)
                }
                Spacer(Modifier.width(8.dp))
                Pill(text = "已登录", color = c.primary, background = c.primarySoft)
            }

            SettingsDivider()

            KeyValueRow(label = "当前账号", value = session.username)
            KeyValueRow(label = "同步服务器", value = session.serverUrl)
            KeyValueRow(
                label = "最近同步",
                value = if (session.lastSyncAt > 0L) dateTimeOf(session.lastSyncAt) else "尚未同步",
                valueColor = if (session.lastSyncAt > 0L) c.ink else c.muted,
            )
            KeyValueRow(label = "云端版本", value = "v${session.version}")

            if (error != null) {
                Spacer(Modifier.height(4.dp))
                FormError(error)
            }
            if (message != null && error == null) {
                Spacer(Modifier.height(4.dp))
                StatusNote(message ?: "")
            }

            Spacer(Modifier.height(10.dp))
            PrimaryButton(
                text = if (busy) "正在同步…" else "立即同步",
                icon = Icons.Rounded.Sync,
                enabled = !busy,
                onClick = { syncNow() },
            )
            Spacer(Modifier.height(8.dp))
            GhostButton(
                text = "退出登录",
                icon = Icons.Rounded.Logout,
                enabled = !busy,
                onClick = { confirmLogout = true },
                modifier = Modifier.fillMaxWidth(),
            )
        }
    } else {
        SectionCard {
            FieldLabel("服务器地址")
            Spacer(Modifier.height(6.dp))
            ShijiInput(
                value = serverUrl,
                onValueChange = {
                    serverUrl = it
                    error = null
                    message = null
                },
                placeholder = "https://shiji.example.com",
                keyboardType = KeyboardType.Uri,
                singleLine = true,
                isError = error != null && error!!.contains("服务器地址"),
            )
            Spacer(Modifier.height(10.dp))
            FieldLabel("用户名")
            Spacer(Modifier.height(6.dp))
            ShijiInput(
                value = username,
                onValueChange = {
                    username = it
                    error = null
                    message = null
                },
                placeholder = "2–24 位，可用中文、字母、数字、_ 或 -",
                singleLine = true,
            )
            Spacer(Modifier.height(10.dp))
            FieldLabel("密码")
            Spacer(Modifier.height(6.dp))
            ShijiInput(
                value = password,
                onValueChange = {
                    password = it
                    error = null
                    message = null
                },
                placeholder = "至少 8 位",
                keyboardType = KeyboardType.Password,
                singleLine = true,
                visualTransformation = if (showPassword) VisualTransformation.None else PasswordTransformation(),
                trailing = {
                    IconButton(onClick = { showPassword = !showPassword }) {
                        Icon(
                            imageVector = if (showPassword) Icons.Rounded.VisibilityOff else Icons.Rounded.Visibility,
                            contentDescription = if (showPassword) "隐藏密码" else "显示密码",
                            tint = c.muted,
                            modifier = Modifier.size(19.dp),
                        )
                    }
                },
            )

            if (error != null) {
                Spacer(Modifier.height(4.dp))
                FormError(error)
            }
            if (message != null && error == null) {
                Spacer(Modifier.height(4.dp))
                StatusNote(message ?: "")
            }

            Spacer(Modifier.height(12.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                GhostButton(
                    text = "注册",
                    enabled = !busy,
                    onClick = { submit(true) },
                    modifier = Modifier.weight(1f),
                )
                PrimaryButton(
                    text = if (busy) "正在连接…" else "登录",
                    enabled = !busy,
                    onClick = { submit(false) },
                    modifier = Modifier.weight(1f),
                )
            }
            Spacer(Modifier.height(8.dp))
            HintText("登录或注册后会自动进行首次同步；之后可随时点「立即同步」合并本机与云端。还没有账号时先注册，再到其他设备登录同一账号。")
        }
    }

    Spacer(Modifier.height(10.dp))
    Row(verticalAlignment = Alignment.Top) {
        Icon(Icons.Rounded.Lock, contentDescription = null, tint = c.muted2, modifier = Modifier.size(13.dp).padding(top = 1.dp))
        Spacer(Modifier.width(6.dp))
        Text(
            text = "API Key 与天气位置只留在本机，不参与同步；退出登录不会删除本机数据。",
            fontSize = 11.5.sp,
            lineHeight = 17.sp,
            color = c.muted,
        )
    }

    if (confirmLogout) {
        ConfirmDialog(
            title = "退出登录？",
            text = "退出后本机数据仍会保留，但不会继续与云端同步；之后重新登录即可再次同步。",
            confirmText = "退出登录",
            onConfirm = {
                confirmLogout = false
                if (!busy) {
                    error = null
                    message = null
                    busy = true
                    scope.launch {
                        val result = store.logout()
                        busy = false
                        password = ""
                        toast(context, result.message)
                    }
                }
            },
            onDismiss = { confirmLogout = false },
            destructive = false,
        )
    }
}

/* ---------- 数据与备份 ---------- */

@Composable
private fun DataSection(state: AppState, store: AppStore) {
    val c = shijiColors()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var message by remember { mutableStateOf<String?>(null) }
    var pendingImport by remember { mutableStateOf<String?>(null) }
    var confirmRestore by remember { mutableStateOf(false) }
    var confirmClear by remember { mutableStateOf(false) }

    fun reportError(text: String) {
        error = text
        message = null
        toast(context, text)
    }

    fun reportDone(text: String) {
        error = null
        message = text
        toast(context, text)
    }

    val createDocument = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri == null) {
            busy = false
            return@rememberLauncherForActivityResult
        }
        val exportName = store.suggestedExportName()
        scope.launch {
            val ok = withContext(Dispatchers.IO) {
                try {
                    val text = store.buildExportJson()
                    val output = context.contentResolver.openOutputStream(uri)
                    if (output == null) {
                        false
                    } else {
                        output.use { it.write(text.toByteArray(Charsets.UTF_8)) }
                        true
                    }
                } catch (_: Exception) {
                    false
                }
            }
            busy = false
            if (ok) reportDone("备份已导出：$exportName。") else reportError("导出失败，请重试。")
        }
    }

    val openDocument = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        busy = true
        error = null
        message = null
        scope.launch {
            val (text, readError) = withContext(Dispatchers.IO) { readBackupFile(context, uri) }
            busy = false
            if (text == null) {
                reportError(readError ?: "无法读取所选文件，请重试。")
            } else {
                pendingImport = text
            }
        }
    }

    SectionHeader(
        index = "06",
        title = "数据与备份",
        trailing = { Icon(Icons.Rounded.Storage, contentDescription = null, tint = c.muted2, modifier = Modifier.size(16.dp)) },
    )
    SectionCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconTile(icon = Icons.Rounded.Storage, tint = c.gold, size = 38.dp)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text("本机数据", fontSize = 11.5.sp, color = c.muted)
                Spacer(Modifier.height(2.dp))
                Text(
                    text = "${state.projects.size} 个项目 · ${state.events.size} 条日程 · ${state.transactions.size} 笔账目 · ${state.notes.size} 篇笔记",
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    color = c.ink,
                    lineHeight = 19.sp,
                )
            }
        }

        Spacer(Modifier.height(4.dp))
        SettingsDivider()

        SettingActionRow(
            icon = Icons.Rounded.FileDownload,
            tint = c.primary,
            title = "导出 JSON 备份",
            subtitle = "生成备份文件并选择保存位置；备份不含 API Key 与旧附件内容。",
            enabled = !busy,
            onClick = {
                if (!busy) {
                    busy = true
                    error = null
                    message = null
                    createDocument.launch(store.suggestedExportName())
                }
            },
        )
        SettingsDivider()
        SettingActionRow(
            icon = Icons.Rounded.FileUpload,
            tint = c.blue,
            title = "导入备份",
            subtitle = "选择 JSON 备份，确认后整库替换；文件必须是有效的时迹备份。",
            enabled = !busy,
            onClick = {
                if (!busy) {
                    error = null
                    message = null
                    openDocument.launch(arrayOf("application/json", "application/octet-stream", "text/plain"))
                }
            },
        )
        SettingsDivider()
        SettingActionRow(
            icon = Icons.Rounded.RestartAlt,
            tint = c.gold,
            title = "恢复示例数据",
            subtitle = "用示例项目、日程、账目和笔记替换当前内容，适合重新体验。",
            enabled = !busy,
            onClick = {
                if (!busy) {
                    error = null
                    message = null
                    confirmRestore = true
                }
            },
        )
        SettingsDivider()
        SettingActionRow(
            icon = Icons.Rounded.DeleteOutline,
            tint = c.red,
            title = "清空全部数据",
            subtitle = "删除全部项目、日程、账目、笔记与 AI 对话，操作前会再次确认。",
            enabled = !busy,
            onClick = {
                if (!busy) {
                    error = null
                    message = null
                    confirmClear = true
                }
            },
        )

        if (busy) {
            Spacer(Modifier.height(8.dp))
            Text("正在处理，请稍候…", fontSize = 12.sp, color = c.muted)
        }
        if (error != null) {
            Spacer(Modifier.height(8.dp))
            FormError(error)
        }
        if (message != null && error == null) {
            Spacer(Modifier.height(8.dp))
            StatusNote(message ?: "")
        }
        Spacer(Modifier.height(6.dp))
        HintText("备份包含项目、日程、账目、笔记与设置，时间线以导出时的数据为准；导入会整库替换并生成同步墓碑。")
    }

    if (pendingImport != null) {
        val text = pendingImport ?: ""
        ConfirmDialog(
            title = "导入备份？",
            text = "导入后，当前的项目、日程、账目、笔记与设置会被备份内容整库替换，且无法撤销。若备份未包含 API Key，则会保留本机现有的 Key。",
            confirmText = "导入并替换",
            onConfirm = {
                pendingImport = null
                busy = true
                error = null
                message = null
                scope.launch {
                    val err = withContext(Dispatchers.IO) { store.importBackupText(text) }
                    busy = false
                    if (err == null) reportDone("备份已导入，数据已恢复。") else reportError(err)
                }
            },
            onDismiss = { pendingImport = null },
            destructive = true,
        )
    }

    if (confirmRestore) {
        ConfirmDialog(
            title = "恢复示例数据？",
            text = "示例数据中的 4 个项目、5 条日程、6 笔账目与 2 篇笔记会替换当前全部项目、日程、账目与笔记。月度预算、默认提醒、天气与 AI 配置也会恢复默认（主题保留），AI 对话会清空；操作无法撤销，建议先导出备份。",
            confirmText = "恢复示例",
            onConfirm = {
                confirmRestore = false
                store.restoreSeed()
                reportDone("已恢复示例数据。")
            },
            onDismiss = { confirmRestore = false },
            destructive = true,
        )
    }

    if (confirmClear) {
        ConfirmDialog(
            title = "清空全部数据？",
            text = "全部项目、日程、账目、笔记和 AI 对话将被清空，月度预算归零，天气、AI 与提醒设置恢复默认（主题与同步账号保留）。操作无法撤销，建议先导出备份。",
            confirmText = "清空全部",
            onConfirm = {
                confirmClear = false
                store.clearAll()
                reportDone("所有数据已清空。")
            },
            onDismiss = { confirmClear = false },
            destructive = true,
        )
    }
}

/* ---------- 小部件与工具 ---------- */

@Composable
private fun SettingsDivider() {
    val c = shijiColors()
    Box(
        Modifier
            .fillMaxWidth()
            .padding(vertical = 12.dp)
            .height(1.dp)
            .background(c.line),
    )
}

@Composable
private fun StatusNote(text: String, ok: Boolean = true) {
    val c = shijiColors()
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(11.dp))
            .background(if (ok) c.primarySoft else c.red.copy(alpha = 0.08f))
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Icon(
            imageVector = if (ok) Icons.Rounded.CheckCircle else Icons.Rounded.ErrorOutline,
            contentDescription = null,
            tint = if (ok) c.primary else c.red,
            modifier = Modifier.size(15.dp).padding(top = 1.dp),
        )
        Spacer(Modifier.width(6.dp))
        Text(
            text = text,
            fontSize = 12.sp,
            lineHeight = 17.sp,
            color = if (ok) c.primary else c.red,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
private fun SettingActionRow(
    icon: ImageVector,
    tint: Color,
    title: String,
    subtitle: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    danger: Boolean = false,
) {
    val c = shijiColors()
    Surface(
        onClick = onClick,
        enabled = enabled,
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(12.dp),
        color = Color.Transparent,
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp, horizontal = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconTile(icon = icon, tint = if (enabled) tint else c.muted2, size = 38.dp)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text = title,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = if (!enabled) c.muted2 else if (danger) c.red else c.ink,
                )
                Spacer(Modifier.height(2.dp))
                Text(
                    text = subtitle,
                    fontSize = 11.5.sp,
                    lineHeight = 17.sp,
                    color = c.muted,
                )
            }
            Spacer(Modifier.width(6.dp))
            Icon(
                imageVector = Icons.Rounded.ChevronRight,
                contentDescription = null,
                tint = c.muted2,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}

/** 读取用户选择的备份文件；限制 32 MB 防止误选大文件导致内存问题。 */
private fun readBackupFile(context: Context, uri: Uri): Pair<String?, String?> {
    return try {
        val input = context.contentResolver.openInputStream(uri)
            ?: return null to "无法打开所选文件，请重试。"
        input.use { stream ->
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(16 * 1024)
            var total = 0L
            while (true) {
                val read = stream.read(buffer)
                if (read < 0) break
                total += read
                if (total > 32L * 1024 * 1024) {
                    return null to "文件超过 32 MB，无法导入。"
                }
                out.write(buffer, 0, read)
            }
            val text = String(out.toByteArray(), Charsets.UTF_8)
            if (text.isBlank()) return null to "文件内容为空，无法导入。"
            text to null
        }
    } catch (_: Exception) {
        null to "无法读取所选文件，请重试。"
    }
}

/** 打开本应用的通知设置；失败时退回应用详情页。 */
private fun openNotificationSettings(context: Context) {
    try {
        val intent = Intent(AndroidSettings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(AndroidSettings.EXTRA_APP_PACKAGE, context.packageName)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    } catch (_: Exception) {
        try {
            val fallback = Intent(
                AndroidSettings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:${context.packageName}"),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(fallback)
        } catch (_: Exception) {
            toast(context, "无法打开系统设置，请手动前往系统设置开启通知权限。")
        }
    }
}
