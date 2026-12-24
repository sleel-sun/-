package com.shiji.app

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import java.io.ByteArrayOutputStream
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.roundToInt

/*
 * 项目甘特图 PNG 导出：直接用 Bitmap + Canvas 绘制，不依赖 Compose 截图。
 * 布局与配色与 Web 端 src/gantt-export.js 保持一致。
 */

private const val GANTT_MARGIN = 36
private const val GANTT_CARD_PADDING = 30
private const val GANTT_LABEL_WIDTH = 320
private const val GANTT_HEAD_HEIGHT = 66
private const val GANTT_PROJECT_ROW_HEIGHT = 68
private const val GANTT_TASK_ROW_HEIGHT = 46
private const val GANTT_HINT_ROW_HEIGHT = 46
private const val GANTT_CHART_TOP_OFFSET = 124
private const val GANTT_TITLE_TOP_OFFSET = 42
private const val GANTT_META_TOP_OFFSET = 86
private const val GANTT_FOOTER_OFFSET = 34
private const val GANTT_MIN_WIDTH = 1200
private const val GANTT_MAX_WIDTH = 6000
private const val GANTT_MAX_HEIGHT = 6000
private const val GANTT_MAX_PIXELS = 24_000_000
private const val GANTT_DAY_WIDTH = 30f
private const val GANTT_WEEK_DAY_WIDTH = 12f
private const val GANTT_BASE_WIDTH = GANTT_MARGIN * 2 + GANTT_CARD_PADDING * 2 + GANTT_LABEL_WIDTH
private const val GANTT_FIXED_HEIGHT =
    GANTT_MARGIN * 2 + GANTT_CARD_PADDING + GANTT_CHART_TOP_OFFSET + GANTT_HEAD_HEIGHT + GANTT_FOOTER_OFFSET + 22

private val GANTT_BG = Color.parseColor("#f4f0e8")
private val GANTT_CARD = Color.parseColor("#fdfbf7")
private val GANTT_INK = Color.parseColor("#1f1b16")
private val GANTT_INK_SOFT = Color.parseColor("#4a4238")
private val GANTT_MUTED = Color.parseColor("#5e554a")
private val GANTT_MUTED_2 = Color.parseColor("#7b7266")
private val GANTT_ACCENT = Color.parseColor("#c2402a")
private val GANTT_PRIMARY = Color.parseColor("#1d5648")
private val GANTT_SAFE_PROJECT_COLOR = Color.parseColor("#146356")
private val GANTT_CHART_BODY = Color.parseColor("#fbf9f4")
private val GANTT_CHART_HEAD = Color.parseColor("#f6f1e9")

private val GANTT_LINE = withAlpha(GANTT_INK, 0.12f)
private val GANTT_LINE_SOFT = withAlpha(GANTT_INK, 0.06f)
private val GANTT_WHITE = Color.WHITE

private val GANTT_LEGEND = listOf(
    "project" to "项目周期",
    "task" to "任务",
    "done" to "已完成",
    "today" to "今天",
)

/** 项目是否有可排期数据：有效的项目周期，或至少一个同时具备起止日期的任务。 */
fun hasGanttSchedule(project: Project): Boolean {
    if (isValidDate(project.startDate) && isValidDate(project.endDate)) return true
    return project.tasks.any { isValidDate(it.startDate) && isValidDate(it.endDate) }
}

/** 导出文件名：甘特图_{项目名}_{today}.png，非法字符与空白替换为下划线。 */
fun ganttExportFilename(project: Project, today: String = todayStr()): String {
    val safeName = project.name
        .replace(Regex("[\\\\/:*?\"<>|\\s]+"), "_")
        .trim('_')
        .take(48)
        .ifBlank { "项目" }
    val safeDate = if (isValidDate(today)) today else todayStr()
    return "甘特图_${safeName}_${safeDate}.png"
}

/** 渲染整张项目甘特图并编码为 PNG 字节；调用方负责在 IO/Default 线程执行。 */
fun ganttPngBytes(project: Project, today: String = todayStr()): ByteArray {
    val bitmap = renderGanttBitmap(project, today)
    try {
        val out = ByteArrayOutputStream()
        val ok = bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        if (!ok) throw IllegalStateException("PNG 编码失败")
        return out.toByteArray()
    } finally {
        bitmap.recycle()
    }
}

/** 绘制甘特图位图（ARGB_8888）。宽度 ≥ 1200px，高度上限 6000px，超出任务会截断。 */
fun renderGanttBitmap(project: Project, today: String = todayStr()): Bitmap {
    val spec = buildGanttScene(project, today)
    val bitmap = Bitmap.createBitmap(spec.width, spec.height, Bitmap.Config.ARGB_8888)
    GanttPainter(spec).paint(Canvas(bitmap))
    return bitmap
}

private data class GanttScene(
    val project: Project,
    val today: String,
    val zoom: String,
    val layout: GanttLayout,
    val dayWidth: Float,
    val width: Int,
    val height: Int,
    val cardX: Float,
    val cardY: Float,
    val cardW: Float,
    val cardH: Float,
    val boxX: Float,
    val boxW: Float,
    val timelineX: Float,
    val timelineW: Float,
    val innerTop: Float,
    val titleY: Float,
    val metaTop: Float,
    val chartY: Float,
    val chartH: Float,
    val bodyTop: Float,
    val bodyH: Float,
    val bodyBottom: Float,
    val footerBaseline: Float,
    val projectStart: String,
    val projectEnd: String,
    val projectColor: Int,
    val statusLabel: String,
    val statusBg: Int,
    val statusFg: Int,
    val tasks: List<Task>,
    val shownTasks: List<Task>,
    val unscheduled: List<Task>,
    val hiddenTaskCount: Int,
    val doneCount: Int,
    val taskTotal: Int,
    val progressPct: Int,
    val rows: List<Int>,
)

private data class GanttBar(val left: Float, val width: Float)

private fun buildGanttScene(project: Project, todayInput: String): GanttScene {
    val today = if (isValidDate(todayInput)) todayInput else todayStr()
    val allTasks = project.tasks
    val taskBounds = allTasks.mapNotNull { task ->
        val s = task.startDate?.takeIf { isValidDate(it) }
        val e = task.endDate?.takeIf { isValidDate(it) }
        val from = s ?: e
        val to = e ?: s
        if (from != null && to != null) minOf(from, to) to maxOf(from, to) else null
    }
    val rangeStart = (listOfNotNull(project.startDate.takeIf { isValidDate(it) }) + taskBounds.map { it.first }).minOrNull()
    val rangeEnd = (listOfNotNull(project.endDate.takeIf { isValidDate(it) }) + taskBounds.map { it.second }).maxOrNull()
    // 与网页端一致：时间轴覆盖项目周期与任务日期，并始终包含今天。
    // Android 的 buildGanttLayout 只在项目周期有效时才纳入任务日期，因此用并集范围构建布局。
    val hasRange = rangeStart != null && rangeEnd != null
    val rangeFrom = if (hasRange) minOf(rangeStart!!, rangeEnd!!) else today
    val rangeTo = if (hasRange) maxOf(rangeStart!!, rangeEnd!!) else today
    val layout = if (hasRange) {
        buildGanttLayout(listOf(project.copy(startDate = rangeFrom, endDate = rangeTo)), today)
    } else {
        buildGanttLayout(listOf(project), today)
    }
    val zoomStart = if (rangeFrom < today) rangeFrom else today
    val zoomEnd = if (rangeTo > today) rangeTo else today
    val zoom = if (diffDays(zoomStart, zoomEnd) + 1 > 46) "week" else "day"
    val desiredDayWidth = if (zoom == "day") GANTT_DAY_WIDTH else GANTT_WEEK_DAY_WIDTH
    val width = (GANTT_BASE_WIDTH + ceil(layout.totalDays * desiredDayWidth).toInt())
        .coerceIn(GANTT_MIN_WIDTH, GANTT_MAX_WIDTH)
    val boxX = (GANTT_MARGIN + GANTT_CARD_PADDING).toFloat()
    val boxW = (width - GANTT_MARGIN * 2 - GANTT_CARD_PADDING * 2).toFloat()
    val timelineW = boxW - GANTT_LABEL_WIDTH
    val dayWidth = timelineW / layout.totalDays.toFloat()

    val scheduled = allTasks
        .filter { isValidDate(it.startDate) && isValidDate(it.endDate) }
        .sortedWith(
            compareBy<Task>(
                { it.startDate ?: "" },
                { it.endDate ?: "" },
                { if (it.done) 1 else 0 },
            ),
        )
    val unscheduled = allTasks.filter {
        !isValidDate(it.startDate) && !isValidDate(it.endDate)
    }
    // 高度上限 6000px；同时限制总像素，避免超宽超长项目在手机上 OOM。
    val maxHeight = minOf(GANTT_MAX_HEIGHT, GANTT_MAX_PIXELS / width)
    val maxBodyHeight = maxHeight - GANTT_FIXED_HEIGHT
    val roomForTasks = (maxBodyHeight - GANTT_PROJECT_ROW_HEIGHT - GANTT_HINT_ROW_HEIGHT) / GANTT_TASK_ROW_HEIGHT
    val truncated = scheduled.size > roomForTasks
    val shownCount = if (truncated) roomForTasks else scheduled.size
    val shownTasks = scheduled.take(shownCount)
    val hiddenTaskCount = scheduled.size - shownCount

    val rows = mutableListOf<Int>()
    rows.add(GANTT_PROJECT_ROW_HEIGHT)
    repeat(shownCount) { rows.add(GANTT_TASK_ROW_HEIGHT) }
    if (truncated) rows.add(GANTT_HINT_ROW_HEIGHT)
    if (scheduled.isEmpty()) rows.add(GANTT_HINT_ROW_HEIGHT)
    val bodyHInt = rows.sum()
    val bodyH = bodyHInt.toFloat()

    val cardX = GANTT_MARGIN.toFloat()
    val cardY = GANTT_MARGIN.toFloat()
    val chartY = boxX + GANTT_CHART_TOP_OFFSET
    val headH = GANTT_HEAD_HEIGHT.toFloat()
    val chartH = headH + bodyH
    val bodyTop = chartY + headH
    val footerBaseline = chartY + chartH + GANTT_FOOTER_OFFSET
    val height = GANTT_FIXED_HEIGHT + bodyHInt

    val projectColor = safeProjectColor(project.color)
    val statusLabel = PROJECT_STATUS[project.status] ?: "进行中"
    val (statusBg, statusFg) = when (project.status) {
        "paused" -> Color.parseColor("#efe7d7") to Color.parseColor("#86601f")
        "done" -> Color.parseColor("#e2eae4") to Color.parseColor("#2f6b4f")
        else -> Color.parseColor("#e3ebe7") to Color.parseColor("#1d5648")
    }

    val projectStart = if (isValidDate(project.startDate)) project.startDate else layout.start
    val rawProjectEnd = project.endDate
    val projectEnd = if (isValidDate(rawProjectEnd) && rawProjectEnd >= projectStart) rawProjectEnd else projectStart

    val progressPct = (projectProgress(project) * 100f).roundToInt()
    val doneCount = allTasks.count { it.done }

    return GanttScene(
        project = project,
        today = today,
        zoom = zoom,
        layout = layout,
        dayWidth = dayWidth,
        width = width,
        height = height,
        cardX = cardX,
        cardY = cardY,
        cardW = width - GANTT_MARGIN * 2f,
        cardH = height - GANTT_MARGIN * 2f,
        boxX = boxX,
        boxW = boxW,
        timelineX = boxX + GANTT_LABEL_WIDTH,
        timelineW = timelineW,
        innerTop = boxX,
        titleY = boxX + GANTT_TITLE_TOP_OFFSET,
        metaTop = boxX + GANTT_META_TOP_OFFSET,
        chartY = chartY,
        chartH = chartH,
        bodyTop = bodyTop,
        bodyH = bodyH,
        bodyBottom = bodyTop + bodyH,
        footerBaseline = footerBaseline,
        projectStart = projectStart,
        projectEnd = projectEnd,
        projectColor = projectColor,
        statusLabel = statusLabel,
        statusBg = statusBg,
        statusFg = statusFg,
        tasks = scheduled,
        shownTasks = shownTasks,
        unscheduled = unscheduled,
        hiddenTaskCount = hiddenTaskCount,
        doneCount = doneCount,
        taskTotal = allTasks.size,
        progressPct = progressPct,
        rows = rows,
    )
}

private fun safeProjectColor(hex: String): Int {
    if (!Regex("^#[0-9a-fA-F]{6}$").matches(hex)) return GANTT_SAFE_PROJECT_COLOR
    return try {
        Color.parseColor(hex)
    } catch (_: Exception) {
        GANTT_SAFE_PROJECT_COLOR
    }
}

private fun withAlpha(color: Int, alpha: Float): Int {
    val a = (alpha.coerceIn(0f, 1f) * 255f).roundToInt().coerceIn(0, 255)
    return (color and 0x00FFFFFF) or (a shl 24)
}

private fun mixColor(from: Int, to: Int, amount: Float): Int {
    val t = amount.coerceIn(0f, 1f)
    fun channel(shift: Int): Int {
        val a = (from shr shift) and 0xFF
        val b = (to shr shift) and 0xFF
        return (a + (b - a) * t).roundToInt().coerceIn(0, 255) shl shift
    }
    return (0xFF shl 24) or channel(16) or channel(8) or channel(0)
}

private fun typefaceFor(weight: Int): Typeface = when {
    weight >= 700 -> Typeface.create("sans-serif", Typeface.BOLD)
    weight >= 500 -> Typeface.create("sans-serif-medium", Typeface.NORMAL)
    else -> Typeface.create("sans-serif", Typeface.NORMAL)
}

private fun ganttBar(layout: GanttLayout, dayWidth: Float, start: String?, end: String?, inset: Float): GanttBar {
    val fromDate = if (isValidDate(start)) start!! else layout.start
    val endDate = if (isValidDate(end)) end!! else fromDate
    val rawFrom = diffDays(layout.start, fromDate).toInt().coerceIn(0, layout.totalDays - 1)
    val rawTo = diffDays(layout.start, endDate).toInt().coerceIn(0, layout.totalDays - 1)
    val from = minOf(rawFrom, rawTo)
    val to = maxOf(rawFrom, rawTo, from)
    val days = to - from + 1
    return GanttBar(
        left = from * dayWidth + inset,
        width = max(8f, days * dayWidth - inset * 2f),
    )
}

private class GanttPainter(private val s: GanttScene) {
    private lateinit var canvas: Canvas

    fun paint(canvas: Canvas) {
        this.canvas = canvas
        drawBackdrop()
        drawCard()
        drawHeader()
        drawChart()
        drawFooter()
    }

    private fun fillPaint(color: Int, alpha: Float = 1f): Paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
        this.color = color
        if (alpha < 1f) this.alpha = (Color.alpha(color) * alpha.coerceIn(0f, 1f)).roundToInt()
    }

    private fun strokePaint(color: Int, width: Float, alpha: Float = 1f): Paint =
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            this.color = color
            if (alpha < 1f) this.alpha = (Color.alpha(color) * alpha.coerceIn(0f, 1f)).roundToInt()
            strokeWidth = width
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }

    private fun textPaint(color: Int, size: Float, weight: Int = 500, align: Paint.Align = Paint.Align.LEFT): Paint =
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            this.color = color
            textSize = size
            typeface = typefaceFor(weight)
            textAlign = align
        }

    private fun fillRound(left: Float, top: Float, right: Float, bottom: Float, radius: Float, color: Int) {
        canvas.drawRoundRect(left, top, right, bottom, radius, radius, fillPaint(color))
    }

    private fun strokeRound(left: Float, top: Float, right: Float, bottom: Float, radius: Float, color: Int, width: Float = 1f) {
        canvas.drawRoundRect(left, top, right, bottom, radius, radius, strokePaint(color, width))
    }

    private fun drawEllipsized(text: String, x: Float, baseline: Float, paint: Paint, maxWidth: Float) {
        if (maxWidth <= 0f) return
        var out = text
        if (paint.measureText(out) > maxWidth) {
            while (out.isNotEmpty() && paint.measureText("$out…") > maxWidth) out = out.dropLast(1)
            out = if (out.isEmpty()) "" else "$out…"
        }
        if (out.isNotEmpty()) canvas.drawText(out, x, baseline, paint)
    }

    private fun drawCheck(cx: Float, cy: Float, size: Float, color: Int, lineWidth: Float) {
        val path = Path().apply {
            moveTo(cx - size * 0.36f, cy + size * 0.03f)
            lineTo(cx - size * 0.10f, cy + size * 0.29f)
            lineTo(cx + size * 0.40f, cy - size * 0.30f)
        }
        canvas.drawPath(path, strokePaint(color, lineWidth))
    }

    private fun drawBackdrop() {
        canvas.drawColor(GANTT_BG)
        val size = max(s.width, s.height).toFloat()
        val topGlow = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(
                s.width - 90f,
                20f,
                size * 0.62f,
                intArrayOf(withAlpha(s.projectColor, 0.10f), withAlpha(s.projectColor, 0f)),
                null,
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRect(0f, 0f, s.width.toFloat(), s.height.toFloat(), topGlow)
        val bottomGlow = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(
                0f,
                s.height.toFloat(),
                size * 0.55f,
                intArrayOf(withAlpha(GANTT_PRIMARY, 0.07f), withAlpha(GANTT_PRIMARY, 0f)),
                null,
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRect(0f, 0f, s.width.toFloat(), s.height.toFloat(), bottomGlow)
    }

    private fun drawCard() {
        // 柔和投影（用多层半透明圆角矩形近似）
        fillRound(s.cardX, s.cardY + 8f, s.cardX + s.cardW, s.cardY + s.cardH + 8f, 28f, withAlpha(GANTT_INK, 0.06f))
        fillRound(s.cardX, s.cardY + 4f, s.cardX + s.cardW, s.cardY + s.cardH + 4f, 26f, withAlpha(GANTT_INK, 0.08f))
        fillRound(s.cardX, s.cardY, s.cardX + s.cardW, s.cardY + s.cardH, 24f, GANTT_CARD)
        strokeRound(s.cardX, s.cardY, s.cardX + s.cardW, s.cardY + s.cardH, 24f, withAlpha(GANTT_INK, 0.08f), 1f)
    }

    private fun drawBrandLogo(x: Float, y: Float) {
        fillRound(x, y, x + 26f, y + 26f, 8f, GANTT_PRIMARY)
        val ring = strokePaint(GANTT_CARD, 1.8f)
        canvas.drawCircle(x + 12f, y + 12f, 6.6f, ring)
        canvas.drawLine(x + 12f, y + 12f, x + 12f, y + 8.4f, ring)
        canvas.drawLine(x + 12f, y + 12f, x + 15f, y + 13.8f, ring)
        val dot = fillPaint(GANTT_ACCENT)
        canvas.drawCircle(x + 21f, y + 21f, 2.4f, dot)
        canvas.drawCircle(x + 21f, y + 21f, 2.4f, strokePaint(GANTT_PRIMARY, 1.2f))
    }

    private fun drawHeader() {
        val color = s.projectColor
        val brandPaint = textPaint(GANTT_INK, 14.5f, 700)
        drawBrandLogo(s.boxX, s.innerTop)
        canvas.drawText("时迹", s.boxX + 36f, s.innerTop + 18f, brandPaint)
        val brandW = brandPaint.measureText("时迹")
        val subBrand = textPaint(GANTT_MUTED, 11.5f, 500)
        canvas.drawText("· 项目甘特图", s.boxX + 36f + brandW + 6f, s.innerTop + 18f, subBrand)

        val datePaint = textPaint(GANTT_MUTED_2, 10.5f, 500, Paint.Align.RIGHT)
        canvas.drawText("导出日期 ${fullDateLabel(s.today)}", s.boxX + s.boxW, s.innerTop + 18f, datePaint)

        // 标题
        fillRound(s.boxX, s.titleY + 2f, s.boxX + 5f, s.titleY + 30f, 2.5f, color)
        val titlePaint = textPaint(GANTT_INK, 30f, 700)
        drawEllipsized(
            s.project.name.ifBlank { "未命名项目" },
            s.boxX + 16f,
            s.titleY + 25f,
            titlePaint,
            s.boxW - 18f,
        )

        // 状态胶囊 + 周期 + 任务统计
        val statusPaint = textPaint(s.statusFg, 11f, 500)
        val pillW = statusPaint.measureText(s.statusLabel) + 32f
        fillRound(s.boxX, s.metaTop, s.boxX + pillW, s.metaTop + 22f, 11f, s.statusBg)
        canvas.drawCircle(s.boxX + 13f, s.metaTop + 11f, 3f, fillPaint(color))
        canvas.drawText(s.statusLabel, s.boxX + 21f, s.metaTop + 15f, statusPaint)

        var metaX = s.boxX + pillW + 12f
        val rangePaint = textPaint(GANTT_INK_SOFT, 11.5f, 500)
        var rangeShown = formatDateRange(s.projectStart, s.projectEnd)
        val rangeMax = s.boxW * 0.36f
        if (rangePaint.measureText(rangeShown) > rangeMax) {
            var cut = rangeShown
            while (cut.isNotEmpty() && rangePaint.measureText("$cut…") > rangeMax) cut = cut.dropLast(1)
            rangeShown = if (cut.isEmpty()) "" else "$cut…"
        }
        canvas.drawText(rangeShown, metaX, s.metaTop + 15f, rangePaint)
        metaX += rangePaint.measureText(rangeShown) + 14f

        val metaPaint = textPaint(GANTT_MUTED, 11f, 500)
        val taskText = "任务 ${s.doneCount}/${s.taskTotal}"
        canvas.drawText(taskText, metaX, s.metaTop + 15f, metaPaint)
        metaX += metaPaint.measureText(taskText) + 14f
        canvas.drawText("完成 ${s.progressPct}%", metaX, s.metaTop + 15f, metaPaint)

        drawLegend(s.boxX + s.boxW, s.metaTop + 15f, color)
    }

    private fun drawLegend(rightX: Float, baseline: Float, color: Int) {
        val labelPaint = textPaint(GANTT_MUTED, 10.5f, 500)
        val widths = GANTT_LEGEND.map { labelPaint.measureText(it.second) }
        var total = 0f
        GANTT_LEGEND.indices.forEach { i ->
            total += 14f + 5f + widths[i] + if (i < GANTT_LEGEND.lastIndex) 16f else 0f
        }
        var x = rightX - total
        val swatchY = baseline - 9f
        GANTT_LEGEND.forEachIndexed { index, item ->
            when (item.first) {
                "project" -> {
                    fillRound(x, swatchY, x + 14f, swatchY + 9f, 3f, mixColor(GANTT_CARD, color, 0.14f))
                    strokeRound(x, swatchY, x + 14f, swatchY + 9f, 3f, withAlpha(color, 0.38f), 1f)
                }
                "task" -> fillRound(x, swatchY, x + 14f, swatchY + 9f, 3f, color)
                "done" -> {
                    fillRound(x, swatchY, x + 14f, swatchY + 9f, 3f, mixColor(GANTT_CARD, color, 0.26f))
                    strokeRound(x, swatchY, x + 14f, swatchY + 9f, 3f, withAlpha(color, 0.5f), 1f)
                }
                "today" -> {
                    val p = strokePaint(GANTT_ACCENT, 2f)
                    canvas.drawLine(x + 7f, baseline - 10f, x + 7f, baseline + 2f, p)
                }
            }
            canvas.drawText(item.second, x + 19f, baseline, labelPaint)
            x += 14f + 5f + widths[index] + 16f
        }
    }

    private fun drawChart() {
        val color = s.projectColor
        val dayWidth = s.dayWidth
        val timelineX = s.timelineX
        val chartTop = s.chartY
        val chartBottom = s.chartY + s.chartH
        val headH = GANTT_HEAD_HEIGHT
        val bodyTop = s.bodyTop
        val bodyBottom = s.bodyBottom
        val todayX = timelineX + (s.layout.todayOffset + 0.5f) * dayWidth
        val treeX = s.boxX + 7f

        val clip = Path().apply {
            addRoundRect(RectF(s.boxX, chartTop, s.boxX + s.boxW, chartBottom), 14f, 14f, Path.Direction.CW)
        }
        canvas.save()
        canvas.clipPath(clip)

        // 背景
        canvas.drawRect(s.boxX, chartTop, s.boxX + s.boxW, chartBottom, fillPaint(GANTT_CHART_BODY))
        canvas.drawRect(s.boxX, chartTop, s.boxX + s.boxW, chartTop + headH, fillPaint(GANTT_CHART_HEAD))

        // 项目行渐变底
        val tintPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(
                s.boxX,
                0f,
                s.boxX + minOf(s.boxW, 760f),
                0f,
                intArrayOf(withAlpha(color, 0.10f), withAlpha(color, 0.035f), withAlpha(color, 0f)),
                floatArrayOf(0f, 0.55f, 1f),
                Shader.TileMode.CLAMP,
            )
        }
        canvas.drawRect(s.boxX, bodyTop, s.boxX + s.boxW, bodyTop + GANTT_PROJECT_ROW_HEIGHT, tintPaint)

        // 周末底纹
        val weekendPaint = fillPaint(withAlpha(GANTT_INK, 0.03f))
        s.layout.days.forEach { day ->
            if (day.isWeekend) {
                val x = timelineX + day.index * dayWidth
                canvas.drawRect(x, bodyTop, x + dayWidth, bodyBottom, weekendPaint)
            }
        }

        // 纵线
        if (s.zoom == "day") {
            val grid = strokePaint(withAlpha(GANTT_INK, 0.05f), 1f)
            s.layout.days.drop(1).forEach { day ->
                val x = timelineX + day.index * dayWidth + 0.5f
                canvas.drawLine(x, bodyTop, x, bodyBottom, grid)
            }
        } else {
            val grid = strokePaint(withAlpha(GANTT_INK, 0.06f), 1f)
            s.layout.weeks.drop(1).forEach { week ->
                val x = timelineX + week.startIndex * dayWidth + 0.5f
                canvas.drawLine(x, bodyTop, x, bodyBottom, grid)
            }
        }
        // 月分隔线
        val monthSep = strokePaint(GANTT_LINE, 1f)
        s.layout.months.drop(1).forEach { month ->
            val x = timelineX + month.startIndex * dayWidth + 0.5f
            canvas.drawLine(x, chartTop, x, bodyBottom, monthSep)
        }

        // 今天：光晕 + 实线
        val glow = strokePaint(GANTT_ACCENT, 6f, alpha = 0.10f)
        canvas.drawLine(todayX, bodyTop, todayX, bodyBottom, glow)
        val todaySolid = strokePaint(GANTT_ACCENT, 2f)
        canvas.drawLine(
            todayX,
            chartTop + if (s.zoom == "day") 42f else 32f,
            todayX,
            bodyBottom,
            todaySolid,
        )

        // 行分隔线
        var sepY = bodyTop
        s.rows.dropLast(1).forEachIndexed { index, height ->
            sepY += height
            val line = strokePaint(
                if (index == 0) withAlpha(GANTT_INK, 0.10f) else withAlpha(GANTT_INK, 0.055f),
                1f,
            )
            canvas.drawLine(s.boxX, sepY + 0.5f, s.boxX + s.boxW, sepY + 0.5f, line)
        }

        // 左侧树线
        val treeBottom = if (s.shownTasks.isNotEmpty()) {
            bodyTop + GANTT_PROJECT_ROW_HEIGHT + (s.shownTasks.size - 1) * GANTT_TASK_ROW_HEIGHT + 13f
        } else {
            bodyTop + GANTT_PROJECT_ROW_HEIGHT + 23f
        }
        canvas.drawLine(treeX, bodyTop + 24f, treeX, treeBottom, strokePaint(withAlpha(color, 0.28f), 1.2f))

        drawChartHeader(todayX)

        // 项目行
        val projectRowY = bodyTop
        canvas.drawCircle(treeX, projectRowY + 24f, 8f, fillPaint(withAlpha(color, 0.14f)))
        canvas.drawCircle(treeX, projectRowY + 24f, 4.5f, fillPaint(color))
        val namePaint = textPaint(GANTT_INK, 15f, 700)
        drawEllipsized(
            s.project.name.ifBlank { "未命名项目" },
            s.boxX + 24f,
            projectRowY + 28f,
            namePaint,
            GANTT_LABEL_WIDTH - 34f,
        )

        val subMain = "${s.statusLabel} · 任务 ${s.doneCount}/${s.taskTotal} · 完成 ${s.progressPct}%"
        val subMax = GANTT_LABEL_WIDTH - 34f
        if (s.unscheduled.isNotEmpty()) {
            val suffix = " · ${s.unscheduled.size} 项未排期"
            val suffixPaint = textPaint(GANTT_ACCENT, 10.5f, 600)
            val suffixW = suffixPaint.measureText(suffix)
            val mainPaint = textPaint(GANTT_MUTED, 10.5f, 500)
            val main = ellipsizeText(subMain, mainPaint, maxOf(0f, subMax - suffixW))
            canvas.drawText(main, s.boxX + 24f, projectRowY + 48f, mainPaint)
            if (main.isNotEmpty()) {
                canvas.drawText(suffix, s.boxX + 24f + mainPaint.measureText(main), projectRowY + 48f, suffixPaint)
            }
        } else {
            drawEllipsized(subMain, s.boxX + 24f, projectRowY + 48f, textPaint(GANTT_MUTED, 10.5f, 500), subMax)
        }

        drawProjectBar(projectRowY)

        // 任务行
        s.shownTasks.forEachIndexed { index, task ->
            drawTaskRow(task, index)
        }

        // 截断提示
        if (s.hiddenTaskCount > 0) {
            val rowY = bodyTop + GANTT_PROJECT_ROW_HEIGHT + s.shownTasks.size * GANTT_TASK_ROW_HEIGHT
            val paint = textPaint(GANTT_ACCENT, 11.5f, 500)
            drawEllipsized(
                "另有 ${s.hiddenTaskCount} 项任务未显示（图片高度已达上限）",
                s.boxX + 24f,
                rowY + 28f,
                paint,
                s.boxW - 48f,
            )
        }

        // 暂无排期任务提示
        if (s.tasks.isEmpty()) {
            val hintY = bodyTop + GANTT_PROJECT_ROW_HEIGHT
            canvas.drawText("暂无已排期任务", s.boxX + 24f, hintY + 28f, textPaint(GANTT_MUTED, 11.5f, 500))
            val hint = if (s.unscheduled.isNotEmpty()) {
                "${s.unscheduled.size} 项任务等待排期，可在项目中设置日期后重新导出"
            } else {
                "在项目编辑中为任务设置起止日期后即可显示"
            }
            drawEllipsized(
                hint,
                s.timelineX + 18f,
                hintY + 28f,
                textPaint(GANTT_MUTED_2, 11.5f, 500),
                s.timelineW - 36f,
            )
        }

        canvas.restore()
        strokeRound(s.boxX, chartTop, s.boxX + s.boxW, chartBottom, 14f, withAlpha(GANTT_INK, 0.10f), 1f)
    }

    private fun ellipsizeText(text: String, paint: Paint, maxWidth: Float): String {
        if (maxWidth <= 0f) return ""
        if (paint.measureText(text) <= maxWidth) return text
        var out = text
        while (out.isNotEmpty() && paint.measureText("$out…") > maxWidth) out = out.dropLast(1)
        return if (out.isEmpty()) "" else "$out…"
    }

    private fun drawChartHeader(todayX: Float) {
        val color = s.projectColor
        val dayWidth = s.dayWidth
        val chartY = s.chartY
        val headH = GANTT_HEAD_HEIGHT
        val timelineX = s.timelineX

        // 月份
        val monthPaint = textPaint(GANTT_INK_SOFT, 12f, 600)
        s.layout.months.forEach { month ->
            val monthWidth = month.days * dayWidth
            if (monthWidth >= 52f) {
                drawEllipsized(
                    month.label,
                    timelineX + month.startIndex * dayWidth + 10f,
                    chartY + 21f,
                    monthPaint,
                    monthWidth - 16f,
                )
            }
        }

        if (s.zoom == "day") {
            s.layout.days.forEach { day ->
                val cx = timelineX + (day.index + 0.5f) * dayWidth
                val weekdayPaint = textPaint(
                    when {
                        day.isToday -> GANTT_ACCENT
                        day.isWeekend -> GANTT_MUTED_2
                        else -> GANTT_MUTED
                    },
                    10.5f,
                    500,
                    Paint.Align.CENTER,
                )
                canvas.drawText(weekdayNarrow(day.date), cx, chartY + 38f, weekdayPaint)
                if (day.isToday) {
                    canvas.drawCircle(cx, chartY + 52f, 11f, fillPaint(GANTT_ACCENT))
                    val numberPaint = textPaint(GANTT_WHITE, 11.5f, 700, Paint.Align.CENTER)
                    canvas.drawText(day.day.toString(), cx, chartY + 56.5f, numberPaint)
                } else {
                    val numberPaint = textPaint(
                        if (day.isWeekend) GANTT_MUTED_2 else GANTT_INK_SOFT,
                        11.5f,
                        600,
                        Paint.Align.CENTER,
                    )
                    canvas.drawText(day.day.toString(), cx, chartY + 56.5f, numberPaint)
                }
            }
        } else {
            // 周模式：周分隔与标签
            val weekSep = strokePaint(GANTT_LINE_SOFT, 1f)
            s.layout.weeks.drop(1).forEach { week ->
                val x = timelineX + week.startIndex * dayWidth
                canvas.drawLine(x, chartY + 28f, x, chartY + headH - 1f, weekSep)
            }
            val weekPaint = textPaint(GANTT_MUTED, 10.5f, 500, Paint.Align.CENTER)
            s.layout.weeks.forEach { week ->
                val weekWidth = week.days * dayWidth
                if (weekWidth >= 40f) {
                    val text = if (weekWidth >= 74f) "${week.label} ${week.dayLabel}" else week.label
                    val cx = timelineX + (week.startIndex + week.days / 2f) * dayWidth
                    drawEllipsized(text, cx, chartY + 46f, weekPaint, weekWidth - 8f)
                }
            }
            canvas.drawCircle(todayX, chartY + 48f, 4.5f, fillPaint(GANTT_ACCENT))
            canvas.drawCircle(todayX, chartY + 48f, 4.5f, strokePaint(GANTT_CARD, 2f))
        }

        // 左上角标题
        val cornerTitle = textPaint(GANTT_INK_SOFT, 12.5f, 700)
        canvas.drawText("项目 / 任务", s.boxX + 18f, chartY + 25f, cornerTitle)
        val cornerSub = buildString {
            append("1 个项目 · ${s.tasks.size} 项已排期")
            if (s.unscheduled.isNotEmpty()) append(" · ${s.unscheduled.size} 项未排期")
        }
        drawEllipsized(
            cornerSub,
            s.boxX + 18f,
            chartY + 45f,
            textPaint(GANTT_MUTED, 10.5f, 500),
            GANTT_LABEL_WIDTH - 36f,
        )

        // 左右分隔线
        canvas.drawLine(timelineX, chartY, timelineX, chartY + s.chartH, strokePaint(GANTT_LINE, 1f))
        canvas.drawLine(s.boxX, chartY + headH, s.boxX + s.boxW, chartY + headH, strokePaint(GANTT_LINE, 1f))
    }

    private fun drawProjectBar(projectRowY: Float) {
        val color = s.projectColor
        val box = ganttBar(s.layout, s.dayWidth, s.projectStart, s.projectEnd, 2f)
        val barX = s.timelineX + box.left
        val barY = projectRowY + (GANTT_PROJECT_ROW_HEIGHT - 26f) / 2f
        val barW = box.width
        val barH = 26f
        fillRound(barX, barY, barX + barW, barY + barH, 9f, mixColor(GANTT_CARD, color, 0.14f))
        val progress = (s.progressPct / 100f).coerceIn(0f, 1f)
        val filled = barW * progress
        if (filled > 0.5f) {
            val path = Path().apply {
                addRoundRect(RectF(barX, barY, barX + barW, barY + barH), 9f, 9f, Path.Direction.CW)
            }
            canvas.save()
            canvas.clipPath(path)
            val gradientPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = LinearGradient(
                    barX,
                    0f,
                    barX + barW,
                    0f,
                    intArrayOf(mixColor(color, GANTT_WHITE, 0.16f), color),
                    null,
                    Shader.TileMode.CLAMP,
                )
            }
            canvas.drawRect(barX, barY, barX + filled, barY + barH, gradientPaint)
            canvas.restore()
        }
        strokeRound(barX, barY, barX + barW, barY + barH, 9f, withAlpha(color, 0.38f), 1f)
    }

    private fun drawTaskRow(task: Task, index: Int) {
        val color = s.projectColor
        val rowY = s.bodyTop + GANTT_PROJECT_ROW_HEIGHT + index * GANTT_TASK_ROW_HEIGHT
        val start = task.startDate ?: return
        val end = task.endDate ?: return
        val overdue = !task.done && end < s.today
        val treeX = s.boxX + 7f
        val checkY = rowY + 13f

        if (task.done) {
            canvas.drawCircle(treeX, checkY, 5.5f, fillPaint(color))
            drawCheck(treeX, checkY, 7.2f, GANTT_WHITE, 1.8f)
        } else {
            canvas.drawCircle(treeX, checkY, 5.5f, fillPaint(GANTT_CHART_BODY))
            canvas.drawCircle(treeX, checkY, 5.5f, strokePaint(withAlpha(color, 0.5f), 1.4f))
        }

        val titlePaint = textPaint(if (task.done) GANTT_MUTED_2 else GANTT_INK_SOFT, 12.5f, 500)
        val title = ellipsizeText(task.title.ifBlank { "未命名任务" }, titlePaint, GANTT_LABEL_WIDTH - 34f)
        canvas.drawText(title, s.boxX + 24f, rowY + 16f, titlePaint)
        if (task.done && title.isNotEmpty()) {
            val titleW = titlePaint.measureText(title)
            canvas.drawLine(
                s.boxX + 24f,
                rowY + 11.8f,
                s.boxX + 24f + titleW,
                rowY + 11.8f,
                strokePaint(withAlpha(GANTT_MUTED_2, 0.65f), 1f),
            )
        }

        val stateText = when {
            task.done -> " · 已完成"
            overdue -> " · 已逾期"
            else -> ""
        }
        val metaText = formatDateRange(task.startDate, task.endDate) + stateText
        val metaPaint = textPaint(if (overdue) GANTT_ACCENT else GANTT_MUTED_2, 10.5f, 500)
        drawEllipsized(metaText, s.boxX + 24f, rowY + 32f, metaPaint, GANTT_LABEL_WIDTH - 34f)

        val box = ganttBar(s.layout, s.dayWidth, start, end, 2f)
        val barX = s.timelineX + box.left
        val barY = rowY + (GANTT_TASK_ROW_HEIGHT - 14f) / 2f
        val barW = box.width
        val barH = 14f
        if (task.done) {
            fillRound(barX, barY, barX + barW, barY + barH, 5.5f, mixColor(GANTT_CHART_BODY, color, 0.24f))
            strokeRound(barX, barY, barX + barW, barY + barH, 5.5f, withAlpha(color, 0.5f), 1f)
            if (barW >= 18f) drawCheck(barX + barW / 2f, barY + 7f, 7.4f, GANTT_INK_SOFT, 1.7f)
        } else {
            fillRound(barX, barY + 2.5f, barX + barW, barY + barH + 2.5f, 5.5f, withAlpha(color, 0.16f))
            val gradientPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = LinearGradient(
                    0f,
                    barY,
                    0f,
                    barY + barH,
                    intArrayOf(mixColor(color, GANTT_WHITE, 0.22f), color),
                    null,
                    Shader.TileMode.CLAMP,
                )
            }
            canvas.drawRoundRect(barX, barY, barX + barW, barY + barH, 5.5f, 5.5f, gradientPaint)
        }
        if (overdue) {
            canvas.drawCircle(barX + barW - 2f, barY + 2f, 3.6f, fillPaint(GANTT_ACCENT))
            canvas.drawCircle(barX + barW - 2f, barY + 2f, 3.6f, strokePaint(GANTT_CHART_BODY, 2f))
        }
    }

    private fun drawFooter() {
        val infoX = s.boxX + 7f
        val infoY = s.footerBaseline - 4f
        canvas.drawCircle(infoX, infoY, 6f, strokePaint(GANTT_MUTED_2, 1.2f))
        canvas.drawCircle(infoX, infoY - 2.3f, 1f, fillPaint(GANTT_MUTED_2))
        canvas.drawLine(infoX, infoY - 0.5f, infoX, infoY + 3.2f, strokePaint(GANTT_MUTED_2, 1.2f))

        val rightText = "由 时迹 导出 · ${s.today}"
        val rightPaint = textPaint(GANTT_MUTED_2, 10.5f, 500, Paint.Align.RIGHT)
        canvas.drawText(rightText, s.boxX + s.boxW, s.footerBaseline, rightPaint)
        val rightW = rightPaint.measureText(rightText)

        val footText = buildString {
            append("时间轴 ${formatDateRange(s.layout.start, s.layout.end)} · ")
            append(if (s.zoom == "day") "日" else "周")
            append("视图")
            if (s.unscheduled.isNotEmpty()) append(" · 未排期任务 ${s.unscheduled.size} 项")
        }
        drawEllipsized(
            footText,
            s.boxX + 22f,
            s.footerBaseline,
            textPaint(GANTT_MUTED_2, 10.5f, 500),
            s.boxW - 22f - rightW - 20f,
        )
    }
}
