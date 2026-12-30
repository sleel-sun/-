package com.shiji.app.ui

import android.app.TimePickerDialog
import android.content.Context
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AcUnit
import androidx.compose.material.icons.rounded.AccountBalanceWallet
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.DirectionsBus
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Home
import androidx.compose.material.icons.rounded.LocalHospital
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Movie
import androidx.compose.material.icons.rounded.Payments
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.School
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.ShoppingBag
import androidx.compose.material.icons.rounded.SpaceDashboard
import androidx.compose.material.icons.rounded.TaskAlt
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ArrowBack
import androidx.compose.material.icons.rounded.BlurOn
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.CalendarToday
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Cloud
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.ErrorOutline
import androidx.compose.material.icons.rounded.FlashOn
import androidx.compose.material.icons.rounded.Grain
import androidx.compose.material.icons.rounded.NightsStay
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material.icons.rounded.WaterDrop
import androidx.compose.material.icons.rounded.WbCloudy
import androidx.compose.material.icons.rounded.WbSunny
import androidx.compose.material.icons.rounded.Weekend
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FloatingActionButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.BrandGreen
import com.shiji.app.BrandPaper
import com.shiji.app.BrandRed
import com.shiji.app.ShijiType
import com.shiji.app.parseDate
import com.shiji.app.shijiColors
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.max

/* ---------- 颜色与文本小工具 ---------- */

fun String.toColorOr(fallback: Color): Color = try {
    Color(android.graphics.Color.parseColor(this))
} catch (_: Exception) {
    fallback
}

@Composable
fun projectColor(hex: String): Color {
    val c = shijiColors()
    return hex.toColorOr(c.primary)
}

@Composable
fun categoryColor(name: String): Color {
    val c = shijiColors()
    return when (name) {
        "餐饮" -> c.accent
        "交通" -> c.blue
        "居住" -> c.gold
        "购物" -> c.violet
        "娱乐" -> c.accent
        "医疗" -> c.red
        "学习" -> c.primary
        "工资" -> c.green
        "奖金" -> c.gold
        "理财" -> c.blue
        "兼职" -> c.violet
        "其他收入" -> c.primary
        "其他" -> c.muted
        else -> c.inkSoft
    }
}

fun categoryIcon(name: String): ImageVector = when (name) {
    "餐饮" -> Icons.Rounded.Restaurant
    "交通" -> Icons.Rounded.DirectionsBus
    "居住" -> Icons.Rounded.Home
    "购物" -> Icons.Rounded.ShoppingBag
    "娱乐" -> Icons.Rounded.Movie
    "医疗" -> Icons.Rounded.LocalHospital
    "学习" -> Icons.Rounded.School
    "工资" -> Icons.Rounded.Payments
    "奖金" -> Icons.Rounded.Payments
    "理财" -> Icons.Rounded.Payments
    "兼职" -> Icons.Rounded.Payments
    "其他收入" -> Icons.Rounded.Payments
    "其他" -> Icons.Rounded.MoreHoriz
    else -> Icons.Rounded.MoreHoriz
}

fun weatherVector(key: String): ImageVector = when (key) {
    "sun" -> Icons.Rounded.WbSunny
    "moon" -> Icons.Rounded.NightsStay
    "cloud-sun", "cloud-moon" -> Icons.Rounded.WbCloudy
    "fog" -> Icons.Rounded.BlurOn
    "cloud-rain", "rain" -> Icons.Rounded.Grain
    "snow", "cloud-snow" -> Icons.Rounded.AcUnit
    "cloud-lightning" -> Icons.Rounded.FlashOn
    else -> Icons.Rounded.Cloud
}

fun tempText(value: Double?): String = if (value == null) "—" else "${Math.round(value)}°"

fun clockOf(millis: Long): String =
    LocalDateTime.ofInstant(Instant.ofEpochMilli(millis), ZoneId.systemDefault())
        .format(DateTimeFormatter.ofPattern("HH:mm", Locale.CHINA))

fun dateTimeOf(millis: Long): String =
    LocalDateTime.ofInstant(Instant.ofEpochMilli(millis), ZoneId.systemDefault())
        .format(DateTimeFormatter.ofPattern("M月d日 HH:mm", Locale.CHINA))

fun dateOfMillis(millis: Long): String =
    LocalDateTime.ofInstant(Instant.ofEpochMilli(millis), ZoneId.systemDefault())
        .format(DateTimeFormatter.ofPattern("yyyy-MM-dd", Locale.CHINA))

fun wordCountText(text: String): Int = text.replace(Regex("\\s+"), "").length

/* ---------- 宣纸底、页头、卡片 ---------- */

/** 纸白底：两团极柔光 + 细纤维点。 */
@Composable
fun PaperBackdrop(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val c = shijiColors()
    Box(
        modifier
            .fillMaxSize()
            .background(c.bg)
            .drawBehind {
                drawRect(
                    brush = Brush.radialGradient(
                        colors = listOf(c.primary.copy(alpha = 0.075f), Color.Transparent),
                        center = Offset(size.width * 0.96f, -size.height * 0.02f),
                        radius = max(size.width, size.height) * 0.72f,
                    ),
                )
                drawRect(
                    brush = Brush.radialGradient(
                        colors = listOf(c.accent.copy(alpha = 0.045f), Color.Transparent),
                        center = Offset(-size.width * 0.08f, size.height * 0.92f),
                        radius = size.width * 0.86f,
                    ),
                )
                // 细纤维点：固定线性同余序列，避免每次重组抖动
                var seed = 20250214L
                val step = 34.dp.toPx()
                val dot = 1.15.dp.toPx()
                val count = ((size.width / step).toInt() + 1) * ((size.height / step).toInt() + 1)
                var i = 0
                while (i < count && i < 900) {
                    seed = (seed * 6364136223846793005L + 1442695040888963407L)
                    val x = (((seed ushr 16) and 0xFFFF).toFloat() / 65535f) * size.width
                    seed = (seed * 6364136223846793005L + 1442695040888963407L)
                    val y = (((seed ushr 16) and 0xFFFF).toFloat() / 65535f) * size.height
                    drawCircle(
                        color = c.ink.copy(alpha = 0.04f),
                        radius = dot,
                        center = Offset(x, y),
                    )
                    i++
                }
            },
    ) { content() }
}

@Composable
fun SealMark(size: Dp = 34.dp) {
    Box(
        modifier = Modifier
            .size(size)
            .clip(RoundedCornerShape(size * 0.27f))
            .background(BrandGreen)
            .border(1.dp, BrandPaper.copy(alpha = 0.22f), RoundedCornerShape(size * 0.27f)),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = "时",
            fontFamily = ShijiType.serif,
            fontWeight = FontWeight.Bold,
            fontSize = (size.value * 0.48f).sp,
            color = BrandPaper,
        )
        // 品牌落点：右下角那点陶红，浅色/深色主题下都不反色。
        Box(
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .padding(size * 0.08f)
                .size(size * 0.14f)
                .clip(CircleShape)
                .background(BrandRed),
        )
    }
}

@Composable
fun ScreenHeader(
    kicker: String,
    title: String,
    subtitle: String? = null,
    modifier: Modifier = Modifier,
    trailing: (@Composable RowScope.() -> Unit)? = null,
) {
    val c = shijiColors()
    Column(modifier.fillMaxWidth().padding(top = 6.dp, bottom = 18.dp)) {
        Text(
            text = kicker,
            style = MaterialTheme.typography.labelMedium,
            color = c.accent,
        )
        Spacer(Modifier.height(4.dp))
        Row(verticalAlignment = Alignment.Bottom) {
            Text(
                text = title,
                style = MaterialTheme.typography.headlineLarge,
                color = c.ink,
                modifier = Modifier.weight(1f),
            )
            if (trailing != null) {
                Row(verticalAlignment = Alignment.CenterVertically, content = trailing)
            }
        }
        if (!subtitle.isNullOrBlank()) {
            Spacer(Modifier.height(7.dp))
            Text(text = subtitle, style = MaterialTheme.typography.bodyMedium, color = c.muted, lineHeight = 21.sp)
        }
    }
}

@Composable
fun SectionHeader(
    index: String,
    title: String,
    modifier: Modifier = Modifier,
    trailing: (@Composable () -> Unit)? = null,
) {
    val c = shijiColors()
    Row(modifier.fillMaxWidth().padding(top = 24.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(
            text = index,
            fontFamily = ShijiType.sans,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = 1.2.sp,
            color = c.accent,
            modifier = Modifier.padding(top = 3.dp, end = 8.dp),
        )
        Text(
            text = title,
            style = MaterialTheme.typography.titleLarge,
            color = c.ink,
            modifier = Modifier.weight(1f),
        )
        if (trailing != null) trailing()
    }
}

@Composable
fun SectionCard(
    modifier: Modifier = Modifier,
    padding: PaddingValues = PaddingValues(16.dp),
    color: Color? = null,
    content: @Composable () -> Unit,
) {
    val c = shijiColors()
    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(18.dp),
        color = color ?: c.surface,
        border = BorderStroke(1.dp, c.line),
        shadowElevation = 0.dp,
    ) {
        Column(Modifier.padding(padding)) { content() }
    }
}

@Composable
fun Pill(
    text: String,
    modifier: Modifier = Modifier,
    color: Color? = null,
    background: Color? = null,
    icon: ImageVector? = null,
) {
    val c = shijiColors()
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(100.dp))
            .background(background ?: c.bgSoft)
            .padding(horizontal = 9.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = color ?: c.inkSoft, modifier = Modifier.size(12.dp))
            Spacer(Modifier.width(4.dp))
        }
        Text(
            text = text,
            fontSize = 11.sp,
            lineHeight = 14.sp,
            fontWeight = FontWeight.Medium,
            color = color ?: c.inkSoft,
            maxLines = 1,
        )
    }
}

@Composable
fun CircleIconButton(
    icon: ImageVector,
    contentDescription: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    tint: Color? = null,
    background: Color? = null,
    size: Dp = 40.dp,
) {
    val c = shijiColors()
    Surface(
        onClick = onClick,
        modifier = modifier.size(size),
        shape = CircleShape,
        color = background ?: c.surface.copy(alpha = 0.9f),
        border = BorderStroke(1.dp, c.line),
        shadowElevation = 0.dp,
    ) {
        Box(contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = contentDescription, tint = tint ?: c.inkSoft, modifier = Modifier.size(19.dp))
        }
    }
}

@Composable
fun IconTile(
    icon: ImageVector,
    tint: Color,
    modifier: Modifier = Modifier,
    size: Dp = 40.dp,
) {
    Box(
        modifier = modifier.size(size).clip(RoundedCornerShape(size * 0.31f)).background(tint.copy(alpha = 0.12f)),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(size * 0.5f))
    }
}

@Composable
fun EmptyState(
    icon: ImageVector,
    title: String,
    text: String,
    modifier: Modifier = Modifier,
) {
    val c = shijiColors()
    Column(
        modifier = modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 28.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(
            modifier = Modifier.size(54.dp).clip(CircleShape).background(c.bgSoft),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = null, tint = c.muted, modifier = Modifier.size(24.dp))
        }
        Spacer(Modifier.height(12.dp))
        Text(title, style = MaterialTheme.typography.titleMedium, color = c.ink, textAlign = TextAlign.Center)
        Spacer(Modifier.height(4.dp))
        Text(text, style = MaterialTheme.typography.bodySmall, color = c.muted, textAlign = TextAlign.Center, lineHeight = 19.sp)
    }
}

/* ---------- 按钮、分段选择、标签 ---------- */

@Composable
fun PrimaryButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    icon: ImageVector? = null,
) {
    val c = shijiColors()
    Button(
        onClick = onClick,
        enabled = enabled,
        modifier = modifier.fillMaxWidth().height(50.dp),
        shape = RoundedCornerShape(14.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = c.primary,
            contentColor = c.primaryInk,
            disabledContainerColor = c.bgSoft,
            disabledContentColor = c.muted2,
        ),
        elevation = ButtonDefaults.buttonElevation(0.dp, 0.dp, 0.dp, 0.dp, 0.dp),
        contentPadding = PaddingValues(horizontal = 18.dp, vertical = 0.dp),
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(7.dp))
        }
        Text(text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.2.sp)
    }
}

@Composable
fun GhostButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    icon: ImageVector? = null,
    danger: Boolean = false,
) {
    val c = shijiColors()
    val tint = if (danger) c.red else c.inkSoft
    Surface(
        onClick = onClick,
        enabled = enabled,
        modifier = modifier.height(44.dp),
        shape = RoundedCornerShape(12.dp),
        color = if (danger) c.red.copy(alpha = 0.07f) else c.bgSoft,
        border = BorderStroke(1.dp, if (danger) c.red.copy(alpha = 0.18f) else c.line),
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.Center,
        ) {
            if (icon != null) {
                Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(16.dp))
                Spacer(Modifier.width(6.dp))
            }
            Text(text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = tint)
        }
    }
}

@Composable
fun TextAction(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    color: Color? = null,
) {
    val c = shijiColors()
    Text(
        text = text,
        fontSize = 12.5.sp,
        fontWeight = FontWeight.SemiBold,
        color = color ?: c.primary,
        modifier = modifier.clip(RoundedCornerShape(8.dp)).clickable(onClick = onClick).padding(horizontal = 6.dp, vertical = 4.dp),
    )
}

@Composable
fun SegmentedControl(
    options: List<Pair<String, String>>,
    selected: String,
    onSelect: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = shijiColors()
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(c.bgSoft)
            .border(1.dp, c.line, RoundedCornerShape(14.dp))
            .padding(3.dp),
    ) {
        options.forEach { (value, label) ->
            val active = value == selected
            Box(
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(11.dp))
                    .background(if (active) c.primary else Color.Transparent)
                    .clickable { onSelect(value) }
                    .padding(vertical = 9.dp, horizontal = 6.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = label,
                    fontSize = 13.sp,
                    fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                    color = if (active) c.primaryInk else c.muted,
                    maxLines = 1,
                )
            }
        }
    }
}

@Composable
fun TagPill(text: String, modifier: Modifier = Modifier) {
    val c = shijiColors()
    Text(
        text = text,
        fontSize = 11.5.sp,
        lineHeight = 15.sp,
        color = c.primary,
        modifier = modifier
            .clip(RoundedCornerShape(8.dp))
            .background(c.primarySoft)
            .padding(horizontal = 8.dp, vertical = 3.dp),
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun TagFlow(tags: List<String>, modifier: Modifier = Modifier, max: Int = 12) {
    FlowRow(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        tags.take(max).forEach { TagPill(it) }
    }
}

/* ---------- 表单控件 ---------- */

@Composable
fun FieldLabel(text: String, modifier: Modifier = Modifier, required: Boolean = false) {
    val c = shijiColors()
    Row(modifier.padding(bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = c.inkSoft, letterSpacing = 0.2.sp)
        if (required) {
            Text(" *", fontSize = 12.sp, fontWeight = FontWeight.Bold, color = c.accent)
        }
    }
}

@Composable
fun ShijiInput(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    isError: Boolean = false,
    singleLine: Boolean = true,
    maxLines: Int = if (singleLine) 1 else 6,
    minLines: Int = 1,
    keyboardType: KeyboardType = KeyboardType.Text,
    visualTransformation: VisualTransformation = VisualTransformation.None,
    prefix: String? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val c = shijiColors()
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier.fillMaxWidth(),
        enabled = enabled,
        placeholder = { Text(placeholder, color = c.muted2, fontSize = 14.sp) },
        textStyle = MaterialTheme.typography.bodyMedium.copy(color = c.ink, lineHeight = 22.sp),
        singleLine = singleLine,
        maxLines = maxLines,
        minLines = minLines,
        isError = isError,
        keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
        visualTransformation = visualTransformation,
        prefix = if (prefix != null) ({ Text(prefix, color = c.muted, fontSize = 14.sp) }) else null,
        trailingIcon = trailing,
        shape = RoundedCornerShape(12.dp),
        colors = OutlinedTextFieldDefaults.colors(
            focusedTextColor = c.ink,
            unfocusedTextColor = c.ink,
            disabledTextColor = c.muted,
            focusedContainerColor = c.surface,
            unfocusedContainerColor = c.surface,
            disabledContainerColor = c.bgSoft,
            cursorColor = c.primary,
            focusedBorderColor = c.primary,
            unfocusedBorderColor = c.line,
            disabledBorderColor = c.line,
            errorBorderColor = c.red,
            focusedPlaceholderColor = c.muted2,
            unfocusedPlaceholderColor = c.muted2,
            errorPlaceholderColor = c.muted2,
            focusedPrefixColor = c.muted,
            unfocusedPrefixColor = c.muted,
            errorPrefixColor = c.muted,
        ),
    )
}

@Composable
fun FormError(text: String?, modifier: Modifier = Modifier) {
    val c = shijiColors()
    if (!text.isNullOrBlank()) {
        Row(modifier.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Rounded.ErrorOutline, contentDescription = null, tint = c.red, modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(5.dp))
            Text(text, color = c.red, fontSize = 12.sp, lineHeight = 17.sp)
        }
    }
}

@Composable
fun PickerField(
    value: String,
    placeholder: String,
    icon: ImageVector,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    muted: Boolean = false,
) {
    val c = shijiColors()
    Surface(
        onClick = onClick,
        modifier = modifier,
        shape = RoundedCornerShape(12.dp),
        color = c.surface,
        border = BorderStroke(1.dp, c.line),
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 13.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(icon, contentDescription = null, tint = c.muted, modifier = Modifier.size(17.dp))
            Spacer(Modifier.width(8.dp))
            Text(
                text = value.ifBlank { placeholder },
                color = if (value.isBlank() || muted) c.muted2 else c.ink,
                fontSize = 14.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
        }
    }
}

@Composable
fun SheetHandle() {
    val c = shijiColors()
    Box(Modifier.fillMaxWidth().padding(top = 10.dp, bottom = 4.dp), contentAlignment = Alignment.Center) {
        Box(Modifier.width(38.dp).height(4.dp).clip(RoundedCornerShape(2.dp)).background(c.lineStrong))
    }
}

/** 底部编辑 sheet 的统一外壳。 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun EditorSheet(
    title: String,
    kicker: String,
    onClose: () -> Unit,
    onDelete: (() -> Unit)? = null,
    deleteLabel: String = "删除",
    content: @Composable () -> Unit,
) {
    val c = shijiColors()
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(
        onDismissRequest = onClose,
        sheetState = sheetState,
        containerColor = c.surface,
        contentColor = c.ink,
        scrimColor = c.scrim,
        dragHandle = { SheetHandle() },
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
        tonalElevation = 0.dp,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .navigationBarsPadding()
                .imePadding()
                .padding(bottom = 20.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(kicker, fontSize = 11.sp, letterSpacing = 1.sp, fontWeight = FontWeight.SemiBold, color = c.accent)
                    Spacer(Modifier.height(2.dp))
                    Text(title, style = MaterialTheme.typography.headlineSmall, color = c.ink)
                }
                IconButton(onClick = onClose) {
                    Icon(Icons.Rounded.Close, contentDescription = "关闭", tint = c.muted)
                }
            }
            Spacer(Modifier.height(14.dp))
            content()
            if (onDelete != null) {
                Spacer(Modifier.height(20.dp))
                GhostButton(
                    text = deleteLabel,
                    onClick = onDelete,
                    icon = Icons.Rounded.DeleteOutline,
                    danger = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
        }
    }
}

@Composable
fun ConfirmDialog(
    title: String,
    text: String,
    confirmText: String,
    onConfirm: () -> Unit,
    onDismiss: () -> Unit,
    destructive: Boolean = true,
) {
    val c = shijiColors()
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = c.surface,
        titleContentColor = c.ink,
        textContentColor = c.inkSoft,
        shape = RoundedCornerShape(22.dp),
        title = { Text(title, style = MaterialTheme.typography.titleLarge, color = c.ink) },
        text = { Text(text, style = MaterialTheme.typography.bodyMedium, color = c.inkSoft, lineHeight = 22.sp) },
        confirmButton = {
            TextButton(onClick = onConfirm) {
                Text(confirmText, color = if (destructive) c.red else c.primary, fontWeight = FontWeight.SemiBold)
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("取消", color = c.muted) }
        },
    )
}

/* ---------- 日期与时间选择 ---------- */

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ShijiDatePickerDialog(
    initial: String?,
    onPick: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val initialMillis = remember(initial) {
        try {
            parseDate(initial)?.atStartOfDay(ZoneOffset.UTC)?.toInstant()?.toEpochMilli()
        } catch (_: Exception) {
            null
        }
    }
    val state = rememberDatePickerState(initialSelectedDateMillis = initialMillis)
    DatePickerDialog(
        onDismissRequest = onDismiss,
        confirmButton = {
            TextButton(onClick = {
                val millis = state.selectedDateMillis
                if (millis != null) {
                    val date = Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC).toLocalDate().toString()
                    onPick(date)
                } else {
                    onDismiss()
                }
            }) { Text("确定", color = shijiColors().primary, fontWeight = FontWeight.SemiBold) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("取消", color = shijiColors().muted) }
        },
        colors = androidx.compose.material3.DatePickerDefaults.colors(
            containerColor = shijiColors().surface,
            titleContentColor = shijiColors().ink,
            headlineContentColor = shijiColors().ink,
            weekdayContentColor = shijiColors().muted,
            subheadContentColor = shijiColors().inkSoft,
            navigationContentColor = shijiColors().inkSoft,
            yearContentColor = shijiColors().ink,
            currentYearContentColor = shijiColors().primary,
            selectedYearContentColor = shijiColors().primaryInk,
            selectedYearContainerColor = shijiColors().primary,
            dayContentColor = shijiColors().ink,
            selectedDayContentColor = shijiColors().primaryInk,
            selectedDayContainerColor = shijiColors().primary,
            todayContentColor = shijiColors().primary,
            todayDateBorderColor = shijiColors().primary,
            dividerColor = shijiColors().line,
        ),
    ) {
        DatePicker(state = state, showModeToggle = false)
    }
}

fun showTimePicker(context: Context, initial: String, onPick: (String) -> Unit) {
    val parts = initial.split(":")
    val hour = parts.getOrNull(0)?.toIntOrNull() ?: 9
    val minute = parts.getOrNull(1)?.toIntOrNull() ?: 0
    TimePickerDialog(
        context,
        { _, h, m -> onPick(String.format(Locale.US, "%02d:%02d", h, m)) },
        hour.coerceIn(0, 23),
        minute.coerceIn(0, 59),
        true,
    ).show()
}

/* ---------- 根容器：宣纸底、顶栏、底栏、FAB ---------- */

data class NavTab(val key: String, val label: String, val icon: ImageVector)

val NAV_TABS = listOf(
    NavTab("overview", "总览", Icons.Rounded.SpaceDashboard),
    NavTab("calendar", "日历", Icons.Rounded.CalendarMonth),
    NavTab("projects", "项目", Icons.Rounded.TaskAlt),
    NavTab("ledger", "账本", Icons.Rounded.AccountBalanceWallet),
    NavTab("knowledge", "知识", Icons.Rounded.MenuBook),
)

@Composable
fun ShijiScaffold(
    tab: String,
    onTab: (String) -> Unit,
    onAssistant: () -> Unit,
    onSettings: () -> Unit,
    onFab: () -> Unit,
    content: @Composable () -> Unit,
) {
    val c = shijiColors()
    Box(Modifier.fillMaxSize()) {
        PaperBackdrop {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .statusBarsPadding(),
            ) {
                // 顶栏：印章 + 应用名，右侧助手与设置
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = 20.dp, end = 16.dp, top = 10.dp, bottom = 2.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    SealMark()
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = "时迹",
                            fontFamily = ShijiType.serif,
                            fontWeight = FontWeight.Bold,
                            fontSize = 19.sp,
                            color = c.ink,
                            letterSpacing = 1.5.sp,
                        )
                        Text(
                            text = "把日子过成自己的样子",
                            fontSize = 10.sp,
                            color = c.muted2,
                            letterSpacing = 0.4.sp,
                        )
                    }
                    CircleIconButton(
                        icon = Icons.Rounded.AutoAwesome,
                        contentDescription = "AI 助手",
                        onClick = onAssistant,
                    )
                    Spacer(Modifier.width(8.dp))
                    CircleIconButton(
                        icon = Icons.Rounded.Settings,
                        contentDescription = "设置",
                        onClick = onSettings,
                    )
                }
                Box(Modifier.weight(1f).fillMaxWidth()) { content() }
            }
        }

        // FAB 位于底栏上方右侧
        ExtendedFloatingActionButton(
            onClick = onFab,
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .navigationBarsPadding()
                .padding(end = 18.dp, bottom = 86.dp),
            shape = RoundedCornerShape(18.dp),
            containerColor = c.primary,
            contentColor = c.primaryInk,
            elevation = FloatingActionButtonDefaults.elevation(
                defaultElevation = 3.dp,
                pressedElevation = 2.dp,
                hoveredElevation = 3.dp,
                focusedElevation = 3.dp,
            ),
        ) {
            Icon(Icons.Rounded.Add, contentDescription = null, modifier = Modifier.size(19.dp))
            Spacer(Modifier.width(5.dp))
            Text("新建", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.3.sp)
        }

        // 底栏胶囊
        Surface(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .navigationBarsPadding()
                .padding(start = 16.dp, end = 16.dp, bottom = 10.dp)
                .fillMaxWidth(),
            shape = RoundedCornerShape(24.dp),
            color = c.surface.copy(alpha = 0.97f),
            border = BorderStroke(1.dp, c.line),
            shadowElevation = 0.dp,
        ) {
            Row(Modifier.fillMaxWidth().padding(5.dp)) {
                NAV_TABS.forEach { item ->
                    val active = item.key == tab
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(19.dp))
                            .background(if (active) c.primarySoft else Color.Transparent)
                            .clickable { onTab(item.key) }
                            .padding(vertical = 7.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Icon(
                            imageVector = item.icon,
                            contentDescription = item.label,
                            tint = if (active) c.primary else c.muted,
                            modifier = Modifier.size(21.dp),
                        )
                        Spacer(Modifier.height(2.dp))
                        Text(
                            text = item.label,
                            fontSize = 10.sp,
                            lineHeight = 13.sp,
                            fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                            color = if (active) c.primary else c.muted,
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun ContentPadding(bottom: Dp = 104.dp, horizontal: Dp = 20.dp): PaddingValues =
    PaddingValues(start = horizontal, end = horizontal, top = 0.dp, bottom = bottom)

@Composable
fun PasswordTransformation(): VisualTransformation = remember { PasswordVisualTransformation() }

@Composable
fun KeyValueRow(
    label: String,
    value: String,
    valueColor: Color? = null,
    modifier: Modifier = Modifier,
) {
    val c = shijiColors()
    Row(modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = MaterialTheme.typography.bodySmall, color = c.muted, modifier = Modifier.weight(1f))
        Text(
            value,
            fontSize = 13.sp,
            fontWeight = FontWeight.Medium,
            color = valueColor ?: c.ink,
            style = TextStyle(fontFeatureSettings = "tnum"),
            textAlign = TextAlign.End,
        )
    }
}

/** 全屏二级页（详情/助手/设置）的顶栏：返回 + 标题 + 右侧动作。 */
@Composable
fun OverlayTopBar(
    title: String,
    kicker: String = "",
    onBack: () -> Unit,
    actions: @Composable RowScope.() -> Unit = {},
) {
    val c = shijiColors()
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 16.dp, end = 12.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CircleIconButton(
            icon = Icons.Rounded.ArrowBack,
            contentDescription = "返回",
            onClick = onBack,
            size = 38.dp,
        )
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            if (kicker.isNotBlank()) {
                Text(
                    text = kicker,
                    fontSize = 9.5.sp,
                    letterSpacing = 1.6.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = c.muted2,
                )
                Spacer(Modifier.height(2.dp))
            }
            Text(
                text = title,
                fontFamily = ShijiType.serif,
                fontWeight = FontWeight.Bold,
                fontSize = 20.sp,
                color = c.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        Spacer(Modifier.width(6.dp))
        actions()
    }
}

/** 二级页正文底部安全留白。 */
@Composable
fun OverlayBottomPadding(): Dp = 28.dp
