package com.shiji.app.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.Label
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.FileDownload
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.Project
import com.shiji.app.Transaction
import com.shiji.app.buildReimbursementCsv
import com.shiji.app.defaultReimbursementRange
import com.shiji.app.filterReimbursements
import com.shiji.app.formatReimbursementMoney
import com.shiji.app.reimbursementCsvBytes
import com.shiji.app.reimbursementFileName
import com.shiji.app.reimbursementRangeError
import com.shiji.app.reimbursementSummary
import com.shiji.app.reimbursementTags
import com.shiji.app.shijiColors
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private data class PendingCsv(val bytes: ByteArray, val count: Int)

/** 报销明细表：按起止日期与标签筛选支出，实时预览并导出 UTF-8（带 BOM）CSV。 */
@Composable
fun ReimbursementSheet(
    transactions: List<Transaction>,
    projects: List<Project>,
    month: String,
    today: String,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val c = shijiColors()
    val scope = rememberCoroutineScope()
    val defaultRange = remember(month, today) { defaultReimbursementRange(month, today) }
    var from by rememberSaveable(month, today) { mutableStateOf(defaultRange.first) }
    var to by rememberSaveable(month, today) { mutableStateOf(defaultRange.second) }
    var tag by rememberSaveable(month, today) { mutableStateOf("") }
    var tagMenuOpen by remember { mutableStateOf(false) }
    var pendingExport by remember { mutableStateOf<PendingCsv?>(null) }

    val tags = remember(transactions) { reimbursementTags(transactions) }
    val rangeError = reimbursementRangeError(from, to)
    val matched = remember(transactions, from, to, tag) {
        if (rangeError != null) emptyList() else filterReimbursements(transactions, from, to, tag)
    }
    val summary = remember(matched) { reimbursementSummary(matched) }
    val previewText = when {
        rangeError != null -> rangeError
        matched.isEmpty() -> "所选范围内没有符合条件的支出。"
        else -> "符合条件的支出：${summary.count} 笔 · 合计 ${formatReimbursementMoney(summary.total)}"
    }

    val createCsv = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/csv")) { uri ->
        val pending = pendingExport
        pendingExport = null
        if (uri != null && pending != null) {
            scope.launch {
                val ok = withContext(Dispatchers.IO) {
                    try {
                        val output = context.contentResolver.openOutputStream(uri)
                        if (output == null) {
                            false
                        } else {
                            output.use { it.write(pending.bytes) }
                            true
                        }
                    } catch (_: Exception) {
                        false
                    }
                }
                if (ok) {
                    toast(context, "报销明细表已导出，共 ${pending.count} 笔支出")
                    onDismiss()
                } else {
                    toast(context, "导出失败，请重试")
                }
            }
        }
    }

    fun export() {
        val error = reimbursementRangeError(from, to)
        if (error != null) {
            toast(context, error)
            return
        }
        val list = filterReimbursements(transactions, from, to, tag)
        if (list.isEmpty()) {
            toast(context, "所选范围内没有符合条件的支出")
            return
        }
        val csv = buildReimbursementCsv(
            items = list,
            from = from,
            to = to,
            tag = tag,
            projectName = { id -> projects.firstOrNull { it.id == id }?.name },
            now = System.currentTimeMillis(),
        )
        pendingExport = PendingCsv(reimbursementCsvBytes(csv), list.size)
        createCsv.launch(reimbursementFileName(from, to, tag))
    }

    EditorSheet(
        title = "报销明细表",
        kicker = "账本",
        onClose = onDismiss,
    ) {
        Text(
            text = "按起止日期和标签筛选支出，导出为 CSV 表格。",
            fontSize = 12.5.sp,
            lineHeight = 19.sp,
            color = c.muted,
        )
        Spacer(Modifier.height(14.dp))

        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            DateField(
                label = "开始日期",
                value = from,
                onChange = { from = it ?: from },
                modifier = Modifier.weight(1f),
                required = true,
            )
            DateField(
                label = "结束日期",
                value = to,
                onChange = { to = it ?: to },
                modifier = Modifier.weight(1f),
                required = true,
            )
        }
        FormError(rangeError)

        Spacer(Modifier.height(14.dp))
        FormSectionTitle("标签")
        Box(Modifier.fillMaxWidth()) {
            PickerField(
                value = if (tag.isEmpty()) "全部支出" else "#$tag",
                placeholder = "全部支出",
                icon = Icons.AutoMirrored.Rounded.Label,
                onClick = { tagMenuOpen = true },
                modifier = Modifier.fillMaxWidth(),
            )
            DropdownMenu(
                expanded = tagMenuOpen,
                onDismissRequest = { tagMenuOpen = false },
            ) {
                DropdownMenuItem(
                    text = {
                        Text(
                            text = "全部支出",
                            fontSize = 13.5.sp,
                            fontWeight = if (tag.isEmpty()) FontWeight.SemiBold else FontWeight.Normal,
                            color = if (tag.isEmpty()) c.primary else c.inkSoft,
                        )
                    },
                    trailingIcon = {
                        if (tag.isEmpty()) {
                            Icon(Icons.Rounded.Check, contentDescription = null, tint = c.primary, modifier = Modifier.size(16.dp))
                        }
                    },
                    onClick = {
                        tag = ""
                        tagMenuOpen = false
                    },
                )
                tags.forEach { item ->
                    DropdownMenuItem(
                        text = {
                            Text(
                                text = "#$item",
                                fontSize = 13.5.sp,
                                fontWeight = if (tag == item) FontWeight.SemiBold else FontWeight.Normal,
                                color = if (tag == item) c.primary else c.inkSoft,
                            )
                        },
                        trailingIcon = {
                            if (tag == item) {
                                Icon(Icons.Rounded.Check, contentDescription = null, tint = c.primary, modifier = Modifier.size(16.dp))
                            }
                        },
                        onClick = {
                            tag = item
                            tagMenuOpen = false
                        },
                    )
                }
            }
        }
        Spacer(Modifier.height(6.dp))
        HintText(
            if (tags.isEmpty()) {
                "还没有带标签的支出。先在记一笔时填写标签（如「差旅」），再回来导出。"
            } else {
                "选择要报销的标签；不选标签则包含所选日期内的全部支出。"
            },
        )

        Spacer(Modifier.height(14.dp))
        val valid = rangeError == null && matched.isNotEmpty()
        Box(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(if (valid) c.primarySoft else c.bgSoft)
                .padding(horizontal = 12.dp, vertical = 10.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier
                        .size(6.dp)
                        .clip(RoundedCornerShape(3.dp))
                        .background(if (valid) c.primary else c.accent),
                )
                Spacer(Modifier.width(8.dp))
                Text(
                    text = previewText,
                    fontSize = 12.5.sp,
                    lineHeight = 18.sp,
                    fontWeight = if (valid) FontWeight.SemiBold else FontWeight.Medium,
                    color = if (valid) c.primary else c.accent,
                )
            }
        }

        Spacer(Modifier.height(18.dp))
        FormActions(
            onCancel = onDismiss,
            onSave = { export() },
            saveLabel = "导出 CSV",
            enabled = valid && pendingExport == null,
            icon = Icons.Rounded.FileDownload,
        )
    }
}
