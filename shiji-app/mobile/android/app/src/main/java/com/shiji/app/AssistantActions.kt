package com.shiji.app

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.math.BigDecimal
import java.util.Locale
import kotlin.math.min

/*
 * 助手可执行操作：解析 AI 回复中的操作块、归一化、摘要与执行。
 * 与 Web 端 src/assistant-actions.js 保持同一协议与文案（Kotlin 为一次性完整回复）。
 */

const val AI_ACTION_MAX = 10
const val AI_ACTION_MAX_AMOUNT = 99999999.99
private const val AI_ACTION_TITLE_MAX = 80
private const val AI_ACTION_NAME_MAX = 60
private const val AI_ACTION_NOTE_MAX = 600
private const val AI_ACTION_TX_NOTE_MAX = 200
private const val AI_ACTION_DESC_MAX = 300

/** 归一化后的助手操作（字段与 Web 端一致，未使用字段为空/默认值）。 */
data class AssistantAction(
    val action: String = "",
    // create_event
    val title: String = "",
    val date: String = "",
    val start: String = "09:00",
    val end: String = "10:00",
    val allDay: Boolean = false,
    val reminder: Int? = null,
    val project: String = "",
    val note: String = "",
    // create_project
    val name: String = "",
    val description: String = "",
    val status: String = "active",
    val budget: Double = 0.0,
    val startDate: String? = null,
    val endDate: String? = null,
    val color: String = "",
    // create_transaction
    val type: String = "expense",
    val amount: Double = 0.0,
    val category: String = "",
    val tags: List<String> = emptyList(),
    // add_task / complete_task
    val task: String = "",
)

data class ActionResult(
    val ok: Boolean,
    val text: String,
    val action: AssistantAction? = null,
)

data class AssistantApplyOutcome(
    val state: AppState?,
    val results: List<ActionResult>,
    val submitted: Boolean,
)

data class ParsedAssistantActions(
    val content: String,
    val actions: List<AssistantAction>,
    val error: String = "",
)

private val ACTION_FENCE = Regex("(?i)```[ \\t]*shiji-action[ \\t]*\\r?\\n?([\\s\\S]*?)```")
private val JSON_FENCE = Regex("(?i)```[ \\t]*(?:json)?[ \\t]*\\r?\\n([\\s\\S]*?)```")
private val ACTION_OPEN = Regex("(?i)```[ \\t]*shiji-action\\b")
private val COLOR_RE = Regex("^#[0-9a-fA-F]{6}$")
private val MANY_NEWLINES_RE = Regex("\\n{3,}")

/* ---------- 归一化 ---------- */

private fun actionText(value: Any?, max: Int): String = valueToString(value).trim().take(max)

private fun jsTruthy(value: Any?): Boolean = when (value) {
    null, JSONObject.NULL -> false
    is Boolean -> value
    is Number -> value.toDouble() != 0.0
    is String -> value.isNotEmpty()
    else -> true
}

/** 与 Web optionalDate 对齐：null=缺省/为空，""=非法，其余为有效日期。 */
private fun optionalDate(value: Any?): String? {
    if (value == null || value == JSONObject.NULL || value == "") return null
    val text = value as? String
    return if (text != null && isValidDate(text)) text else ""
}

/** 与 Web dateOrToday 对齐：缺省/为空返回 baseToday；非法返回 ""。 */
private fun dateOrToday(value: Any?, baseToday: String): String {
    if (value == null || value == JSONObject.NULL || value == "") return baseToday
    val text = value as? String
    return if (text != null && isValidDate(text)) text else ""
}

private fun reminderOf(value: Any?): Int? {
    if (value is String && value.isEmpty()) return null
    return normalizeReminder(valueToDouble(value))
}

/** 归一化一条操作；不合法返回 null。与 Web normalizeAssistantAction 对齐。 */
fun normalizeAssistantAction(raw: JSONObject?, today: String = todayStr()): AssistantAction? {
    if (raw == null) return null
    val kind = actionText(raw.opt("action"), 40)
    if (kind != "create_event" && kind != "create_project" && kind != "add_task" &&
        kind != "complete_task" && kind != "create_transaction"
    ) return null
    val baseToday = if (isValidDate(today)) today else todayStr()

    if (kind == "create_event") {
        val title = actionText(raw.opt("title"), AI_ACTION_TITLE_MAX)
        if (title.isEmpty()) return null
        val date = dateOrToday(raw.rawValue("date"), baseToday)
        if (date.isEmpty()) return null
        val allDay = raw.bool("allDay")
        var start = actionText(raw.opt("start"), 5).takeIf { isValidTime(it) } ?: "09:00"
        var end = actionText(raw.opt("end"), 5).takeIf { isValidTime(it) } ?: "10:00"
        if (allDay) {
            start = "00:00"
            end = "23:59"
        } else if (end <= start) {
            end = if (start == "23:59") "23:59" else addMinutesToTime(start, 60)
        }
        return AssistantAction(
            action = kind,
            title = title,
            date = date,
            start = start,
            end = end,
            allDay = allDay,
            reminder = reminderOf(raw.rawValue("reminder")),
            project = actionText(raw.opt("project"), AI_ACTION_NAME_MAX),
            note = actionText(raw.opt("note"), AI_ACTION_NOTE_MAX),
        )
    }

    if (kind == "create_project") {
        val name = actionText(raw.opt("name"), AI_ACTION_NAME_MAX)
        if (name.isEmpty()) return null
        val startDate = dateOrToday(raw.rawValue("startDate"), baseToday)
        if (startDate.isEmpty()) return null
        val endParsed = optionalDate(raw.rawValue("endDate"))
        if (endParsed == "") return null
        var endDate = endParsed ?: addDays(startDate, 30)
        if (endDate < startDate) endDate = startDate
        val budgetNumber = raw.num("budget")
        val budget = if (budgetNumber.isFinite() && budgetNumber > 0) {
            roundMoney(min(budgetNumber, AI_ACTION_MAX_AMOUNT))
        } else {
            0.0
        }
        val status = raw.text("status").takeIf { PROJECT_STATUS.containsKey(it) } ?: "active"
        val color = (raw.rawValue("color") as? String)?.takeIf { COLOR_RE.matches(it) } ?: ""
        return AssistantAction(
            action = kind,
            name = name,
            description = actionText(raw.opt("description"), AI_ACTION_DESC_MAX),
            status = status,
            budget = budget,
            startDate = startDate,
            endDate = endDate,
            color = color,
        )
    }

    if (kind == "add_task") {
        val project = actionText(raw.opt("project"), AI_ACTION_NAME_MAX)
        val title = actionText(raw.opt("title"), AI_ACTION_TITLE_MAX)
        if (project.isEmpty() || title.isEmpty()) return null
        val startParsed = optionalDate(raw.rawValue("startDate"))
        if (startParsed == "") return null
        val endParsed = optionalDate(raw.rawValue("endDate"))
        if (endParsed == "") return null
        var startDate = startParsed
        var endDate = endParsed
        if (startDate != null && endDate == null) endDate = startDate
        if (startDate == null && endDate != null) startDate = endDate
        if (startDate != null && endDate != null && endDate < startDate) endDate = startDate
        return AssistantAction(
            action = kind,
            project = project,
            title = title,
            startDate = startDate,
            endDate = endDate,
        )
    }

    if (kind == "complete_task") {
        val project = actionText(raw.opt("project"), AI_ACTION_NAME_MAX)
        val task = actionText(raw.opt("task"), AI_ACTION_TITLE_MAX)
        if (project.isEmpty() || task.isEmpty()) return null
        return AssistantAction(action = kind, project = project, task = task)
    }

    // create_transaction
    val type = if (raw.text("type").trim() == "income") "income" else "expense"
    val amountNumber = raw.num("amount")
    if (!amountNumber.isFinite() || amountNumber <= 0 || amountNumber > AI_ACTION_MAX_AMOUNT) return null
    val date = dateOrToday(raw.rawValue("date"), baseToday)
    if (date.isEmpty()) return null
    val allowed = if (type == "income") INCOME_CATEGORIES else EXPENSE_CATEGORIES
    val categoryRaw = actionText(raw.opt("category"), 20)
    val category = if (allowed.contains(categoryRaw)) categoryRaw else allowed.last()
    return AssistantAction(
        action = kind,
        project = actionText(raw.opt("project"), AI_ACTION_NAME_MAX),
        date = date,
        note = actionText(raw.opt("note"), AI_ACTION_TX_NOTE_MAX),
        tags = normalizeNoteTags(raw.rawValue("tags")),
        type = type,
        amount = roundMoney(amountNumber),
        category = category,
    )
}

/* ---------- 序列化（对话记录） ---------- */

fun assistantActionToJson(action: AssistantAction): JSONObject {
    val tags = JSONArray()
    action.tags.forEach { tags.put(it) }
    return JSONObject()
        .put("action", action.action)
        .put("title", action.title)
        .put("date", action.date)
        .put("start", action.start)
        .put("end", action.end)
        .put("allDay", action.allDay)
        .put("reminder", action.reminder ?: JSONObject.NULL)
        .put("project", action.project)
        .put("note", action.note)
        .put("name", action.name)
        .put("description", action.description)
        .put("status", action.status)
        .put("budget", action.budget)
        .put("startDate", action.startDate ?: JSONObject.NULL)
        .put("endDate", action.endDate ?: JSONObject.NULL)
        .put("color", action.color)
        .put("type", action.type)
        .put("amount", action.amount)
        .put("category", action.category)
        .put("tags", tags)
        .put("task", action.task)
}

fun assistantActionFromJson(raw: JSONObject?, today: String = todayStr()): AssistantAction? =
    normalizeAssistantAction(raw, today)

/* ---------- 解析 ---------- */

private class ActionBlock(val actions: List<AssistantAction>, val invalid: Int)

private fun parseActionBlock(body: String, today: String): ActionBlock? {
    val trimmed = body.trim()
    val parsed: Any? = try {
        JSONTokener(trimmed).nextValue()
    } catch (_: Exception) {
        return null
    }
    val items: List<Any?> = when {
        parsed is JSONArray -> (0 until parsed.length()).map { parsed.opt(it) }
        parsed is JSONObject -> {
            val explicit = parsed.optJSONArray("actions")
            when {
                explicit != null -> (0 until explicit.length()).map { explicit.opt(it) }
                jsTruthy(parsed.opt("action")) -> listOf(parsed)
                else -> return null
            }
        }
        else -> return null
    }
    if (items.isEmpty()) return null
    val actions = mutableListOf<AssistantAction>()
    var invalid = 0
    for (item in items) {
        val raw = item as? JSONObject
        val normalized = normalizeAssistantAction(raw, today)
        if (normalized != null) actions.add(normalized) else invalid += 1
    }
    return ActionBlock(actions, invalid)
}

/**
 * 解析 AI 回复里的可执行操作：优先 ```shiji-action 块，其次普通 ```json 块（仅当能解析出操作时移除）。
 * 返回清理后的正文、归一化操作列表与错误提示。
 */
fun parseAssistantActions(source: String, today: String = todayStr()): ParsedAssistantActions {
    var content = source
    val actions = mutableListOf<AssistantAction>()
    var invalid = 0
    var broken = false
    var labeled = 0

    content = ACTION_FENCE.replace(content) { match ->
        labeled += 1
        val parsed = parseActionBlock(match.groupValues[1], today)
        if (parsed == null) {
            broken = true
            ""
        } else {
            invalid += parsed.invalid
            actions.addAll(parsed.actions)
            ""
        }
    }

    if (labeled == 0) {
        content = JSON_FENCE.replace(content) { match ->
            val parsed = parseActionBlock(match.groupValues[1], today)
            if (parsed == null || parsed.actions.isEmpty()) {
                match.value
            } else {
                invalid += parsed.invalid
                actions.addAll(parsed.actions)
                ""
            }
        }
    }

    val kept = actions.take(AI_ACTION_MAX)
    val error = when {
        broken -> "操作块内容无法解析，已忽略；可以再让 AI 试一次，或手动处理。"
        invalid > 0 -> "已忽略 $invalid 个格式不完整的操作。"
        actions.size > AI_ACTION_MAX -> "一次最多执行 10 个操作，多余的操作已忽略。"
        kept.isEmpty() && labeled > 0 -> "操作块里没有可执行的操作。"
        else -> ""
    }
    content = MANY_NEWLINES_RE.replace(content, "\n\n").trim()
    return ParsedAssistantActions(content, kept, error)
}

/** 去掉操作块；partial=true 时连未闭合的操作块也截掉（非流式保留兼容）。 */
fun stripActionBlocks(text: String, partial: Boolean = false): String {
    var content = ACTION_FENCE.replace(text) { "" }
    if (partial) {
        val match = ACTION_OPEN.find(content)
        if (match != null) content = content.substring(0, match.range.first)
    }
    return MANY_NEWLINES_RE.replace(content, "\n\n").trimEnd()
}

/* ---------- 摘要与执行 ---------- */

/** JS 数字转字符串（35.0 -> "35"，35.5 -> "35.5"），用于结果与摘要文案。 */
private fun jsNumberText(value: Double): String {
    val rounded = roundMoney(value)
    return if (rounded.isFinite() && rounded == Math.floor(rounded) && Math.abs(rounded) < 1e15) {
        rounded.toLong().toString()
    } else {
        BigDecimal.valueOf(rounded).stripTrailingZeros().toPlainString()
    }
}

/** 操作的一句话摘要（待确认卡片使用），与 Web actionSummary 对齐。 */
fun actionSummary(action: AssistantAction): String = when (action.action) {
    "create_event" -> {
        val whenText = if (action.allDay) "全天" else "${action.start}-${action.end}"
        val extras = buildString {
            if (action.reminder != null) append("，").append(reminderText(action.reminder))
            if (action.project.isNotEmpty()) append("，项目：").append(action.project)
        }
        "新增日程「${action.title}」（${action.date} $whenText$extras）"
    }
    "create_project" -> {
        val budget = if (action.budget != 0.0) "，预算 ¥${jsNumberText(action.budget)}" else ""
        "新建项目「${action.name}」（${action.startDate} 至 ${action.endDate}$budget）"
    }
    "add_task" -> {
        val dates = if (action.startDate != null) {
            val end = if (action.endDate != null && action.endDate != action.startDate) " 至 ${action.endDate}" else ""
            "（${action.startDate}$end）"
        } else {
            ""
        }
        "给项目「${action.project}」添加任务「${action.title}」$dates"
    }
    "complete_task" -> "完成项目「${action.project}」的任务「${action.task}」"
    "create_transaction" -> {
        val kind = if (action.type == "income") "收入" else "支出"
        val extras = buildString {
            if (action.note.isNotEmpty()) append("，").append(action.note)
            if (action.project.isNotEmpty()) append("，项目：").append(action.project)
        }
        "记一笔$kind（¥${jsNumberText(action.amount)}，${action.category}，${action.date}$extras）"
    }
    else -> ""
}

private fun findProject(projects: List<Project>, name: String): Project? {
    val key = name.trim().lowercase(Locale.ROOT)
    if (key.isEmpty()) return null
    return projects.firstOrNull { it.name.trim().lowercase(Locale.ROOT) == key }
}

private fun findTask(project: Project, title: String): Task? {
    val key = title.trim().lowercase(Locale.ROOT)
    if (key.isEmpty()) return null
    return project.tasks.firstOrNull { !it.done && it.title.trim().lowercase(Locale.ROOT) == key }
        ?: project.tasks.firstOrNull { it.title.trim().lowercase(Locale.ROOT) == key }
}

/**
 * 执行一批操作（整批原子）：任一步失败则返回 state=null（不写入），并返回已完成步骤的结果。
 * 全部成功返回新 state 与 submitted=true。
 */
fun executeAssistantActions(
    state: AppState,
    actions: List<AssistantAction>,
    now: Long = System.currentTimeMillis(),
    today: String = todayStr(),
): AssistantApplyOutcome {
    if (actions.isEmpty()) return AssistantApplyOutcome(null, emptyList(), false)
    val baseToday = if (isValidDate(today)) today else todayStr()

    val events = state.events.toMutableList()
    val projects = state.projects.map { it.copy(tasks = it.tasks.toList()) }.toMutableList()
    val transactions = state.transactions.toMutableList()
    val results = mutableListOf<ActionResult>()

    fun apply(action: AssistantAction): ActionResult {
        when (action.action) {
            "create_event" -> {
                val title = action.title.trim().take(AI_ACTION_TITLE_MAX)
                if (title.isEmpty()) return ActionResult(false, "日程缺少标题，未新增。", action)
                if (!isValidDate(action.date)) return ActionResult(false, "日程「$title」的日期无效，未新增。", action)
                val project = if (action.project.isNotEmpty()) findProject(projects, action.project) else null
                if (action.project.isNotEmpty() && project == null) {
                    return ActionResult(false, "找不到项目「${action.project}」，日程「$title」未新增。", action)
                }
                events.add(
                    Event(
                        id = uid("e"),
                        title = title,
                        date = action.date,
                        start = action.start,
                        end = action.end,
                        allDay = action.allDay,
                        reminder = action.reminder,
                        projectId = project?.id,
                        note = action.note,
                        done = false,
                        completedAt = null,
                        createdAt = now,
                    ),
                )
                return ActionResult(true, "已新增日程「$title」（${action.date}）。", action)
            }

            "create_project" -> {
                val name = action.name.trim().take(AI_ACTION_NAME_MAX)
                if (name.isEmpty()) return ActionResult(false, "项目缺少名称，未新建。", action)
                if (findProject(projects, name) != null) {
                    return ActionResult(false, "项目「$name」已存在，未重复新建。", action)
                }
                if (!isValidDate(action.startDate) || !isValidDate(action.endDate)) {
                    return ActionResult(false, "项目「$name」的日期无效，未新建。", action)
                }
                val startDate = action.startDate!!
                var endDate = action.endDate!!
                if (endDate < startDate) endDate = startDate
                val budgetNumber = action.budget
                val budget = if (budgetNumber.isFinite() && budgetNumber > 0) {
                    roundMoney(min(budgetNumber, AI_ACTION_MAX_AMOUNT))
                } else {
                    0.0
                }
                val color = if (COLOR_RE.matches(action.color)) action.color else PROJECT_COLORS[projects.size % PROJECT_COLORS.size]
                projects.add(
                    Project(
                        id = uid("p"),
                        name = name,
                        description = action.description,
                        color = color,
                        status = action.status,
                        budget = budget,
                        startDate = startDate,
                        endDate = endDate,
                        tasks = emptyList(),
                        createdAt = now,
                    ),
                )
                return ActionResult(true, "已新建项目「$name」（$startDate 至 $endDate）。", action)
            }

            "add_task" -> {
                val project = findProject(projects, action.project)
                if (project == null) return ActionResult(false, "找不到项目「${action.project}」，任务未添加。", action)
                val title = action.title.trim().take(AI_ACTION_TITLE_MAX)
                if (title.isEmpty()) return ActionResult(false, "任务缺少标题，未添加。", action)
                val duplicate = project.tasks.any {
                    it.title.trim().lowercase(Locale.ROOT) == title.lowercase(Locale.ROOT)
                }
                if (duplicate) {
                    return ActionResult(false, "项目「${project.name}」里已有任务「$title」，未重复添加。", action)
                }
                var startDate = action.startDate?.takeIf { isValidDate(it) }
                var endDate = action.endDate?.takeIf { isValidDate(it) }
                if (startDate != null && endDate == null) endDate = startDate
                if (startDate == null && endDate != null) startDate = endDate
                if (startDate != null && endDate != null && endDate < startDate) endDate = startDate
                // 未提供有效日期时自动按项目 nextTaskRange 排期，保证新待办出现在总览/日历。
                if (startDate == null && endDate == null) {
                    val range = nextTaskRange(project)
                    if (range != null) {
                        startDate = range.first
                        endDate = range.second
                    }
                }
                val task = Task(
                    id = uid("task"),
                    title = title,
                    done = false,
                    completedAt = null,
                    startDate = startDate,
                    endDate = endDate,
                )
                val index = projects.indexOfFirst { it.id == project.id }
                projects[index] = project.copy(tasks = project.tasks + task)
                val dates = if (startDate != null && endDate != null) {
                    "（$startDate${if (endDate != startDate) " 至 $endDate" else ""}）"
                } else {
                    ""
                }
                val scheduleText = if (startDate != null) "，已排入日程" else ""
                return ActionResult(true, "已给项目「${project.name}」添加任务「$title」$dates$scheduleText。", action)
            }

            "complete_task" -> {
                val project = findProject(projects, action.project)
                    ?: return ActionResult(false, "找不到项目「${action.project}」，任务未完成。", action)
                val task = findTask(project, action.task)
                    ?: return ActionResult(false, "项目「${project.name}」里找不到未完成任务「${action.task}」。", action)
                if (task.done) return ActionResult(false, "任务「${task.title}」已经是完成状态。", action)
                val index = projects.indexOfFirst { it.id == project.id }
                projects[index] = project.copy(
                    tasks = project.tasks.map {
                        if (it.id == task.id) it.copy(done = true, completedAt = now) else it
                    },
                )
                return ActionResult(true, "已完成项目「${project.name}」的任务「${task.title}」。", action)
            }

            "create_transaction" -> {
                val type = if (action.type == "income") "income" else "expense"
                val allowed = if (type == "income") INCOME_CATEGORIES else EXPENSE_CATEGORIES
                val amountNumber = action.amount
                if (!amountNumber.isFinite() || amountNumber <= 0 || amountNumber > AI_ACTION_MAX_AMOUNT) {
                    return ActionResult(false, "记账金额无效，未记录。", action)
                }
                if (!isValidDate(action.date)) return ActionResult(false, "记账日期无效，未记录。", action)
                var project: Project? = null
                if (action.project.isNotEmpty()) {
                    project = findProject(projects, action.project)
                    if (project == null) {
                        return ActionResult(false, "找不到项目「${action.project}」，这笔账未记录。", action)
                    }
                }
                val category = if (allowed.contains(action.category)) action.category else allowed.last()
                val tags = normalizeNoteTags(action.tags)
                transactions.add(
                    Transaction(
                        id = uid("t"),
                        type = type,
                        amount = roundMoney(amountNumber),
                        category = category,
                        date = action.date,
                        projectId = project?.id,
                        tags = tags,
                        note = action.note.take(AI_ACTION_TX_NOTE_MAX),
                        createdAt = now,
                    ),
                )
                val kind = if (type == "income") "收入" else "支出"
                return ActionResult(
                    true,
                    "已记录$kind ¥${jsNumberText(roundMoney(amountNumber))}（$category，${action.date}）。",
                    action,
                )
            }

            else -> return ActionResult(false, "不支持的操作类型，已忽略。", action)
        }
    }

    for (rawAction in actions) {
        val normalized = normalizeAssistantAction(assistantActionToJson(rawAction), baseToday)
            ?: run {
                results.add(ActionResult(false, "有一个操作格式无效，已忽略。", rawAction))
                return AssistantApplyOutcome(null, results, false)
            }
        val result = apply(normalized)
        results.add(result)
        if (!result.ok) return AssistantApplyOutcome(null, results, false)
    }

    return AssistantApplyOutcome(
        state = state.copy(events = events, projects = projects, transactions = transactions),
        results = results,
        submitted = true,
    )
}
