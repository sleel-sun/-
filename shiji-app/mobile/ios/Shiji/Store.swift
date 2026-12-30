import SwiftUI
import Foundation
import UserNotifications

struct ImportFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// 全局状态仓库：持有 AppState、同步 / 天气 / AI / 提醒 / 聊天，并把变更落盘。
@MainActor
final class Store: ObservableObject {
    @Published private(set) var state: AppState
    @Published var toast: ToastMessage? = nil
    @Published var forecast: WeatherForecast? = nil
    @Published var weatherLoading: Bool = false
    @Published var weatherError: String? = nil
    @Published var syncSession: SyncSession
    @Published var syncBusy: Bool = false
    @Published var syncMessage: String? = nil
    @Published var syncError: String? = nil
    @Published var chatMessages: [ChatMessage] = []
    @Published var aiBusy: Bool = false
    @Published var aiError: String? = nil

    private(set) var snapshot: SyncSnapshot
    private let stateURL: URL
    private let chatURL: URL
    private let sessionKey = "shiji.sync.session.v1"
    private let syncClient: SyncClient
    let weatherService: WeatherService
    private let locationProvider = LocationProvider()
    private let reminders: ReminderScheduler
    private let aiClient: AIClient
    private var saveTask: Task<Void, Never>? = nil
    private var toastTask: Task<Void, Never>? = nil
    /// 最近一次 parseBackup 读出的附件文件，applyImported 时写入本机。
    private var pendingImportFiles: [JSONValue] = []

    // MARK: - 初始化

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = support.appendingPathComponent("Shiji", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let stateURL = dir.appendingPathComponent("state.json")
        let chatURL = dir.appendingPathComponent("chat.json")
        self.stateURL = stateURL
        self.chatURL = chatURL

        self.syncClient = SyncClient()
        self.weatherService = WeatherService()
        self.reminders = ReminderScheduler()
        self.aiClient = AIClient()

        let loaded = Store.loadState(from: stateURL)
        let hadState = loaded != nil
        var initial = Normalizer.normalizeState(loaded ?? Seed.factoryState())
        SyncEngine.ensureSyncState(&initial)
        self.state = initial
        self.snapshot = SyncEngine.captureSnapshot(initial)
        self.syncSession = Store.loadSession(key: "shiji.sync.session.v1")
        self.chatMessages = Store.loadChat(from: chatURL)

        if !hadState {
            saveNow()
        }
        // 清理上次异常退出可能遗留的、不再被任何记录引用的附件文件。
        AttachmentStore.pruneUnreferenced(transactions: initial.transactions, notes: initial.notes)
        WidgetBridge.publish(initial)
        if initial.settings.desktopNotify {
            reminders.requestAuthorization { [weak self] _ in
                Task { @MainActor in self?.refreshReminders() }
            }
        } else {
            reminders.rebuild(events: initial.events, settings: initial.settings)
        }
    }

    // MARK: - 持久化

    private static func loadState(from url: URL) -> AppState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let decoded = try? JSONDecoder().decode(AppState.self, from: data) else {
            // 文件损坏：备份一份，避免后续保存把它覆盖得无从排查；随后用示例数据启动。
            let backup = url.deletingLastPathComponent().appendingPathComponent("state.corrupt.json")
            try? data.write(to: backup, options: .atomic)
            return nil
        }
        return decoded
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        do {
            let data = try JSONEncoder().encode(state)
            try data.write(to: stateURL, options: .atomic)
            WidgetBridge.publish(state)
        } catch {
            showToast("保存失败：\(error.localizedDescription)", kind: .error)
        }
    }

    private static func loadSession(key: String) -> SyncSession {
        guard let data = UserDefaults.standard.data(forKey: key),
              let session = try? JSONDecoder().decode(SyncSession.self, from: data) else {
            return SyncSession()
        }
        return session
    }

    private func saveSession() {
        if let data = try? JSONEncoder().encode(syncSession) {
            UserDefaults.standard.set(data, forKey: sessionKey)
        }
    }

    private static func loadChat(from url: URL) -> [ChatMessage] {
        guard let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([ChatMessage].self, from: data) else {
            return []
        }
        let valid = list.filter { $0.role == "user" || $0.role == "assistant" }
        return Array(valid.suffix(60))
    }

    private func saveChat() {
        guard let data = try? JSONEncoder().encode(chatMessages) else { return }
        try? data.write(to: chatURL, options: .atomic)
    }

    private func trimChat() {
        if chatMessages.count > 60 {
            chatMessages = Array(chatMessages.suffix(60))
        }
    }

    // MARK: - Toast

    func showToast(_ text: String, kind: ToastKind = .info) {
        toastTask?.cancel()
        let message = ToastMessage(text: text, kind: kind)
        toast = message
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            guard !Task.isCancelled else { return }
            if self?.toast?.id == message.id {
                self?.toast = nil
            }
        }
    }

    // MARK: - 变更管线

    /// 本地编辑：规范化 → ensure → stamp → 落盘 → 重排提醒。
    private func commit(_ mutate: (inout AppState) -> Void) {
        var next = state
        mutate(&next)
        let now = DateUtils.nowMs()
        next = Normalizer.normalizeState(next, now: now)
        SyncEngine.ensureSyncState(&next, now: now)
        SyncEngine.stampStateChanges(&next, previous: snapshot, now: now)
        let newSnapshot = SyncEngine.captureSnapshot(next)
        state = next
        snapshot = newSnapshot
        scheduleSave()
        reminders.rebuild(events: next.events, settings: next.settings)
    }

    func refreshReminders() {
        reminders.authorizationStatus { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.reminders.rebuild(events: self.state.events, settings: self.state.settings)
            }
        }
    }

    /// 打开 App：提醒视为已读（清掉已送达通知与图标角标），完成后重排。
    func markRemindersRead() {
        ReminderScheduler.markAllRead { [weak self] in
            Task { @MainActor in self?.refreshReminders() }
        }
    }

    // MARK: - 日程

    func upsertEvent(_ event: EventItem) {
        let id = event.id
        commit { s in
            if let index = s.events.firstIndex(where: { $0.id == id }) {
                s.events[index] = event
            } else {
                s.events.append(event)
            }
        }
    }

    func deleteEvent(_ id: String) {
        commit { s in s.events.removeAll { $0.id == id } }
    }

    func toggleEventDone(_ id: String) {
        let now = DateUtils.nowMs()
        commit { s in
            guard let index = s.events.firstIndex(where: { $0.id == id }) else { return }
            let done = !s.events[index].done
            s.events[index].done = done
            s.events[index].completedAt = done ? now : nil
        }
    }

    // MARK: - 项目与任务

    func upsertProject(_ project: Project) {
        let id = project.id
        commit { s in
            if let index = s.projects.firstIndex(where: { $0.id == id }) {
                s.projects[index] = project
            } else {
                s.projects.append(project)
            }
        }
    }

    func deleteProject(_ id: String) {
        commit { s in s.projects.removeAll { $0.id == id } }
    }

    /// 更新项目位置（nil 表示清除）。经 commit 落盘并触发同步，归一化时非法坐标会被丢弃。
    func updateProjectLocation(projectId: String, location: ProjectLocation?) {
        commit { s in
            guard let index = s.projects.firstIndex(where: { $0.id == projectId }) else { return }
            s.projects[index].location = location
        }
    }

    func upsertTask(projectId: String, task: ProjectTask) {
        let taskId = task.id
        commit { s in
            guard let pi = s.projects.firstIndex(where: { $0.id == projectId }) else { return }
            if let ti = s.projects[pi].tasks.firstIndex(where: { $0.id == taskId }) {
                s.projects[pi].tasks[ti] = task
            } else {
                s.projects[pi].tasks.append(task)
            }
        }
    }

    func deleteTask(projectId: String, taskId: String) {
        commit { s in
            guard let pi = s.projects.firstIndex(where: { $0.id == projectId }) else { return }
            s.projects[pi].tasks.removeAll { $0.id == taskId }
        }
    }

    func toggleTask(projectId: String, taskId: String) {
        let now = DateUtils.nowMs()
        commit { s in
            guard let pi = s.projects.firstIndex(where: { $0.id == projectId }),
                  let ti = s.projects[pi].tasks.firstIndex(where: { $0.id == taskId }) else { return }
            let done = !s.projects[pi].tasks[ti].done
            s.projects[pi].tasks[ti].done = done
            s.projects[pi].tasks[ti].completedAt = done ? now : nil
        }
    }

    /// 勾选一条安排：待办更新任务完成状态，事件更新事件完成状态。
    func toggleScheduleItem(_ item: ScheduleItem) {
        switch item.kind {
        case .task:
            if let projectId = item.projectId, let taskId = item.taskId {
                toggleTask(projectId: projectId, taskId: taskId)
            }
        case .event:
            if let eventId = item.eventId {
                toggleEventDone(eventId)
            }
        }
    }

    // MARK: - 账目

    func upsertTransaction(_ transaction: TransactionItem) {
        let id = transaction.id
        commit { s in
            if let index = s.transactions.firstIndex(where: { $0.id == id }) {
                s.transactions[index] = transaction
            } else {
                s.transactions.append(transaction)
            }
        }
    }

    func deleteTransaction(_ id: String) {
        commit { s in s.transactions.removeAll { $0.id == id } }
    }

    // MARK: - 笔记

    func upsertNote(_ note: NoteItem) {
        let now = DateUtils.nowMs()
        commit { s in
            var next = note
            if let index = s.notes.firstIndex(where: { $0.id == note.id }) {
                next.createdAt = s.notes[index].createdAt
                next.updatedAt = now
                next.attachments = s.notes[index].attachments // 本客户端不管理附件文件，原样保留
                s.notes[index] = next
            } else {
                next.createdAt = now
                next.updatedAt = now
                next.attachments = []
                s.notes.append(next)
            }
        }
    }

    func deleteNote(_ id: String) {
        commit { s in s.notes.removeAll { $0.id == id } }
    }

    func toggleNotePinned(_ id: String) {
        let now = DateUtils.nowMs()
        commit { s in
            guard let index = s.notes.firstIndex(where: { $0.id == id }) else { return }
            s.notes[index].pinned.toggle()
            s.notes[index].updatedAt = now
        }
    }

    // MARK: - 设置

    func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        commit { s in mutate(&s.settings) }
    }

    /// 切换外观：只接受 light / dark（不跟随系统），变更即写入并持久化。
    func setTheme(_ theme: String) {
        let next = theme == "dark" ? "dark" : "light"
        guard next != state.settings.theme else { return }
        updateSettings { $0.theme = next }
    }

    func setMonthlyBudget(_ value: Double) {
        updateSettings { $0.monthlyBudget = value }
    }

    func setDefaultReminder(_ value: Int?) {
        updateSettings { $0.defaultReminder = value }
    }

    func setReminderSound(_ on: Bool) {
        updateSettings { $0.reminderSound = on }
    }

    func setAISettings(baseUrl: String, model: String, apiKey: String) {
        updateSettings { $0.ai = AISettings(baseUrl: baseUrl, model: model, apiKey: apiKey) }
    }

    func setDesktopNotify(_ on: Bool) {
        updateSettings { $0.desktopNotify = on }
        if on {
            reminders.requestAuthorization { [weak self] _ in
                Task { @MainActor in self?.refreshReminders() }
            }
        }
    }

    func checkNotificationStatus(_ completion: @escaping (UNAuthorizationStatus) -> Void) {
        reminders.authorizationStatus(completion: completion)
    }

    // MARK: - 天气

    func refreshWeatherIfNeeded(force: Bool = false) async {
        let place = state.settings.weather ?? ShijiConst.defaultWeatherPlace
        let now = DateUtils.nowMs()

        if !force {
            if let current = forecast,
               WeatherService.samePlace(latitude: current.latitude, longitude: current.longitude, place),
               now - current.fetchedAt < WeatherService.cacheTTL {
                return
            }
            if forecast == nil, let cached = weatherService.loadCache(),
               WeatherService.samePlace(latitude: cached.latitude, longitude: cached.longitude, place) {
                forecast = cached
                if now - cached.fetchedAt < WeatherService.cacheTTL { return }
            }
        }
        if weatherLoading { return }
        weatherLoading = true
        defer { weatherLoading = false }
        do {
            let fresh = try await weatherService.fetch(place: place)
            forecast = fresh
            weatherError = nil
            weatherService.saveCache(fresh)
        } catch {
            weatherError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            if forecast == nil, let cached = weatherService.loadCache(),
               WeatherService.samePlace(latitude: cached.latitude, longitude: cached.longitude, place) {
                forecast = cached
            }
        }
    }

    /// keepForecast：坐标没变时保留当前天气卡片，后台静默刷新，避免整张卡片闪成加载态。
    func setWeatherPlace(_ place: Place?, keepForecast: Bool = false) async {
        let normalized = Normalizer.normalizePlace(place)
        updateSettings { $0.weather = normalized }
        weatherError = nil
        if keepForecast, let current = forecast, let normalized,
           WeatherService.samePlace(latitude: current.latitude, longitude: current.longitude, normalized) {
            if current.placeName != normalized.name {
                forecast?.placeName = normalized.name
                if let updated = forecast { weatherService.saveCache(updated) }
            }
            await refreshWeatherIfNeeded(force: false)
            return
        }
        forecast = nil
        await refreshWeatherIfNeeded(force: true)
    }

    private static let weatherAutoAskedKey = "shiji.weather.auto.v1"

    /// 取一次设备定位并保存为天气地点：先用「当前位置」立即显示天气，再在后台把名称补成城市名。
    @discardableResult
    func setWeatherToCurrentLocation() async -> Bool {
        guard let location = await locationProvider.requestOnce() else { return false }
        let place = Place(
            id: "current",
            name: WeatherService.currentPlaceName,
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        )
        guard Normalizer.normalizePlace(place) != nil else { return false }
        let previous = state.settings.weather
        let knownCity = previous?.id == "current"
            && previous?.name != WeatherService.currentPlaceName
            && (previous.map { WeatherService.samePlace($0, place) } ?? false)
        let initial = knownCity
            ? Place(id: "current", name: previous?.name ?? WeatherService.currentPlaceName,
                    latitude: place.latitude, longitude: place.longitude)
            : place
        await setWeatherPlace(initial, keepForecast: true)
        if knownCity { return true }
        if let city = await WeatherService.cityName(for: location) {
            let saved = state.settings.weather
            if let saved, saved.id == "current", WeatherService.samePlace(saved, place) {
                let named = Place(id: "current", name: city, latitude: saved.latitude, longitude: saved.longitude)
                await setWeatherPlace(named, keepForecast: true)
            }
        }
        return true
    }

    /// 首次打开且还没设置城市（或一直在跟随「当前位置」）时，用设备定位显示当地天气。
    /// 用户自己选过城市的不动；系统里拒绝过定位的不再追问；跟随「当前位置」的每次启动静默刷新。
    func autoLocateWeatherIfNeeded() async {
        let saved = state.settings.weather
        let following = saved == nil || saved?.name == WeatherService.currentPlaceName || saved?.id == "current"
        guard following else { return }
        let status = locationProvider.authorizationStatus
        if status == .denied || status == .restricted { return }
        let defaults = UserDefaults.standard
        if status == .notDetermined {
            if defaults.bool(forKey: Self.weatherAutoAskedKey) { return }
            defaults.set(true, forKey: Self.weatherAutoAskedKey)
        }
        _ = await setWeatherToCurrentLocation()
    }

    // MARK: - AI 助手

    func isAIConfigured(_ config: AISettings? = nil) -> Bool {
        let c = config ?? state.settings.ai
        return !c.baseUrl.isEmpty && !c.model.isEmpty
    }

    /// 发送一条消息。成功返回 true；失败时撤回本条用户消息并保留输入（由视图读取 aiError 展示）。
    func sendChat(prompt: String, selectedNotes: [NoteItem], includeWorkspace: Bool) async -> Bool {
        let text = prompt.trimmed
        guard !text.isEmpty else { return false }
        let config = state.settings.ai
        guard !config.baseUrl.isEmpty else {
            aiError = "还没有填写 AI 接口地址，请先在「设置」里配置。"
            return false
        }
        guard !config.model.isEmpty else {
            aiError = "还没有填写模型名称，请先在「设置」里配置。"
            return false
        }
        aiError = nil
        let userMessage = ChatMessage(id: IDGen.uid("m"), role: "user", content: text, createdAt: DateUtils.nowMs())
        chatMessages.append(userMessage)
        trimChat()
        aiBusy = true
        defer { aiBusy = false }
        let system = AIClient.systemPrompt(
            selectedNotes: selectedNotes,
            workspaceDigest: includeWorkspace ? Metrics.workspaceDigest(state) : nil,
            today: DateUtils.todayStr()
        )
        do {
            let reply = try await aiClient.chat(system: system, messages: chatMessages, config: config)
            let parsed = AssistantActionProtocol.parseAssistantActions(reply, today: DateUtils.todayStr())
            let replyContent: String
            if parsed.content.isEmpty && !parsed.actions.isEmpty {
                replyContent = "（已生成以下操作，请在下方确认）"
            } else {
                replyContent = parsed.content
            }
            let assistant = ChatMessage(
                id: IDGen.uid("m"),
                role: "assistant",
                content: replyContent,
                createdAt: DateUtils.nowMs(),
                actions: parsed.actions,
                actionsError: parsed.error,
                actionsState: parsed.actions.isEmpty ? "" : "pending",
                actionResults: []
            )
            chatMessages.append(assistant)
            trimChat()
            saveChat()
            return true
        } catch {
            chatMessages.removeAll { $0.id == userMessage.id }
            saveChat()
            aiError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return false
        }
    }

    func clearChat() {
        chatMessages = []
        aiError = nil
        saveChat()
    }

    /// 供笔记编辑页等场景复用的单轮 AI 调用（不写入聊天记录）。
    func chatOnce(system: String, user: String) async throws -> String {
        let config = state.settings.ai
        guard !config.baseUrl.isEmpty else {
            throw AIFailure("还没有填写 AI 接口地址，请先在「设置」里配置。")
        }
        guard !config.model.isEmpty else {
            throw AIFailure("还没有填写模型名称，请先在「设置」里配置。")
        }
        let message = ChatMessage(id: IDGen.uid("m"), role: "user", content: user, createdAt: DateUtils.nowMs())
        return try await aiClient.chat(system: system, messages: [message], config: config)
    }

    /// 执行某条 assistant 消息里的整批操作：仅当全部成功才提交数据；
    /// 消息状态与每条结果都会写回聊天记录。返回 (成功与否, 给 UI 的提示文案)。
    @discardableResult
    func applyAssistantActions(messageId: String) -> (ok: Bool, message: String)? {
        guard !aiBusy else {
            showToast("正在生成回复，请稍后再执行操作", kind: .error)
            return nil
        }
        guard let index = chatMessages.lastIndex(where: { $0.id == messageId }) else { return nil }
        guard chatMessages[index].actionsState == "pending", !chatMessages[index].actions.isEmpty else {
            return nil
        }
        let actions = chatMessages[index].actions
        let outcome = AssistantActionExecutor.execute(
            state: state,
            actions: actions,
            now: DateUtils.nowMs(),
            today: DateUtils.todayStr()
        )
        chatMessages[index].actionResults = outcome.results
        if outcome.submitted, let nextState = outcome.state {
            chatMessages[index].actionsState = "applied"
            commit { $0 = nextState }
            saveChat()
            let text = "已执行 \(actions.count) 项操作"
            showToast(text, kind: .success)
            return (true, text)
        }
        chatMessages[index].actionsState = "failed"
        saveChat()
        let failed = outcome.results.first { !$0.ok }
        let text = failed?.text ?? "操作没有执行成功，数据未变更"
        showToast(text, kind: .error)
        return (false, text)
    }

    /// 忽略某条消息里的操作：只改状态并保存，不写入任何数据。
    func dismissAssistantActions(messageId: String) {
        guard let index = chatMessages.lastIndex(where: { $0.id == messageId }) else { return }
        guard chatMessages[index].actionsState == "pending" else { return }
        chatMessages[index].actionsState = "dismissed"
        saveChat()
    }

    /// 测试连接：用表单上的值发一条 ping（不落盘）。
    func testAIConnection(baseUrl: String, model: String, apiKey: String) async -> (ok: Bool, message: String) {
        let config = Normalizer.normalizeAISettings(AISettings(baseUrl: baseUrl, model: model, apiKey: apiKey))
        if config.baseUrl.isEmpty {
            return (false, "接口地址无效：请填写以 http:// 或 https:// 开头的地址。")
        }
        if config.model.isEmpty {
            return (false, "请填写模型名称。")
        }
        let ping = ChatMessage(id: "ping", role: "user", content: "ping", createdAt: DateUtils.nowMs())
        do {
            _ = try await aiClient.chat(system: "你是连接测试助手，请用一句话简短回复。", messages: [ping], config: config)
            return (true, "连接成功，模型已响应。")
        } catch {
            return (false, (error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    /// 把 AI 回复存为笔记：标题取首行 / 前 20 字，正文为回复内容。
    func saveAssistantReplyAsNote(_ content: String) -> String? {
        let trimmed = content.trimmed
        guard !trimmed.isEmpty else { return nil }
        let firstLine = trimmed.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? trimmed
        let cleaned = firstLine
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "*", with: "")
            .replacingOccurrences(of: "`", with: "")
            .trimmed
        let title = cleaned.isEmpty ? "AI 回复" : String(cleaned.prefix(20))
        let now = DateUtils.nowMs()
        let note = NoteItem(
            id: IDGen.uid("n"),
            title: title,
            content: content,
            collection: "",
            projectId: "",
            tags: [],
            attachments: [],
            pinned: false,
            createdAt: now,
            updatedAt: now
        )
        upsertNote(note)
        return title
    }

    // MARK: - 账号与同步

    private static func validationError(serverUrl rawUrl: String, username rawName: String, password: String) -> String? {
        if SyncClient.normalizeServerUrl(rawUrl) == nil {
            return "服务器地址无效：请填写以 http:// 或 https:// 开头的地址。"
        }
        if SyncClient.normalizeUsername(rawName) == nil {
            return "用户名需为 2–24 位中文、字母、数字、下划线或短横线。"
        }
        if !SyncClient.isValidPassword(password) {
            return "密码长度需为 8–128 位。"
        }
        return nil
    }

    func login(serverUrl: String, username: String, password: String) async {
        syncMessage = nil
        syncError = nil
        if let error = Store.validationError(serverUrl: serverUrl, username: username, password: password) {
            syncError = error
            return
        }
        guard let url = SyncClient.normalizeServerUrl(serverUrl),
              let name = SyncClient.normalizeUsername(username) else { return }
        syncBusy = true
        defer { syncBusy = false }
        do {
            let auth = try await syncClient.login(serverUrl: url, username: name, password: password)
            syncSession = SyncSession(serverUrl: url, username: auth.username, token: auth.token, lastSyncAt: 0, version: 0)
            saveSession()
            await performSync(loginFallback: true)
        } catch {
            handleSyncFailure(error)
        }
    }

    func register(serverUrl: String, username: String, password: String) async {
        syncMessage = nil
        syncError = nil
        if let error = Store.validationError(serverUrl: serverUrl, username: username, password: password) {
            syncError = error
            return
        }
        guard let url = SyncClient.normalizeServerUrl(serverUrl),
              let name = SyncClient.normalizeUsername(username) else { return }
        syncBusy = true
        defer { syncBusy = false }
        do {
            let auth = try await syncClient.register(serverUrl: url, username: name, password: password)
            syncSession = SyncSession(serverUrl: url, username: auth.username, token: auth.token, lastSyncAt: 0, version: 0)
            saveSession()
            await performSync(loginFallback: true)
            if syncError == nil, let msg = syncMessage {
                syncMessage = "注册成功，\(msg)"
            }
        } catch {
            handleSyncFailure(error)
        }
    }

    func syncNow() async {
        syncMessage = nil
        syncError = nil
        guard syncSession.isLoggedIn else {
            syncError = "请先登录同步账号。"
            return
        }
        syncBusy = true
        defer { syncBusy = false }
        await performSync(loginFallback: false)
    }

    func logout() async {
        syncMessage = nil
        syncError = nil
        let session = syncSession
        syncBusy = true
        defer { syncBusy = false }
        if !session.token.isEmpty, !session.serverUrl.isEmpty {
            await syncClient.logout(serverUrl: session.serverUrl, token: session.token)
        }
        syncSession = SyncSession(serverUrl: session.serverUrl, username: "", token: "", lastSyncAt: 0, version: 0)
        saveSession()
        syncMessage = "已退出登录，本机数据保持不变。"
    }

    /// 同步：先 GET 云端（含附件 files），再 POST 合并（带上云端还缺的附件），应用合并结果并下载新附件。
    private func performSync(loginFallback: Bool) async {
        guard syncSession.isLoggedIn else {
            syncError = "请先登录同步账号。"
            return
        }
        let server = syncSession.serverUrl
        let token = syncSession.token
        var local = state
        SyncEngine.ensureSyncState(&local)
        do {
            let cloud = try await syncClient.fetch(serverUrl: server, token: token)
            let localSynced = SyncEngine.buildSyncedState(local)
            let uploadFiles = AttachmentStore.uploadFiles(local: local, existing: cloud.files)
            var result = try await syncClient.push(
                serverUrl: server,
                token: token,
                state: localSynced,
                files: uploadFiles
            )
            if loginFallback, result.state == nil {
                if cloud.state != nil {
                    result = cloud
                } else {
                    result = try await syncClient.push(
                        serverUrl: server,
                        token: token,
                        state: localSynced,
                        files: uploadFiles
                    )
                }
            }
            guard let merged = result.state else {
                syncError = "同步服务器没有返回合并结果，请稍后再试。"
                return
            }
            let next = SyncEngine.applySyncedState(local: local, cloud: merged)
            state = next
            snapshot = SyncEngine.captureSnapshot(next)
            // 下载云端新附件（跳过本机已有的），再清理不再被引用的本机文件。
            let finalFiles = result.files.isEmpty ? cloud.files : result.files
            AttachmentStore.pullRemoteFiles(finalFiles, transactions: next.transactions, notes: next.notes)
            AttachmentStore.pruneUnreferenced(transactions: next.transactions, notes: next.notes)
            saveNow()
            reminders.rebuild(events: state.events, settings: state.settings)
            syncSession.version = result.version
            syncSession.lastSyncAt = DateUtils.nowMs()
            saveSession()
            syncError = nil
            syncMessage = "同步完成（\(DateUtils.dateTimeLabel(syncSession.lastSyncAt))）"
        } catch {
            handleSyncFailure(error)
        }
    }

    private func handleSyncFailure(_ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        syncError = message
        if let failure = error as? SyncFailure, failure.unauthorized {
            // 401：提示重新登录并清 token，保留服务器地址与用户名。
            syncSession.token = ""
            saveSession()
            syncError = message.isEmpty ? "登录已失效，请重新登录。" : message
        }
    }

    var syncStatusText: String {
        if syncBusy { return "正在同步…" }
        if syncSession.isLoggedIn {
            if syncSession.lastSyncAt > 0 {
                return "已登录 \(syncSession.username) · 最近同步 \(DateUtils.dateTimeLabel(syncSession.lastSyncAt))"
            }
            return "已登录 \(syncSession.username) · 尚未同步"
        }
        if !syncSession.username.isEmpty {
            return "未登录（上次账号 \(syncSession.username)）"
        }
        return "未登录"
    }

    // MARK: - 数据：导入 / 导出 / 恢复 / 清空

    func exportBackupData() -> Data? {
        var exportState = state
        exportState.settings.ai.apiKey = "" // API Key 只留本机，不进备份
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let stateData = try? encoder.encode(exportState),
              var obj = try? JSONSerialization.jsonObject(with: stateData) as? [String: Any] else {
            return nil
        }
        obj["exportedAt"] = ISO8601DateFormatter().string(from: Date())
        var files: [[String: Any]] = []
        for id in AttachmentStore.referencedIds(transactions: state.transactions, notes: state.notes) {
            guard let meta = AttachmentStore.findMeta(id: id, transactions: state.transactions, notes: state.notes),
                  let data = AttachmentStore.loadData(id: id) else { continue }
            let mime = meta.type.isEmpty ? "application/octet-stream" : meta.type
            files.append([
                "id": id,
                "name": meta.name,
                "type": mime,
                "size": data.count,
                "data": "data:\(mime);base64,\(data.base64EncodedString())"
            ])
        }
        obj["files"] = files
        return try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    /// 解析并校验备份；校验必须有 projects / events / transactions 数组。
    func parseBackup(data: Data) throws -> AppState {
        guard !data.isEmpty else { throw ImportFailure("文件是空的，请选择有效的 JSON 备份。") }
        guard data.count <= 80 * 1024 * 1024 else { throw ImportFailure("备份文件过大，请选择小于 80 MB 的 JSON 文件。") }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ImportFailure("文件不是有效的 JSON 备份。")
        }
        guard root["projects"] is [Any], root["events"] is [Any], root["transactions"] is [Any] else {
            throw ImportFailure("备份文件缺少 projects、events 或 transactions 数据。")
        }
        guard let decoded = try? JSONDecoder().decode(AppState.self, from: data) else {
            throw ImportFailure("备份数据格式不正确，无法解析。")
        }
        var imported = decoded
        if imported.settings.ai.apiKey.trimmed.isEmpty {
            imported.settings.ai.apiKey = state.settings.ai.apiKey
        }
        pendingImportFiles = AttachmentStore.backupFiles(from: data)
        return Normalizer.normalizeState(imported)
    }

    /// 导入备份：整库替换；使用备份里的 sync（缺失则 ensure 补齐）；重置同步基线。
    @discardableResult
    func applyImported(_ imported: AppState) -> String {
        let now = DateUtils.nowMs()
        replaceAll(with: imported, importedSync: true, settingsChanged: true, now: now)
        let installed = AttachmentStore.installBackupFiles(pendingImportFiles)
        pendingImportFiles = []
        clearChat()
        let base = "备份已导入：\(state.projects.count) 个项目、\(state.events.count) 项日程、\(state.transactions.count) 笔账目、\(state.notes.count) 篇笔记。"
        return installed > 0 ? "\(base)附件 \(installed) 个。" : base
    }

    /// 恢复示例数据：整库替换为示例；旧记录写 tombstone、新记录 revision = now，settingsUpdatedAt 视差异更新。
    func restoreSeed() {
        let now = DateUtils.nowMs()
        var fresh = Seed.factoryState(now: now)
        fresh.settings.ai.apiKey = state.settings.ai.apiKey
        fresh.settings.weather = state.settings.weather
        replaceAll(with: fresh, importedSync: false, settingsChanged: true, now: now)
        AttachmentStore.clearAllFiles()
        clearChat()
    }

    /// 清空全部数据：只清项目 / 日程 / 账目 / 笔记与 AI 对话，保留设置（主题、预算、提醒、天气、AI）。
    func clearAllData() {
        let now = DateUtils.nowMs()
        var empty = AppState()
        empty.settings = state.settings
        replaceAll(with: empty, importedSync: false, settingsChanged: false, now: now)
        AttachmentStore.clearAllFiles()
        clearChat()
    }

    private func replaceAll(with replacement: AppState, importedSync: Bool, settingsChanged: Bool, now: Int64) {
        var next = Normalizer.normalizeState(replacement, now: now)
        if importedSync {
            SyncEngine.ensureSyncState(&next, now: now)
        } else {
            let oldSnapshot = SyncEngine.captureSnapshot(state)
            let newSnapshot = SyncEngine.captureSnapshot(next)
            var sync = state.sync
            for (kind, prefix) in ShijiConst.syncKinds {
                let oldIds = Set((oldSnapshot.records[kind] ?? [:]).keys)
                let newIds = Set((newSnapshot.records[kind] ?? [:]).keys)
                for id in oldIds.subtracting(newIds) where !id.isEmpty {
                    let key = "\(prefix):\(id)"
                    sync.revisions.removeValue(forKey: key)
                    sync.tombstones[key] = now
                }
                for id in newIds where !id.isEmpty {
                    let key = "\(prefix):\(id)"
                    sync.revisions[key] = now
                    sync.tombstones.removeValue(forKey: key)
                }
            }
            if settingsChanged && oldSnapshot.settings != newSnapshot.settings {
                sync.settingsUpdatedAt = now
            }
            next.sync = Normalizer.normalizeSync(sync)
            SyncEngine.ensureSyncState(&next, now: now)
        }
        state = next
        snapshot = SyncEngine.captureSnapshot(next)
        saveNow()
        reminders.rebuild(events: state.events, settings: state.settings)
    }

    // MARK: - 查询辅助

    func project(_ id: String?) -> Project? { project(for: id) }

    func project(for id: String?) -> Project? {
        guard let id = id, !id.isEmpty else { return nil }
        return state.projects.first { $0.id == id }
    }

    func projectName(_ id: String?) -> String? {
        project(for: id)?.name
    }

    func note(for id: String) -> NoteItem? {
        state.notes.first { $0.id == id }
    }
}
