package com.shiji.app

import java.util.Locale

/**
 * 首次启动示例数据：4 个项目、今日 3 条日程 + 未来 2 天各 1 条、本月 6 笔账目、2 篇笔记。
 * 所有日期以启动当天为基准；数量与形状按 NATIVE_SPEC §2。
 */
fun seedState(now: Long = System.currentTimeMillis(), theme: String = "light"): AppState {
    val today = todayStr(now)
    val clock = "HH:mm"
    val month = monthKey(today)
    val dayOfMonth = today.takeLast(2).toIntOrNull() ?: 1
    val daysThisMonth = daysInMonth(month)

    fun day(offset: Int, dayOfMonthValue: Int = dayOfMonth): String {
        val base = String.format(Locale.US, "%s-%02d", month, minOf(daysThisMonth, maxOf(1, dayOfMonthValue)))
        return addDays(base, offset)
    }
    fun doneAt(date: String): Long = localMillis(date, "18:00") ?: (now - 86_400_000L)

    /* ---------- 项目 ---------- */
    val portfolio = Project(
        id = "p_portfolio",
        name = "作品集改版",
        description = "重排项目案例与个人介绍，让首页在三秒内说清楚「我是谁、做过什么」。",
        color = PROJECT_COLORS[0],
        status = "active",
        budget = 4500.0,
        startDate = addDays(today, -8),
        endDate = addDays(today, 18),
        tasks = listOf(
            Task("task_pf_copy", "梳理介绍文案", done = true, completedAt = doneAt(addDays(today, -4)), startDate = addDays(today, -8), endDate = addDays(today, -4)),
            Task("task_pf_layout", "首页布局与视觉方向", done = true, completedAt = doneAt(addDays(today, -1)), startDate = addDays(today, -6), endDate = addDays(today, -1)),
            Task("task_pf_cases", "项目案例排版", done = false, startDate = today, endDate = addDays(today, 5)),
            Task("task_pf_motion", "动效与交互细节", done = false, startDate = addDays(today, 4), endDate = addDays(today, 9)),
            Task("task_pf_launch", "上线前自查与发布", done = false, startDate = addDays(today, 10), endDate = addDays(today, 16)),
        ),
        createdAt = now - 9 * 86_400_000L,
    )

    val trip = Project(
        id = "p_trip",
        name = "冬日京都旅行",
        description = "五天四晚的京都慢旅行：寺院、町屋与咖啡馆，预算控制在 12000 元以内。",
        color = PROJECT_COLORS[1],
        status = "active",
        budget = 12000.0,
        startDate = addDays(today, -12),
        endDate = addDays(today, 30),
        tasks = listOf(
            Task("task_trip_plan", "确定行程与预算", done = true, completedAt = doneAt(addDays(today, -9)), startDate = addDays(today, -12), endDate = addDays(today, -9)),
            Task("task_trip_stay", "挑选住宿区域", done = true, completedAt = doneAt(addDays(today, -5)), startDate = addDays(today, -9), endDate = addDays(today, -5)),
            Task("task_trip_spots", "京都红叶与寺庙清单", done = true, completedAt = doneAt(addDays(today, -1)), startDate = addDays(today, -7), endDate = addDays(today, -1)),
            Task("task_trip_flight", "机票比价与预订", done = false, startDate = addDays(today, -2), endDate = addDays(today, 2)),
            Task("task_trip_pack", "打包与出发准备", done = false, startDate = addDays(today, 20), endDate = addDays(today, 28)),
        ),
        createdAt = now - 13 * 86_400_000L,
    )

    val running = Project(
        id = "p_running",
        name = "半程马拉松计划",
        description = "十二周循序渐进的跑步计划，先把 5 公里跑稳，再慢慢加长周末距离。",
        color = PROJECT_COLORS[2],
        status = "paused",
        budget = 1600.0,
        startDate = addDays(today, -5),
        endDate = addDays(today, 45),
        tasks = listOf(
            Task("task_run_plan", "制定 12 周训练表", done = true, completedAt = doneAt(addDays(today, -3)), startDate = addDays(today, -5), endDate = addDays(today, -3)),
            Task("task_run_5k", "基础慢跑 5 公里", done = false, startDate = addDays(today, -2), endDate = addDays(today, 2)),
            Task("task_run_10k", "周末长距离 10 公里", done = false, startDate = addDays(today, 3), endDate = addDays(today, 10)),
            Task("task_run_race", "测试赛与配速复盘", done = false, startDate = addDays(today, 28), endDate = addDays(today, 35)),
        ),
        createdAt = now - 6 * 86_400_000L,
    )

    val study = Project(
        id = "p_study",
        name = "书房焕新",
        description = "换一张够宽的书桌，重新安排书架与灯光，让长时间阅读和写作更舒服。",
        color = PROJECT_COLORS[3],
        status = "done",
        budget = 3000.0,
        startDate = addDays(today, -30),
        endDate = addDays(today, -3),
        tasks = listOf(
            Task("task_study_measure", "测量书房尺寸", done = true, completedAt = doneAt(addDays(today, -27)), startDate = addDays(today, -30), endDate = addDays(today, -27)),
            Task("task_study_buy", "挑选书桌与书架", done = true, completedAt = doneAt(addDays(today, -20)), startDate = addDays(today, -26), endDate = addDays(today, -20)),
            Task("task_study_light", "收纳与灯光布置", done = true, completedAt = doneAt(addDays(today, -12)), startDate = addDays(today, -19), endDate = addDays(today, -12)),
            Task("task_study_clean", "旧物清理与收尾", done = true, completedAt = doneAt(addDays(today, -3)), startDate = addDays(today, -10), endDate = addDays(today, -3)),
        ),
        createdAt = now - 31 * 86_400_000L,
    )

    /* ---------- 日程：今日 3 条 + 未来 2 天各 1 条 ---------- */
    val events = listOf(
        Event(
            id = "e_morning",
            title = "晨间复盘与今日规划",
            date = today,
            start = "09:30",
            end = "10:15",
            allDay = false,
            reminder = null,
            projectId = null,
            note = "",
            done = true,
            completedAt = now - 45 * 60_000L,
            createdAt = now - 10 * 60_000L,
        ),
        Event(
            id = "e_review",
            title = "作品集首页评审",
            date = today,
            start = "16:00",
            end = "17:00",
            allDay = false,
            reminder = 15,
            projectId = portfolio.id,
            note = "带上首页改版稿与文案清单，重点确认信息层级。",
            done = false,
            createdAt = now - 9 * 60_000L,
        ),
        Event(
            id = "e_trip_docs",
            title = "京都旅行材料整理",
            date = today,
            start = "00:00",
            end = "23:59",
            allDay = true,
            reminder = null,
            projectId = trip.id,
            note = "护照、签证材料与行程确认单统一放进旅行文件夹。",
            done = false,
            createdAt = now - 8 * 60_000L,
        ),
        Event(
            id = "e_visa",
            title = "整理签证申请材料",
            date = addDays(today, 1),
            start = "10:00",
            end = "11:00",
            allDay = false,
            reminder = 15,
            projectId = trip.id,
            note = "",
            done = false,
            createdAt = now - 7 * 60_000L,
        ),
        Event(
            id = "e_flight",
            title = "机票比价与预订",
            date = addDays(today, 2),
            start = "15:00",
            end = "16:00",
            allDay = false,
            reminder = null,
            projectId = trip.id,
            note = "",
            done = false,
            createdAt = now - 6 * 60_000L,
        ),
    )

    /* ---------- 本月 6 笔账目 ---------- */
    val assistDay = dayOfMonth.coerceAtLeast(1)
    val salaryDay = minOf(assistDay, 5).coerceAtMost(daysThisMonth)
    val transactions = listOf(
        Transaction(
            id = "t_lunch",
            type = "expense",
            amount = 32.5,
            category = "餐饮",
            date = today,
            projectId = null,
            note = "午餐·牛肉面",
            createdAt = now - 3 * 60 * 60_000L,
        ),
        Transaction(
            id = "t_metro",
            type = "expense",
            amount = 6.0,
            category = "交通",
            date = today,
            projectId = null,
            note = "地铁通勤",
            createdAt = now - 7 * 60 * 60_000L,
        ),
        Transaction(
            id = "t_shoes",
            type = "expense",
            amount = 268.0,
            category = "购物",
            date = day(-1),
            projectId = running.id,
            note = "跑鞋折扣",
            createdAt = now - 30 * 60 * 60_000L,
        ),
        Transaction(
            id = "t_ebook",
            type = "expense",
            amount = 89.0,
            category = "学习",
            date = day(-3),
            projectId = portfolio.id,
            note = "设计类电子书",
            createdAt = now - 3 * 86_400_000L,
        ),
        Transaction(
            id = "t_rent",
            type = "expense",
            amount = 1800.0,
            category = "居住",
            date = day(-4),
            projectId = null,
            note = "本月房租",
            createdAt = now - 4 * 86_400_000L,
        ),
        Transaction(
            id = "t_salary",
            type = "income",
            amount = 18500.0,
            category = "工资",
            date = String.format(Locale.US, "%s-%02d", month, salaryDay),
            projectId = null,
            note = "上月工资",
            createdAt = now - 5 * 86_400_000L,
        ),
    )

    /* ---------- 2 篇笔记 ---------- */
    val reviewContent = """
        ## 本周进展
        - 完成作品集首页的信息梳理
        - 京都行程定了大方向：寺院、町屋、咖啡馆
        - 跑步计划先暂停，等旅行回来再恢复

        ## 值得保留的做法
        > 先把最重要的一件事做完，再打开消息列表。

        1. 每天只定三件必须完成的事
        2. 晚上花五分钟记录卡在哪里
        3. 周末统一整理笔记与账目

        ## 下周提醒
        - 评审前把首页文案读出声
        - 记得预约签证递交时间
        - 控制外食支出，月底留出余量

        ```text
        专注时段 09:30–11:30
        运动     周二 / 周四 傍晚
        ```
    """.trimIndent()

    val checklistContent = """
        # 界面排版检查清单

        发布前快速过一遍，避免小问题积累成大返工。

        - [ ] **层级**：一屏只有一个主标题，卡片标题不超过 17 字
        - [ ] **留白**：页面边距 16，卡片内边距 16，组间距 12
        - [ ] **色彩**：主色只用于主要动作和关键状态
        - [ ] **数字**：金额用等宽数字，千分位分隔
        - [ ] **对比度**：辅助文字与卡片背景保持清晰可读

        ---

        参考：[Material 3 设计规范](https://m3.material.io/) 与 *《写给大家看的设计书》*。
        删除线示例：~~旧版首页~~ 已归档。
    """.trimIndent()

    val notes = listOf(
        Note(
            id = "n_review",
            title = "每周复盘模板",
            content = reviewContent,
            collection = "工作方法",
            projectId = "",
            tags = listOf("复盘", "模板"),
            attachments = emptyList(),
            pinned = true,
            createdAt = now - 2 * 86_400_000L,
            updatedAt = now - 3 * 60 * 60_000L,
        ),
        Note(
            id = "n_layout",
            title = "界面排版检查清单",
            content = checklistContent,
            collection = "设计笔记",
            projectId = portfolio.id,
            tags = listOf("设计", "清单"),
            attachments = emptyList(),
            pinned = false,
            createdAt = now - 5 * 86_400_000L,
            updatedAt = now - 1 * 86_400_000L,
        ),
    )

    val settings = Settings(
        monthlyBudget = 6500.0,
        theme = if (theme == "dark") "dark" else "light",
        defaultReminder = 15,
        desktopNotify = true,
        reminderSound = true,
        weather = null,
        ai = AiSettings(),
    )

    val state = AppState(
        version = 1,
        settings = settings,
        projects = listOf(portfolio, trip, running, study),
        events = events,
        transactions = transactions,
        notes = notes,
        sync = SyncMeta(),
    )
    return ensureSyncState(state, now)
}
