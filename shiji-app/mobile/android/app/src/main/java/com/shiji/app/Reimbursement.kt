package com.shiji.app

import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** 报销明细表的列顺序（与网页端、iOS 端保持一致）。 */
val REIMBURSEMENT_COLUMNS = listOf("序号", "日期", "分类", "项目", "标签", "备注", "金额（元）", "附件")

/** 账目附件文件名（按顺序用顿号连接），写入报销明细行的「附件」列。 */
fun reimbursementAttachmentNames(item: Transaction): String =
    item.attachments.map { it.name.trim() }.filter { it.isNotEmpty() }.joinToString("、")

/** 默认报销区间：当前账本月份的第一天到该月最后一天；若为本月则到今天是止。 */
fun defaultReimbursementRange(month: String, today: String = todayStr()): Pair<String, String> {
    val safeToday = if (isValidDate(today)) today else todayStr()
    val key = if (Regex("^\\d{4}-\\d{2}$").matches(month) && isValidDate("$month-01")) month else monthKey(safeToday)
    val from = "$key-01"
    val to = if (key == monthKey(safeToday)) safeToday else "$key-${daysInMonth(key).toString().padStart(2, '0')}"
    return from to to
}

/** 汇总所有支出账目里出现过的标签，按使用次数降序，用于报销筛选下拉。 */
fun reimbursementTags(transactions: List<Transaction>): List<String> {
    val counts = linkedMapOf<String, TagUse>()
    for (item in transactions) {
        if (item.type != "expense") continue
        for (raw in item.tags) {
            val name = raw.trim()
            if (name.isEmpty()) continue
            val key = name.lowercase(Locale.ROOT)
            val existing = counts[key]
            if (existing != null) existing.count += 1 else counts[key] = TagUse(name, 1)
        }
    }
    return counts.values
        .sortedWith(compareByDescending<TagUse> { it.count }.thenBy(String.CASE_INSENSITIVE_ORDER) { it.name })
        .map { it.name }
}

private data class TagUse(val name: String, var count: Int)

/** 报销筛选：只取支出，日期闭区间，标签为空表示全部支出；按日期、录入时间升序。 */
fun filterReimbursements(
    transactions: List<Transaction>,
    from: String,
    to: String,
    tag: String = "",
): List<Transaction> {
    if (!isValidDate(from) || !isValidDate(to) || from > to) return emptyList()
    val wanted = tag.trim().lowercase(Locale.ROOT)
    return transactions
        .filter { item ->
            item.type == "expense" &&
                isValidDate(item.date) &&
                item.date >= from &&
                item.date <= to
        }
        .filter { item ->
            wanted.isEmpty() || item.tags.any { it.trim().lowercase(Locale.ROOT) == wanted }
        }
        .sortedWith(compareBy<Transaction> { it.date }.thenBy { it.createdAt })
}

/** 校验报销区间，返回给用户看的错误；null 表示有效。 */
fun reimbursementRangeError(from: String, to: String): String? = when {
    !isValidDate(from) || !isValidDate(to) -> "请填写有效的起止日期。"
    from > to -> "结束日期不能早于开始日期。"
    else -> null
}

data class ReimbursementSummary(val count: Int, val total: Double)

fun reimbursementSummary(items: List<Transaction>): ReimbursementSummary {
    val total = items.sumOf { it.amount }
    return ReimbursementSummary(items.size, roundMoney(total))
}

/** 报销预览金额：始终保留两位小数并带千分位（与网页端 moneySmart 一致）。 */
fun formatReimbursementMoney(value: Double): String =
    "¥" + String.format(Locale.US, "%,.2f", roundMoney(value))

/** CSV 单元格：文本含逗号、引号、换行或首尾空白时用双引号包裹，引号翻倍；可选防公式注入前缀。 */
fun csvCell(value: String, protectFormula: Boolean = false): String {
    var text = value
    if (protectFormula && text.isNotEmpty() && text[0] in charArrayOf('=', '+', '-', '@', '\t', '\r')) {
        text = "'$text"
    }
    val needsQuote = text.any { it == '"' || it == ',' || it == '\r' || it == '\n' } ||
        text.isNotEmpty() && (text.first().isWhitespace() || text.last().isWhitespace())
    return if (needsQuote) "\"" + text.replace("\"", "\"\"") + "\"" else text
}

fun formatExportTime(now: Long = System.currentTimeMillis()): String =
    Instant.ofEpochMilli(now).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"))

fun reimbursementFileName(from: String, to: String, tag: String = ""): String {
    val safeTag = tag.trim().replace(Regex("[\\\\/:*?\"<>|\\s]+"), "_").trim('_')
    return "报销明细表_${from}_${to}${if (safeTag.isNotEmpty()) "_$safeTag" else ""}.csv"
}

/** 生成报销明细表 CSV 文本（不含 BOM，导出时由调用方写入 UTF-8 BOM）。 */
fun buildReimbursementCsv(
    items: List<Transaction>,
    from: String,
    to: String,
    tag: String = "",
    projectName: (String?) -> String? = { null },
    now: Long = System.currentTimeMillis(),
): String {
    val lines = mutableListOf<String>()
    lines.add("报销明细表")
    lines.add("统计范围,${csvCell(from)} 至 ${csvCell(to)}")
    lines.add("标签,${csvCell(tag.ifEmpty { "全部支出" }, true)}")
    lines.add("导出时间,${csvCell(formatExportTime(now))}")
    lines.add(",")
    lines.add(REIMBURSEMENT_COLUMNS.joinToString(","))
    items.forEachIndexed { index, item ->
        val project = if (item.projectId != null) projectName(item.projectId)?.takeIf { it.isNotBlank() } ?: "" else ""
        lines.add(
            listOf(
                csvCell((index + 1).toString()),
                csvCell(item.date),
                csvCell(item.category, true),
                csvCell(project.ifEmpty { "未关联项目" }, true),
                csvCell(item.tags.joinToString(" "), true),
                csvCell(item.note, true),
                String.format(Locale.US, "%.2f", roundMoney(item.amount)),
                csvCell(reimbursementAttachmentNames(item), true),
            ).joinToString(","),
        )
    }
    val summary = reimbursementSummary(items)
    lines.add("合计（${summary.count} 笔）,,,,,,${String.format(Locale.US, "%.2f", summary.total)},")
    return lines.joinToString("\r\n")
}

/** 导出字节：UTF-8 BOM + CSV 正文。 */
fun reimbursementCsvBytes(csv: String): ByteArray =
    byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte()) + csv.toByteArray(Charsets.UTF_8)
