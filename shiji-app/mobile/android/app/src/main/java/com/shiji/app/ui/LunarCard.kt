package com.shiji.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.shiji.app.LunarAlmanac
import com.shiji.app.LunarDay
import com.shiji.app.LunarEngine
import com.shiji.app.LunarInfo
import com.shiji.app.ShijiType
import com.shiji.app.shijiColors

/**
 * 选中日期的黄历卡片：农历 / 干支 / 宜忌 / 冲煞值神等。
 * 数据来自 [LunarEngine.dayFull]，与 Web 端黄历面板保持一致。
 */
@Composable
fun LunarAlmanacCard(date: String, modifier: Modifier = Modifier) {
    val day = remember(date) { LunarEngine.dayFull(date) }
    val lunar = day?.lunar
    val almanac = day?.almanac
    SectionCard(modifier = modifier, padding = PaddingValues(horizontal = 16.dp, vertical = 14.dp)) {
        if (day == null || lunar == null || almanac == null) {
            UnsupportedLunarHint(day)
        } else {
            AlmanacContent(day = day, lunar = lunar, almanac = almanac)
        }
    }
}

@Composable
private fun UnsupportedLunarHint(day: LunarDay?) {
    val c = shijiColors()
    Text(
        text = if (day == null) "农历数据暂不可用" else "该日期超出农历数据范围（1900–2101）",
        fontSize = 12.sp,
        lineHeight = 18.sp,
        color = c.muted,
    )
    if (day != null && day.festivals.isNotEmpty()) {
        Spacer(Modifier.height(8.dp))
        ChipFlow {
            day.festivals.forEach { name ->
                LunarTag(text = name, kind = LunarChipKind.FESTIVAL)
            }
        }
    }
}

@Composable
private fun AlmanacContent(day: LunarDay, lunar: LunarInfo, almanac: LunarAlmanac) {
    val c = shijiColors()

    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
        Column(Modifier.weight(1f)) {
            Text(
                text = "农历${lunar.text}",
                fontFamily = ShijiType.serif,
                fontWeight = FontWeight.Bold,
                fontSize = 19.sp,
                color = c.ink,
            )
            Spacer(Modifier.height(4.dp))
            Text(
                text = "${lunar.yearGanZhi}年 · ${lunar.monthGanZhi}月 · ${lunar.dayGanZhi}日 · 属${lunar.zodiac}",
                fontSize = 11.5.sp,
                lineHeight = 17.sp,
                color = c.muted,
            )
        }
        Spacer(Modifier.width(8.dp))
        LunarStatusPill(day)
    }

    val chips = festivalChips(day)
    if (chips.isNotEmpty()) {
        Spacer(Modifier.height(10.dp))
        ChipFlow {
            chips.forEach { pair ->
                LunarTag(text = pair.first, kind = pair.second)
            }
        }
    }

    Spacer(Modifier.height(12.dp))
    YiJiRow(label = "宜", items = almanac.yi, isYi = true)
    Spacer(Modifier.height(8.dp))
    YiJiRow(label = "忌", items = almanac.ji, isYi = false)

    Spacer(Modifier.height(10.dp))
    FactRow("冲煞", "冲${almanac.chongShengXiao}(${almanac.chongGan}${almanac.chong})煞${almanac.sha}")
    FactRow("值神", joinNonEmpty(almanac.tianShen, almanac.tianShenType, almanac.tianShenLuck))
    FactRow("建除", almanac.zhiXing)
    FactRow("纳音", almanac.naYin)
    FactRow("星宿", joinNonEmpty(almanac.xiu, almanac.xiuLuck))
    FactRow("节气", solarTermLine(day))

    var expanded by rememberSaveable(day.date) { mutableStateOf(false) }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
            .clip(RoundedCornerShape(8.dp))
            .clickable { expanded = !expanded }
            .padding(vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = if (expanded) "收起黄历详情" else "更多黄历",
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            color = c.primary,
        )
        Spacer(Modifier.width(4.dp))
        Text(text = if (expanded) "▴" else "▾", fontSize = 11.sp, color = c.primary)
    }
    if (expanded) {
        RowDivider()
        Spacer(Modifier.height(2.dp))
        FactRow("彭祖", joinNonEmpty(almanac.pengZuGan, almanac.pengZuZhi, sep = "；"))
        FactRow("吉神", almanac.jiShen.joinToString(" "))
        FactRow("凶煞", almanac.xiongSha.joinToString(" "))
        FactRow(
            "胎神",
            listOfNotNull(
                almanac.tai.takeIf { it.isNotEmpty() },
                if (almanac.monthTai.isNotEmpty()) "月胎神 ${almanac.monthTai}" else null,
            ).joinToString(" · "),
        )
        FactRow("方位", "喜神 ${almanac.xi} · 福神 ${almanac.fu} · 财神 ${almanac.cai}")
        FactRow("贵人", "阳贵 ${almanac.yangGui} · 阴贵 ${almanac.yinGui}")
        FactRow("太岁", "日 ${almanac.taiSui} · 月 ${almanac.taiSuiMonth} · 年 ${almanac.taiSuiYear}")
        FactRow(
            "五行",
            "日干 ${almanac.dayGanZhi.take(1)}${almanac.wuXingGan} · 日支 ${almanac.dayGanZhi.drop(1).take(1)}${almanac.wuXingZhi}",
        )
    }
}

@Composable
private fun LunarStatusPill(day: LunarDay) {
    val c = shijiColors()
    val holiday = day.holiday
    val text: String
    val fg: Color
    val bg: Color
    when {
        holiday != null && holiday.isWork -> {
            text = "${holiday.name} · 班"
            fg = c.muted
            bg = c.bgSoft
        }
        holiday != null -> {
            text = "${holiday.name} · 休"
            fg = c.accent
            bg = c.accentSoft
        }
        day.isRest -> {
            text = "周末"
            fg = c.accent
            bg = c.accentSoft
        }
        else -> {
            text = "工作日"
            fg = c.muted
            bg = c.bgSoft
        }
    }
    Pill(text = text, color = fg, background = bg)
}

private enum class LunarChipKind { TERM, HOLIDAY, FESTIVAL }

private fun festivalChips(day: LunarDay): List<Pair<String, LunarChipKind>> {
    val out = ArrayList<Pair<String, LunarChipKind>>()
    if (day.term.isNotEmpty()) out.add(day.term to LunarChipKind.TERM)
    val holiday = day.holiday
    if (holiday != null) out.add(holiday.name to LunarChipKind.HOLIDAY)
    day.festivals.forEach { name ->
        if (name != day.term && (holiday == null || name != holiday.name)) {
            out.add(name to LunarChipKind.FESTIVAL)
        }
    }
    return out
}

private fun solarTermLine(day: LunarDay): String {
    if (day.term.isNotEmpty()) return "今日 ${day.term}"
    val parts = ArrayList<String>()
    day.prevTerm?.let { parts.add("${it.name} ${it.days} 天前") }
    day.nextTerm?.let { parts.add("${it.name} ${it.days} 天后") }
    return parts.joinToString(" · ")
}

private fun joinNonEmpty(a: String, b: String, sep: String = "·"): String =
    listOf(a, b).filter { it.isNotEmpty() }.joinToString(sep)

private fun joinNonEmpty(a: String, b: String, c: String, sep: String = "·"): String =
    listOf(a, b, c).filter { it.isNotEmpty() }.joinToString(sep)

@Composable
private fun LunarTag(text: String, kind: LunarChipKind, modifier: Modifier = Modifier) {
    val c = shijiColors()
    val fg = when (kind) {
        LunarChipKind.TERM -> c.primary
        LunarChipKind.HOLIDAY -> c.accent
        LunarChipKind.FESTIVAL -> c.gold
    }
    val bg = when (kind) {
        LunarChipKind.TERM -> c.primarySoft
        LunarChipKind.HOLIDAY -> c.accentSoft
        LunarChipKind.FESTIVAL -> c.gold.copy(alpha = 0.14f)
    }
    Text(
        text = text,
        fontSize = 11.sp,
        lineHeight = 15.sp,
        fontWeight = FontWeight.Medium,
        color = fg,
        modifier = modifier
            .clip(RoundedCornerShape(7.dp))
            .background(bg)
            .padding(horizontal = 8.dp, vertical = 4.dp),
    )
}

@Composable
private fun YiJiRow(label: String, items: List<String>, isYi: Boolean) {
    val c = shijiColors()
    val fg = if (isYi) c.primary else c.accent
    val bg = if (isYi) c.primarySoft else c.accentSoft
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
        Box(
            modifier = Modifier
                .padding(top = 1.dp)
                .size(20.dp)
                .clip(RoundedCornerShape(6.dp))
                .background(bg),
            contentAlignment = Alignment.Center,
        ) {
            Text(text = label, fontSize = 11.sp, fontWeight = FontWeight.Bold, color = fg)
        }
        Spacer(Modifier.width(8.dp))
        ChipFlow(Modifier.weight(1f)) {
            items.forEach { item ->
                Text(
                    text = item,
                    fontSize = 11.sp,
                    lineHeight = 15.sp,
                    color = fg,
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .background(bg)
                        .padding(horizontal = 7.dp, vertical = 3.dp),
                )
            }
        }
    }
}

@Composable
private fun FactRow(label: String, value: String) {
    val c = shijiColors()
    if (value.isEmpty()) return
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 3.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Text(
            text = label,
            fontSize = 11.sp,
            lineHeight = 17.sp,
            color = c.muted2,
            modifier = Modifier.width(40.dp),
        )
        Text(
            text = value,
            fontSize = 12.sp,
            lineHeight = 17.sp,
            color = c.inkSoft,
            modifier = Modifier.weight(1f),
        )
    }
}
