import Foundation

// MARK: - 基础工具

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    func truncated(_ maxLength: Int) -> String {
        guard maxLength >= 0 else { return self }
        return count > maxLength ? String(prefix(maxLength)) : self
    }
}

/// 任意 JSON 值：附件等本客户端不解释的字段原样透传，避免同步丢失。
enum JSONValue: Codable, Equatable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let b = try? c.decode(Bool.self) { self = .bool(b); return }
        if let n = try? c.decode(Double.self) { self = .number(n); return }
        if let s = try? c.decode(String.self) { self = .string(s); return }
        if let a = try? c.decode([JSONValue].self) { self = .array(a); return }
        if let o = try? c.decode([String: JSONValue].self) { self = .object(o); return }
        self = .null
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .number(let n): try c.encode(n)
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }
}

/// 解码数组时跳过坏元素，避免一条脏数据毁掉整个导入 / 同步结果。
func decodeLossyArray<T: Decodable, K: CodingKey>(
    _ type: T.Type,
    from container: KeyedDecodingContainer<K>,
    forKey key: K
) -> [T] {
    guard var arr = try? container.nestedUnkeyedContainer(forKey: key) else { return [] }
    var out: [T] = []
    while !arr.isAtEnd {
        let before = arr.currentIndex
        if let item = try? arr.decode(T.self) {
            out.append(item)
        } else {
            _ = try? arr.decode(JSONValue.self)
        }
        if arr.currentIndex == before { break }
    }
    return out
}

// MARK: - 常量

enum ShijiConst {
    static let stateVersion = 1
    static let expenseCategories = ["餐饮", "交通", "居住", "购物", "娱乐", "医疗", "学习", "其他"]
    static let incomeCategories = ["工资", "奖金", "理财", "兼职", "其他收入"]
    static let projectColors = ["#4a7663", "#a86045", "#4a7288", "#4b7f62", "#8a6e3a", "#776a96"]
    static let projectStatuses = ["active", "paused", "done"]
    static let noteCollections = ["工作方法", "设计笔记", "读书摘录", "生活灵感"]
    static let noteMaxTitle = 120
    static let noteMaxContent = 20_000
    static let noteTagMax = 8
    static let noteTagMaxLength = 24
    static let reminderOptions: [Int?] = [nil, 0, 5, 15, 30, 60, 180, 1440]
    static let defaultWeatherPlace = Place(id: "beijing", name: "北京", latitude: 39.9042, longitude: 116.4074)
    static let defaultAIBaseURL = "https://api.openai.com/v1"
    static let defaultAIModel = "gpt-4o-mini"
    static let maxReminderMinutes = 10_080
    static let maxTombstones = 5_000
    static let syncKinds: [(kind: String, prefix: String)] = [
        ("projects", "p"), ("events", "e"), ("transactions", "t"), ("notes", "n"),
    ]

    static func categoryList(_ type: String) -> [String] {
        type == "income" ? incomeCategories : expenseCategories
    }

    static func statusLabel(_ status: String) -> String {
        switch status {
        case "active": return "进行中"
        case "paused": return "已暂停"
        case "done": return "已完成"
        default: return status
        }
    }

    static func colorHex(_ hex: String) -> String {
        let s = hex.trimmed
        if s.count == 7, s.hasPrefix("#"), s.dropFirst().allSatisfy({ $0.isHexDigit }) { return s.uppercased() }
        return "#4a7663"
    }

    static func isHexColor(_ s: String) -> Bool {
        s.count == 7 && s.hasPrefix("#") && s.dropFirst().allSatisfy { $0.isHexDigit }
    }
}

// MARK: - 模型

struct Place: Codable, Equatable {
    var id: String
    var name: String
    var latitude: Double
    var longitude: Double

    init(id: String = "custom", name: String, latitude: Double, longitude: Double) {
        self.id = id
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
    }

    enum CodingKeys: String, CodingKey { case id, name, latitude, longitude }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? "custom"
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        latitude = (try? c.decode(Double.self, forKey: .latitude)) ?? 0
        longitude = (try? c.decode(Double.self, forKey: .longitude)) ?? 0
    }
}

struct AISettings: Codable, Equatable {
    var baseUrl: String
    var model: String
    var apiKey: String

    init(baseUrl: String = ShijiConst.defaultAIBaseURL, model: String = ShijiConst.defaultAIModel, apiKey: String = "") {
        self.baseUrl = baseUrl
        self.model = model
        self.apiKey = apiKey
    }

    enum CodingKeys: String, CodingKey { case baseUrl, model, apiKey }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        baseUrl = (try? c.decode(String.self, forKey: .baseUrl)) ?? ""
        model = (try? c.decode(String.self, forKey: .model)) ?? ""
        apiKey = (try? c.decode(String.self, forKey: .apiKey)) ?? ""
    }
}

struct AppSettings: Codable, Equatable {
    var monthlyBudget: Double
    var theme: String
    var defaultReminder: Int?
    var desktopNotify: Bool
    var reminderSound: Bool
    var weather: Place?
    var ai: AISettings

    init(
        monthlyBudget: Double = 6500,
        theme: String = "light",
        defaultReminder: Int? = 15,
        desktopNotify: Bool = true,
        reminderSound: Bool = true,
        weather: Place? = nil,
        ai: AISettings = AISettings()
    ) {
        self.monthlyBudget = monthlyBudget
        self.theme = theme
        self.defaultReminder = defaultReminder
        self.desktopNotify = desktopNotify
        self.reminderSound = reminderSound
        self.weather = weather
        self.ai = ai
    }

    enum CodingKeys: String, CodingKey {
        case monthlyBudget, theme, defaultReminder, desktopNotify, reminderSound, weather, ai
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
        weather = (try? c.decodeIfPresent(Place.self, forKey: .weather)) ?? nil
        ai = (try? c.decode(AISettings.self, forKey: .ai)) ?? AISettings()
    }

    /// 必须保留 null：defaultReminder = nil 表示「不提醒」，字段缺失会被理解为默认 15 分钟。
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
        if let w = weather {
            try c.encode(w, forKey: .weather)
        } else {
            try c.encodeNil(forKey: .weather)
        }
        try c.encode(ai, forKey: .ai)
    }
}

struct ProjectTask: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var done: Bool
    var completedAt: Int64?
    var startDate: String?
    var endDate: String?
    var createdAt: Int64

    init(
        id: String,
        title: String,
        done: Bool = false,
        completedAt: Int64? = nil,
        startDate: String? = nil,
        endDate: String? = nil,
        createdAt: Int64
    ) {
        self.id = id
        self.title = title
        self.done = done
        self.completedAt = completedAt
        self.startDate = startDate
        self.endDate = endDate
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, done, completedAt, startDate, endDate, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? ""
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        done = (try? c.decode(Bool.self, forKey: .done)) ?? false
        completedAt = (try? c.decodeIfPresent(Int64.self, forKey: .completedAt)) ?? nil
        startDate = (try? c.decodeIfPresent(String.self, forKey: .startDate)) ?? nil
        endDate = (try? c.decodeIfPresent(String.self, forKey: .endDate)) ?? nil
        createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? 0
    }
}

/// 项目位置（WGS84），与 Web 端 `project.location` 对齐。
struct ProjectLocation: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    /// 位置名称 / 地址，可为空，最长 120 字。
    var address: String
    /// 记录时刻（毫秒时间戳），可为 0。
    var capturedAt: Int64

    init(latitude: Double, longitude: Double, address: String = "", capturedAt: Int64 = 0) {
        self.latitude = latitude
        self.longitude = longitude
        self.address = address
        self.capturedAt = capturedAt
    }

    enum CodingKeys: String, CodingKey {
        case latitude, longitude, address, capturedAt
    }

    /// 宽松解码：address / capturedAt 类型不对时回退默认值；坐标为非有限数或越界时抛错，由 Project 降级为 nil。
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let lat = (try? c.decode(Double.self, forKey: .latitude)) ?? .nan
        let lng = (try? c.decode(Double.self, forKey: .longitude)) ?? .nan
        guard lat.isFinite, lng.isFinite, lat >= -90, lat <= 90, lng >= -180, lng <= 180 else {
            throw DecodingError.dataCorruptedError(forKey: .latitude, in: c, debugDescription: "invalid project location")
        }
        latitude = lat
        longitude = lng
        address = ((try? c.decode(String.self, forKey: .address)) ?? "").trimmed.truncated(120)
        let rawTime = (try? c.decode(Double.self, forKey: .capturedAt)) ?? 0
        if rawTime.isFinite, rawTime > 0, rawTime <= 4_102_444_800_000 {
            capturedAt = Int64(rawTime.rounded())
        } else {
            capturedAt = 0
        }
    }
}

struct Project: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var description: String
    var color: String
    var status: String
    var budget: Double
    var startDate: String
    var endDate: String
    var tasks: [ProjectTask]
    var createdAt: Int64
    /// 项目位置；旧数据无此字段时为 nil。
    var location: ProjectLocation? = nil

    init(
        id: String,
        name: String,
        description: String = "",
        color: String = ShijiConst.projectColors[0],
        status: String = "active",
        budget: Double = 0,
        startDate: String,
        endDate: String,
        tasks: [ProjectTask] = [],
        createdAt: Int64,
        location: ProjectLocation? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.color = color
        self.status = status
        self.budget = budget
        self.startDate = startDate
        self.endDate = endDate
        self.tasks = tasks
        self.createdAt = createdAt
        self.location = location
    }

    enum CodingKeys: String, CodingKey {
        case id, name, description, color, status, budget, startDate, endDate, tasks, createdAt, location
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? ""
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        description = (try? c.decode(String.self, forKey: .description)) ?? ""
        color = (try? c.decode(String.self, forKey: .color)) ?? ShijiConst.projectColors[0]
        status = (try? c.decode(String.self, forKey: .status)) ?? "active"
        budget = (try? c.decode(Double.self, forKey: .budget)) ?? 0
        startDate = (try? c.decode(String.self, forKey: .startDate)) ?? ""
        endDate = (try? c.decode(String.self, forKey: .endDate)) ?? ""
        tasks = decodeLossyArray(ProjectTask.self, from: c, forKey: .tasks)
        createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? 0
        location = (try? c.decodeIfPresent(ProjectLocation.self, forKey: .location)) ?? nil
    }
}

struct EventItem: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var date: String
    var start: String
    var end: String
    var allDay: Bool
    var reminder: Int?
    var projectId: String?
    var note: String
    var done: Bool
    var completedAt: Int64?
    var createdAt: Int64

    init(
        id: String,
        title: String,
        date: String,
        start: String = "09:00",
        end: String = "10:00",
        allDay: Bool = false,
        reminder: Int? = 15,
        projectId: String? = nil,
        note: String = "",
        done: Bool = false,
        completedAt: Int64? = nil,
        createdAt: Int64
    ) {
        self.id = id
        self.title = title
        self.date = date
        self.start = start
        self.end = end
        self.allDay = allDay
        self.reminder = reminder
        self.projectId = projectId
        self.note = note
        self.done = done
        self.completedAt = completedAt
        self.createdAt = createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, date, start, end, allDay, reminder, projectId, note, done, completedAt, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? ""
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        date = (try? c.decode(String.self, forKey: .date)) ?? ""
        start = (try? c.decode(String.self, forKey: .start)) ?? "09:00"
        end = (try? c.decode(String.self, forKey: .end)) ?? "10:00"
        allDay = (try? c.decode(Bool.self, forKey: .allDay)) ?? false
        reminder = (try? c.decodeIfPresent(Int.self, forKey: .reminder)) ?? nil
        projectId = (try? c.decodeIfPresent(String.self, forKey: .projectId)) ?? nil
        note = (try? c.decode(String.self, forKey: .note)) ?? ""
        done = (try? c.decode(Bool.self, forKey: .done)) ?? false
        completedAt = (try? c.decodeIfPresent(Int64.self, forKey: .completedAt)) ?? nil
        createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? 0
    }
}

struct TransactionItem: Codable, Identifiable, Equatable {
    var id: String
    var type: String
    var amount: Double
    var category: String
    var projectId: String?
    var date: String
    var note: String
    var tags: [String]
    /// 账目附件元数据：本端不管理附件文件，原样透传给 Web 端。
    var attachments: [JSONValue]
    var createdAt: Int64

    init(
        id: String,
        type: String,
        amount: Double,
        category: String,
        projectId: String? = nil,
        date: String,
        note: String = "",
        tags: [String] = [],
        attachments: [JSONValue] = [],
        createdAt: Int64
    ) {
        self.id = id
        self.type = type
        self.amount = amount
        self.category = category
        self.projectId = projectId
        self.date = date
        self.note = note
        self.tags = tags
        self.attachments = attachments
        self.createdAt = createdAt
    }

    /// 附件文件名，供报销明细表「附件」列使用。
    var attachmentNames: [String] {
        attachments.compactMap { value in
            guard case .object(let object) = value,
                  case .string(let rawName) = object["name"] else { return nil }
            let name = rawName.trimmed
            return name.isEmpty ? nil : name
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, type, amount, category, projectId, date, note, tags, attachments, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? ""
        type = (try? c.decode(String.self, forKey: .type)) ?? "expense"
        amount = (try? c.decode(Double.self, forKey: .amount)) ?? 0
        category = (try? c.decode(String.self, forKey: .category)) ?? ""
        projectId = (try? c.decodeIfPresent(String.self, forKey: .projectId)) ?? nil
        date = (try? c.decode(String.self, forKey: .date)) ?? ""
        note = (try? c.decode(String.self, forKey: .note)) ?? ""
        tags = (try? c.decodeIfPresent([String].self, forKey: .tags)) ?? []
        attachments = decodeLossyArray(JSONValue.self, from: c, forKey: .attachments)
        createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? 0
    }
}

struct NoteItem: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var content: String
    var collection: String
    var projectId: String
    var tags: [String]
    var attachments: [JSONValue]
    var pinned: Bool
    var createdAt: Int64
    var updatedAt: Int64

    init(
        id: String,
        title: String,
        content: String = "",
        collection: String = "",
        projectId: String = "",
        tags: [String] = [],
        attachments: [JSONValue] = [],
        pinned: Bool = false,
        createdAt: Int64,
        updatedAt: Int64? = nil
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.collection = collection
        self.projectId = projectId
        self.tags = tags
        self.attachments = attachments
        self.pinned = pinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, content, collection, projectId, tags, attachments, pinned, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? ""
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        content = (try? c.decode(String.self, forKey: .content)) ?? ""
        collection = (try? c.decode(String.self, forKey: .collection)) ?? ""
        projectId = (try? c.decode(String.self, forKey: .projectId)) ?? ""
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        attachments = (try? c.decode([JSONValue].self, forKey: .attachments)) ?? []
        pinned = (try? c.decode(Bool.self, forKey: .pinned)) ?? false
        createdAt = (try? c.decode(Int64.self, forKey: .createdAt)) ?? 0
        updatedAt = (try? c.decode(Int64.self, forKey: .updatedAt)) ?? 0
    }
}

/// 同步元数据：记录修订时间与墓碑（删除时间），与服务端 / Web 端字段一致。
struct SyncState: Codable, Equatable {
    var revisions: [String: Int64]
    var tombstones: [String: Int64]
    var settingsUpdatedAt: Int64

    init(revisions: [String: Int64] = [:], tombstones: [String: Int64] = [:], settingsUpdatedAt: Int64 = 0) {
        self.revisions = revisions
        self.tombstones = tombstones
        self.settingsUpdatedAt = settingsUpdatedAt
    }

    enum CodingKeys: String, CodingKey { case revisions, tombstones, settingsUpdatedAt }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        revisions = (try? c.decode([String: Int64].self, forKey: .revisions)) ?? [:]
        tombstones = (try? c.decode([String: Int64].self, forKey: .tombstones)) ?? [:]
        settingsUpdatedAt = (try? c.decode(Int64.self, forKey: .settingsUpdatedAt)) ?? 0
    }
}

struct AppState: Codable, Equatable {
    var version: Int
    var settings: AppSettings
    var projects: [Project]
    var events: [EventItem]
    var transactions: [TransactionItem]
    var notes: [NoteItem]
    var sync: SyncState

    init(
        version: Int = 1,
        settings: AppSettings = AppSettings(),
        projects: [Project] = [],
        events: [EventItem] = [],
        transactions: [TransactionItem] = [],
        notes: [NoteItem] = [],
        sync: SyncState = SyncState()
    ) {
        self.version = version
        self.settings = settings
        self.projects = projects
        self.events = events
        self.transactions = transactions
        self.notes = notes
        self.sync = sync
    }

    enum CodingKeys: String, CodingKey {
        case version, settings, projects, events, transactions, notes, sync
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(Int.self, forKey: .version)) ?? 1
        settings = (try? c.decode(AppSettings.self, forKey: .settings)) ?? AppSettings()
        projects = decodeLossyArray(Project.self, from: c, forKey: .projects)
        events = decodeLossyArray(EventItem.self, from: c, forKey: .events)
        transactions = decodeLossyArray(TransactionItem.self, from: c, forKey: .transactions)
        notes = decodeLossyArray(NoteItem.self, from: c, forKey: .notes)
        sync = (try? c.decode(SyncState.self, forKey: .sync)) ?? SyncState()
    }
}

// MARK: - 规范化（对齐 Web 版 model.js）

enum Normalizer {
    static func normalizeState(_ raw: AppState, now: Int64 = DateUtils.nowMs()) -> AppState {
        var state = AppState()
        state.version = ShijiConst.stateVersion
        state.settings = normalizeSettings(raw.settings)
        state.projects = raw.projects.compactMap { normalizeProject($0, now: now) }
        let validIds = Set(state.projects.map { $0.id })
        state.events = raw.events.compactMap { normalizeEvent($0, validProjectIds: validIds, now: now) }
        state.transactions = raw.transactions.compactMap { normalizeTransaction($0, validProjectIds: validIds, now: now) }
        state.notes = raw.notes.compactMap { normalizeNote($0, validProjectIds: validIds, now: now) }
        state.sync = normalizeSync(raw.sync)
        return state
    }

    static func normalizeReminder(_ value: Int?) -> Int? {
        guard let v = value else { return nil }
        if v < 0 { return nil }
        return min(v, ShijiConst.maxReminderMinutes)
    }

    static func normalizeSettings(_ raw: AppSettings) -> AppSettings {
        var s = raw
        let budget = raw.monthlyBudget.isFinite ? raw.monthlyBudget : 6500
        s.monthlyBudget = DateUtils.roundMoney(max(0, min(budget, 999_999_999.99)))
        s.theme = raw.theme == "dark" ? "dark" : "light"
        s.defaultReminder = normalizeReminder(raw.defaultReminder)
        s.weather = normalizePlace(raw.weather)
        s.ai = normalizeAISettings(raw.ai)
        return s
    }

    static func normalizePlace(_ raw: Place?) -> Place? {
        guard let p = raw,
              p.latitude.isFinite, p.longitude.isFinite,
              p.latitude >= -90, p.latitude <= 90,
              p.longitude >= -180, p.longitude <= 180
        else { return nil }
        let name = p.name.trimmed.truncated(40)
        let id = p.id.trimmed.isEmpty ? "custom" : p.id.trimmed.truncated(80)
        return Place(id: id, name: name.isEmpty ? "当前位置" : name, latitude: p.latitude, longitude: p.longitude)
    }

    static func normalizeAISettings(_ raw: AISettings) -> AISettings {
        var base = raw.baseUrl.trimmed.truncated(300)
        if !base.isEmpty {
            let lower = base.lowercased()
            if !(lower.hasPrefix("http://") || lower.hasPrefix("https://")) {
                base = ""
            } else {
                while base.hasSuffix("/") { base.removeLast() }
            }
        }
        let model = raw.model.trimmed.truncated(80)
        let key = raw.apiKey.trimmed.truncated(300)
        return AISettings(baseUrl: base, model: model, apiKey: key)
    }

    static func normalizeSync(_ raw: SyncState) -> SyncState {
        var out = SyncState()
        for (k, v) in raw.revisions {
            let key = k.trimmed.truncated(160)
            guard !key.isEmpty else { continue }
            out.revisions[key] = max(0, v)
        }
        for (k, v) in raw.tombstones {
            let key = k.trimmed.truncated(160)
            guard !key.isEmpty, v > 0 else { continue }
            out.tombstones[key] = v
        }
        out.settingsUpdatedAt = max(0, raw.settingsUpdatedAt)
        return out
    }

    static func normalizeProject(_ raw: Project, now: Int64) -> Project? {
        let name = raw.name.trimmed.truncated(60)
        guard !name.isEmpty else { return nil }
        let today = DateUtils.todayStr()
        var p = raw
        p.id = raw.id.trimmed.isEmpty ? IDGen.uid("p") : raw.id.trimmed
        p.name = name
        p.description = raw.description.trimmed.truncated(300)
        p.color = ShijiConst.colorHex(raw.color)
        p.status = ShijiConst.projectStatuses.contains(raw.status) ? raw.status : "active"
        let budget = raw.budget.isFinite ? raw.budget : 0
        p.budget = DateUtils.roundMoney(max(0, min(budget, 999_999_999.99)))
        let start = DateUtils.isDateStr(raw.startDate) ? raw.startDate : today
        let endRaw = DateUtils.isDateStr(raw.endDate) ? raw.endDate : start
        p.startDate = start
        p.endDate = endRaw < start ? start : endRaw
        p.createdAt = raw.createdAt > 0 ? raw.createdAt : now
        p.location = normalizeProjectLocation(raw.location)

        var seenTaskIds = Set<String>()
        var tasks: [ProjectTask] = []
        for t in raw.tasks {
            guard tasks.count < 80 else { break }
            let title = t.title.trimmed.truncated(80)
            guard !title.isEmpty else { continue }
            var id = t.id.trimmed
            if id.isEmpty || seenTaskIds.contains(id) { id = IDGen.uid("task") }
            seenTaskIds.insert(id)
            let done = t.done
            var completedAt: Int64? = nil
            if done {
                completedAt = (t.completedAt ?? 0) > 0 ? t.completedAt : p.createdAt
            }
            var startDate: String? = (t.startDate.flatMap { DateUtils.isDateStr($0) ? $0 : nil })
            var endDate: String? = (t.endDate.flatMap { DateUtils.isDateStr($0) ? $0 : nil })
            if startDate == nil, let e = endDate { startDate = e }
            if endDate == nil, let s = startDate { endDate = s }
            if let s = startDate, let e = endDate, e < s { endDate = s }
            tasks.append(ProjectTask(
                id: id,
                title: title,
                done: done,
                completedAt: completedAt,
                startDate: startDate,
                endDate: endDate,
                createdAt: t.createdAt > 0 ? t.createdAt : now
            ))
        }
        p.tasks = tasks
        return p
    }

    /// 位置归一化：坐标非法（非有限 / 越界）整体丢弃；地址 trim + 截 120 字；时间戳负值归 0。
    static func normalizeProjectLocation(_ raw: ProjectLocation?) -> ProjectLocation? {
        guard let loc = raw,
              loc.latitude.isFinite, loc.longitude.isFinite,
              loc.latitude >= -90, loc.latitude <= 90,
              loc.longitude >= -180, loc.longitude <= 180
        else { return nil }
        return ProjectLocation(
            latitude: loc.latitude,
            longitude: loc.longitude,
            address: loc.address.trimmed.truncated(120),
            capturedAt: max(0, loc.capturedAt)
        )
    }

    static func normalizeEvent(_ raw: EventItem, validProjectIds: Set<String>, now: Int64) -> EventItem? {
        let title = raw.title.trimmed.truncated(80)
        guard !title.isEmpty else { return nil }
        let date = raw.date.trimmed
        guard DateUtils.isDateStr(date) else { return nil }
        var e = raw
        e.id = raw.id.trimmed.isEmpty ? IDGen.uid("e") : raw.id.trimmed
        e.title = title
        e.date = date
        e.allDay = raw.allDay
        var start = DateUtils.isValidTime(raw.start) ? raw.start : "09:00"
        var end = DateUtils.isValidTime(raw.end) ? raw.end : "10:00"
        if raw.allDay {
            start = "00:00"
            end = "23:59"
        } else if end <= start {
            end = start == "23:59" ? "23:59" : DateUtils.addMinutesToTime(start, 60)
        }
        e.start = start
        e.end = end
        e.reminder = normalizeReminder(raw.reminder)
        if let pid = raw.projectId, validProjectIds.contains(pid) {
            e.projectId = pid
        } else {
            e.projectId = nil
        }
        e.note = raw.note.trimmed.truncated(600)
        e.done = raw.done
        if raw.done {
            e.completedAt = (raw.completedAt ?? 0) > 0 ? raw.completedAt : now
        } else {
            e.completedAt = nil
        }
        e.createdAt = raw.createdAt > 0 ? raw.createdAt : now
        return e
    }

    static func normalizeTransaction(_ raw: TransactionItem, validProjectIds: Set<String>, now: Int64) -> TransactionItem? {
        guard raw.type == "expense" || raw.type == "income" else { return nil }
        let amountRaw = raw.amount.isFinite ? raw.amount : 0
        let amount = DateUtils.roundMoney(amountRaw)
        guard amount > 0 else { return nil }
        let date = raw.date.trimmed
        guard DateUtils.isDateStr(date) else { return nil }
        let cats = ShijiConst.categoryList(raw.type)
        var t = raw
        t.id = raw.id.trimmed.isEmpty ? IDGen.uid("t") : raw.id.trimmed
        t.amount = amount
        t.category = cats.contains(raw.category) ? raw.category : (cats.last ?? "其他")
        if let pid = raw.projectId, validProjectIds.contains(pid) {
            t.projectId = pid
        } else {
            t.projectId = nil
        }
        t.date = date
        t.note = raw.note.trimmed.truncated(200)
        t.tags = normalizeTags(raw.tags)
        t.createdAt = raw.createdAt > 0 ? raw.createdAt : now
        return t
    }

    static func normalizeTags(_ raw: [String]) -> [String] {
        // 与网页 normalizeNoteTags 一致：空白、逗号、中文逗号、分号、顿号都视为分隔符。
        let separators = CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: ",，;；、"))
        var tokens: [String] = []
        for item in raw {
            tokens.append(contentsOf: item.components(separatedBy: separators))
        }
        var seen = Set<String>()
        var out: [String] = []
        for item in tokens {
            var s = item.trimmed
            while s.hasPrefix("#") { s.removeFirst() }
            s = s.trimmed.truncated(24)
            guard !s.isEmpty else { continue }
            let key = s.lowercased()
            if seen.contains(key) { continue }
            seen.insert(key)
            out.append(s)
            if out.count >= 8 { break }
        }
        return out
    }

    static func normalizeNote(_ raw: NoteItem, validProjectIds: Set<String>, now: Int64) -> NoteItem? {
        let content = raw.content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .truncated(20_000)
        let trimmedTitle = raw.title.trimmed.truncated(120)
        if trimmedTitle.isEmpty && content.trimmed.isEmpty { return nil }
        var n = raw
        n.id = raw.id.trimmed.isEmpty ? IDGen.uid("n") : raw.id.trimmed
        n.title = trimmedTitle.isEmpty ? "未命名笔记" : trimmedTitle
        n.content = content
        n.collection = raw.collection.trimmed.truncated(40)
        if validProjectIds.contains(raw.projectId) {
            n.projectId = raw.projectId
        } else {
            n.projectId = ""
        }
        n.tags = normalizeTags(raw.tags)
        n.attachments = raw.attachments
        n.pinned = raw.pinned
        n.createdAt = raw.createdAt > 0 ? raw.createdAt : now
        let updated = raw.updatedAt > 0 ? raw.updatedAt : n.createdAt
        n.updatedAt = max(updated, n.createdAt)
        return n
    }
}

// MARK: - 日程条目（事件 + 带日期任务派生）

/// 总览/日历里的一条安排：既可能来自事件，也可能来自项目里带起止日期的待办。
/// 任务不会写入 `state.events`，而是每次按 `[startDate, endDate]` 派生，
/// 因此修改任务或项目后所有界面立即一致，持久化与同步结构保持不变。
struct ScheduleItem: Identifiable {
    enum Kind: String {
        case event
        case task
    }

    let kind: Kind
    let id: String
    let date: String
    let title: String
    let allDay: Bool
    let start: String
    let end: String
    let reminder: Int?
    let projectId: String?
    let note: String
    let done: Bool
    let completedAt: Int64?
    let createdAt: Int64
    let eventId: String?
    let taskId: String?

    var isTask: Bool { kind == .task }

    init(event: EventItem) {
        kind = .event
        id = event.id
        date = event.date
        title = event.title
        allDay = event.allDay
        start = event.start
        end = event.end
        reminder = event.reminder
        projectId = event.projectId
        note = event.note
        done = event.done
        completedAt = event.completedAt
        createdAt = event.createdAt
        eventId = event.id
        taskId = nil
    }

    init(project: Project, task: ProjectTask, date: String) {
        kind = .task
        id = "task:\(project.id):\(task.id)"
        self.date = date
        title = task.title
        allDay = true
        start = "00:00"
        end = "23:59"
        reminder = nil
        projectId = project.id
        note = ""
        done = task.done
        completedAt = task.completedAt
        createdAt = project.createdAt
        eventId = nil
        taskId = task.id
    }
}

// MARK: - 派生计算（与 Web 版一致）

enum Metrics {
    static func projectProgress(_ project: Project) -> Double {
        if project.status == "done" { return 1 }
        let total = project.tasks.count
        guard total > 0 else { return 0 }
        let done = project.tasks.filter { $0.done }.count
        return Double(done) / Double(total)
    }

    static func projectSpent(_ project: Project, transactions: [TransactionItem]) -> Double {
        let sum = transactions
            .filter { $0.type == "expense" && $0.projectId == project.id }
            .reduce(0.0) { $0 + $1.amount }
        return DateUtils.roundMoney(sum)
    }

    static func budgetSummary(month: String, transactions: [TransactionItem], budget: Double) -> (expense: Double, income: Double, remaining: Double, ratio: Double) {
        var expense = 0.0
        var income = 0.0
        for t in transactions where DateUtils.monthKey(t.date) == month {
            if t.type == "expense" { expense += t.amount } else { income += t.amount }
        }
        expense = DateUtils.roundMoney(expense)
        income = DateUtils.roundMoney(income)
        let remaining = DateUtils.roundMoney(budget - expense)
        let ratio = budget > 0 ? expense / budget : 0
        return (expense, income, remaining, ratio)
    }

    static func categoryTotals(transactions: [TransactionItem], type: String, month: String? = nil) -> [(category: String, total: Double)] {
        var map: [String: Double] = [:]
        for t in transactions where t.type == type {
            if let m = month, DateUtils.monthKey(t.date) != m { continue }
            map[t.category, default: 0] += t.amount
        }
        let order = ShijiConst.categoryList(type)
        return map.map { (category: $0.key, total: DateUtils.roundMoney($0.value)) }
            .sorted { a, b in
                if a.total != b.total { return a.total > b.total }
                let ia = order.firstIndex(of: a.category) ?? Int.max
                let ib = order.firstIndex(of: b.category) ?? Int.max
                return ia < ib
            }
    }

    static func sortedEvents(_ events: [EventItem], on date: String) -> [EventItem] {
        events.filter { $0.date == date }.sorted { a, b in
            if a.allDay != b.allDay { return a.allDay }
            if a.start != b.start { return a.start < b.start }
            if a.title != b.title { return a.title < b.title }
            return a.createdAt < b.createdAt
        }
    }

    static func sortedEventsOnDay(_ events: [EventItem], date: String) -> [EventItem] {
        sortedEvents(events, on: date)
    }

    /// 任务在日程里的起止日期（与 Web `taskDateBounds` 一致）：只有一端则按单日，两端都缺则不排期。
    static func taskDateBounds(_ task: ProjectTask) -> (start: String, end: String)? {
        let rawStart = task.startDate ?? ""
        let rawEnd = task.endDate ?? ""
        let s = DateUtils.isDateStr(rawStart) ? rawStart : ""
        let e = DateUtils.isDateStr(rawEnd) ? rawEnd : ""
        if s.isEmpty && e.isEmpty { return nil }
        let start = s.isEmpty ? e : s
        let end = e.isEmpty ? s : e
        return (start, end < start ? start : end)
    }

    /// 某一天的安排（事件 + 覆盖该日的项目任务），只读派生，不修改 `state`。
    static func scheduleOn(_ state: AppState, on date: String) -> [ScheduleItem] {
        var items: [ScheduleItem] = []
        for event in state.events where event.date == date {
            items.append(ScheduleItem(event: event))
        }
        for project in state.projects {
            for task in project.tasks {
                guard let bounds = taskDateBounds(task),
                      date >= bounds.start, date <= bounds.end else { continue }
                items.append(ScheduleItem(project: project, task: task, date: date))
            }
        }
        return sortScheduleItems(items)
    }

    /// `[start, end]` 日期区间内的安排总数（事件按日期，任务按覆盖天数）。
    static func scheduleCount(_ state: AppState, from start: String, to end: String) -> Int {
        guard start <= end else { return 0 }
        var count = state.events.filter { $0.date >= start && $0.date <= end }.count
        for project in state.projects {
            for task in project.tasks {
                guard let bounds = taskDateBounds(task) else { continue }
                let s = max(bounds.start, start)
                let e = min(bounds.end, end)
                if s <= e, let days = DateUtils.diffDays(s, e) {
                    count += days + 1
                }
            }
        }
        return count
    }

    /// 从 `startDate` 起 N 天内的安排；跨天任务只按窗口内首次出现日列一次（与 Web `scheduleUpcoming` 对齐）。
    static func scheduleUpcoming(_ state: AppState, from startDate: String, days: Int = 7) -> [ScheduleItem] {
        let safeDays = max(1, min(days, 366))
        var seenTasks = Set<String>()
        var items: [ScheduleItem] = []
        for offset in 0..<safeDays {
            let date = DateUtils.addDays(startDate, offset)
            for item in scheduleOn(state, on: date) {
                if item.isTask {
                    if seenTasks.contains(item.id) { continue }
                    seenTasks.insert(item.id)
                }
                items.append(item)
            }
        }
        return items
    }

    /// 统一排序：全天事件 → 待办 → 定时事件；组内按标题本地化比较，定时事件先按开始时间，再按 id 稳定收尾。
    static func sortScheduleItems(_ items: [ScheduleItem]) -> [ScheduleItem] {
        let locale = Locale(identifier: "zh_CN")
        return items.sorted { a, b in
            let ga = scheduleGroup(a)
            let gb = scheduleGroup(b)
            if ga != gb { return ga < gb }
            if ga == 2, a.start != b.start { return a.start < b.start }
            let titleOrder = a.title.compare(b.title, options: [], range: nil, locale: locale)
            if titleOrder != .orderedSame { return titleOrder == .orderedAscending }
            return a.id < b.id
        }
    }

    private static func scheduleGroup(_ item: ScheduleItem) -> Int {
        if item.kind == .task { return 1 }
        return item.allDay ? 0 : 2
    }

    static func transactionsOn(_ transactions: [TransactionItem], date: String) -> [TransactionItem] {
        transactions.filter { $0.date == date }.sorted { a, b in
            if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
            return a.id < b.id
        }
    }

    /// 活跃项目在前（进行中 → 暂停 → 已完成），同状态按创建时间倒序。
    static func sortedProjects(_ projects: [Project]) -> [Project] {
        let rank: [String: Int] = ["active": 0, "paused": 1, "done": 2]
        return projects.sorted { a, b in
            let ra = rank[a.status] ?? 3
            let rb = rank[b.status] ?? 3
            if ra != rb { return ra < rb }
            if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
            return a.name < b.name
        }
    }

    /// 新任务默认排期（与 Web / Android / Harmony 的 `nextTaskRange` 契约一致）：
    /// 接在项目内最后一个已排期任务之后，默认 2 天，并夹在项目周期内；
    /// 项目未设置周期时退回今天单日，保证新任务总能出现在总览 / 日历。
    static func nextTaskRange(project: Project) -> (start: String, end: String) {
        let hasStart = DateUtils.isDateStr(project.startDate)
        let hasEnd = DateUtils.isDateStr(project.endDate)
        guard hasStart || hasEnd else {
            let today = DateUtils.todayStr()
            return (today, today)
        }
        let projectStart = hasStart ? project.startDate : project.endDate
        let rawEnd = hasEnd ? project.endDate : project.startDate
        let projectEnd = rawEnd < projectStart ? projectStart : rawEnd
        var cursor = projectStart
        for t in project.tasks {
            guard let bounds = taskDateBounds(t) else { continue }
            let next = DateUtils.addDays(bounds.end, 1)
            if next > cursor { cursor = next }
        }
        if cursor > projectEnd {
            let tail = DateUtils.addDays(projectEnd, -1)
            cursor = tail < projectStart ? projectStart : tail
        }
        let twoDaysLater = DateUtils.addDays(cursor, 1)
        return (cursor, twoDaysLater > projectEnd ? projectEnd : twoDaysLater)
    }

    /// 快捷提示词用的工作区概览（AI 上下文）。
    static func workspaceDigest(_ state: AppState) -> String {
        let today = DateUtils.todayStr()
        var lines: [String] = []
        lines.append("今天：\(DateUtils.fullDateLabel(today))")
        if let defaultReminder = Normalizer.normalizeReminder(state.settings.defaultReminder) {
            lines.append("新日程默认提醒：\(DateUtils.reminderLabel(defaultReminder))")
        }
        let active = sortedProjects(state.projects).filter { $0.status == "active" }
        if !active.isEmpty {
            lines.append("进行中项目：")
            for p in active.prefix(6) {
                let done = p.tasks.filter { $0.done }.count
                let spent = projectSpent(p, transactions: state.transactions)
                lines.append("- \(p.name)（任务 \(done)/\(p.tasks.count)，已花 ¥\(DateUtils.money(spent))\(p.budget > 0 ? " / 预算 ¥\(DateUtils.money(p.budget))" : "")，\(p.startDate) 至 \(p.endDate)）")
            }
            for p in active {
                let pendingTasks = p.tasks
                    .filter { !$0.done && !$0.title.trimmed.isEmpty }
                    .prefix(20)
                    .map { $0.title.trimmed }
                if !pendingTasks.isEmpty {
                    lines.append("- 项目「\(p.name)」未完成任务：\(pendingTasks.joined(separator: "、"))")
                }
            }
        }
        let upcoming = state.events
            .filter { $0.date >= today && !$0.done }
            .sorted { a, b in
                if a.date != b.date { return a.date < b.date }
                if a.allDay != b.allDay { return a.allDay }
                return a.start < b.start
            }
            .prefix(8)
        if !upcoming.isEmpty {
            lines.append("接下来的日程：")
            for e in upcoming {
                let rel = DateUtils.relativeDayLabel(e.date)
                let day = rel.isEmpty ? DateUtils.dayLabel(e.date) : rel
                lines.append("- \(day) \(DateUtils.timeRangeLabel(start: e.start, end: e.end, allDay: e.allDay)) \(e.title)\(e.done ? "（已完成）" : "")")
            }
        }
        let month = DateUtils.monthKey(today)
        let summary = budgetSummary(month: month, transactions: state.transactions, budget: state.settings.monthlyBudget)
        lines.append("本月支出 ¥\(DateUtils.money(summary.expense))，收入 ¥\(DateUtils.money(summary.income))，预算 ¥\(DateUtils.money(state.settings.monthlyBudget))。")
        return lines.joined(separator: "\n")
    }
}
