import Foundation

// MARK: - 同步数据模型

struct SyncSession: Codable, Equatable {
    var serverUrl: String
    var username: String
    var token: String
    var lastSyncAt: Int64
    var version: Int

    init(serverUrl: String = "", username: String = "", token: String = "", lastSyncAt: Int64 = 0, version: Int = 0) {
        self.serverUrl = serverUrl
        self.username = username
        self.token = token
        self.lastSyncAt = lastSyncAt
        self.version = version
    }

    var isLoggedIn: Bool { !token.isEmpty }
}

struct SyncFailure: LocalizedError {
    let message: String
    var unauthorized: Bool = false

    init(_ message: String, unauthorized: Bool = false) {
        self.message = message
        self.unauthorized = unauthorized
    }

    var errorDescription: String? { message }
}

/// 可同步设置子集：{monthlyBudget, theme, defaultReminder, desktopNotify, reminderSound, ai:{baseUrl, model}}。
/// 注意：不含 ai.apiKey 与 weather 位置。
struct SyncAISettings: Codable, Equatable {
    var baseUrl: String
    var model: String
}

struct SyncSettings: Codable, Equatable {
    var monthlyBudget: Double
    var theme: String
    var defaultReminder: Int?
    var desktopNotify: Bool
    var reminderSound: Bool
    var ai: SyncAISettings

    init(monthlyBudget: Double = 6500, theme: String = "light", defaultReminder: Int? = 15, desktopNotify: Bool = true, reminderSound: Bool = true, ai: SyncAISettings = SyncAISettings(baseUrl: ShijiConst.defaultAIBaseURL, model: ShijiConst.defaultAIModel)) {
        self.monthlyBudget = monthlyBudget
        self.theme = theme
        self.defaultReminder = defaultReminder
        self.desktopNotify = desktopNotify
        self.reminderSound = reminderSound
        self.ai = ai
    }

    enum CodingKeys: String, CodingKey {
        case monthlyBudget, theme, defaultReminder, desktopNotify, reminderSound, ai
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        monthlyBudget = (try? c.decode(Double.self, forKey: .monthlyBudget)) ?? 6500
        theme = (try? c.decode(String.self, forKey: .theme)) ?? "light"
        if c.contains(.defaultReminder) {
            defaultReminder = (try? c.decodeIfPresent(Int.self, forKey: .defaultReminder)) ?? nil
        } else {
            defaultReminder = 15
        }
        desktopNotify = (try? c.decode(Bool.self, forKey: .desktopNotify)) ?? true
        reminderSound = (try? c.decode(Bool.self, forKey: .reminderSound)) ?? true
        ai = (try? c.decode(SyncAISettings.self, forKey: .ai)) ?? SyncAISettings(baseUrl: ShijiConst.defaultAIBaseURL, model: ShijiConst.defaultAIModel)
    }

    /// 保留 null：defaultReminder = nil 表示「不提醒」。
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(monthlyBudget, forKey: .monthlyBudget)
        try c.encode(theme, forKey: .theme)
        if let r = defaultReminder {
            try c.encode(r, forKey: .defaultReminder)
        } else {
            try c.encodeNil(forKey: .defaultReminder)
        }
        try c.encode(desktopNotify, forKey: .desktopNotify)
        try c.encode(reminderSound, forKey: .reminderSound)
        try c.encode(ai, forKey: .ai)
    }
}

/// 同步载荷 / 云端状态：{projects, events, transactions, notes, settings, sync}。
struct SyncedState: Codable, Equatable {
    var projects: [Project]
    var events: [EventItem]
    var transactions: [TransactionItem]
    var notes: [NoteItem]
    var settings: SyncSettings?
    var sync: SyncState

    init(
        projects: [Project] = [],
        events: [EventItem] = [],
        transactions: [TransactionItem] = [],
        notes: [NoteItem] = [],
        settings: SyncSettings? = nil,
        sync: SyncState = SyncState()
    ) {
        self.projects = projects
        self.events = events
        self.transactions = transactions
        self.notes = notes
        self.settings = settings
        self.sync = sync
    }

    enum CodingKeys: String, CodingKey {
        case projects, events, transactions, notes, settings, sync
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        projects = decodeLossyArray(Project.self, from: c, forKey: .projects)
        events = decodeLossyArray(EventItem.self, from: c, forKey: .events)
        transactions = decodeLossyArray(TransactionItem.self, from: c, forKey: .transactions)
        notes = decodeLossyArray(NoteItem.self, from: c, forKey: .notes)
        settings = (try? c.decodeIfPresent(SyncSettings.self, forKey: .settings)) ?? nil
        sync = (try? c.decode(SyncState.self, forKey: .sync)) ?? SyncState()
    }
}

struct SyncAuthResult {
    var token: String
    var username: String
}

struct SyncCloudResult {
    var version: Int
    var state: SyncedState?
    var files: [String: JSONValue] = [:]
}

// MARK: - 同步引擎（等价于 Web 版 sync-merge.js）

enum SyncEngine {
    /// 稳定序列化：键排序、无空格。
    static let stableEncoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()

    static func syncKey(kind: String, id: String) -> String {
        let prefix = ShijiConst.syncKinds.first { $0.kind == kind }?.prefix ?? "x"
        return "\(prefix):\(id)"
    }

    static func syncSettings(from s: AppSettings) -> SyncSettings {
        SyncSettings(
            monthlyBudget: s.monthlyBudget,
            theme: s.theme,
            defaultReminder: s.defaultReminder,
            desktopNotify: s.desktopNotify,
            reminderSound: s.reminderSound,
            ai: SyncAISettings(baseUrl: s.ai.baseUrl, model: s.ai.model)
        )
    }

    static func fingerprint<T: Encodable>(_ value: T) -> String {
        guard let data = try? stableEncoder.encode(value) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// 可同步设置子集的指纹（用于判断 settingsUpdatedAt 是否需要更新）。
    static func settingsSignature(_ settings: AppSettings) -> String {
        fingerprint(syncSettings(from: settings))
    }

    static func ensureSyncState(_ state: inout AppState, now: Int64 = DateUtils.nowMs()) {
        state.sync = Normalizer.normalizeSync(state.sync)

        var entries: [(kind: String, id: String, createdAt: Int64)] = []
        for p in state.projects { entries.append(("projects", p.id, p.createdAt)) }
        for e in state.events { entries.append(("events", e.id, e.createdAt)) }
        for t in state.transactions { entries.append(("transactions", t.id, t.createdAt)) }
        for n in state.notes { entries.append(("notes", n.id, n.createdAt)) }

        for entry in entries {
            guard !entry.id.isEmpty else { continue }
            let key = syncKey(kind: entry.kind, id: entry.id)
            let revision = state.sync.revisions[key] ?? max(0, entry.createdAt)
            state.sync.revisions[key] = max(0, revision)
            if let tomb = state.sync.tombstones[key], tomb <= (state.sync.revisions[key] ?? 0) {
                state.sync.tombstones[key] = nil
            }
        }
        state.sync.tombstones = pruneTombstones(state.sync.tombstones)
    }

    static func pruneTombstones(_ tombstones: [String: Int64], limit: Int = ShijiConst.maxTombstones) -> [String: Int64] {
        guard tombstones.count > limit else { return tombstones }
        let sorted = tombstones.sorted { a, b in
            if a.value != b.value { return a.value > b.value }
            return a.key < b.key
        }
        let keep = sorted.prefix(limit)
        var out: [String: Int64] = [:]
        for (k, v) in keep { out[k] = v }
        return out
    }

    // MARK: 快照与变更标记

    static func captureSnapshot(_ state: AppState) -> SyncSnapshot {
        var snap = SyncSnapshot()
        var projects: [String: String] = [:]
        for p in state.projects { projects[p.id] = fingerprint(p) }
        snap.records["projects"] = projects
        var events: [String: String] = [:]
        for e in state.events { events[e.id] = fingerprint(e) }
        snap.records["events"] = events
        var transactions: [String: String] = [:]
        for t in state.transactions { transactions[t.id] = fingerprint(t) }
        snap.records["transactions"] = transactions
        var notes: [String: String] = [:]
        for n in state.notes { notes[n.id] = fingerprint(n) }
        snap.records["notes"] = notes
        snap.settings = settingsSignature(state.settings)
        return snap
    }

    /// 对比快照：新增 / 修改记录 revision = now；消失的记录写 tombstone；设置子集变化更新 settingsUpdatedAt。
    static func stampStateChanges(_ state: inout AppState, previous: SyncSnapshot, now: Int64 = DateUtils.nowMs()) {
        state.sync = Normalizer.normalizeSync(state.sync)
        let current = captureSnapshot(state)

        for (kind, _) in ShijiConst.syncKinds {
            let oldRecords = previous.records[kind] ?? [:]
            let newRecords = current.records[kind] ?? [:]
            let prefix = ShijiConst.syncKinds.first { $0.kind == kind }?.prefix ?? "x"
            var allIds = Set(oldRecords.keys)
            allIds.formUnion(newRecords.keys)
            for id in allIds {
                guard !id.isEmpty else { continue }
                let key = "\(prefix):\(id)"
                let oldPrint = oldRecords[id]
                let newPrint = newRecords[id]
                if let newPrint = newPrint {
                    if oldPrint != newPrint {
                        state.sync.revisions[key] = now
                    }
                    if let tomb = state.sync.tombstones[key], tomb <= (state.sync.revisions[key] ?? 0) {
                        state.sync.tombstones[key] = nil
                    }
                } else {
                    state.sync.revisions[key] = nil
                    state.sync.tombstones[key] = now
                }
            }
        }

        if previous.settings != current.settings {
            state.sync.settingsUpdatedAt = now
        }
        state.sync.tombstones = pruneTombstones(state.sync.tombstones)
    }

    // MARK: 上传 / 应用

    static func buildSyncedState(_ state: AppState) -> SyncedState {
        SyncedState(
            projects: state.projects,
            events: state.events,
            transactions: state.transactions,
            notes: state.notes,
            settings: syncSettings(from: state.settings),
            sync: state.sync
        )
    }

    /// 应用服务器合并结果：记录与 sync 用返回的；settings 用返回的可同步子集；保留本机 ai.apiKey 与 weather。
    static func applySyncedState(local: AppState, cloud: SyncedState) -> AppState {
        var next = AppState()
        next.version = ShijiConst.stateVersion
        next.settings = local.settings
        if let cloudSettings = cloud.settings {
            next.settings.monthlyBudget = cloudSettings.monthlyBudget
            next.settings.theme = cloudSettings.theme
            next.settings.defaultReminder = cloudSettings.defaultReminder
            next.settings.desktopNotify = cloudSettings.desktopNotify
            next.settings.reminderSound = cloudSettings.reminderSound
            next.settings.ai.baseUrl = cloudSettings.ai.baseUrl
            next.settings.ai.model = cloudSettings.ai.model
            // apiKey / weather 保持本机值（next.settings 已从 local 拷贝）
        }
        next.projects = cloud.projects
        next.events = cloud.events
        next.transactions = cloud.transactions
        next.notes = cloud.notes
        next.sync = cloud.sync
        var normalized = Normalizer.normalizeState(next)
        ensureSyncState(&normalized)
        return normalized
    }
}

/// 本地变更检测基线（不持久化）。
struct SyncSnapshot: Equatable {
    var records: [String: [String: String]] = [:]
    var settings: String = ""
}

// MARK: - 同步 HTTP 客户端

@MainActor
final class SyncClient {
    private let urlSession: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 300
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.urlSession = URLSession(configuration: config)
    }

    // MARK: 校验

    /// 只接受 http/https；去掉尾部 `/`、query、hash；空地址无效。
    static func normalizeServerUrl(_ raw: String) -> String? {
        let trimmed = raw.trimmed
        guard !trimmed.isEmpty, trimmed.count <= 500 else { return nil }
        guard var comps = URLComponents(string: trimmed) else { return nil }
        guard let scheme = comps.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        guard let host = comps.host, !host.isEmpty else { return nil }
        comps.query = nil
        comps.fragment = nil
        var str = comps.string ?? ""
        while str.hasSuffix("/") { str.removeLast() }
        guard !str.isEmpty else { return nil }
        return str
    }

    /// 用户名 2–24 位中文 / 字母 / 数字 / 下划线 / 短横线。
    static func normalizeUsername(_ raw: String) -> String? {
        let s = raw.trimmed
        guard (2...24).contains(s.count) else { return nil }
        for ch in s {
            let ok = ch.isLetter || ch.isNumber || ch == "_" || ch == "-"
            if !ok { return nil }
        }
        return s
    }

    /// 密码 8–128 位（不裁剪空白，按用户输入提交）。
    static func isValidPassword(_ raw: String) -> Bool {
        (8...128).contains(raw.count)
    }

    // MARK: 认证

    func login(serverUrl: String, username: String, password: String) async throws -> SyncAuthResult {
        try await auth(path: "/api/auth/login", serverUrl: serverUrl, username: username, password: password)
    }

    func register(serverUrl: String, username: String, password: String) async throws -> SyncAuthResult {
        try await auth(path: "/api/auth/register", serverUrl: serverUrl, username: username, password: password)
    }

    private func auth(path: String, serverUrl: String, username: String, password: String) async throws -> SyncAuthResult {
        guard let url = URL(string: serverUrl + path) else {
            throw SyncFailure("同步服务器地址无效，请填写以 http:// 或 https:// 开头的地址。")
        }
        let body = try? JSONSerialization.data(withJSONObject: ["username": username, "password": password])
        let (data, status) = try await perform(url: url, method: "POST", body: body, token: nil)
        guard status == 200 || status == 201 else {
            throw SyncFailure(errorMessage(from: data, status: status))
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = obj["token"] as? String, !token.isEmpty else {
            throw SyncFailure("同步服务器返回的数据格式不正确。")
        }
        var name = username
        if let user = obj["user"] as? [String: Any], let u = user["username"] as? String, !u.isEmpty {
            name = u
        }
        return SyncAuthResult(token: token, username: name)
    }

    /// 退出登录：失败也由调用方清理本地会话。
    func logout(serverUrl: String, token: String) async {
        guard !serverUrl.isEmpty, !token.isEmpty, let url = URL(string: serverUrl + "/api/auth/logout") else { return }
        _ = try? await perform(url: url, method: "POST", body: nil, token: token)
    }

    // MARK: 同步

    func fetch(serverUrl: String, token: String) async throws -> SyncCloudResult {
        guard let url = URL(string: serverUrl + "/api/sync") else {
            throw SyncFailure("同步服务器地址无效，请填写以 http:// 或 https:// 开头的地址。")
        }
        let (data, status) = try await perform(url: url, method: "GET", body: nil, token: token)
        return try handleSyncResponse(data: data, status: status)
    }

    func push(
        serverUrl: String,
        token: String,
        state: SyncedState,
        files: [String: JSONValue] = [:]
    ) async throws -> SyncCloudResult {
        guard let url = URL(string: serverUrl + "/api/sync") else {
            throw SyncFailure("同步服务器地址无效，请填写以 http:// 或 https:// 开头的地址。")
        }
        let payload = SyncPushBody(state: state, files: files)
        guard let body = try? JSONEncoder().encode(payload) else {
            throw SyncFailure("无法构造同步请求。")
        }
        let (data, status) = try await perform(url: url, method: "POST", body: body, token: token)
        return try handleSyncResponse(data: data, status: status)
    }

    private func handleSyncResponse(data: Data, status: Int) throws -> SyncCloudResult {
        if status == 401 {
            throw SyncFailure(errorMessage(from: data, status: status), unauthorized: true)
        }
        guard status == 200 else {
            throw SyncFailure(errorMessage(from: data, status: status))
        }
        guard let response = try? JSONDecoder().decode(SyncHTTPResponse.self, from: data) else {
            throw SyncFailure("同步服务器返回的数据格式不正确。")
        }
        return SyncCloudResult(version: response.version ?? 0, state: response.state, files: response.files ?? [:])
    }

    // MARK: 底层请求

    private func perform(url: URL, method: String, body: Data?, token: String?) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let token = token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, response) = try await urlSession.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            return (data, status)
        } catch let error as URLError {
            if error.code == .timedOut {
                throw SyncFailure("连接同步服务器超时，请稍后再试。")
            }
            throw SyncFailure("无法连接同步服务器，请检查服务器地址和网络。")
        } catch {
            throw SyncFailure("无法连接同步服务器，请检查服务器地址和网络。")
        }
    }

    private func errorMessage(from data: Data, status: Int) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let message = obj["error"] as? String, !message.isEmpty {
            return message
        }
        if status == 401 { return "登录已失效，请重新登录。" }
        if status == 404 { return "同步服务器地址不正确（404）。" }
        if status == 0 { return "同步服务器没有响应，请检查服务器地址和网络。" }
        return "同步服务器返回错误（\(status)）。"
    }
}

private struct SyncPushBody: Codable {
    var state: SyncedState
    var files: [String: JSONValue]
}

private struct SyncHTTPResponse: Decodable {
    var version: Int?
    var state: SyncedState?
    var files: [String: JSONValue]?

    enum CodingKeys: String, CodingKey { case version, state, files }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? nil
        state = (try? c.decodeIfPresent(SyncedState.self, forKey: .state)) ?? nil
        files = (try? c.decodeIfPresent([String: JSONValue].self, forKey: .files)) ?? nil
    }
}
