package com.shiji.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Event
import androidx.compose.material.icons.rounded.MenuBook
import androidx.compose.material.icons.rounded.Payments
import androidx.compose.material.icons.rounded.TaskAlt
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.ShijiType
import com.shiji.app.shijiColors

/**
 * FAB「新建」打开的快捷入口：日程 / 记一笔 / 项目 / 笔记。
 * 2×2 卡片，与页面中的编辑表单共用同一个底部弹层语言。
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun QuickAddSheet(
    onDismiss: () -> Unit,
    onPick: (String) -> Unit,
) {
    val c = shijiColors()
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = c.surface,
        contentColor = c.ink,
        scrimColor = Color(0x66000000),
        dragHandle = { SheetHandle() },
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
        tonalElevation = 0.dp,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(start = 20.dp, end = 20.dp, bottom = 22.dp),
        ) {
            Row(verticalAlignment = Alignment.Top) {
                Column(Modifier.weight(1f)) {
                    Text(
                        text = "快捷新建",
                        fontSize = 11.sp,
                        fontWeight = FontWeight.SemiBold,
                        letterSpacing = 1.5.sp,
                        color = c.accent,
                    )
                    Spacer(Modifier.height(4.dp))
                    Text(
                        text = "往时迹里添点什么？",
                        fontFamily = ShijiType.serif,
                        fontWeight = FontWeight.Bold,
                        fontSize = 23.sp,
                        lineHeight = 30.sp,
                        color = c.ink,
                    )
                    Spacer(Modifier.height(4.dp))
                    Text(
                        text = "选一种开始，剩下的交给时迹慢慢记。",
                        fontSize = 12.sp,
                        lineHeight = 18.sp,
                        color = c.muted,
                    )
                }
                Spacer(Modifier.width(12.dp))
                SealMark(size = 38.dp)
            }

            Spacer(Modifier.height(18.dp))

            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                QuickAddCard(
                    title = "日程",
                    caption = "安排一件事，设好提醒",
                    icon = Icons.Rounded.Event,
                    tint = c.primary,
                    modifier = Modifier.weight(1f),
                    onClick = { onPick("event") },
                )
                QuickAddCard(
                    title = "记一笔",
                    caption = "收入支出，随手记下",
                    icon = Icons.Rounded.Payments,
                    tint = c.accent,
                    modifier = Modifier.weight(1f),
                    onClick = { onPick("tx") },
                )
            }
            Spacer(Modifier.height(12.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                QuickAddCard(
                    title = "项目",
                    caption = "给长期的事安个家",
                    icon = Icons.Rounded.TaskAlt,
                    tint = c.blue,
                    modifier = Modifier.weight(1f),
                    onClick = { onPick("project") },
                )
                QuickAddCard(
                    title = "笔记",
                    caption = "收下灵感、资料与想法",
                    icon = Icons.Rounded.MenuBook,
                    tint = c.gold,
                    modifier = Modifier.weight(1f),
                    onClick = { onPick("note") },
                )
            }

            Spacer(Modifier.height(14.dp))
            Text(
                text = "也可以在各页顶部找到「＋」，把当下的事放进对应的日子里。",
                fontSize = 11.sp,
                lineHeight = 17.sp,
                color = c.muted2,
                modifier = Modifier.padding(horizontal = 2.dp),
            )
        }
    }
}

@Composable
private fun QuickAddCard(
    title: String,
    caption: String,
    icon: ImageVector,
    tint: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val c = shijiColors()
    Surface(
        onClick = onClick,
        modifier = modifier.height(132.dp),
        shape = RoundedCornerShape(20.dp),
        color = c.surface,
        border = BorderStroke(1.dp, c.line),
        tonalElevation = 0.dp,
        shadowElevation = 0.dp,
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = 14.dp, vertical = 13.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconTile(icon = icon, tint = tint, size = 42.dp)
                Spacer(Modifier.weight(1f))
                Icon(
                    imageVector = Icons.Rounded.ChevronRight,
                    contentDescription = null,
                    tint = c.muted2,
                    modifier = Modifier.size(17.dp),
                )
            }
            Spacer(Modifier.weight(1f))
            Text(
                text = title,
                fontFamily = ShijiType.serif,
                fontSize = 18.sp,
                fontWeight = FontWeight.Bold,
                color = c.ink,
            )
            Spacer(Modifier.height(3.dp))
            Text(
                text = caption,
                fontSize = 11.sp,
                lineHeight = 16.sp,
                color = c.muted,
            )
        }
    }
}
