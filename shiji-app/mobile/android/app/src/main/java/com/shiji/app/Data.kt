package com.shiji.app

import org.json.JSONArray
import org.json.JSONObject
import java.text.Collator
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeParseException
import java.time.temporal.ChronoUnit
import java.util.Locale
import java.util.UUID
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToLong

/* ---------- 领域模型（字段名与 Web 端 state JSON 完全一致） ---------- */

data class Place(
    val name: String,
    val latitude: Double,
    val longitude: Double,
    /** true 表示跟随设备定位（名称补成城市名后仍自动跟随）。 */
    val auto: Boolean = false,
)

data class AiSettings(
    val baseUrl: String = AI_DEFAULT_BASE_URL,
    val model: String = AI_DEFAULT_MODEL,
    val apiKey: String = "",
) {
    val configured: Boolean get() = baseUrl.isNotBlank() && model.isNotBlank()
}

data class Settings(
    val monthlyBudget: Double = 6500.0,
    val theme: String = "light",
    val defaultReminder: Int? = 15,
    val desktopNotify: Boolean = true,
    val reminderSound: Boolean = true,
    val weather: Place? = null,
    val ai: AiSettings = AiSettings(),
)

data class Task(
    val id: String,
    val title: String,
    val done: Boolean = false,
    val completedAt: Long? = null,
    val startDate: String? = null,
    val endDate: String? = null,
)

/** 项目位置（WGS84 坐标）。address 为用户可编辑的位置名称，可为空；capturedAt 为 0 表示未知。 */
data class ProjectLocation(
    val latitude: Double,
    val longitude: Double,
    val address: String = "",
    val capturedAt: Long = 0L,
)

data class Project(
    val id: String,
    val name: String,
    val description: String = "",
    val color: String = PROJECT_COLORS[0],
    val status: String = "active",
    val budget: Double = 0.0,
    val startDate: String = todayStr(),
    val endDate: String = addDays(todayStr(), 30),
    val tasks: List<Task> = emptyList(),
    val createdAt: Long = System.currentTimeMillis(),
    val location: ProjectLocation? = null,
)

data class Event(
    val id: String,
    val title: String,
    val date: String,
    val start: String = "09:00",
    val end: String = "10:00",
    val allDay: Boolean = false,
    val reminder: Int? = null,
    val projectId: String? = null,
    val note: String = "",
    val done: Boolean = false,
    val completedAt: Long? = null,
    val createdAt: Long = System.currentTimeMillis(),
)

data class Transaction(
    val id: String,
    val type: String,
    val amount: Double,
    val category: String,
    val date: String,
    val projectId: String? = null,
    val tags: List<String> = emptyList(),
    val note: String = "",
    val attachments: List<Attachment> = emptyList(),
    val createdAt: Long = System.currentTimeMillis(),
)

data class Attachment(
    val id: String,
    val type: String,
    val name: String,
    val size: Long,
    val kind: String,
    val createdAt: Long,
)

data class Note(
    val id: String,
    val title: String,
    val content: String = "",
    val collection: String = "",
    val projectId: String = "",
    val tags: List<String> = emptyList(),
    val attachments: List<Attachment> = emptyList(),
    val pinned: Boolean = false,
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis(),
)

data class SyncMeta(
    val revisions: Map<String, Long> = emptyMap(),
    val tombstones: Map<String, Long> = emptyMap(),
    val settingsUpdatedAt: Long = 0L,
)

data class AppState(
    val version: Int = 1,
    val settings: Settings = Settings(),
    val projects: List<Project> = emptyList(),
    val events: List<Event> = emptyList(),
    val transactions: List<Transaction> = emptyList(),
    val notes: List<Note> = emptyList(),
    val sync: SyncMeta = SyncMeta(),
)

/* ---------- 常量 ---------- */

val PROJECT_COLORS = listOf("#4a7663", "#a86045", "#4a7288", "#4b7f62", "#8a6e3a", "#776a96")
val EXPENSE_CATEGORIES = listOf("餐饮", "交通", "居住", "购物", "娱乐", "医疗", "学习", "其他")
val INCOME_CATEGORIES = listOf("工资", "奖金", "理财", "兼职", "其他收入")
val NOTE_COLLECTION_SUGGESTIONS = listOf("工作方法", "设计笔记", "读书摘录", "生活灵感")
val PROJECT_STATUS = linkedMapOf("active" to "进行中", "paused" to "已暂停", "done" to "已完成")
val REMINDER_OPTIONS: List<Pair<Int?, String>> = listOf(
    null to "不提醒",
    0 to "准时提醒",
    5 to "提前 5 分钟",
    15 to "提前 15 分钟",
    30 to "提前 30 分钟",
    60 to "提前 1 小时",
    180 to "提前 3 小时",
    1440 to "提前 1 天",
)
const val DEFAULT_LATITUDE = 39.9042
const val DEFAULT_LONGITUDE = 116.4074
const val DEFAULT_PLACE_NAME = "北京"
const val AI_DEFAULT_BASE_URL = "https://api.openai.com/v1"
const val AI_DEFAULT_MODEL = "gpt-4o-mini"
const val NOTE_MAX_TITLE = 120
const val NOTE_MAX_CONTENT = 20000
const val NOTE_TAG_MAX = 8
const val NOTE_ATTACHMENT_MAX = 8
const val TRANSACTION_ATTACHMENT_MAX = 8
const val REMINDER_MAX_MINUTES = 10080
const val ALL_DAY_REMINDER_HOUR = 9
const val MAX_TOMBSTONES = 5000

/* ---------- 基础工具 ---------- */

private const val ROUND_EPSILON = 2.220446049250313E-16

fun roundMoney(value: Double): Double = Math.round((value + ROUND_EPSILON) * 100.0) / 100.0

fun clampNumber(value: Double, min: Double, fallback: Double): Double =
    if (value.isFinite()) max(min, value) else fallback

fun round2(value: Double): Double = Math.round(value * 100.0) / 100.0

fun uid(prefix: String = "id"): String =
    prefix + "_" + UUID.randomUUID().toString().replace("-", "").take(12)

fun formatMoney(value: Double): String {
    val rounded = roundMoney(value)
    return if (abs(rounded - rounded.toLong()) < 0.005) {
        "¥" + String.format(Locale.US, "%,d", rounded.toLong())
    } else {
        "¥" + String.format(Locale.US, "%,.2f", rounded)
    }
}

fun nullIfZero(value: Long): Long? = if (value > 0L) value else null

/* ---------- 日期与时间（本地时区） ---------- */

private val DATE_RE = Regex("^\\d{4}-\\d{2}-\\d{2}$")
private val TIME_RE = Regex("^([01]\\d|2[0-3]):[0-5]\\d$")
private val WEEKDAY_SHORT = listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")
private val WEEKDAY_LONG = listOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")
private val WEEKDAY_NARROW = listOf("一", "二", "三", "四", "五", "六", "日")

fun isValidDate(value: String?): Boolean {
    if (value == null || !DATE_RE.matches(value)) return false
    return try {
        LocalDate.parse(value, DateTimeFormatter.ISO_LOCAL_DATE)
        true
    } catch (_: DateTimeParseException) {
        false
    }
}

fun isValidTime(value: String?): Boolean = value != null && TIME_RE.matches(value)

fun parseDate(value: String?): LocalDate? {
    if (value == null || !DATE_RE.matches(value)) return null
    return try {
        LocalDate.parse(value, DateTimeFormatter.ISO_LOCAL_DATE)
    } catch (_: DateTimeParseException) {
        null
    }
}

fun todayStr(now: Long = System.currentTimeMillis()): String =
    Instant.ofEpochMilli(now).atZone(ZoneId.systemDefault()).toLocalDate().toString()

fun nowTimeStr(now: Long = System.currentTimeMillis()): String =
    Instant.ofEpochMilli(now).atZone(ZoneId.systemDefault()).toLocalTime()
        .format(DateTimeFormatter.ofPattern("HH:mm"))

fun addDays(date: String, amount: Int): String =
    parseDate(date)?.plusDays(amount.toLong())?.toString() ?: todayStr()

fun diffDays(from: String, to: String): Long {
    val a = parseDate(from) ?: return 0
    val b = parseDate(to) ?: return 0
    return ChronoUnit.DAYS.between(a, b)
}

fun shiftMonth(key: String, delta: Int): String {
    val parts = key.split("-")
    val year = parts.getOrNull(0)?.toIntOrNull() ?: return key
    val month = parts.getOrNull(1)?.toIntOrNull() ?: return key
    val total = year * 12 + (month - 1) + delta
    val y = Math.floorDiv(total, 12)
    val m = Math.floorMod(total, 12) + 1
    return String.format(Locale.US, "%04d-%02d", y, m)
}

fun monthKey(dateStr: String): String = dateStr.take(7)

fun daysInMonth(key: String): Int {
    val parts = key.split("-")
    val year = parts.getOrNull(0)?.toIntOrNull() ?: return 30
    val month = parts.getOrNull(1)?.toIntOrNull() ?: return 30
    return try {
        java.time.YearMonth.of(year, month).lengthOfMonth()
    } catch (_: Exception) {
        30
    }
}

fun dayOfWeek(dateStr: String): Int {
    val date = parseDate(dateStr) ?: return 0
    return date.dayOfWeek.value - 1 // 周一 = 0
}

fun weekdayShort(dateStr: String): String = WEEKDAY_SHORT[dayOfWeek(dateStr)]
fun weekdayLong(dateStr: String): String = WEEKDAY_LONG[dayOfWeek(dateStr)]
fun weekdayNarrow(dateStr: String): String = WEEKDAY_NARROW[dayOfWeek(dateStr)]

fun monthLabel(key: String): String {
    val parts = key.split("-")
    val year = parts.getOrNull(0)?.toIntOrNull() ?: 0
    val month = parts.getOrNull(1)?.toIntOrNull() ?: 0
    return "${year}年${month}月"
}

fun dayLabel(dateStr: String): String {
    val date = parseDate(dateStr) ?: return dateStr
    return "${date.monthValue}月${date.dayOfMonth}日"
}

fun fullDateLabel(dateStr: String): String {
    val date = parseDate(dateStr) ?: return dateStr
    return "${date.year}年${date.monthValue}月${date.dayOfMonth}日 ${weekdayLong(dateStr)}"
}

fun relativeDayLabel(dateStr: String, today: String = todayStr()): String {
    return when (diffDays(today, dateStr)) {
        0L -> "今天"
        1L -> "明天"
        2L -> "后天"
        -1L -> "昨天"
        else -> "${dayLabel(dateStr)} ${weekdayShort(dateStr)}"
    }
}

fun formatDateRange(start: String?, end: String?): String {
    val a = parseDate(start)
    val b = parseDate(end)
    if (a == null && b == null) return "未设置日期"
    if (a != null && b == null) return fullDateLabel(start!!)
    if (a == null && b != null) return fullDateLabel(end!!)
    if (a!!.year != b!!.year) {
        return "${a.year}年${a.monthValue}月${a.dayOfMonth}日 – ${b.year}年${b.monthValue}月${b.dayOfMonth}日"
    }
    if (a.monthValue == b.monthValue && a.dayOfMonth == b.dayOfMonth) {
        return "${a.monthValue}月${a.dayOfMonth}日"
    }
    if (a.monthValue == b.monthValue) {
        return "${a.monthValue}月${a.dayOfMonth}日 – ${b.dayOfMonth}日"
    }
    return "${a.monthValue}月${a.dayOfMonth}日 – ${b.monthValue}月${b.dayOfMonth}日"
}

fun timeToMinutes(time: String): Int? {
    if (!TIME_RE.matches(time)) return null
    val (h, m) = time.split(":")
    return h.toInt() * 60 + m.toInt()
}

fun minutesToTime(minutes: Int): String {
    val clamped = min(23 * 60 + 59, max(0, minutes))
    return String.format(Locale.US, "%02d:%02d", clamped / 60, clamped % 60)
}

fun addMinutesToTime(start: String, minutes: Int): String {
    val base = timeToMinutes(start) ?: 9 * 60
    return minutesToTime(base + minutes)
}

fun timeRangeText(start: String, end: String): String = "$start–$end"

fun localMillis(dateStr: String, time: String): Long? {
    val date = parseDate(dateStr) ?: return null
    val minutes = timeToMinutes(time) ?: return null
    val dateTime = LocalDateTime.of(date.year, date.monthValue, date.dayOfMonth, minutes / 60, minutes % 60, 0, 0)
    return dateTime.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
}

/* ---------- 提醒时间 ---------- */

fun normalizeReminder(value: Any?): Int? {
    if (value == null || value == JSONObject.NULL || value == "") return null
    val number = when (value) {
        is Number -> value.toDouble()
        is String -> value.trim().toDoubleOrNull() ?: return null
        else -> return null
    }
    if (!number.isFinite() || number < 0) return null
    return min(REMINDER_MAX_MINUTES, Math.round(number).toInt())
}

fun reminderText(reminder: Int?): String = when {
    reminder == null -> "不提醒"
    reminder == 0 -> "准时提醒"
    reminder % 1440 == 0 -> "提前 ${reminder / 1440} 天"
    reminder % 60 == 0 -> "提前 ${reminder / 60} 小时"
    else -> "提前 $reminder 分钟"
}

/** 事件基准时间（全天 09:00，其余 start）减去提醒分钟数；本地时区。 */
fun reminderAt(event: Event): Long? {
    val minutes = normalizeReminder(event.reminder) ?: return null
    val baseTime = if (event.allDay) String.format(Locale.US, "%02d:00", ALL_DAY_REMINDER_HOUR) else event.start
    val base = localMillis(event.date, baseTime) ?: return null
    return base - minutes * 60_000L
}

/* ---------- JSON 读取助手 ---------- */

internal fun JSONObject.rawValue(key: String): Any? = if (has(key)) opt(key) else null

internal fun valueToString(value: Any?): String = when (value) {
    null, JSONObject.NULL -> ""
    is String -> value
    else -> value.toString()
}

internal fun JSONObject.text(key: String): String = valueToString(rawValue(key))

internal fun valueToDouble(value: Any?): Double = when (value) {
    null, JSONObject.NULL -> Double.NaN
    is Number -> value.toDouble()
    is String -> {
        val trimmed = value.trim()
        if (trimmed.isEmpty()) 0.0 else trimmed.toDoubleOrNull() ?: Double.NaN
    }
    is Boolean -> if (value) 1.0 else 0.0
    else -> Double.NaN
}

internal fun JSONObject.num(key: String): Double = valueToDouble(rawValue(key))

internal fun JSONObject.bool(key: String): Boolean = when (val value = rawValue(key)) {
    is Boolean -> value
    is Number -> value.toDouble() != 0.0
    is String -> value.isNotEmpty()
    else -> false
}

internal fun JSONObject.notFalse(key: String): Boolean = rawValue(key) != false

internal fun trimText(value: Any?, max: Int): String = valueToString(value).trim().take(max)

internal fun nullableString(value: Any?): String? = when (value) {
    null, JSONObject.NULL -> null
    is String -> value
    else -> value.toString()
}

internal fun nullableLong(value: Any?): Long? = when (value) {
    null, JSONObject.NULL -> null
    is Number -> value.toLong()
    is String -> value.trim().toLongOrNull() ?: value.trim().toDoubleOrNull()?.toLong()
    else -> null
}

internal fun nullableInt(value: Any?): Int? = when (value) {
    null, JSONObject.NULL -> null
    is Number -> value.toInt()
    is String -> value.trim().toIntOrNull()
    else -> null
}

internal fun nullableDouble(value: Any?): Double? = when (value) {
    null, JSONObject.NULL -> null
    is Number -> value.toDouble()
    is String -> value.trim().toDoubleOrNull()
    else -> null
}

/* ---------- 规范化（与 model.js 等价） ---------- */

fun normalizePlace(raw: Any?): Place? {
    val source = raw as? JSONObject ?: return null
    val latitude = nullableDouble(source.rawValue("latitude")) ?: return null
    val longitude = nullableDouble(source.rawValue("longitude")) ?: return null
    if (!latitude.isFinite() || !longitude.isFinite()) return null
    if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) return null
    val name = source.text("name").trim().take(40).ifBlank { "当前位置" }
    return Place(name, latitude, longitude, auto = source.optBoolean("auto", false))
}

fun normalizeAiSettings(raw: Any?): AiSettings {
    // 与 iOS 一致：缺失 ai 字段时采用默认接口与模型；显式写入的空串保留为「未配置」。
    val source = raw as? JSONObject ?: return AiSettings()
    var baseUrl = source.text("baseUrl").trim().take(300)
    if (baseUrl.isNotEmpty() && !Regex("^https?://", RegexOption.IGNORE_CASE).containsMatchIn(baseUrl)) baseUrl = ""
    baseUrl = baseUrl.trimEnd('/')
    return AiSettings(
        baseUrl = baseUrl,
        model = source.text("model").trim().take(80),
        apiKey = source.text("apiKey").trim().take(300),
    )
}

fun normalizeNoteTags(value: Any?): List<String> {
    val raw: List<Any?> = when (value) {
        is JSONArray -> (0 until value.length()).map { value.opt(it) }
        is List<*> -> value
        null, JSONObject.NULL -> valueToString(null).split(Regex("[\\s,，;；]+"))
        else -> valueToString(value).split(Regex("[\\s,，;；]+"))
    }
    val tags = mutableListOf<String>()
    for (item in raw) {
        val tag = valueToString(item).trim().replace(Regex("^#+"), "").trim().take(24)
        if (tag.isEmpty()) continue
        if (tags.any { it.lowercase(Locale.ROOT) == tag.lowercase(Locale.ROOT) }) continue
        tags.add(tag)
        if (tags.size >= NOTE_TAG_MAX) break
    }
    return tags
}

private fun normalizeAttachment(raw: Any?): Attachment? {
    val source = raw as? JSONObject ?: return null
    val id = source.text("id").trim().take(80)
    if (id.isEmpty()) return null
    val type = source.text("type").trim().take(100).ifEmpty { "application/octet-stream" }
    val size = source.num("size").let { if (it.isFinite() && it > 0) Math.round(it) else 0L }
    val createdAt = source.num("createdAt").let { if (it.isFinite()) it.toLong() else System.currentTimeMillis() }
    return Attachment(
        id = id,
        type = type,
        name = source.text("name").trim().take(120).ifEmpty { "未命名文件" },
        size = size,
        kind = if (Regex("^image/", RegexOption.IGNORE_CASE).containsMatchIn(type)) "image" else "file",
        createdAt = createdAt,
    )
}

fun normalizeTask(raw: Any?): Task? {
    val source = raw as? JSONObject ?: return null
    val title = source.text("title").trim().take(80)
    if (title.isEmpty()) return null
    var startDate = source.text("startDate").takeIf { isValidDate(it) }
    var endDate = source.text("endDate").takeIf { isValidDate(it) }
    if (startDate != null && endDate == null) endDate = startDate
    if (startDate == null && endDate != null) startDate = endDate
    if (startDate != null && endDate != null && endDate < startDate) endDate = startDate
    val completedAt = source.num("completedAt").let { if (it.isFinite() && it > 0) Math.round(it) else null }
    return Task(
        id = source.text("id").takeIf { it.isNotEmpty() }?.take(80) ?: uid("task"),
        title = title,
        done = source.bool("done"),
        completedAt = completedAt,
        startDate = startDate,
        endDate = endDate,
    )
}

/** 读取项目位置：坐标必须有限且在经纬度范围内，否则整体丢弃为 null；旧数据无此字段同样为 null。 */
fun normalizeProjectLocation(raw: Any?): ProjectLocation? {
    val source = raw as? JSONObject ?: return null
    val latitude = nullableDouble(source.rawValue("latitude")) ?: return null
    val longitude = nullableDouble(source.rawValue("longitude")) ?: return null
    if (!latitude.isFinite() || !longitude.isFinite()) return null
    if (latitude < -90.0 || latitude > 90.0 || longitude < -180.0 || longitude > 180.0) return null
    val address = source.text("address").trim().take(120)
    val capturedAt = (nullableLong(source.rawValue("capturedAt")) ?: 0L).coerceAtLeast(0L)
    return ProjectLocation(
        latitude = latitude,
        longitude = longitude,
        address = address,
        capturedAt = capturedAt,
    )
}

fun normalizeProject(raw: Any?): Project? {
    val source = raw as? JSONObject ?: return null
    val name = source.text("name").trim().take(60)
    if (name.isEmpty()) return null
    val color = source.text("color").takeIf { Regex("^#[0-9a-fA-F]{6}$").matches(it) } ?: PROJECT_COLORS[0]
    val status = source.text("status").takeIf { PROJECT_STATUS.containsKey(it) } ?: "active"
    val startDate = source.text("startDate").takeIf { isValidDate(it) } ?: todayStr()
    var endDate = source.text("endDate").takeIf { isValidDate(it) } ?: addDays(startDate, 30)
    if (diffDays(startDate, endDate) < 0) endDate = startDate
    val tasks = (source.optJSONArray("tasks") ?: JSONArray()).let { arr ->
        (0 until arr.length()).mapNotNull { normalizeTask(arr.opt(it)) }.take(80)
    }
    val createdAt = source.num("createdAt").let { if (it.isFinite()) it.toLong() else System.currentTimeMillis() }
    val budget = roundMoney(clampNumber(source.num("budget"), 0.0, 0.0))
    val location = normalizeProjectLocation(source.opt("location"))
    return Project(
        id = source.text("id").takeIf { it.isNotEmpty() }?.take(80) ?: uid("p"),
        name = name,
        description = source.text("description").trim().take(300),
        color = color,
        status = status,
        budget = budget,
        startDate = startDate,
        endDate = endDate,
        tasks = tasks,
        createdAt = createdAt,
        location = location,
    )
}

fun normalizeEvent(raw: Any?, validProjectIds: Set<String>): Event? {
    val source = raw as? JSONObject ?: return null
    val title = source.text("title").trim().take(80)
    val date = source.text("date")
    if (title.isEmpty() || !isValidDate(date)) return null
    val allDay = source.bool("allDay")
    var start = source.text("start").takeIf { isValidTime(it) } ?: "09:00"
    var end = source.text("end").takeIf { isValidTime(it) } ?: "10:00"
    if (allDay) {
        start = "00:00"
        end = "23:59"
    } else if (end <= start) {
        end = addMinutesToTime(start, 60)
    }
    val projectId = source.text("projectId").takeIf { it.isNotEmpty() && validProjectIds.contains(it) }
    val completedAt = source.num("completedAt").let { if (it.isFinite() && it > 0) Math.round(it) else null }
    val createdAt = source.num("createdAt").let { if (it.isFinite()) it.toLong() else System.currentTimeMillis() }
    return Event(
        id = source.text("id").takeIf { it.isNotEmpty() }?.take(80) ?: uid("e"),
        title = title,
        date = date,
        start = start,
        end = end,
        allDay = allDay,
        reminder = normalizeReminder(source.rawValue("reminder")),
        projectId = projectId,
        note = source.text("note").trim().take(600),
        done = source.bool("done"),
        completedAt = completedAt,
        createdAt = createdAt,
    )
}

fun normalizeTransaction(raw: Any?, validProjectIds: Set<String>): Transaction? {
    val source = raw as? JSONObject ?: return null
    val type = source.text("type")
    if (type != "expense" && type != "income") return null
    val amount = roundMoney(source.num("amount"))
    if (!amount.isFinite() || amount <= 0) return null
    val date = source.text("date")
    if (!isValidDate(date)) return null
    val categories = if (type == "income") INCOME_CATEGORIES else EXPENSE_CATEGORIES
    val rawCategory = source.text("category")
    val category = rawCategory.takeIf { categories.contains(it) } ?: categories.last()
    val projectId = source.text("projectId").takeIf { it.isNotEmpty() && validProjectIds.contains(it) }
    val createdAt = source.num("createdAt").let { if (it.isFinite()) it.toLong() else System.currentTimeMillis() }
    val attachments = (source.optJSONArray("attachments") ?: JSONArray()).let { arr ->
        (0 until arr.length()).mapNotNull { normalizeAttachment(arr.opt(it)) }.take(TRANSACTION_ATTACHMENT_MAX)
    }
    return Transaction(
        id = source.text("id").takeIf { it.isNotEmpty() }?.take(80) ?: uid("t"),
        type = type,
        amount = amount,
        category = category,
        date = date,
        projectId = projectId,
        tags = normalizeNoteTags(source.rawValue("tags")),
        note = source.text("note").trim().take(200),
        attachments = attachments,
        createdAt = createdAt,
    )
}

fun normalizeNote(raw: Any?): Note? {
    val source = raw as? JSONObject ?: return null
    val title = source.text("title").trim().take(NOTE_MAX_TITLE)
    val content = source.text("content").replace(Regex("\\r\\n?"), "\n").take(NOTE_MAX_CONTENT)
    if (title.isEmpty() && content.trim().isEmpty()) return null
    val now = System.currentTimeMillis()
    val createdAt = source.num("createdAt").let { if (it.isFinite()) it.toLong() else now }
    val updatedAt = source.num("updatedAt").let { if (it.isFinite()) it.toLong() else createdAt }
    val attachments = (source.optJSONArray("attachments") ?: JSONArray()).let { arr ->
        (0 until arr.length()).mapNotNull { normalizeAttachment(arr.opt(it)) }.take(NOTE_ATTACHMENT_MAX)
    }
    return Note(
        id = source.text("id").takeIf { it.isNotEmpty() }?.take(80) ?: uid("n"),
        title = title.ifEmpty { "未命名笔记" },
        content = content,
        collection = source.text("collection").trim().take(40),
        projectId = source.text("projectId").trim().take(80),
        tags = normalizeNoteTags(source.rawValue("tags")),
        attachments = attachments,
        pinned = source.bool("pinned"),
        createdAt = createdAt,
        updatedAt = max(updatedAt, createdAt),
    )
}

/* ---------- 同步元数据 ---------- */

private val SYNC_KINDS = listOf("projects", "events", "transactions", "notes")
private val SYNC_KIND_PREFIX = mapOf("projects" to "p", "events" to "e", "transactions" to "t", "notes" to "n")

fun syncKey(kind: String, id: String): String = "${SYNC_KIND_PREFIX[kind] ?: "x"}:$id"

private fun normalizeTimestampMap(raw: Any?, allowZero: Boolean): MutableMap<String, Long> {
    val out = LinkedHashMap<String, Long>()
    val source = raw as? JSONObject ?: return out
    val keys = source.keys()
    while (keys.hasNext()) {
        val key = keys.next()
        if (key.isEmpty() || key.length > 160) continue
        val value = valueToDouble(source.opt(key))
        if (!value.isFinite() || value < 0 || (!allowZero && value == 0.0)) continue
        out[key] = Math.round(value)
    }
    return out
}

fun pruneTombstones(tombstones: Map<String, Long>): Map<String, Long> {
    if (tombstones.size <= MAX_TOMBSTONES) return tombstones
    return tombstones.entries.sortedWith(compareByDescending<Map.Entry<String, Long>> { it.value }.thenBy { it.key })
        .take(MAX_TOMBSTONES)
        .associate { it.key to it.value }
}

private fun recordCreatedAt(kind: String, record: Any): Long = when (record) {
    is Project -> record.createdAt
    is Event -> record.createdAt
    is Transaction -> record.createdAt
    is Note -> record.createdAt
    else -> 0L
}

/**
 * 补齐 sync 元数据：缺 revision 用 createdAt 兜底；tombstone ≤ 现有 revision 则移除；
 * 墓碑最多 5000 条；settingsUpdatedAt 原样保留（0 表示尚未记录设置变更，由首次设置改动刷新）。
 */
fun ensureSyncState(state: AppState, now: Long = System.currentTimeMillis(), freshSettings: Boolean = false): AppState {
    val revisions = LinkedHashMap<String, Long>()
    revisions.putAll(normalizeTimestampMap(syncMetaToJson(state.sync).opt("revisions"), allowZero = true))
    var tombstones = normalizeTimestampMap(syncMetaToJson(state.sync).opt("tombstones"), allowZero = false).toMutableMap()

    fun visit(kind: String, records: List<Any>) {
        for (record in records) {
            val id = when (record) {
                is Project -> record.id
                is Event -> record.id
                is Transaction -> record.id
                is Note -> record.id
                else -> ""
            }
            if (id.isEmpty()) continue
            val key = syncKey(kind, id)
            if (!revisions.containsKey(key)) revisions[key] = max(0L, recordCreatedAt(kind, record))
            val tomb = tombstones[key]
            if (tomb != null && tomb <= (revisions[key] ?: 0L)) tombstones.remove(key)
        }
    }
    visit("projects", state.projects)
    visit("events", state.events)
    visit("transactions", state.transactions)
    visit("notes", state.notes)

    // revisions 只保留现存记录
    val validKeys = HashSet<String>()
    state.projects.forEach { validKeys.add(syncKey("projects", it.id)) }
    state.events.forEach { validKeys.add(syncKey("events", it.id)) }
    state.transactions.forEach { validKeys.add(syncKey("transactions", it.id)) }
    state.notes.forEach { validKeys.add(syncKey("notes", it.id)) }
    revisions.keys.retainAll(validKeys)

    val settingsUpdatedAt = max(0L, state.sync.settingsUpdatedAt)
    return state.copy(
        sync = SyncMeta(
            revisions = revisions.toMap(),
            tombstones = pruneTombstones(tombstones),
            settingsUpdatedAt = settingsUpdatedAt,
        ),
    )
}

fun normalizeState(raw: JSONObject?, now: Long = System.currentTimeMillis()): AppState {
    val source = raw ?: JSONObject()
    val projects = (source.optJSONArray("projects") ?: JSONArray()).let { arr ->
        (0 until arr.length()).mapNotNull { normalizeProject(arr.opt(it)) }
    }
    val projectIds = projects.map { it.id }.toSet()
    val events = (source.optJSONArray("events") ?: JSONArray()).let { arr ->
        (0 until arr.length()).mapNotNull { normalizeEvent(arr.opt(it), projectIds) }
    }
    val transactions = (source.optJSONArray("transactions") ?: JSONArray()).let { arr ->
        (0 until arr.length()).mapNotNull { normalizeTransaction(arr.opt(it), projectIds) }
    }
    val notes = (source.optJSONArray("notes") ?: JSONArray()).let { arr ->
        (0 until arr.length()).mapNotNull { normalizeNote(arr.opt(it)) }
            .map { if (it.projectId.isNotEmpty() && !projectIds.contains(it.projectId)) it.copy(projectId = "") else it }
    }
    val settingsSource = source.optJSONObject("settings") ?: JSONObject()
    val defaultReminder = if (settingsSource.has("defaultReminder")) {
        normalizeReminder(settingsSource.rawValue("defaultReminder"))
    } else {
        15
    }
    val settings = Settings(
        monthlyBudget = roundMoney(clampNumber(settingsSource.num("monthlyBudget"), 0.0, 6500.0)),
        theme = if (settingsSource.text("theme") == "dark") "dark" else "light",
        defaultReminder = defaultReminder,
        desktopNotify = settingsSource.notFalse("desktopNotify"),
        reminderSound = settingsSource.notFalse("reminderSound"),
        weather = normalizePlace(settingsSource.rawValue("weather")),
        ai = normalizeAiSettings(settingsSource.rawValue("ai")),
    )
    val sync = parseSyncMeta(source.optJSONObject("sync"))
    val state = AppState(
        version = 1,
        settings = settings,
        projects = projects,
        events = events,
        transactions = transactions,
        notes = notes,
        sync = sync,
    )
    return ensureSyncState(state, now)
}

private fun parseSyncMeta(raw: JSONObject?): SyncMeta {
    val source = raw ?: return SyncMeta()
    val revisions = normalizeTimestampMap(source.opt("revisions"), allowZero = true).toMap()
    val tombstones = normalizeTimestampMap(source.opt("tombstones"), allowZero = false).toMap()
    val settingsUpdatedAt = Math.round(valueToDouble(if (source.has("settingsUpdatedAt")) source.opt("settingsUpdatedAt") else null)
        .let { if (it.isFinite() && it > 0) it else 0.0 })
    return SyncMeta(revisions = revisions, tombstones = tombstones, settingsUpdatedAt = settingsUpdatedAt)
}

fun parseImportedState(raw: JSONObject): AppState {
    if (!raw.has("projects") || raw.optJSONArray("projects") == null ||
        !raw.has("events") || raw.optJSONArray("events") == null ||
        !raw.has("transactions") || raw.optJSONArray("transactions") == null
    ) {
        throw IllegalArgumentException("备份缺少项目、日程或账目数据。")
    }
    return normalizeState(raw)
}

fun emptyState(
    monthlyBudget: Double = 0.0,
    theme: String = "light",
    now: Long = System.currentTimeMillis(),
): AppState {
    val settings = Settings(
        monthlyBudget = roundMoney(clampNumber(monthlyBudget, 0.0, 0.0)),
        theme = if (theme == "dark") "dark" else "light",
        defaultReminder = 15,
        desktopNotify = true,
        reminderSound = true,
        weather = null,
        ai = AiSettings(),
    )
    return normalizeState(JSONObject().put("settings", settingsToJson(settings)), now)
}

/* ---------- 序列化 ---------- */

private fun placeToJson(place: Place?): Any = if (place == null) JSONObject.NULL else JSONObject()
    .put("name", place.name)
    .put("latitude", place.latitude)
    .put("longitude", place.longitude)
    .apply { if (place.auto) put("auto", true) }

private fun aiSettingsToJson(ai: AiSettings, includeApiKey: Boolean = true): JSONObject {
    val o = JSONObject().put("baseUrl", ai.baseUrl).put("model", ai.model)
    if (includeApiKey) o.put("apiKey", ai.apiKey)
    return o
}

fun settingsToJson(settings: Settings): JSONObject = JSONObject()
    .put("monthlyBudget", settings.monthlyBudget)
    .put("theme", settings.theme)
    .put("defaultReminder", settings.defaultReminder?.let { it as Any } ?: JSONObject.NULL)
    .put("desktopNotify", settings.desktopNotify)
    .put("reminderSound", settings.reminderSound)
    .put("weather", placeToJson(settings.weather))
    .put("ai", aiSettingsToJson(settings.ai))

fun syncSettingsToJson(settings: Settings): JSONObject = JSONObject()
    .put("monthlyBudget", settings.monthlyBudget)
    .put("theme", settings.theme)
    .put("defaultReminder", settings.defaultReminder?.let { it as Any } ?: JSONObject.NULL)
    .put("desktopNotify", settings.desktopNotify)
    .put("reminderSound", settings.reminderSound)
    .put("ai", aiSettingsToJson(settings.ai, includeApiKey = false))

fun applySyncSettings(local: Settings, incoming: JSONObject?): Settings {
    if (incoming == null) return local
    var next = local
    if (incoming.has("monthlyBudget") && incoming.opt("monthlyBudget") != JSONObject.NULL) {
        next = next.copy(monthlyBudget = roundMoney(clampNumber(incoming.num("monthlyBudget"), 0.0, 6500.0)))
    }
    if (incoming.has("theme") && incoming.opt("theme") != JSONObject.NULL) {
        next = next.copy(theme = if (incoming.text("theme") == "dark") "dark" else "light")
    }
    if (incoming.has("defaultReminder")) {
        next = next.copy(defaultReminder = normalizeReminder(incoming.rawValue("defaultReminder")))
    }
    if (incoming.has("desktopNotify") && incoming.opt("desktopNotify") != JSONObject.NULL) {
        next = next.copy(desktopNotify = incoming.notFalse("desktopNotify"))
    }
    if (incoming.has("reminderSound") && incoming.opt("reminderSound") != JSONObject.NULL) {
        next = next.copy(reminderSound = incoming.notFalse("reminderSound"))
    }
    val aiIncoming = incoming.optJSONObject("ai")
    if (aiIncoming != null) {
        val localAi = next.ai
        val baseUrl = when (val value = aiIncoming.rawValue("baseUrl")) {
            is String -> value
            else -> localAi.baseUrl
        }
        val model = when (val value = aiIncoming.rawValue("model")) {
            is String -> value
            else -> localAi.model
        }
        next = next.copy(
            ai = normalizeAiSettings(
                JSONObject().put("baseUrl", baseUrl).put("model", model).put("apiKey", localAi.apiKey),
            ),
        )
    }
    // API Key 与天气位置始终是本机设置
    return next.copy(weather = local.weather, ai = next.ai.copy(apiKey = local.ai.apiKey))
}

fun syncMetaToJson(sync: SyncMeta): JSONObject {
    val revisions = JSONObject()
    sync.revisions.toSortedMap().forEach { (k, v) -> revisions.put(k, v) }
    val tombstones = JSONObject()
    sync.tombstones.toSortedMap().forEach { (k, v) -> tombstones.put(k, v) }
    return JSONObject()
        .put("revisions", revisions)
        .put("tombstones", tombstones)
        .put("settingsUpdatedAt", sync.settingsUpdatedAt)
}

fun taskToJson(task: Task): JSONObject = JSONObject()
    .put("id", task.id)
    .put("title", task.title)
    .put("done", task.done)
    .put("completedAt", task.completedAt?.let { it as Any } ?: JSONObject.NULL)
    .put("startDate", task.startDate?.let { it as Any } ?: JSONObject.NULL)
    .put("endDate", task.endDate?.let { it as Any } ?: JSONObject.NULL)

fun projectLocationToJson(location: ProjectLocation): JSONObject = JSONObject()
    .put("latitude", location.latitude)
    .put("longitude", location.longitude)
    .put("address", location.address.trim().take(120))
    .put("capturedAt", location.capturedAt.coerceAtLeast(0L))

fun projectToJson(p: Project): JSONObject {
    val tasks = JSONArray()
    p.tasks.forEach { tasks.put(taskToJson(it)) }
    return JSONObject()
        .put("id", p.id)
        .put("name", p.name)
        .put("description", p.description)
        .put("color", p.color)
        .put("status", p.status)
        .put("budget", p.budget)
        .put("startDate", p.startDate)
        .put("endDate", p.endDate)
        .put("tasks", tasks)
        .put("createdAt", p.createdAt)
        .put("location", p.location?.let { projectLocationToJson(it) } ?: JSONObject.NULL)
}

fun eventToJson(e: Event): JSONObject = JSONObject()
    .put("id", e.id)
    .put("title", e.title)
    .put("date", e.date)
    .put("start", e.start)
    .put("end", e.end)
    .put("allDay", e.allDay)
    .put("reminder", e.reminder?.let { it as Any } ?: JSONObject.NULL)
    .put("projectId", e.projectId?.let { it as Any } ?: JSONObject.NULL)
    .put("note", e.note)
    .put("done", e.done)
    .put("completedAt", e.completedAt?.let { it as Any } ?: JSONObject.NULL)
    .put("createdAt", e.createdAt)

fun transactionToJson(t: Transaction): JSONObject {
    val tags = JSONArray()
    t.tags.forEach { tags.put(it) }
    val attachments = JSONArray()
    t.attachments.forEach { attachments.put(attachmentToJson(it)) }
    return JSONObject()
        .put("id", t.id)
        .put("type", t.type)
        .put("amount", t.amount)
        .put("category", t.category)
        .put("projectId", t.projectId?.let { it as Any } ?: JSONObject.NULL)
        .put("tags", tags)
        .put("date", t.date)
        .put("note", t.note)
        .put("attachments", attachments)
        .put("createdAt", t.createdAt)
}

fun attachmentToJson(a: Attachment): JSONObject = JSONObject()
    .put("id", a.id)
    .put("name", a.name)
    .put("type", a.type)
    .put("size", a.size)
    .put("kind", a.kind)
    .put("createdAt", a.createdAt)

fun noteToJson(n: Note): JSONObject {
    val tags = JSONArray()
    n.tags.forEach { tags.put(it) }
    val attachments = JSONArray()
    n.attachments.forEach { attachments.put(attachmentToJson(it)) }
    return JSONObject()
        .put("id", n.id)
        .put("title", n.title)
        .put("content", n.content)
        .put("collection", n.collection)
        .put("projectId", n.projectId)
        .put("tags", tags)
        .put("attachments", attachments)
        .put("pinned", n.pinned)
        .put("createdAt", n.createdAt)
        .put("updatedAt", n.updatedAt)
}

fun stateToJson(state: AppState): JSONObject {
    val projects = JSONArray(); state.projects.forEach { projects.put(projectToJson(it)) }
    val events = JSONArray(); state.events.forEach { events.put(eventToJson(it)) }
    val transactions = JSONArray(); state.transactions.forEach { transactions.put(transactionToJson(it)) }
    val notes = JSONArray(); state.notes.forEach { notes.put(noteToJson(it)) }
    return JSONObject()
        .put("version", state.version)
        .put("settings", settingsToJson(state.settings))
        .put("projects", projects)
        .put("events", events)
        .put("transactions", transactions)
        .put("notes", notes)
        .put("sync", syncMetaToJson(state.sync))
}

/** 同步上传格式：settings 仅可同步子集；files 为空对象。 */
fun stateToSyncPayload(state: AppState): JSONObject {
    val projects = JSONArray(); state.projects.forEach { projects.put(projectToJson(it)) }
    val events = JSONArray(); state.events.forEach { events.put(eventToJson(it)) }
    val transactions = JSONArray(); state.transactions.forEach { transactions.put(transactionToJson(it)) }
    val notes = JSONArray(); state.notes.forEach { notes.put(noteToJson(it)) }
    val syncState = JSONObject()
        .put("projects", projects)
        .put("events", events)
        .put("transactions", transactions)
        .put("notes", notes)
        .put("settings", syncSettingsToJson(state.settings))
        .put("sync", syncMetaToJson(state.sync))
    return syncState
}

/** 应用服务器合并后的 state：可同步设置 + AI baseUrl/model，保留本机 apiKey 与天气。 */
fun applyMergedState(local: AppState, mergedRaw: JSONObject, now: Long = System.currentTimeMillis()): AppState {
    val normalized = normalizeState(mergedRaw, now)
    val incomingSettings = mergedRaw.optJSONObject("settings")
    val settings = applySyncSettings(local.settings, incomingSettings)
    return normalized.copy(
        settings = settings.copy(
            weather = local.settings.weather,
            ai = settings.ai.copy(apiKey = local.settings.ai.apiKey),
        ),
    )
}

/* ---------- 稳定序列化与快照 ---------- */

fun stableStringify(value: Any?): String = when (value) {
    null, JSONObject.NULL -> "null"
    is JSONObject -> {
        val keys = value.keys().asSequence().toList().sorted()
        keys.joinToString(prefix = "{", postfix = "}", separator = ",") { key ->
            JSONObject.quote(key) + ":" + stableStringify(value.opt(key))
        }
    }
    is JSONArray -> (0 until value.length()).joinToString(prefix = "[", postfix = "]", separator = ",") {
        stableStringify(value.opt(it))
    }
    is String -> JSONObject.quote(value)
    is Boolean -> value.toString()
    is Number -> numberToJsonString(value)
    else -> JSONObject.quote(value.toString())
}

private fun numberToJsonString(value: Number): String {
    val d = value.toDouble()
    if (d.isFinite() && d == Math.floor(d) && abs(d) < 1e15) return d.toLong().toString()
    return d.toString()
}

data class SyncSnapshot(
    val records: Map<String, String>,
    val settings: String,
)

fun captureSyncSnapshot(state: AppState): SyncSnapshot {
    val records = LinkedHashMap<String, String>()
    state.projects.forEach { records[syncKey("projects", it.id)] = stableStringify(projectToJson(it)) }
    state.events.forEach { records[syncKey("events", it.id)] = stableStringify(eventToJson(it)) }
    state.transactions.forEach { records[syncKey("transactions", it.id)] = stableStringify(transactionToJson(it)) }
    state.notes.forEach { records[syncKey("notes", it.id)] = stableStringify(noteToJson(it)) }
    val settings = stableStringify(syncSettingsToJson(state.settings))
    return SyncSnapshot(records, settings)
}

/**
 * 对比旧快照刷新修订号：新增/修改记录 → revision=now；删除 → 删 revision、写 tombstone=now；
 * 可同步设置变化 → settingsUpdatedAt=now。返回 (状态, 新快照)。
 */
fun stampStateChanges(
    state: AppState,
    previous: SyncSnapshot?,
    now: Long = System.currentTimeMillis(),
): Pair<AppState, SyncSnapshot> {
    val ensured = ensureSyncState(state, now, freshSettings = false)
    val revisions = ensured.sync.revisions.toMutableMap()
    val tombstones = ensured.sync.tombstones.toMutableMap()
    val current = captureSyncSnapshot(ensured)
    val curRecords = current.records
    val prevRecords = previous?.records

    val curKeys = curRecords.keys
    for (key in curKeys) {
        val prevSig = prevRecords?.get(key)
        if (prevRecords == null || prevSig == null || prevSig != curRecords[key]) {
            revisions[key] = now
            // 只有墓碑不晚于新修订号时才清除；跨越时钟偏差的删除仍应优先。
            if ((tombstones[key] ?: 0L) <= now) tombstones.remove(key)
        } else if (!revisions.containsKey(key)) {
            revisions[key] = now
        }
    }
    if (prevRecords != null) {
        for (key in prevRecords.keys) {
            if (curRecords.containsKey(key)) continue
            revisions.remove(key)
            tombstones[key] = now
        }
    }
    var settingsUpdatedAt = ensured.sync.settingsUpdatedAt
    if (prevRecords != null && previous.settings != current.settings) {
        settingsUpdatedAt = now
    }
    val nextSync = SyncMeta(
        revisions = revisions.toMap(),
        tombstones = pruneTombstones(tombstones),
        settingsUpdatedAt = settingsUpdatedAt,
    )
    return ensured.copy(sync = nextSync) to current
}

/* ---------- 派生数据 ---------- */

fun categoryForType(type: String): List<String> =
    if (type == "income") INCOME_CATEGORIES else EXPENSE_CATEGORIES

fun projectSpent(projectId: String, transactions: List<Transaction>): Double =
    roundMoney(transactions.filter { it.projectId == projectId && it.type == "expense" }.sumOf { it.amount })

fun projectProgress(project: Project): Float {
    if (project.tasks.isEmpty()) return 0f
    return project.tasks.count { it.done }.toFloat() / project.tasks.size.toFloat()
}

fun noteCollectionLabel(note: Note): String = note.collection.ifBlank { "未分类" }

fun noteExcerpt(note: Note, max: Int = 140): String {
    val text = note.content
        .replace(Regex("```[\\s\\S]*?```"), " ")
        .replace(Regex("!\\[[^\\]]*\\]\\([^)]*\\)"), " ")
        .replace(Regex("\\[([^\\]]+)\\]\\([^)]*\\)"), "$1")
        .replace(Regex("^#{1,6}\\s+", RegexOption.MULTILINE), "")
        .replace(Regex("^\\s*(?:[-*+]|\\d+\\.)\\s+", RegexOption.MULTILINE), "")
        .replace(Regex("^>\\s?", RegexOption.MULTILINE), "")
        .replace(Regex("[*_~`]"), "")
        .replace(Regex("\\s+"), " ")
        .trim()
    return if (text.length > max) text.take(max).trimEnd() + "…" else text
}

fun noteWordCount(note: Note): Int = note.content.replace(Regex("\\s+"), "").length

data class MonthSummary(
    val expense: Double,
    val income: Double,
    val budget: Double,
    val remaining: Double,
    val overBudget: Boolean,
)

fun monthSummary(state: AppState, month: String): MonthSummary {
    val list = state.transactions.filter { monthKey(it.date) == month }
    val expense = roundMoney(list.filter { it.type == "expense" }.sumOf { it.amount })
    val income = roundMoney(list.filter { it.type == "income" }.sumOf { it.amount })
    val budget = state.settings.monthlyBudget
    return MonthSummary(expense, income, budget, roundMoney(budget - expense), expense > budget)
}

data class CategorySlice(val name: String, val amount: Double, val ratio: Float)

fun expenseBreakdown(transactions: List<Transaction>, month: String, limit: Int = 5): List<CategorySlice> {
    val list = transactions.filter { it.type == "expense" && monthKey(it.date) == month }
    val total = list.sumOf { it.amount }
    if (total <= 0) return emptyList()
    return list.groupBy { it.category }
        .map { (name, items) -> name to roundMoney(items.sumOf { it.amount }) }
        .sortedWith(compareByDescending<Pair<String, Double>> { it.second }.thenBy { it.first })
        .take(limit)
        .map { (name, amount) -> CategorySlice(name, amount, (amount / total).toFloat()) }
}

fun upcomingEvents(events: List<Event>, today: String): List<Event> =
    events.filter { !it.done && it.date >= today }
        .sortedWith(compareBy<Event> { it.date }.thenBy { if (it.allDay) "00:00" else it.start })

fun eventsForDate(events: List<Event>, date: String): List<Event> =
    events.filter { it.date == date }.sortedWith(compareBy<Event> { it.allDay }.thenBy { it.start }.thenBy { it.createdAt })

/* ---------- 派生日程（事件 + 项目待办，不改写 events、不写持久化） ---------- */

/**
 * 派生到日程里的一条安排。
 * 事件保持原字段语义；带日期的项目任务在 startDate..endDate 的每一天各派生一条
 * （任务恒为全天、无提醒），提醒逻辑仍只针对 events。
 */
data class ScheduleItem(
    val kind: String,
    val id: String,
    val date: String,
    val title: String,
    val allDay: Boolean,
    val start: String,
    val end: String,
    val reminder: Int?,
    val projectId: String?,
    val note: String,
    val done: Boolean,
    val completedAt: Long?,
    val createdAt: Long,
    val eventId: String?,
    val taskId: String?,
) {
    val isTask: Boolean get() = kind == "task"
    val isEvent: Boolean get() = kind == "event"
}

/** 任务在日程中占用的日期区间（含首尾；只填一端按单日；反向区间收敛为开始日）。 */
private fun taskDateBounds(task: Task): Pair<String, String>? {
    val start = task.startDate?.takeIf { isValidDate(it) }
    val end = task.endDate?.takeIf { isValidDate(it) }
    if (start == null && end == null) return null
    val first = start ?: end!!
    val last = end ?: first
    return first to (if (last < first) first else last)
}

private fun scheduleGroup(item: ScheduleItem): Int = when {
    item.kind == "task" -> 1
    item.allDay -> 0
    else -> 2
}

/** 全天事件组 0、任务组 1、定时事件组 2；组内按标题本地化比较/时间排序，再按 id。 */
private fun compareSchedule(a: ScheduleItem, b: ScheduleItem, collator: Collator): Int {
    val group = scheduleGroup(a) - scheduleGroup(b)
    if (group != 0) return group
    if (scheduleGroup(a) == 2) {
        val time = a.start.compareTo(b.start)
        if (time != 0) return time
        val title = collator.compare(a.title, b.title)
        if (title != 0) return title
        return a.id.compareTo(b.id)
    }
    val title = collator.compare(a.title, b.title)
    if (title != 0) return title
    return a.id.compareTo(b.id)
}

/**
 * 某一天的安排：事件（date 相同）+ 带日期项目任务（区间内每天一次）。
 * 不修改任何原始数据，云端/导入导出/旧数据自动生效。
 */
private fun scheduleOnWith(state: AppState, date: String, collator: Collator): List<ScheduleItem> {
    val items = mutableListOf<ScheduleItem>()
    for (event in state.events) {
        if (event.date != date) continue
        items.add(
            ScheduleItem(
                kind = "event",
                id = event.id,
                date = event.date,
                title = event.title,
                allDay = event.allDay,
                start = event.start,
                end = event.end,
                reminder = event.reminder,
                projectId = event.projectId,
                note = event.note,
                done = event.done,
                completedAt = event.completedAt,
                createdAt = event.createdAt,
                eventId = event.id,
                taskId = null,
            ),
        )
    }
    for (project in state.projects) {
        for (task in project.tasks) {
            val bounds = taskDateBounds(task) ?: continue
            if (date < bounds.first || date > bounds.second) continue
            items.add(
                ScheduleItem(
                    kind = "task",
                    id = "task:${project.id}:${task.id}",
                    date = date,
                    title = task.title,
                    allDay = true,
                    start = "00:00",
                    end = "23:59",
                    reminder = null,
                    projectId = project.id,
                    note = "",
                    done = task.done,
                    completedAt = task.completedAt,
                    createdAt = project.createdAt,
                    eventId = null,
                    taskId = task.id,
                ),
            )
        }
    }
    return items.sortedWith(Comparator { a, b -> compareSchedule(a, b, collator) })
}

fun scheduleOn(state: AppState, date: String): List<ScheduleItem> =
    scheduleOnWith(state, date, Collator.getInstance(Locale.CHINA))

/**
 * 接下来 [days] 天（不含今天）的行程：事件逐条，任务在窗口内按首次出现日只列一次，
 * 已完成的条目不进入「即将到来」；按日期、再按 schedule 排序。
 */
fun scheduleUpcoming(state: AppState, today: String, days: Int = 7): List<ScheduleItem> {
    if (!isValidDate(today)) return emptyList()
    val lastDate = addDays(today, days)
    val collator = Collator.getInstance(Locale.CHINA)
    val seenTasks = mutableSetOf<String>()
    val items = mutableListOf<ScheduleItem>()
    var cursor = addDays(today, 1)
    while (cursor <= lastDate) {
        for (item in scheduleOnWith(state, cursor, collator)) {
            if (item.done) continue
            if (item.isTask) {
                val key = "${item.projectId}:${item.taskId}"
                if (!seenTasks.add(key)) continue
            }
            items.add(item)
        }
        cursor = addDays(cursor, 1)
    }
    return items.sortedWith(Comparator { a, b ->
        val byDate = a.date.compareTo(b.date)
        if (byDate != 0) byDate else compareSchedule(a, b, collator)
    })
}

fun transactionsForDate(transactions: List<Transaction>, date: String): List<Transaction> =
    transactions.filter { it.date == date }.sortedByDescending { it.createdAt }

fun monthDays(key: String): List<Pair<String, Boolean>> {
    val parts = key.split("-")
    val year = parts.getOrNull(0)?.toIntOrNull() ?: return emptyList()
    val month = parts.getOrNull(1)?.toIntOrNull() ?: return emptyList()
    val first = try { LocalDate.of(year, month, 1) } catch (_: Exception) { return emptyList() }
    val lead = first.dayOfWeek.value - 1
    val start = first.minusDays(lead.toLong())
    val total = lead + first.lengthOfMonth()
    val cells = ((total + 6) / 7) * 7
    return (0 until cells).map { i ->
        val d = start.plusDays(i.toLong())
        d.toString() to (d.monthValue == month)
    }
}

fun weekDates(anchor: String): List<String> {
    val date = parseDate(anchor) ?: return emptyList()
    val monday = date.minusDays((date.dayOfWeek.value - 1).toLong())
    return (0..6).map { monday.plusDays(it.toLong()).toString() }
}

fun nextTaskRange(project: Project): Pair<String, String>? {
    if (!isValidDate(project.startDate) || !isValidDate(project.endDate)) return null
    val startDate = project.startDate
    val projectEnd = project.endDate
    var cursor = startDate
    for (task in project.tasks) {
        if (task.startDate == null && task.endDate == null) continue
        val end = task.endDate ?: task.startDate ?: continue
        val next = addDays(end, 1)
        if (next > cursor) cursor = next
    }
    if (cursor > projectEnd) {
        val tail = addDays(projectEnd, -1)
        cursor = if (tail < startDate) startDate else tail
    }
    val twoDays = addDays(cursor, 1)
    return cursor to (if (twoDays > projectEnd) projectEnd else twoDays)
}

fun autoScheduleTasks(project: Project): Pair<Project, Int> {
    val start = project.startDate.takeIf { isValidDate(it) } ?: return project to 0
    val end = project.endDate.takeIf { isValidDate(it) } ?: return project to 0
    if (end < start) return project to 0
    val tasks = project.tasks.toMutableList()
    val pending = tasks.indices.filter { tasks[it].startDate == null && tasks[it].endDate == null }
        .sortedWith(compareByDescending<Int> { tasks[it].done }.thenBy { it })
    if (pending.isEmpty()) return project to 0
    var latestEnd: String? = null
    for (task in tasks) {
        val boundsEnd = task.endDate ?: task.startDate
        if (boundsEnd != null && (latestEnd == null || boundsEnd > latestEnd!!)) latestEnd = boundsEnd
    }
    var windowStart = start
    if (latestEnd != null) {
        val after = addDays(latestEnd, 1)
        if (after <= end) windowStart = after
    }
    var windowDays = (diffDays(windowStart, end) + 1).toInt()
    if (windowDays < pending.size) {
        windowStart = start
        windowDays = (diffDays(start, end) + 1).toInt()
    }
    val count = pending.size
    pending.forEachIndexed { order, index ->
        if (windowDays >= count) {
            val offset = (order * windowDays) / count
            val nextOffset = ((order + 1) * windowDays) / count
            tasks[index] = tasks[index].copy(
                startDate = addDays(windowStart, offset),
                endDate = addDays(windowStart, max(offset, nextOffset - 1)),
            )
        } else {
            val offset = min(windowDays - 1, (order * windowDays) / count)
            val date = addDays(windowStart, offset)
            tasks[index] = tasks[index].copy(startDate = date, endDate = date)
        }
    }
    return project.copy(tasks = tasks) to count
}

/* ---------- Gantt 布局 ---------- */

data class GanttDay(
    val date: String,
    val index: Int,
    val day: Int,
    val dayOfWeek: Int,
    val isWeekend: Boolean,
    val isToday: Boolean,
    val isMonthStart: Boolean,
)
data class GanttMonth(val key: String, val label: String, val startIndex: Int, val days: Int)
data class GanttWeek(val startIndex: Int, val days: Int, val date: String, val label: String, val dayLabel: String)
data class GanttLayout(
    val start: String,
    val end: String,
    val today: String,
    val totalDays: Int,
    val dayWidth: Float,
    val todayOffset: Int,
    val days: List<GanttDay>,
    val months: List<GanttMonth>,
    val weeks: List<GanttWeek>,
)

fun buildGanttLayout(projects: List<Project>, today: String = todayStr(), zoomDay: Boolean = true): GanttLayout {
    val dayWidth = 30f
    val pad = 3
    val minSpan = 28
    var start: String? = null
    var end: String? = null
    fun includeRange(range: Pair<String, String>?) {
        if (range == null) return
        if (start == null || range.first < start!!) start = range.first
        if (end == null || range.second > end!!) end = range.second
    }
    projects.forEach { p ->
        if (isValidDate(p.startDate) && isValidDate(p.endDate)) {
            includeRange(p.startDate to p.endDate)
            p.tasks.forEach { t ->
                val s = t.startDate ?: t.endDate
                val e = t.endDate ?: t.startDate
                if (s != null && e != null) includeRange(s to e)
            }
        }
    }
    if (start == null || end == null) {
        start = addDays(today, -pad)
        end = addDays(today, 30 + pad)
    }
    var s = addDays(start!!, -pad)
    var e = addDays(end!!, pad)
    if (today < s) s = addDays(today, -pad)
    if (today > e) e = addDays(today, pad)
    if (diffDays(s, e) + 1 < minSpan) e = addDays(s, minSpan - 1)

    val total = (diffDays(s, e) + 1).toInt()
    val days = mutableListOf<GanttDay>()
    val months = mutableListOf<GanttMonth>()
    for (index in 0 until total) {
        val date = addDays(s, index)
        val dow = dayOfWeek(date)
        days.add(
            GanttDay(
                date = date,
                index = index,
                day = date.takeLast(2).toIntOrNull() ?: 1,
                dayOfWeek = dow,
                isWeekend = dow >= 5,
                isToday = date == today,
                isMonthStart = date.endsWith("-01") || index == 0,
            ),
        )
        val k = monthKey(date)
        val last = months.lastOrNull()
        if (last != null && last.key == k) months[months.size - 1] = last.copy(days = last.days + 1)
        else months.add(GanttMonth(k, monthLabel(k), index, 1))
    }
    val weeks = mutableListOf<GanttWeek>()
    for (day in days) {
        if (weeks.isEmpty() || day.dayOfWeek == 0) {
            weeks.add(GanttWeek(day.index, 0, day.date, "", weekdayShort(day.date)))
        }
        val last = weeks.last()
        weeks[weeks.size - 1] = last.copy(days = last.days + 1, label = "${last.date.take(4).toIntOrNull() ?: 0}/${last.date.substring(5, 7).toIntOrNull() ?: 0}/${last.date.takeLast(2).toIntOrNull() ?: 0}".let { "${(last.date.substring(5, 7).toIntOrNull() ?: 0)}/${last.date.takeLast(2).toIntOrNull() ?: 0}" })
    }
    val todayOffset = max(0, min(total - 1, diffDays(s, today).toInt()))
    return GanttLayout(s, e, today, total, dayWidth, todayOffset, days, months, weeks)
}
