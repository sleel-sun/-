package com.shiji.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CalendarToday
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.ShijiType
import com.shiji.app.roundMoney
import com.shiji.app.shijiColors
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale
import kotlin.math.abs

/* ---------- 表单与筛选的通用控件 ---------- */

/**
 * 可选中的胶囊：表单里用 tonal（浅底绿字），筛选场景用实心主色。
 * 用于项目/分类/标签/栏目/提醒等所有「一组里选一个」的场合。
 */
@Composable
fun ChoiceChip(
    text: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    leading: ImageVector? = null,
    dotColor: Color? = null,
    count: Int? = null,
    tonal: Boolean = false,
) {
    val c = shijiColors()
    val bg = if (selected) {
        if (tonal) c.primarySoft else c.primary
    } else {
        c.surface
    }
    val fg = if (selected) {
        if (tonal) c.primary else c.primaryInk
    } else {
        c.inkSoft
    }
    Surface(
        onClick = onClick,
        modifier = modifier,
        shape = RoundedCornerShape(100.dp),
        color = bg,
        border = BorderStroke(
            1.dp,
            if (selected) {
                if (tonal) c.primary.copy(alpha = 0.42f) else c.primary
            } else {
                c.line
            },
        ),
        shadowElevation = 0.dp,
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 11.dp, vertical = 7.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (dotColor != null) {
                Box(Modifier.size(8.dp).clip(CircleShape).background(dotColor))
                Spacer(Modifier.width(6.dp))
            }
            if (leading != null) {
                Icon(leading, contentDescription = null, tint = fg, modifier = Modifier.size(14.dp))
                Spacer(Modifier.width(5.dp))
            }
            Text(
                text = text,
                fontSize = 12.sp,
                lineHeight = 16.sp,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                color = fg,
                maxLines = 1,
            )
            if (count != null) {
                Spacer(Modifier.width(5.dp))
                Text(
                    text = count.toString(),
                    fontSize = 10.5.sp,
                    lineHeight = 14.sp,
                    fontWeight = FontWeight.Medium,
                    color = if (selected) fg.copy(alpha = 0.72f) else c.muted2,
                    style = TextStyle(fontFeatureSettings = "tnum"),
                )
            }
        }
    }
}

/** FlowRow 包装，调用处不必写实验 API 注解。 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun ChipFlow(
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    FlowRow(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(7.dp),
        verticalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        content()
    }
}

/** 搜索框：放大镜 + 清除按钮，与 ShijiInput 同一套边框与底色。 */
@Composable
fun ShijiSearchField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
) {
    val c = shijiColors()
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        modifier = modifier.fillMaxWidth(),
        placeholder = { Text(placeholder, color = c.muted2, fontSize = 14.sp) },
        leadingIcon = {
            Icon(Icons.Rounded.Search, contentDescription = null, tint = c.muted, modifier = Modifier.size(18.dp))
        },
        trailingIcon = {
            if (value.isNotEmpty()) {
                IconButton(onClick = { onValueChange("") }, modifier = Modifier.size(36.dp)) {
                    Icon(Icons.Rounded.Close, contentDescription = "清除搜索", tint = c.muted2, modifier = Modifier.size(17.dp))
                }
            }
        },
        singleLine = true,
        textStyle = MaterialTheme.typography.bodyMedium.copy(color = c.ink),
        shape = RoundedCornerShape(14.dp),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Text),
        colors = OutlinedTextFieldDefaults.colors(
            focusedTextColor = c.ink,
            unfocusedTextColor = c.ink,
            focusedContainerColor = c.surface,
            unfocusedContainerColor = c.surface,
            cursorColor = c.primary,
            focusedBorderColor = c.primary,
            unfocusedBorderColor = c.line,
            focusedPlaceholderColor = c.muted2,
            unfocusedPlaceholderColor = c.muted2,
        ),
    )
}

/** 表单底部的「取消 / 保存」。 */
@Composable
fun FormActions(
    onCancel: () -> Unit,
    onSave: () -> Unit,
    saveLabel: String,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    icon: ImageVector? = null,
) {
    Row(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        GhostButton(text = "取消", onClick = onCancel, modifier = Modifier.weight(1f))
        PrimaryButton(text = saveLabel, onClick = onSave, enabled = enabled, icon = icon, modifier = Modifier.weight(1f))
    }
}

/** 开关行：标题 + 说明 + 右侧 Switch。 */
@Composable
fun SwitchRow(
    title: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    enabled: Boolean = true,
) {
    val c = shijiColors()
    Row(
        modifier = modifier.fillMaxWidth().padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = if (enabled) c.ink else c.muted)
            if (!subtitle.isNullOrBlank()) {
                Spacer(Modifier.size(2.dp))
                Text(subtitle, fontSize = 11.5.sp, lineHeight = 17.sp, color = c.muted)
            }
        }
        Spacer(Modifier.width(12.dp))
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            enabled = enabled,
            colors = SwitchDefaults.colors(
                checkedThumbColor = c.primaryInk,
                checkedTrackColor = c.primary,
                checkedBorderColor = c.primary,
                uncheckedThumbColor = c.muted,
                uncheckedTrackColor = c.bgSoft,
                uncheckedBorderColor = c.lineStrong,
                disabledCheckedThumbColor = c.muted2,
                disabledCheckedTrackColor = c.bgSoft,
                disabledUncheckedThumbColor = c.muted2,
                disabledUncheckedTrackColor = c.bgSoft,
            ),
        )
    }
}

/**
 * 日期选择字段：点开系统 Material 日期选择器；可选清除。
 * value 为 null 表示未设置（用于任务的起止日期）。
 */
@Composable
fun DateField(
    label: String,
    value: String?,
    onChange: (String?) -> Unit,
    modifier: Modifier = Modifier,
    placeholder: String = "选择日期",
    required: Boolean = false,
    allowClear: Boolean = false,
) {
    val c = shijiColors()
    var open by remember { mutableStateOf(false) }
    Column(modifier) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            FieldLabel(text = label, required = required, modifier = Modifier.weight(1f))
            if (allowClear && value != null) {
                TextAction(text = "清除", onClick = { onChange(null) }, color = c.muted, modifier = Modifier.padding(bottom = 4.dp))
            }
        }
        PickerField(
            value = value ?: "",
            placeholder = placeholder,
            icon = Icons.Rounded.CalendarToday,
            onClick = { open = true },
            modifier = Modifier.fillMaxWidth(),
            muted = value == null,
        )
    }
    if (open) {
        ShijiDatePickerDialog(
            initial = value,
            onPick = {
                open = false
                onChange(it)
            },
            onDismiss = { open = false },
        )
    }
}

/** 小号辅助说明文字。 */
@Composable
fun HintText(text: String, modifier: Modifier = Modifier) {
    val c = shijiColors()
    Text(
        text = text,
        fontSize = 11.5.sp,
        lineHeight = 18.sp,
        color = c.muted,
        modifier = modifier,
    )
}

/** 表单里的可移除标签：点整块移除。 */
@Composable
fun RemovableChip(
    text: String,
    onRemove: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = shijiColors()
    Surface(
        onClick = onRemove,
        modifier = modifier,
        shape = RoundedCornerShape(8.dp),
        color = c.primarySoft,
        border = BorderStroke(1.dp, c.primary.copy(alpha = 0.14f)),
        shadowElevation = 0.dp,
    ) {
        Row(
            modifier = Modifier.padding(start = 8.dp, end = 6.dp, top = 4.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(text, fontSize = 11.5.sp, lineHeight = 15.sp, fontWeight = FontWeight.Medium, color = c.primary)
            Spacer(Modifier.width(4.dp))
            Icon(Icons.Rounded.Close, contentDescription = "移除标签 $text", tint = c.primary.copy(alpha = 0.7f), modifier = Modifier.size(12.dp))
        }
    }
}

/** 编辑表单里的小节标题（比 SectionHeader 轻，不抢视觉）。 */
@Composable
fun FormSectionTitle(text: String, modifier: Modifier = Modifier) {
    val c = shijiColors()
    Row(modifier.fillMaxWidth().padding(top = 6.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(width = 3.dp, height = 13.dp).clip(RoundedCornerShape(2.dp)).background(c.accent))
        Spacer(Modifier.width(7.dp))
        Text(text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = c.ink, letterSpacing = 0.2.sp)
    }
}

/* ---------- 文本与数值小工具 ---------- */

fun plainMoney(value: Double): String {
    val rounded = roundMoney(value)
    return if (abs(rounded - rounded.toLong()) < 0.005) {
        rounded.toLong().toString()
    } else {
        String.format(Locale.US, "%.2f", rounded)
    }
}

fun noteTimeLabel(millis: Long): String {
    return try {
        val zone = ZoneId.systemDefault()
        val at = Instant.ofEpochMilli(millis).atZone(zone)
        val date = at.toLocalDate()
        val today = LocalDate.now(zone)
        val clock = String.format(Locale.US, "%02d:%02d", at.hour, at.minute)
        when {
            date == today -> "今天 $clock"
            date == today.minusDays(1) -> "昨天 $clock"
            date.year == today.year -> "${date.monthValue}月${date.dayOfMonth}日"
            else -> "${date.year}年${date.monthValue}月${date.dayOfMonth}日"
        }
    } catch (_: Exception) {
        ""
    }
}

/** 让等宽数字的样式可被各处复用。 */
val tnum: TextStyle = TextStyle(fontFeatureSettings = "tnum")

/** 该页面统一的正文衬线小标题字体。 */
@Composable
fun serifTitleStyle(): TextStyle = MaterialTheme.typography.headlineSmall.copy(fontFamily = ShijiType.serif)
