package com.shiji.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.time.DateTimeException
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * 农历 / 节气 / 节假日 / 黄历引擎（Android 原生实现）。
 *
 * 与 Web 端 `src/lunar.js` 保持一致的算法与数据语义，数据来自
 * `assets/lunar_data.json`（与 Web 的 `LUNAR_DATA` 同结构）。
 * 数据覆盖 1900–2101 年；范围外返回 supported=false 且 lunar/almanac 为 null。
 */

data class LunarTerm(val name: String, val date: String, val days: Int)

data class LunarHoliday(val name: String, val isWork: Boolean)

data class LunarInfo(
    val year: Int,
    val month: Int,
    val day: Int,
    val isLeap: Boolean,
    val yearGanZhi: String,
    val zodiac: String,
    val monthGanZhi: String,
    val dayGanZhi: String,
    val monthName: String,
    val monthLabel: String,
    val dayName: String,
    val text: String,
)

data class LunarAlmanac(
    val dayGanZhi: String,
    val monthGanZhi: String,
    val yi: List<String>,
    val ji: List<String>,
    val jiShen: List<String>,
    val xiongSha: List<String>,
    val chong: String,
    val chongGan: String,
    val chongGanTie: String,
    val chongShengXiao: String,
    val chongDesc: String,
    val sha: String,
    val tianShen: String,
    val tianShenType: String,
    val tianShenLuck: String,
    val zhiXing: String,
    val naYin: String,
    val pengZuGan: String,
    val pengZuZhi: String,
    val xi: String,
    val fu: String,
    val fuAlt: String,
    val cai: String,
    val yangGui: String,
    val yinGui: String,
    val tai: String,
    val monthTai: String,
    val taiSui: String,
    val taiSuiMonth: String,
    val taiSuiYear: String,
    val xiu: String,
    val xiuLuck: String,
    val wuXingGan: String,
    val wuXingZhi: String,
)

data class LunarDay(
    val date: String,
    val weekday: Int,
    val weekdayName: String,
    val supported: Boolean,
    val lunar: LunarInfo?,
    val term: String,
    val nextTerm: LunarTerm?,
    val prevTerm: LunarTerm?,
    val solarFestivals: List<String>,
    val lunarFestivals: List<String>,
    val lunarOtherFestivals: List<String>,
    val festivals: List<String>,
    val holiday: LunarHoliday?,
    val isRest: Boolean,
    val isWorkday: Boolean,
    val badge: String,
    val shortLabel: String,
    val almanac: LunarAlmanac?,
)

object LunarEngine {
    @Volatile
    private var data: LunarData? = null

    @Volatile
    private var attempted: Boolean = false

    /** 加载 assets/lunar_data.json（幂等；失败时静默降级，后续调用返回 null）。 */
    fun init(context: Context) {
        if (attempted) return
        synchronized(this) {
            if (attempted) return
            attempted = true
            data = try {
                val text = context.assets.open("lunar_data.json")
                    .bufferedReader(Charsets.UTF_8)
                    .use { it.readText() }
                LunarData(JSONObject(text))
            } catch (e: Exception) {
                null
            }
        }
    }

    fun isSupported(date: String): Boolean {
        val d = data ?: return false
        val parsed = parseLunarDate(date) ?: return false
        return parsed.year in d.minYear..d.maxYear
    }

    /** 轻量数据：月历格子里用（不计算黄历）。 */
    fun dayBrief(date: String): LunarDay? {
        val d = data ?: return null
        return buildLunarDay(d, date, withAlmanac = false)
    }

    /** 完整数据：选中日期的黄历卡片用。 */
    fun dayFull(date: String): LunarDay? {
        val d = data ?: return null
        return buildLunarDay(d, date, withAlmanac = true)
    }
}

// ---------------------------------------------------------------------------
// 常量（与 src/lunar.js 一致，全部 0 基；数据文件里 1 基的数组按 JS 的 +1 方式取）
// ---------------------------------------------------------------------------

private val LUNAR_GAN = arrayOf("甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸")
private val LUNAR_ZHI = arrayOf("子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥")
private val LUNAR_SHENG_XIAO = arrayOf("鼠", "牛", "虎", "兔", "龙", "蛇", "马", "羊", "猴", "鸡", "狗", "猪")
private val LUNAR_MONTH_NAMES = arrayOf("", "正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "腊")
private val LUNAR_DAY_NAMES = arrayOf(
    "", "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
    "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
    "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十",
)
private val LUNAR_WEEKDAY_NAMES = arrayOf("日", "一", "二", "三", "四", "五", "六")

private val LUNAR_DATE_RE = Regex("^\\d{4}-\\d{2}-\\d{2}$")

/** 甲子索引表：ganIndex * 12 + zhiIndex -> 0..59，无效组合为 -1。 */
private val LUNAR_JIA_ZI_INDEX: IntArray = IntArray(120) { -1 }.also { table ->
    for (i in 0 until 60) {
        table[(i % 10) * 12 + (i % 12)] = i
    }
}

// ---------------------------------------------------------------------------
// 数据容器与解析
// ---------------------------------------------------------------------------

private class LunarData(root: JSONObject) {
    val minYear: Int = root.optInt("minYear", 1900)
    val maxYear: Int = root.optInt("maxYear", 2101)
    val lunarMinYear: Int = root.optInt("lunarMinYear", 1899)
    val lunarMaxYear: Int = root.optInt("lunarMaxYear", 2101)

    val years: Array<IntArray?> = jsonIntRows(root.optJSONArray("years"))
    val cny: Array<IntArray?> = jsonIntRows(root.optJSONArray("cny"))
    val terms: Array<IntArray?> = jsonIntRows(root.optJSONArray("terms"))
    val termNames: Array<String> = jsonStrings(root, "termNames")

    val holidays: Map<String, LunarHoliday> = parseHolidays(root)
    val solarFestivals: Map<String, String> = jsonStringMap(root, "solarFestivals")
    val lunarFestivals: Map<String, String> = jsonStringMap(root, "lunarFestivals")
    val lunarOtherFestivals: Map<String, List<String>> = parseFestivalLists(root, "lunarOtherFestivals")

    val dayYiJi: String = root.optString("dayYiJi", "")
    val dayShenSha: Array<String> = jsonStrings(root, "dayShenSha")
    val yiJi: Array<String> = jsonStrings(root, "yiJi")
    val shenSha: Array<String> = jsonStrings(root, "shenSha")

    val chong: Array<String> = jsonStrings(root, "chong")
    val chongGan: Array<String> = jsonStrings(root, "chongGan")
    val chongGanTie: Array<String> = jsonStrings(root, "chongGanTie")
    val sha: Map<String, String> = jsonStringMap(root, "sha")

    val tianShen: Array<String> = jsonStrings(root, "tianShen")
    val tianShenType: Map<String, String> = jsonStringMap(root, "tianShenType")
    val tianShenTypeLuck: Map<String, String> = jsonStringMap(root, "tianShenTypeLuck")
    val zhiTianShenOffset: Map<String, Int> = jsonIntMap(root, "zhiTianShenOffset")
    val zhiXing: Array<String> = jsonStrings(root, "zhiXing")

    val naYin: Map<String, String> = jsonStringMap(root, "naYin")
    val pengZuGan: Array<String> = jsonStrings(root, "pengZuGan")
    val pengZuZhi: Array<String> = jsonStrings(root, "pengZuZhi")
    val wuXingGan: Map<String, String> = jsonStringMap(root, "wuXingGan")
    val wuXingZhi: Map<String, String> = jsonStringMap(root, "wuXingZhi")

    val positionDesc: Map<String, String> = jsonStringMap(root, "positionDesc")
    val positionXi: Array<String> = jsonStrings(root, "positionXi")
    val positionYangGui: Array<String> = jsonStrings(root, "positionYangGui")
    val positionYinGui: Array<String> = jsonStrings(root, "positionYinGui")
    val positionFu: Array<String> = jsonStrings(root, "positionFu")
    val positionFu2: Array<String> = jsonStrings(root, "positionFu2")
    val positionCai: Array<String> = jsonStrings(root, "positionCai")
    val positionGan: Array<String> = jsonStrings(root, "positionGan")
    val positionTaiDay: Array<String> = jsonStrings(root, "positionTaiDay")
    val positionTaiMonth: Array<String> = jsonStrings(root, "positionTaiMonth")
    val positionTaiSuiYear: Array<String> = jsonStrings(root, "positionTaiSuiYear")

    val xiu: Map<String, String> = jsonStringMap(root, "xiu")
    val xiuLuck: Map<String, String> = jsonStringMap(root, "xiuLuck")
}

private fun jsonIntRows(array: JSONArray?): Array<IntArray?> {
    if (array == null) return emptyArray()
    return Array(array.length()) { i ->
        val row = array.optJSONArray(i)
        if (row == null) {
            null
        } else {
            IntArray(row.length()) { j -> row.optInt(j, 0) }
        }
    }
}

private fun jsonStrings(o: JSONObject, key: String): Array<String> {
    val a = o.optJSONArray(key) ?: return emptyArray()
    return Array(a.length()) { i -> a.optString(i, "") }
}

private fun jsonStringMap(o: JSONObject, key: String): Map<String, String> {
    val obj = o.optJSONObject(key) ?: return emptyMap()
    val out = HashMap<String, String>()
    val keys = obj.keys()
    while (keys.hasNext()) {
        val k = keys.next()
        out[k] = obj.optString(k, "")
    }
    return out
}

private fun jsonIntMap(o: JSONObject, key: String): Map<String, Int> {
    val obj = o.optJSONObject(key) ?: return emptyMap()
    val out = HashMap<String, Int>()
    val keys = obj.keys()
    while (keys.hasNext()) {
        val k = keys.next()
        out[k] = obj.optInt(k, 0)
    }
    return out
}

private fun parseHolidays(o: JSONObject): Map<String, LunarHoliday> {
    val obj = o.optJSONObject("holidays") ?: return emptyMap()
    val out = HashMap<String, LunarHoliday>()
    val keys = obj.keys()
    while (keys.hasNext()) {
        val k = keys.next()
        val arr = obj.optJSONArray(k) ?: continue
        val name = arr.optString(0, "")
        val isWork = arr.optInt(1, 0) == 1
        out[k] = LunarHoliday(name, isWork)
    }
    return out
}

private fun parseFestivalLists(o: JSONObject, key: String): Map<String, List<String>> {
    val obj = o.optJSONObject(key) ?: return emptyMap()
    val out = HashMap<String, List<String>>()
    val keys = obj.keys()
    while (keys.hasNext()) {
        val k = keys.next()
        val arr = obj.optJSONArray(k) ?: continue
        out[k] = List(arr.length()) { i -> arr.optString(i, "") }
    }
    return out
}

// ---------------------------------------------------------------------------
// 基础工具
// ---------------------------------------------------------------------------

private class ParsedLunarDate(val year: Int, val month: Int, val day: Int, val date: LocalDate)

/** 严格解析 YYYY-MM-DD；无效日期（如 2026-02-30）返回 null，与 JS parseDate 一致。 */
private fun parseLunarDate(value: String?): ParsedLunarDate? {
    val s = value ?: return null
    if (!LUNAR_DATE_RE.matches(s)) return null
    val year = s.substring(0, 4).toIntOrNull() ?: return null
    val month = s.substring(5, 7).toIntOrNull() ?: return null
    val day = s.substring(8, 10).toIntOrNull() ?: return null
    if (month !in 1..12 || day !in 1..31) return null
    // JS 的 Date.UTC 会把 0..99 年映射到 1900..1999，随后的回环校验必然失败；
    // 这里直接按同样结果处理（年份 < 100 视为无效）。
    if (year < 100) return null
    val date = try {
        LocalDate.of(year, month, day)
    } catch (e: DateTimeException) {
        return null
    }
    return ParsedLunarDate(year, month, day, date)
}

private fun positiveMod(value: Int, mod: Int): Int = ((value % mod) + mod) % mod

private fun hex2(n: Int): String = n.toString(16).uppercase().padStart(2, '0')

private fun lunarFormatDate(year: Int, month: Int, day: Int): String =
    year.toString().padStart(4, '0') + "-" +
        month.toString().padStart(2, '0') + "-" +
        day.toString().padStart(2, '0')

/** 模拟 JS 的 String.prototype.substring（负值/越界截断，start > end 时交换）。 */
private fun jsSubstring(s: String, start: Int, end: Int = s.length): String {
    val len = s.length
    var a = start.coerceIn(0, len)
    var b = end.coerceIn(0, len)
    if (a > b) {
        val tmp = a
        a = b
        b = tmp
    }
    return s.substring(a, b)
}

private fun julianDayNoon(year: Int, month: Int, day: Int): Int {
    val a = (14 - month) / 12
    val y = year + 4800 - a
    val m = month + 12 * a - 3
    return day + (153 * m + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 - 32045
}

private fun jiaZiIndex(ganIndex: Int, zhiIndex: Int): Int {
    if (ganIndex !in 0..9 || zhiIndex !in 0..11) return -1
    return LUNAR_JIA_ZI_INDEX[ganIndex * 12 + zhiIndex]
}

private fun jiaZiIndexFromGanZhi(gz: String): Int {
    if (gz.length < 2) return -1
    val gan = LUNAR_GAN.indexOf(gz.substring(0, 1))
    val zhi = LUNAR_ZHI.indexOf(gz.substring(1, 2))
    if (gan < 0 || zhi < 0) return -1
    return jiaZiIndex(gan, zhi)
}

// ---------------------------------------------------------------------------
// 节气
// ---------------------------------------------------------------------------

private class TermDate(val year: Int, val month: Int, val day: Int)

private class AdjacentTerms(val next: LunarTerm?, val prev: LunarTerm?)

/** 返回 year 年第 index 个节气的 YYYYMMDD 数值；数据缺失返回 null。 */
private fun termValue(d: LunarData, year: Int, index: Int): Int? {
    val row = d.terms.getOrNull(year - d.lunarMinYear) ?: return null
    if (index !in row.indices) return null
    val v = row[index]
    val month = v / 100
    val day = v % 100
    return year * 10000 + month * 100 + day
}

private fun termDateParts(d: LunarData, year: Int, index: Int): TermDate? {
    val row = d.terms.getOrNull(year - d.lunarMinYear) ?: return null
    if (index !in row.indices) return null
    val v = row[index]
    return TermDate(year, v / 100, v % 100)
}

private fun getTermOn(d: LunarData, year: Int, month: Int, day: Int): String {
    val row = d.terms.getOrNull(year - d.lunarMinYear) ?: return ""
    val value = month * 100 + day
    for (i in row.indices) {
        if (row[i] == value) return d.termNames.getOrElse(i) { "" }
    }
    return ""
}

private fun getAdjacentTerms(d: LunarData, year: Int, month: Int, day: Int): AdjacentTerms {
    val value = year * 10000 + month * 100 + day
    val now = try {
        LocalDate.of(year, month, day)
    } catch (e: DateTimeException) {
        return AdjacentTerms(null, null)
    }
    var next: LunarTerm? = null
    var prev: LunarTerm? = null

    for (i in 0 until 24) {
        val tv = termValue(d, year, i) ?: continue
        if (tv > value) {
            val parts = termDateParts(d, year, i) ?: continue
            val termDate = try {
                LocalDate.of(parts.year, parts.month, parts.day)
            } catch (e: DateTimeException) {
                continue
            }
            next = LunarTerm(
                name = d.termNames.getOrElse(i) { "" },
                date = lunarFormatDate(parts.year, parts.month, parts.day),
                days = ChronoUnit.DAYS.between(now, termDate).toInt(),
            )
            break
        }
    }
    for (i in 23 downTo 0) {
        val tv = termValue(d, year, i) ?: continue
        if (tv < value) {
            val parts = termDateParts(d, year, i) ?: continue
            val termDate = try {
                LocalDate.of(parts.year, parts.month, parts.day)
            } catch (e: DateTimeException) {
                continue
            }
            prev = LunarTerm(
                name = d.termNames.getOrElse(i) { "" },
                date = lunarFormatDate(parts.year, parts.month, parts.day),
                days = ChronoUnit.DAYS.between(termDate, now).toInt(),
            )
            break
        }
    }
    if (next == null) {
        val nextYear = year + 1
        if (nextYear in d.minYear..d.maxYear) {
            val parts = termDateParts(d, nextYear, 0)
            if (parts != null) {
                try {
                    val termDate = LocalDate.of(parts.year, parts.month, parts.day)
                    next = LunarTerm(
                        name = d.termNames.getOrElse(0) { "" },
                        date = lunarFormatDate(parts.year, parts.month, parts.day),
                        days = ChronoUnit.DAYS.between(now, termDate).toInt(),
                    )
                } catch (e: DateTimeException) {
                    // 数据异常时不提供相邻节气，避免崩溃
                }
            }
        }
    }
    if (prev == null) {
        val prevYear = year - 1
        if (prevYear in d.minYear..d.maxYear) {
            val parts = termDateParts(d, prevYear, 23)
            if (parts != null) {
                try {
                    val termDate = LocalDate.of(parts.year, parts.month, parts.day)
                    prev = LunarTerm(
                        name = d.termNames.getOrElse(23) { "" },
                        date = lunarFormatDate(parts.year, parts.month, parts.day),
                        days = ChronoUnit.DAYS.between(termDate, now).toInt(),
                    )
                } catch (e: DateTimeException) {
                    // 同上
                }
            }
        }
    }
    return AdjacentTerms(next, prev)
}

// ---------------------------------------------------------------------------
// 公历 -> 农历
// ---------------------------------------------------------------------------

private class SolarLunarDate(val year: Int, val month: Int, val day: Int, val isLeap: Boolean)

private fun solarToLunar(d: LunarData, year: Int, month: Int, day: Int): SolarLunarDate? {
    if (year < d.minYear || year > d.maxYear) return null
    val date = try {
        LocalDate.of(year, month, day)
    } catch (e: DateTimeException) {
        return null
    }
    var lunarYear = year
    val firstCny = d.cny.getOrNull(lunarYear - d.lunarMinYear) ?: return null
    if (month < firstCny[0] || (month == firstCny[0] && day < firstCny[1])) {
        lunarYear -= 1
    }
    if (lunarYear < d.lunarMinYear || lunarYear > d.lunarMaxYear) return null
    val cny = d.cny.getOrNull(lunarYear - d.lunarMinYear) ?: return null
    val start = try {
        LocalDate.of(lunarYear, cny[0], cny[1])
    } catch (e: DateTimeException) {
        return null
    }
    var offset = ChronoUnit.DAYS.between(start, date).toInt()
    val entry = d.years.getOrNull(lunarYear - d.lunarMinYear) ?: return null
    if (entry.isEmpty()) return null
    val leap = entry[0]
    val lengths = entry.copyOfRange(1, entry.size)
    var index = 0
    while (index < lengths.size && offset >= lengths[index]) {
        offset -= lengths[index]
        index += 1
    }
    if (index >= lengths.size) return null
    val lunarMonth: Int
    var isLeap = false
    if (leap > 0 && index == leap) {
        lunarMonth = leap
        isLeap = true
    } else if (leap > 0 && index > leap) {
        lunarMonth = index
    } else {
        lunarMonth = index + 1
    }
    return SolarLunarDate(lunarYear, lunarMonth, offset + 1, isLeap)
}

// ---------------------------------------------------------------------------
// 干支
// ---------------------------------------------------------------------------

private class GanZhiContext(
    val dayGanIndex: Int,
    val dayZhiIndex: Int,
    val monthGanIndex: Int,
    val monthZhiIndex: Int,
    val yearGanIndexByLiChun: Int,
    val yearZhiIndexByLiChun: Int,
    val dayGanZhi: String,
    val monthGanZhi: String,
)

private fun getGanZhiContext(d: LunarData, year: Int, month: Int, day: Int): GanZhiContext {
    val offset = julianDayNoon(year, month, day) - 11
    val dayGanIndex = positiveMod(offset, 10)
    val dayZhiIndex = positiveMod(offset, 12)
    val value = year * 10000 + month * 100 + day
    val liChun = termValue(d, year, 2)
    var gzYear: Int
    var monthIndex: Int
    if (liChun != null && value >= liChun) {
        gzYear = year
        monthIndex = 0
        var i = 4
        while (i <= 22) {
            val tv = termValue(d, year, i)
            if (tv != null && value >= tv) monthIndex += 1 else break
            i += 2
        }
    } else {
        gzYear = year - 1
        val tv0 = termValue(d, year, 0)
        monthIndex = if (tv0 != null && value >= tv0) 11 else 10
    }
    val yearGanIndexByLiChun = positiveMod(gzYear - 4, 10)
    val yearZhiIndexByLiChun = positiveMod(gzYear - 4, 12)
    val monthOffset = (((yearGanIndexByLiChun % 5) + 1) * 2) % 10
    val monthGanIndex = (monthIndex + monthOffset) % 10
    val monthZhiIndex = (monthIndex + 2) % 12
    return GanZhiContext(
        dayGanIndex = dayGanIndex,
        dayZhiIndex = dayZhiIndex,
        monthGanIndex = monthGanIndex,
        monthZhiIndex = monthZhiIndex,
        yearGanIndexByLiChun = yearGanIndexByLiChun,
        yearZhiIndexByLiChun = yearZhiIndexByLiChun,
        dayGanZhi = LUNAR_GAN[dayGanIndex] + LUNAR_ZHI[dayZhiIndex],
        monthGanZhi = LUNAR_GAN[monthGanIndex] + LUNAR_ZHI[monthZhiIndex],
    )
}

// ---------------------------------------------------------------------------
// 宜忌 / 神煞（与 lunar-javascript 的查表算法一致）
// ---------------------------------------------------------------------------

private fun getDayYi(d: LunarData, monthGanZhi: String, dayGanZhi: String): List<String> {
    val result = ArrayList<String>()
    val day = hex2(jiaZiIndexFromGanZhi(dayGanZhi))
    val month = hex2(jiaZiIndexFromGanZhi(monthGanZhi))
    var right = d.dayYiJi
    var index = right.indexOf("${day}=")
    while (index > -1) {
        right = right.substring(index + 3)
        var left = right
        val eq = left.indexOf('=')
        if (eq > -1) left = jsSubstring(left, 0, eq - 2)
        val months = jsSubstring(left, 0, left.indexOf(':'))
        var matched = false
        var i = 0
        while (i + 2 <= months.length) {
            if (jsSubstring(months, i, i + 2) == month) {
                matched = true
                break
            }
            i += 2
        }
        if (matched) {
            val ys = jsSubstring(left, left.indexOf(':') + 1)
            val yiStr = jsSubstring(ys, 0, ys.indexOf(','))
            var k = 0
            while (k + 2 <= yiStr.length) {
                val idx = jsSubstring(yiStr, k, k + 2).toIntOrNull(16)
                if (idx != null && idx in d.yiJi.indices) result.add(d.yiJi[idx])
                k += 2
            }
            break
        }
        index = right.indexOf("${day}=")
    }
    if (result.isEmpty() && d.shenSha.isNotEmpty()) result.add(d.shenSha[0])
    return result
}

private fun getDayJi(d: LunarData, monthGanZhi: String, dayGanZhi: String): List<String> {
    val result = ArrayList<String>()
    val day = hex2(jiaZiIndexFromGanZhi(dayGanZhi))
    val month = hex2(jiaZiIndexFromGanZhi(monthGanZhi))
    var right = d.dayYiJi
    var index = right.indexOf("${day}=")
    while (index > -1) {
        right = right.substring(index + 3)
        var left = right
        val eq = left.indexOf('=')
        if (eq > -1) left = jsSubstring(left, 0, eq - 2)
        val months = jsSubstring(left, 0, left.indexOf(':'))
        var matched = false
        var i = 0
        while (i + 2 <= months.length) {
            if (jsSubstring(months, i, i + 2) == month) {
                matched = true
                break
            }
            i += 2
        }
        if (matched) {
            val js = jsSubstring(left, left.indexOf(',') + 1)
            var k = 0
            while (k + 2 <= js.length) {
                val idx = jsSubstring(js, k, k + 2).toIntOrNull(16)
                if (idx != null && idx in d.yiJi.indices) result.add(d.yiJi[idx])
                k += 2
            }
            break
        }
        index = right.indexOf("${day}=")
    }
    if (result.isEmpty() && d.shenSha.isNotEmpty()) result.add(d.shenSha[0])
    return result
}

private fun getShenSha(d: LunarData, monthZhiIndex: Int, dayGanZhi: String, good: Boolean): List<String> {
    val result = ArrayList<String>()
    var m = monthZhiIndex - 2
    if (m < 0) m += 12
    if (m !in d.dayShenSha.indices) {
        if (d.shenSha.isNotEmpty()) result.add(d.shenSha[0])
        return result
    }
    val dayHex = hex2(jiaZiIndexFromGanZhi(dayGanZhi))
    val table = d.dayShenSha[m]
    val match = Regex(";" + dayHex + "(.[^;]*)").find(table)
    if (match != null) {
        val data = match.groupValues[1]
        var i = 0
        while (i + 2 <= data.length) {
            val n = jsSubstring(data, i, i + 2).toIntOrNull(16)
            if (n != null && ((good && n < 60) || (!good && n >= 60))) {
                val idx = n + 1
                if (idx in d.shenSha.indices) result.add(d.shenSha[idx])
            }
            i += 2
        }
    }
    if (result.isEmpty() && d.shenSha.isNotEmpty()) result.add(d.shenSha[0])
    return result
}

// ---------------------------------------------------------------------------
// 方位 / 太岁
// ---------------------------------------------------------------------------

private fun positionDesc(d: LunarData, key: String): String {
    val v = d.positionDesc[key]
    return if (v.isNullOrEmpty()) key else v
}

private fun getTaiSui(d: LunarData, jiaZi: Int, yearZhiIndexByLiChun: Int): String {
    val group = Math.floorDiv(jiaZi, 12)
    val within = Math.floorMod(jiaZi, 12)
    val byDay = arrayOf("震", "离", "中", "兑", "坎")
    if (group in 0 until 5 && within <= 5) return byDay[group]
    return d.positionTaiSuiYear.getOrElse(yearZhiIndexByLiChun) { "中" }.ifEmpty { "中" }
}

// ---------------------------------------------------------------------------
// 黄历
// ---------------------------------------------------------------------------

private fun buildAlmanac(d: LunarData, lunar: SolarLunarDate, ctx: GanZhiContext, weekday: Int): LunarAlmanac {
    val dayGanZhi = ctx.dayGanZhi
    val monthGanZhi = ctx.monthGanZhi

    val jiaZi = jiaZiIndex(ctx.dayGanIndex, ctx.dayZhiIndex)
    val monthZhi = LUNAR_ZHI[ctx.monthZhiIndex]

    val tianShenOffset = d.zhiTianShenOffset[monthZhi] ?: 0
    val tianShenIndex = positiveMod(ctx.dayZhiIndex + tianShenOffset, 12) + 1
    val tianShen = d.tianShen.getOrElse(tianShenIndex) { "" }
    val tianShenType = d.tianShenType[tianShen] ?: ""
    val tianShenLuck = d.tianShenTypeLuck[tianShenType] ?: ""

    val zhiXingIndex = positiveMod(ctx.dayZhiIndex - ctx.monthZhiIndex, 12) + 1
    val zhiXing = d.zhiXing.getOrElse(zhiXingIndex) { "" }

    val chongZhi = d.chong.getOrElse(ctx.dayZhiIndex) { "" }
    val chongShengXiao = LUNAR_SHENG_XIAO.getOrElse(LUNAR_ZHI.indexOf(chongZhi)) { "" }
    val chongGan = d.chongGan.getOrElse(ctx.dayGanIndex) { "" }
    val chongGanTie = d.chongGanTie.getOrElse(ctx.dayGanIndex) { "" }
    val chongDesc = "($chongGan$chongZhi)$chongShengXiao"

    val dayGan = LUNAR_GAN.getOrElse(ctx.dayGanIndex) { "" }
    val dayZhi = LUNAR_ZHI.getOrElse(ctx.dayZhiIndex) { "" }

    val monthTaiSuiIndex = positiveMod(ctx.monthZhiIndex - 2, 12)
    val monthTaiSuiRaw = when (monthTaiSuiIndex % 4) {
        0 -> "艮"
        1 -> d.positionGan.getOrElse(ctx.monthGanIndex) { "" }
        2 -> "坤"
        else -> "巽"
    }

    val xiu = d.xiu["${dayZhi}${weekday}"] ?: ""
    val xiuLuck = if (xiu.isEmpty()) "" else (d.xiuLuck[xiu] ?: "")

    val taiDay = d.positionTaiDay.getOrElse(jiaZi) { "" }
    val taiMonth = if (lunar.isLeap) "" else d.positionTaiMonth.getOrElse(lunar.month - 1) { "" }
    val taiSui = positionDesc(d, getTaiSui(d, jiaZi, ctx.yearZhiIndexByLiChun))
    val taiSuiMonth = positionDesc(d, monthTaiSuiRaw)
    val taiSuiYear = positionDesc(d, d.positionTaiSuiYear.getOrElse(ctx.yearZhiIndexByLiChun) { "中" }.ifEmpty { "中" })

    return LunarAlmanac(
        dayGanZhi = dayGanZhi,
        monthGanZhi = monthGanZhi,
        yi = getDayYi(d, monthGanZhi, dayGanZhi),
        ji = getDayJi(d, monthGanZhi, dayGanZhi),
        jiShen = getShenSha(d, ctx.monthZhiIndex, dayGanZhi, true),
        xiongSha = getShenSha(d, ctx.monthZhiIndex, dayGanZhi, false),
        chong = chongZhi,
        chongGan = chongGan,
        chongGanTie = chongGanTie,
        chongShengXiao = chongShengXiao,
        chongDesc = chongDesc,
        sha = d.sha[dayZhi] ?: "",
        tianShen = tianShen,
        tianShenType = tianShenType,
        tianShenLuck = tianShenLuck,
        zhiXing = zhiXing,
        naYin = d.naYin[dayGanZhi] ?: "",
        pengZuGan = d.pengZuGan.getOrElse(ctx.dayGanIndex + 1) { "" },
        pengZuZhi = d.pengZuZhi.getOrElse(ctx.dayZhiIndex + 1) { "" },
        xi = positionDesc(d, d.positionXi.getOrElse(ctx.dayGanIndex + 1) { "" }),
        fu = positionDesc(d, d.positionFu2.getOrElse(ctx.dayGanIndex + 1) { "" }),
        fuAlt = positionDesc(d, d.positionFu.getOrElse(ctx.dayGanIndex + 1) { "" }),
        cai = positionDesc(d, d.positionCai.getOrElse(ctx.dayGanIndex + 1) { "" }),
        yangGui = positionDesc(d, d.positionYangGui.getOrElse(ctx.dayGanIndex + 1) { "" }),
        yinGui = positionDesc(d, d.positionYinGui.getOrElse(ctx.dayGanIndex + 1) { "" }),
        tai = taiDay,
        monthTai = taiMonth,
        taiSui = taiSui,
        taiSuiMonth = taiSuiMonth,
        taiSuiYear = taiSuiYear,
        xiu = xiu,
        xiuLuck = xiuLuck,
        wuXingGan = d.wuXingGan[dayGan] ?: "",
        wuXingZhi = d.wuXingZhi[dayZhi] ?: "",
    )
}

// ---------------------------------------------------------------------------
// 单日组装
// ---------------------------------------------------------------------------

private fun buildLunarDay(d: LunarData, dateStr: String, withAlmanac: Boolean): LunarDay? {
    val parsed = parseLunarDate(dateStr) ?: return null
    val year = parsed.year
    val month = parsed.month
    val day = parsed.day
    val date = parsed.date
    val weekday = date.dayOfWeek.value % 7

    val lunar = solarToLunar(d, year, month, day)
    val term = getTermOn(d, year, month, day)
    val adjacent = getAdjacentTerms(d, year, month, day)
    val nextTerm = adjacent.next
    val prevTerm = adjacent.prev

    val solarFestivals: List<String> = d.solarFestivals["${month}-${day}"]?.let { listOf(it) } ?: emptyList()
    val lunarFestivals = ArrayList<String>()
    val lunarOtherFestivals = ArrayList<String>()
    if (lunar != null && !lunar.isLeap) {
        val lf = d.lunarFestivals["${lunar.month}-${lunar.day}"]
        if (!lf.isNullOrEmpty()) lunarFestivals.add(lf)
        val other = d.lunarOtherFestivals["${lunar.month}-${lunar.day}"]
        if (other != null) lunarOtherFestivals.addAll(other)
    }

    // 除夕：腊月廿九/三十，且次日进入下一农历年
    val nextDate = date.plusDays(1)
    val nextLunar = solarToLunar(d, nextDate.year, nextDate.monthValue, nextDate.dayOfMonth)
    if (lunar != null && lunar.month == 12 && lunar.day >= 29 &&
        nextLunar != null && nextLunar.year != lunar.year
    ) {
        lunarFestivals.add("除夕")
    }
    // 寒食节：清明前一天
    if (getTermOn(d, nextDate.year, nextDate.monthValue, nextDate.dayOfMonth) == "清明") {
        lunarOtherFestivals.add("寒食节")
    }
    // 春社 / 秋社：立春 / 立秋后的第 5 个戊日
    for (pair in listOf(2 to "春社", 14 to "秋社")) {
        val termIndex = pair.first
        val name = pair.second
        val parts = termDateParts(d, year, termIndex) ?: continue
        val termDate = try {
            LocalDate.of(parts.year, parts.month, parts.day)
        } catch (e: DateTimeException) {
            continue
        }
        val jdn = julianDayNoon(parts.year, parts.month, parts.day)
        val termGanIndex = positiveMod(jdn - 11, 10)
        var offset = 4 - termGanIndex
        if (offset < 0) offset += 10
        if (termDate.plusDays((offset + 40).toLong()) == date) {
            lunarOtherFestivals.add(name)
        }
    }

    val holiday = d.holidays[dateStr]
    val isRest = if (holiday != null) !holiday.isWork else (weekday == 0 || weekday == 6)
    val isWorkday = !isRest
    val badge = if (holiday != null) (if (holiday.isWork) "班" else "休") else ""

    val ctx = if (lunar != null) getGanZhiContext(d, year, month, day) else null
    var lunarInfo: LunarInfo? = null
    if (lunar != null && ctx != null) {
        val yearGanZhi = LUNAR_GAN[positiveMod(lunar.year - 4, 10)] + LUNAR_ZHI[positiveMod(lunar.year - 4, 12)]
        val zodiac = LUNAR_SHENG_XIAO[positiveMod(lunar.year - 4, 12)]
        val monthName = LUNAR_MONTH_NAMES.getOrElse(lunar.month) { "" }
        val monthLabel = when (lunar.month) {
            1 -> "正月"
            11 -> "冬月"
            12 -> "腊月"
            else -> "${monthName}月"
        }
        val dayName = LUNAR_DAY_NAMES.getOrElse(lunar.day) { "" }
        val text = (if (lunar.isLeap) "闰" else "") + monthLabel + dayName
        lunarInfo = LunarInfo(
            year = lunar.year,
            month = lunar.month,
            day = lunar.day,
            isLeap = lunar.isLeap,
            yearGanZhi = yearGanZhi,
            zodiac = zodiac,
            monthGanZhi = ctx.monthGanZhi,
            dayGanZhi = ctx.dayGanZhi,
            monthName = monthName,
            monthLabel = monthLabel,
            dayName = dayName,
            text = text,
        )
    }

    val shortLabel: String = when {
        term.isNotEmpty() -> term
        holiday != null -> holiday.name
        solarFestivals.isNotEmpty() -> solarFestivals[0]
        lunarFestivals.isNotEmpty() -> lunarFestivals[0]
        lunarOtherFestivals.isNotEmpty() -> lunarOtherFestivals[0]
        lunarInfo != null -> if (lunarInfo.day == 1) {
            (if (lunarInfo.isLeap) "闰" else "") + lunarInfo.monthLabel
        } else {
            lunarInfo.dayName
        }
        else -> ""
    }

    val festivals = LinkedHashSet<String>()
    festivals.addAll(solarFestivals)
    festivals.addAll(lunarFestivals)
    festivals.addAll(lunarOtherFestivals)

    val almanac: LunarAlmanac? = if (withAlmanac && lunar != null && ctx != null) {
        buildAlmanac(d, lunar, ctx, weekday)
    } else {
        null
    }

    return LunarDay(
        date = dateStr,
        weekday = weekday,
        weekdayName = "星期" + LUNAR_WEEKDAY_NAMES[weekday],
        supported = lunarInfo != null,
        lunar = lunarInfo,
        term = term,
        nextTerm = nextTerm,
        prevTerm = prevTerm,
        solarFestivals = solarFestivals,
        lunarFestivals = lunarFestivals.toList(),
        lunarOtherFestivals = lunarOtherFestivals.toList(),
        festivals = festivals.toList(),
        holiday = holiday,
        isRest = isRest,
        isWorkday = isWorkday,
        badge = badge,
        shortLabel = shortLabel,
        almanac = almanac,
    )
}
