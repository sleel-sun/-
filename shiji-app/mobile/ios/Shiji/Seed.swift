import Foundation

/// 示例数据（与 Web 版 seedState 对齐）：首次启动、恢复示例数据时使用。
enum Seed {
    static func factoryState(now: Int64 = DateUtils.nowMs()) -> AppState {
        let day = DateUtils.dayMs
        let hour = Int64(3_600_000)

        // 项目一
        let p1Tasks: [ProjectTask] = [
            ProjectTask(id: "task_p1_1", title: "整理现有工作台的问题清单", done: true, completedAt: now - 3 * day, startDate: "2025-09-06", endDate: "2025-09-08", createdAt: now - 30 * day),
            ProjectTask(id: "task_p1_2", title: "梳理每日使用的工具与入口", done: true, completedAt: now - 2 * day, startDate: "2025-09-09", endDate: "2025-09-11", createdAt: now - 30 * day),
            ProjectTask(id: "task_p1_3", title: "画出新工作台布局草图", done: false, completedAt: nil, startDate: "2025-09-12", endDate: "2025-09-16", createdAt: now - 30 * day),
            ProjectTask(id: "task_p1_4", title: "确定收纳与线缆方案", done: false, completedAt: nil, startDate: "2025-09-17", endDate: "2025-09-20", createdAt: now - 30 * day),
            ProjectTask(id: "task_p1_5", title: "采购桌面与收纳件", done: false, completedAt: nil, startDate: "2025-09-21", endDate: "2025-09-24", createdAt: now - 30 * day),
            ProjectTask(id: "task_p1_6", title: "重新布置并整理归档", done: false, completedAt: nil, startDate: "2025-09-25", endDate: "2025-09-29", createdAt: now - 30 * day),
        ]
        let project1 = Project(
            id: "p_workbench",
            name: "工作台改造",
            description: "把用了三年的书桌重新收拾一遍：桌面收纳、走线、灯光，还有每天都用得上的工具。",
            color: "#146356",
            status: "active",
            budget: 8000,
            startDate: "2025-09-06",
            endDate: "2025-10-05",
            tasks: p1Tasks,
            createdAt: now - 30 * day
        )

        // 项目二
        let p2Tasks: [ProjectTask] = [
            ProjectTask(id: "task_p2_1", title: "选 10 条值得走的路线", done: true, completedAt: now - 5 * day, startDate: "2025-08-20", endDate: "2025-08-25", createdAt: now - 28 * day),
            ProjectTask(id: "task_p2_2", title: "实地走一遍西岸路线", done: true, completedAt: now - 4 * day, startDate: "2025-08-26", endDate: "2025-08-29", createdAt: now - 28 * day),
            ProjectTask(id: "task_p2_3", title: "补拍沿途照片", done: false, completedAt: nil, startDate: "2025-09-10", endDate: "2025-09-14", createdAt: now - 28 * day),
            ProjectTask(id: "task_p2_4", title: "写路线说明与交通提示", done: false, completedAt: nil, startDate: "2025-09-15", endDate: "2025-09-19", createdAt: now - 28 * day),
            ProjectTask(id: "task_p2_5", title: "整理成可分享的地图", done: false, completedAt: nil, startDate: "2025-09-20", endDate: "2025-09-22", createdAt: now - 28 * day),
        ]
        let project2 = Project(
            id: "p_citywalk",
            name: "城市漫步地图",
            description: "沿着河岸和老街走一圈，把喜欢的路口、店铺和长椅记下来，做成一张可以带朋友走的地图。",
            color: "#3B6E9A",
            status: "paused",
            budget: 2600,
            startDate: "2025-08-20",
            endDate: "2025-09-22",
            tasks: p2Tasks,
            createdAt: now - 28 * day
        )

        // 日程（示例集中在 2025-09-08 这一天）
        let events: [EventItem] = [
            EventItem(id: "e_standup", title: "晨间站会", date: "2025-09-08", start: "09:30", end: "10:00", allDay: false, reminder: 15, projectId: "p_workbench", note: "同步本周重点：工作台改造收尾。", done: false, completedAt: nil, createdAt: now - 10 * hour),
            EventItem(id: "e_zoning", title: "整理桌面分区草图", date: "2025-09-08", start: "10:30", end: "12:00", allDay: false, reminder: 15, projectId: "p_workbench", note: "把文件、常用工具、走线三个区域定下来。", done: true, completedAt: now - 9 * hour, createdAt: now - 9 * hour),
            EventItem(id: "e_supplier", title: "和供应商确认升降桌报价", date: "2025-09-08", start: "14:00", end: "14:45", allDay: false, reminder: 30, projectId: "p_workbench", note: "问清楚安装和保修。", done: false, completedAt: nil, createdAt: now - 8 * hour),
            EventItem(id: "e_dentist", title: "牙科复诊", date: "2025-09-08", start: "15:30", end: "16:30", allDay: false, reminder: 60, projectId: nil, note: "带上上次的检查单。", done: false, completedAt: nil, createdAt: now - 7 * hour),
            EventItem(id: "e_run", title: "傍晚慢跑 5 公里", date: "2025-09-08", start: "18:30", end: "19:15", allDay: false, reminder: 15, projectId: nil, note: "沿河堤跑，配速不用强求。", done: true, completedAt: now - 6 * hour, createdAt: now - 6 * hour),
            EventItem(id: "e_summary", title: "记录今日三件小事", date: "2025-09-08", start: "21:30", end: "21:45", allDay: false, reminder: nil, projectId: nil, note: "写进本子，明天再看。", done: false, completedAt: nil, createdAt: now - 5 * hour),
            EventItem(id: "e_route", title: "实地走西岸路线", date: "2025-09-08", start: "00:00", end: "23:59", allDay: true, reminder: 15, projectId: "p_citywalk", note: "带上相机和水，注意防晒。", done: false, completedAt: nil, createdAt: now - 4 * hour),
            EventItem(id: "e_pickup", title: "取快递（桌垫与理线夹）", date: "2025-09-08", start: "17:30", end: "18:00", allDay: false, reminder: 15, projectId: "p_workbench", note: "", done: false, completedAt: nil, createdAt: now - 3 * hour),
            EventItem(id: "e_call", title: "和朋友视频聊近况", date: "2025-09-08", start: "20:00", end: "20:30", allDay: false, reminder: 15, projectId: nil, note: "", done: false, completedAt: nil, createdAt: now - 2 * hour),
            EventItem(id: "e_review", title: "复盘这周的工作台改造", date: "2025-09-08", start: "22:00", end: "22:30", allDay: false, reminder: 5, projectId: "p_workbench", note: "", done: false, completedAt: nil, createdAt: now - 1 * hour),
        ]

        // 账目
        let transactions: [TransactionItem] = [
            TransactionItem(id: "t_breakfast", type: "expense", amount: 18.0, category: "餐饮", projectId: nil, date: "2025-09-08", note: "豆浆、饭团", createdAt: now - 10 * hour),
            TransactionItem(id: "t_metro", type: "expense", amount: 6.0, category: "交通", projectId: nil, date: "2025-09-08", note: "地铁", createdAt: now - 9 * hour),
            TransactionItem(id: "t_lamp", type: "expense", amount: 59.9, category: "购物", projectId: "p_workbench", date: "2025-09-08", note: "桌垫 + 理线夹", createdAt: now - 8 * hour),
            TransactionItem(id: "t_lunch", type: "expense", amount: 32.5, category: "餐饮", projectId: nil, date: "2025-09-08", note: "楼下简餐", createdAt: now - 7 * hour),
            TransactionItem(id: "t_water", type: "expense", amount: 4.0, category: "餐饮", projectId: nil, date: "2025-09-08", note: "矿泉水", createdAt: now - 6 * hour),
            TransactionItem(id: "t_snack", type: "expense", amount: 15.8, category: "餐饮", projectId: nil, date: "2025-09-08", note: "酸奶、面包", createdAt: now - 5 * hour),
            TransactionItem(id: "t_salary", type: "income", amount: 18500.0, category: "工资", projectId: nil, date: "2025-09-08", note: "九月工资", createdAt: now - 4 * hour),
            TransactionItem(id: "t_photo", type: "expense", amount: 120.0, category: "娱乐", projectId: "p_citywalk", date: "2025-09-08", note: "冲洗徒步照片", createdAt: now - 3 * hour),
        ]

        // 笔记
        let notes: [NoteItem] = [
            NoteItem(
                id: "n_review",
                title: "周记：把桌面清空之后",
                content: "## 这周做成了什么\n\n- 把桌面上的东西全部清下来，按「每天用 / 偶尔用 / 几乎不用」分了三堆。\n- 发现真正每天会碰的只有七样：键盘、鼠标、台灯、水杯、本子、充电线、耳机。\n- 走线用理线夹固定到桌沿下面，视觉上一下子干净了。\n\n> 桌面不是用来堆放未完成的事的，它应该只留下正在做的事。\n\n## 下周想试的\n\n1. 桌下加一层窄抽屉，放常用但不想摆在桌上的东西。\n2. 每晚收工前留三分钟把东西归位。",
                collection: "生活灵感",
                projectId: "p_workbench",
                tags: ["周记", "整理"],
                attachments: [],
                pinned: true,
                createdAt: now - 2 * day,
                updatedAt: now - 1 * hour
            ),
            NoteItem(
                id: "n_cable",
                title: "走线理线小记",
                content: "线缆整理其实只有三个动作：\n\n1. **收拢**：把同一方向的线并成一束。\n2. **固定**：用理线夹或魔术贴固定在桌沿背面。\n3. **留余量**：插头附近留一段松弛，避免拉扯。\n\n```\n显示器 → 桌下理线槽 → 电源排插\n键盘 / 鼠标 → 桌下集线器 → 同一路\n```\n\n这样以后要换设备，只需要动一根。\n\n参考：[桌下走线示意](https://example.com/cable)（占位链接）",
                collection: "工作方法",
                projectId: "p_workbench",
                tags: ["效率", "收纳", "模板"],
                attachments: [],
                pinned: true,
                createdAt: now - 4 * day,
                updatedAt: now - 2 * day
            ),
            NoteItem(
                id: "n_desk",
                title: "桌面分区草图说明",
                content: "桌面按「手边 / 抬眼 / 起身」三个距离来放东西：\n\n- **手边**：键盘、鼠标、水杯、本子\n- **抬眼**：台灯、小绿植、便签\n- **起身**：文件盒、备用线材、工具箱\n\n## 待确认\n\n- 换 1.4 米的桌面会不会挡住窗边的光？\n- 桌垫选深色还是浅色？\n\n---\n\n先按这个布局试用一周，再决定要不要加窄抽屉。",
                collection: "生活灵感",
                projectId: "p_workbench",
                tags: ["草图", "收纳"],
                attachments: [],
                pinned: false,
                createdAt: now - 6 * day,
                updatedAt: now - 3 * day
            ),
            NoteItem(
                id: "n_procrastination",
                title: "关于拖延的一点观察",
                content: "拖延往往不是因为懒，而是因为任务在脑子里还是一团模糊。\n\n> 把任务写下来的那一刻，它就已经开始变小了。\n\n我试过有效的办法：\n\n- 把「写周报」拆成「列出三件做成的事」\n- 先做五分钟，允许自己随时停下\n- 把手机放到另一个房间\n\n**最小可行动作** 比计划表更有用。",
                collection: "读书摘录",
                projectId: "",
                tags: ["思考", "复盘"],
                attachments: [],
                pinned: false,
                createdAt: now - 9 * day,
                updatedAt: now - 5 * day
            ),
            NoteItem(
                id: "n_light",
                title: "灯光与专注",
                content: "把顶灯关掉，只留一盏暖光台灯之后，晚上更容易进入状态。\n\n- 主灯：4000K，照亮桌面\n- 背景光：2700K，放在显示器后面\n- 亮度：能看清纸面即可，不刺眼\n\n> 好的光让人忘记光的存在。\n\n下次换灯泡时记得记录色温和瓦数。",
                collection: "设计笔记",
                projectId: "p_workbench",
                tags: ["灯光", "专注"],
                attachments: [],
                pinned: false,
                createdAt: now - 12 * day,
                updatedAt: now - 6 * day
            ),
        ]

        var state = AppState()
        state.version = ShijiConst.stateVersion
        state.settings = AppSettings()
        state.projects = [project1, project2]
        state.events = events
        state.transactions = transactions
        state.notes = notes
        state.sync = SyncState()
        return state
    }
}
