package com.shiji.app.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.AppState
import com.shiji.app.AppStore
import com.shiji.app.EXPENSE_CATEGORIES
import com.shiji.app.INCOME_CATEGORIES
import com.shiji.app.Transaction
import com.shiji.app.formatMoney
import com.shiji.app.isValidDate
import com.shiji.app.normalizeNoteTags
import com.shiji.app.roundMoney
import com.shiji.app.shijiColors
import com.shiji.app.todayStr
import com.shiji.app.uid

/** 记一笔 / 编辑账目。收入与支出各自维护分类，切换时自动回退到合法分类。 */
@Composable
fun TransactionEditorSheet(
    txId: String?,
    initialDate: String?,
    state: AppState,
    store: AppStore,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val c = shijiColors()
    val existing = remember(txId, state.transactions) { txId?.let { id -> state.transactions.firstOrNull { it.id == id } } }
    val startType = existing?.type ?: "expense"
    val startCategories = if (startType == "income") INCOME_CATEGORIES else EXPENSE_CATEGORIES

    var type by remember(txId, initialDate) { mutableStateOf(startType) }
    var amount by remember(txId, initialDate) { mutableStateOf(existing?.amount?.let { plainMoney(it) } ?: "") }
    var category by remember(txId, initialDate) {
        mutableStateOf(existing?.category?.takeIf { it in startCategories } ?: startCategories.first())
    }
    var date by remember(txId, initialDate) { mutableStateOf(existing?.date ?: initialDate ?: todayStr()) }
    var projectId by remember(txId, initialDate) { mutableStateOf(existing?.projectId ?: "") }
    var tagsText by remember(txId, initialDate) { mutableStateOf(existing?.tags?.joinToString(" ") ?: "") }
    var note by remember(txId, initialDate) { mutableStateOf(existing?.note ?: "") }
    var errors by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var showDelete by remember { mutableStateOf(false) }

    fun submit() {
        val next = mutableMapOf<String, String>()
        val value = amount.trim().toDoubleOrNull()
        if (amount.isBlank()) next["amount"] = "请输入金额。"
        else if (value == null || !value.isFinite()) next["amount"] = "请输入有效的金额。"
        else if (value <= 0.0) next["amount"] = "金额需要大于 0。"
        if (!isValidDate(date)) next["date"] = "请选择有效日期。"
        if (category.isBlank()) next["category"] = "请选择分类。"
        if (note.length > 200) next["note"] = "备注最多 200 个字。"
        errors = next
        if (next.isNotEmpty()) return

        val now = System.currentTimeMillis()
        val realProject = state.projects.firstOrNull { it.id == projectId }?.id
        val record = Transaction(
            id = existing?.id ?: uid("tx"),
            type = type,
            amount = roundMoney(value ?: 0.0),
            category = category,
            date = date,
            projectId = realProject,
            tags = normalizeNoteTags(tagsText),
            note = note.trim(),
            attachments = existing?.attachments ?: emptyList(),
            createdAt = existing?.createdAt ?: now,
        )
        store.update { current ->
            if (existing != null) {
                val idx = current.transactions.indexOfFirst { it.id == existing.id }
                if (idx < 0) return@update current
                val list = current.transactions.toMutableList()
                list[idx] = record
                current.copy(transactions = list)
            } else {
                current.copy(transactions = current.transactions + record)
            }
        }
        toast(context, if (existing != null) "账目已更新" else "已记一笔")
        onClose()
    }

    EditorSheet(
        title = if (existing != null) "编辑账目" else "记一笔",
        kicker = "账本",
        onClose = onClose,
        onDelete = if (existing != null) {
            { showDelete = true }
        } else {
            null
        },
        deleteLabel = "删除账目",
    ) {
        SegmentedControl(
            options = listOf("expense" to "支出", "income" to "收入"),
            selected = type,
            onSelect = { picked ->
                type = picked
                val list = if (picked == "income") INCOME_CATEGORIES else EXPENSE_CATEGORIES
                if (category !in list) category = list.first()
            },
        )

        Spacer(Modifier.height(16.dp))
        FieldLabel("金额", required = true)
        ShijiInput(
            value = amount,
            onValueChange = { raw ->
                val cleaned = raw.filter { it.isDigit() || it == '.' }
                if (cleaned.count { it == '.' } <= 1) amount = cleaned.take(12)
                if (errors.containsKey("amount")) errors = errors - "amount"
            },
            placeholder = "0.00",
            modifier = Modifier.fillMaxWidth(),
            isError = errors.containsKey("amount"),
            singleLine = true,
            keyboardType = KeyboardType.Decimal,
            prefix = "¥",
            trailing = {
                Text(
                    text = if (type == "income") "收入" else "支出",
                    fontSize = 11.sp,
                    color = if (type == "income") c.green else c.accent,
                    fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold,
                )
            },
        )
        FormError(errors["amount"])

        Spacer(Modifier.height(14.dp))
        DateField(
            label = "日期",
            value = date,
            onChange = {
                date = it ?: date
                if (errors.containsKey("date")) errors = errors - "date"
            },
            required = true,
        )
        FormError(errors["date"])

        Spacer(Modifier.height(16.dp))
        FormSectionTitle("分类")
        ChipFlow {
            val categories = if (type == "income") INCOME_CATEGORIES else EXPENSE_CATEGORIES
            categories.forEach { item ->
                ChoiceChip(
                    text = item,
                    selected = category == item,
                    onClick = { category = item },
                    leading = categoryIcon(item),
                    tonal = true,
                )
            }
        }
        FormError(errors["category"])

        Spacer(Modifier.height(16.dp))
        FormSectionTitle("关联项目")
        if (state.projects.isEmpty()) {
            HintText("还没有项目。这笔账会记在「未关联项目」下，之后可以随时回来补关联。")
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
        FormSectionTitle("标签")
        ShijiInput(
            value = tagsText,
            onValueChange = { tagsText = it.take(160) },
            placeholder = "例如：差旅 报销",
            modifier = Modifier.fillMaxWidth(),
            singleLine = true,
        )
        Spacer(Modifier.height(6.dp))
        HintText("空格或逗号分隔，最多 8 个；可按标签筛选并导出报销明细。")

        Spacer(Modifier.height(16.dp))
        FormSectionTitle("备注")
        ShijiInput(
            value = note,
            onValueChange = {
                note = it.take(201)
                if (errors.containsKey("note")) errors = errors - "note"
            },
            placeholder = "花在哪了，或这笔收入的来源（选填）",
            modifier = Modifier.fillMaxWidth(),
            isError = errors.containsKey("note"),
            singleLine = false,
            maxLines = 4,
            minLines = 2,
        )
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            FormError(errors["note"], Modifier.weight(1f))
            Spacer(Modifier.width(8.dp))
            Text("${note.length}/200", fontSize = 11.sp, color = c.muted2, modifier = Modifier.padding(top = 8.dp))
        }

        Spacer(Modifier.height(18.dp))
        FormActions(
            onCancel = onClose,
            onSave = { submit() },
            saveLabel = if (existing != null) "保存修改" else "保存账目",
        )
    }

    if (showDelete && existing != null) {
        ConfirmDialog(
            title = "删除账目？",
            text = "「${existing.category} ${formatMoney(existing.amount)}」将从账本中移除，操作无法撤销。",
            confirmText = "删除",
            onConfirm = {
                showDelete = false
                store.deleteTransaction(existing.id)
                toast(context, "账目已删除")
                onClose()
            },
            onDismiss = { showDelete = false },
        )
    }
}
