import SwiftUI
import UIKit
import Combine
import UniformTypeIdentifiers
import UserNotifications

// MARK: - 设置页

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss

    // 账号
    @State private var serverUrl = ""
    @State private var username = ""
    @State private var password = ""

    // 日程 / 预算
    @State private var budgetText = ""
    @State private var budgetError: String? = nil

    // 天气
    @State private var cityInput = ""
    @State private var citySearching = false
    @State private var cityLocating = false
    @State private var cityError: String? = nil

    // AI
    @State private var aiBaseUrl = ""
    @State private var aiModel = ""
    @State private var aiKey = ""
    @State private var showAIKey = false
    @State private var aiTesting = false
    @State private var aiFormError: String? = nil
    @State private var aiTestResult: TestOutcome? = nil

    // 通知
    @State private var notifyStatus: UNAuthorizationStatus? = nil

    // 数据
    @State private var showImporter = false
    @State private var pendingImport: AppState? = nil
    @State private var importError: String? = nil
    @State private var pendingConfirm: ConfirmKind? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    appearanceSection
                    prefsSection
                    weatherSection
                    aiSection
                    syncSection
                    dataSection
                    aboutSection
                }
                .pageContentPadding(bottom: 44)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg)
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") {
                        dismiss()
                    }
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundColor(Theme.inkSoft)
                }
            }
        }
        .shijiTheme(store)
        .onAppear {
            loadDrafts()
        }
        .onChange(of: store.syncSession.isLoggedIn) { loggedIn in
            if loggedIn {
                password = ""
                serverUrl = store.syncSession.serverUrl
                username = store.syncSession.username
                store.showToast("已登录 \(store.syncSession.username)", kind: .success)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            refreshNotifyStatus()
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json, .plainText],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
        .alert(confirmTitle, isPresented: confirmPresented, presenting: pendingConfirm) { kind in
            switch kind {
            case .restore:
                Button("恢复示例数据", role: .destructive) { performRestore() }
            case .clear:
                Button("清空全部数据", role: .destructive) { performClear() }
            case .importBackup:
                Button("整库替换", role: .destructive) { performImport() }
            }
            Button("取消", role: .cancel) { pendingConfirm = nil }
        } message: { kind in
            Text(confirmMessage(kind))
        }
    }

    // MARK: - 外观

    private var appearanceSection: some View {
        SettingsSection("外观", symbol: "circle.lefthalf.filled") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    ThemeChoiceCard(
                        title: "浅色 · 清岚",
                        subtitle: "米白纸面、墨绿主色，白天清爽柔和",
                        preview: Theme.lightPreview,
                        selected: store.state.settings.theme != "dark"
                    ) {
                        store.setTheme("light")
                    }
                    ThemeChoiceCard(
                        title: "深色 · 夜岚",
                        subtitle: "低亮墨绿底，夜间专注不刺眼",
                        preview: Theme.darkPreview,
                        selected: store.state.settings.theme == "dark"
                    ) {
                        store.setTheme("dark")
                    }
                }
                Text("切换后立即生效并保存；外观只由这里的设置决定，不跟随系统。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 日程与提醒

    private var prefsSection: some View {
        SettingsSection("日程与提醒", symbol: "bell") {
            VStack(alignment: .leading, spacing: 12) {
                fieldBlock("月度预算（元，0 表示不设预算）") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            ShijiTextField(
                                placeholder: "6500",
                                text: $budgetText,
                                keyboard: .decimalPad,
                                submitLabel: .done,
                                onSubmit: { applyBudget() }
                            )
                            SmallActionButton(title: "保存", filled: true) {
                                applyBudget()
                            }
                        }
                        if let budgetError = budgetError {
                            NoticeText(text: budgetError, isError: true)
                        } else {
                            Text("本月支出会按这个预算计算剩余与进度。")
                                .font(.system(size: 11.5))
                                .foregroundColor(Theme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                fieldBlock("默认提醒（新建日程时预填）") {
                    MenuField(text: DateUtils.reminderLabel(store.state.settings.defaultReminder)) {
                        ForEach(ShijiConst.reminderOptions.indices, id: \.self) { index in
                            let option = ShijiConst.reminderOptions[index]
                            Button {
                                store.setDefaultReminder(option)
                            } label: {
                                if store.state.settings.defaultReminder == option {
                                    Label(DateUtils.reminderLabel(option), systemImage: "checkmark")
                                } else {
                                    Text(DateUtils.reminderLabel(option))
                                }
                            }
                        }
                    }
                }

                toggleRow(
                    title: "系统通知",
                    subtitle: notifyStatusText,
                    isOn: Binding(
                        get: { store.state.settings.desktopNotify },
                        set: { on in toggleDesktopNotify(on) }
                    )
                )

                if notifyStatus == .denied && store.state.settings.desktopNotify {
                    VStack(alignment: .leading, spacing: 8) {
                        NoticeText(
                            text: "系统通知权限未授予，提醒暂时不会弹出。可以到系统「设置 › 时迹 › 通知」里重新开启。",
                            isError: true
                        )
                        Button {
                            openSystemSettings()
                        } label: {
                            HStack(spacing: 4) {
                                Text("去系统设置")
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8, weight: .bold))
                            }
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(Theme.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule(style: .continuous).fill(Theme.primarySoft))
                        }
                        .buttonStyle(.plain)
                    }
                }

                toggleRow(
                    title: "「落印」提示音",
                    subtitle: "关闭后提醒仍会弹出，但不播放品牌提示音。",
                    isOn: Binding(
                        get: { store.state.settings.reminderSound },
                        set: { on in store.setReminderSound(on) }
                    )
                )
            }
        }
    }

    // MARK: - 天气地点

    private var weatherSection: some View {
        SettingsSection("天气地点", symbol: "cloud.sun.fill") {
            VStack(alignment: .leading, spacing: 10) {
                infoRow("当前城市", currentPlaceText)
                Text("天气默认使用北京；可以输入城市名（中英文皆可）查询保存，或点「使用当前位置」按设备定位显示当地天气。首次打开且还没设置城市时也会自动定位一次。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    ShijiTextField(
                        placeholder: "输入城市名，如 杭州 / Tokyo",
                        text: $cityInput,
                        autocapitalization: .words,
                        disableAutocorrection: true,
                        submitLabel: .search,
                        onSubmit: { searchAndSaveCity() }
                    )
                    SmallActionButton(title: citySearching ? "查询中…" : "查询并保存", filled: true) {
                        searchAndSaveCity()
                    }
                    .disabled(citySearching)
                }
                Button {
                    locateCurrentCity()
                } label: {
                    Label(cityLocating ? "定位中…" : "使用当前位置", systemImage: "location.fill")
                }
                .buttonStyle(TonalButtonStyle())
                .disabled(cityLocating || citySearching)
                if let cityError = cityError {
                    NoticeText(text: cityError, isError: true)
                }
                if let weatherError = store.weatherError, cityError == nil {
                    NoticeText(text: "天气暂时拉取失败：\(weatherError)", isError: true)
                }
                Button {
                    restoreDefaultWeather()
                } label: {
                    Label("恢复默认北京", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(TonalButtonStyle())
            }
        }
    }

    // MARK: - AI 助手

    private var aiSection: some View {
        SettingsSection("AI 助手", symbol: "sparkles") {
            VStack(alignment: .leading, spacing: 10) {
                fieldBlock("接口地址") {
                    ShijiTextField(
                        placeholder: "https://api.openai.com/v1",
                        text: $aiBaseUrl,
                        keyboard: .URL,
                        autocapitalization: .never,
                        disableAutocorrection: true
                    )
                }
                fieldBlock("模型") {
                    ShijiTextField(
                        placeholder: "gpt-4o-mini",
                        text: $aiModel,
                        autocapitalization: .never,
                        disableAutocorrection: true
                    )
                }
                fieldBlock("API Key") {
                    HStack(spacing: 6) {
                        ShijiTextField(
                            placeholder: "sk-…",
                            text: $aiKey,
                            autocapitalization: .never,
                            disableAutocorrection: true,
                            isSecure: !showAIKey
                        )
                        Button {
                            showAIKey.toggle()
                        } label: {
                            Image(systemName: showAIKey ? "eye.slash" : "eye")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(Theme.muted)
                                .frame(width: 42, height: 42)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Theme.bgSoft)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Theme.line, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(showAIKey ? "隐藏 API Key" : "显示 API Key")
                    }
                }
                Text("接口需兼容 OpenAI Chat Completions。API Key 只保存在本机：不随同步上传，也不会写入导出备份。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)

                if let aiFormError = aiFormError {
                    NoticeText(text: aiFormError, isError: true)
                }

                HStack(spacing: 8) {
                    Button {
                        saveAISettings()
                    } label: {
                        Text("保存配置")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Button {
                        testAI()
                    } label: {
                        if aiTesting {
                            HStack(spacing: 6) {
                                ProgressView().scaleEffect(0.7)
                                Text("测试中…")
                            }
                        } else {
                            Text("测试连接")
                        }
                    }
                    .buttonStyle(TonalButtonStyle())
                    .disabled(aiTesting)
                }

                if let result = aiTestResult {
                    NoticeText(text: result.text, isError: !result.ok)
                }
            }
        }
    }

    // MARK: - 账号与多端同步

    private var syncSection: some View {
        SettingsSection("账号与多端同步", symbol: "arrow.triangle.2.circlepath") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: store.syncSession.isLoggedIn ? "checkmark.seal.fill" : "person.crop.circle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(store.syncSession.isLoggedIn ? Theme.green : Theme.muted)
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.syncStatusText)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("登录后会把本机数据与云端合并；API Key 与天气位置只留在本机，不会上传。")
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }

                if store.syncSession.isLoggedIn {
                    infoRow("服务器", store.syncSession.serverUrl)
                    infoRow("账号", store.syncSession.username)
                    HStack(spacing: 8) {
                        Button {
                            syncNow()
                        } label: {
                            if store.syncBusy {
                                HStack(spacing: 6) {
                                    ProgressView().scaleEffect(0.7)
                                    Text("同步中…")
                                }
                            } else {
                                Label("立即同步", systemImage: "arrow.triangle.2.circlepath")
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(store.syncBusy)
                        Button {
                            logout()
                        } label: {
                            Text("退出登录")
                        }
                        .buttonStyle(DangerButtonStyle())
                        .disabled(store.syncBusy)
                    }
                    Text("退出登录只会清除本机登录状态，本机数据保持不变。")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    fieldBlock("服务器地址") {
                        ShijiTextField(
                            placeholder: "http://192.168.1.10:8787",
                            text: $serverUrl,
                            keyboard: .URL,
                            autocapitalization: .never,
                            disableAutocorrection: true
                        )
                    }
                    fieldBlock("用户名") {
                        ShijiTextField(
                            placeholder: "2–24 位中文、字母、数字、下划线或短横线",
                            text: $username,
                            autocapitalization: .never,
                            disableAutocorrection: true
                        )
                    }
                    fieldBlock("密码") {
                        ShijiTextField(
                            placeholder: "8–128 位",
                            text: $password,
                            autocapitalization: .never,
                            disableAutocorrection: true,
                            isSecure: true
                        )
                    }
                    HStack(spacing: 8) {
                        Button {
                            submitAuth(register: false)
                        } label: {
                            Text(store.syncBusy ? "处理中…" : "登录")
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(store.syncBusy)
                        Button {
                            submitAuth(register: true)
                        } label: {
                            Text("注册")
                        }
                        .buttonStyle(TonalButtonStyle())
                        .disabled(store.syncBusy)
                    }
                    Text("没有账号时先注册；登录或注册成功后会立即上传本机数据并合并云端。")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let message = store.syncMessage {
                    NoticeText(text: message)
                }
                if let error = store.syncError {
                    NoticeText(text: error, isError: true)
                }
            }
        }
    }

    // MARK: - 数据与备份

    private var dataSection: some View {
        SettingsSection("数据与备份", symbol: "externaldrive") {
            VStack(alignment: .leading, spacing: 10) {
                Text("备份导出为 JSON 文件，包含项目、日程、账目、笔记与可同步设置；AI Key 与同步登录状态不会写入备份。导入会整库替换当前数据。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    exportBackup()
                } label: {
                    Label("导出 JSON 备份（系统分享）", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(TonalButtonStyle())

                Button {
                    importError = nil
                    showImporter = true
                } label: {
                    Label("导入备份（整库替换）", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(TonalButtonStyle())

                if let importError = importError {
                    NoticeText(text: importError, isError: true)
                }

                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 0.5)
                    .padding(.vertical, 2)

                Button {
                    pendingConfirm = .restore
                } label: {
                    Label("恢复示例数据", systemImage: "sparkles")
                }
                .buttonStyle(TonalButtonStyle())

                Button {
                    pendingConfirm = .clear
                } label: {
                    Label("清空全部数据", systemImage: "trash")
                }
                .buttonStyle(DangerButtonStyle())
            }
        }
    }

    // MARK: - 关于

    private var aboutSection: some View {
        SettingsSection("关于时迹", symbol: "info.circle") {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("版本")
                        .font(.system(size: 13))
                        .foregroundColor(Theme.muted)
                    Spacer(minLength: 8)
                    Text(appVersion)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.ink)
                }
                Text("时迹 · 把日程、项目、账本和笔记收在一处。数据默认保存在本机，登录同步账号后可多端合并。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 小控件

    @ViewBuilder
    private func fieldBlock<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            FieldLabel(label)
            content()
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(Theme.muted)
            Spacer(minLength: 8)
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Theme.ink)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Theme.ink)
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(Theme.primary)
        }
    }

    // MARK: - 取值辅助

    private var currentPlaceText: String {
        if let place = store.state.settings.weather {
            let lat = String(format: "%.2f", place.latitude)
            let lon = String(format: "%.2f", place.longitude)
            return "\(place.name)（\(lat), \(lon)）"
        }
        return "北京（默认）"
    }

    private var notifyStatusText: String {
        guard let status = notifyStatus else { return "正在检查通知权限…" }
        switch status {
        case .authorized, .provisional, .ephemeral:
            return "通知权限已开启，日程提醒会按时间弹出。"
        case .denied:
            return "通知权限已关闭。"
        case .notDetermined:
            return "开启后会请求系统通知权限。"
        @unknown default:
            return "通知权限状态未知。"
        }
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = (info?["CFBundleShortVersionString"] as? String) ?? "2.6.0"
        let build = (info?["CFBundleVersion"] as? String) ?? "1"
        return "\(short) (\(build))"
    }

    private var confirmPresented: Binding<Bool> {
        Binding(
            get: { pendingConfirm != nil },
            set: { newValue in
                if !newValue {
                    pendingConfirm = nil
                }
            }
        )
    }

    private var confirmTitle: String {
        switch pendingConfirm {
        case .some(.restore):
            return "恢复示例数据？"
        case .some(.clear):
            return "清空全部数据？"
        case .some(.importBackup):
            return "导入备份并整库替换？"
        case .none:
            return ""
        }
    }

    private func confirmMessage(_ kind: ConfirmKind) -> String {
        switch kind {
        case .restore:
            return "当前的项目、日程、账目、笔记会被示例数据整体替换；主题、预算、提醒、AI 配置、天气地点与账号登录状态会保留。"
        case .clear:
            return "项目、日程、账目、笔记和 AI 对话都会被清空；设置（主题、预算、提醒、AI 配置、天气）会保留。此操作无法撤销。"
        case .importBackup:
            if let imported = pendingImport {
                return "将用这份备份整库替换当前数据：\(imported.projects.count) 个项目、\(imported.events.count) 项日程、\(imported.transactions.count) 笔账目、\(imported.notes.count) 篇笔记。当前内容会被覆盖，请确认。"
            }
            return "将用备份文件整库替换当前数据，当前内容会被覆盖。"
        }
    }

    private static func budgetString(_ value: Double) -> String {
        if value == value.rounded() {
            return String(format: "%.0f", value)
        }
        return String(format: "%.2f", value)
    }

    // MARK: - 载入

    private func loadDrafts() {
        serverUrl = store.syncSession.serverUrl
        username = store.syncSession.username
        let ai = store.state.settings.ai
        aiBaseUrl = ai.baseUrl
        aiModel = ai.model
        aiKey = ai.apiKey
        budgetText = Self.budgetString(store.state.settings.monthlyBudget)
        budgetError = nil
        aiFormError = nil
        cityError = nil
        importError = nil
        refreshNotifyStatus()
    }

    private func refreshNotifyStatus() {
        store.checkNotificationStatus { status in
            notifyStatus = status
        }
    }

    // MARK: - 日程 / 预算行为

    private func applyBudget() {
        var text = budgetText.trimmed
        for token in ["¥", "￥", ",", "，", " "] {
            text = text.replacingOccurrences(of: token, with: "")
        }
        guard let value = Double(text), value.isFinite, value >= 0, value <= 999_999_999.99 else {
            budgetError = "请填写 0–999999999.99 之间的月预算金额。"
            return
        }
        budgetError = nil
        let rounded = DateUtils.roundMoney(value)
        store.setMonthlyBudget(rounded)
        budgetText = Self.budgetString(rounded)
        store.showToast("月度预算已更新为 \(DateUtils.yuan(rounded))", kind: .success)
    }

    private func toggleDesktopNotify(_ on: Bool) {
        store.setDesktopNotify(on)
        refreshNotifyStatus()
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - 天气行为

    private func locateCurrentCity() {
        guard !cityLocating else { return }
        cityLocating = true
        cityError = nil
        Task { @MainActor in
            let ok = await store.setWeatherToCurrentLocation()
            cityLocating = false
            if ok {
                cityInput = ""
                let name = store.state.settings.weather?.name ?? ""
                let text = (!name.isEmpty && name != WeatherService.currentPlaceName) ? "已定位到\(name)" : "已切换到当前位置"
                store.showToast(text, kind: .success)
            } else {
                cityError = "定位不可用：请在系统设置里允许时迹使用位置，或直接输入城市名。"
            }
        }
    }

    private func searchAndSaveCity() {
        let keyword = cityInput.trimmed
        guard !keyword.isEmpty else {
            cityError = "请输入城市名称，例如「杭州」或「Tokyo」。"
            return
        }
        guard !citySearching else { return }
        citySearching = true
        cityError = nil
        Task { @MainActor in
            do {
                let place = try await WeatherService().geocode(city: keyword)
                await store.setWeatherPlace(place)
                citySearching = false
                cityInput = ""
                if let error = store.weatherError {
                    cityError = "地点已保存为「\(place.name)」，但天气暂时拉取失败：\(error)"
                } else {
                    store.showToast("天气地点已切换为「\(place.name)」", kind: .success)
                }
            } catch {
                citySearching = false
                cityError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    private func restoreDefaultWeather() {
        cityError = nil
        Task { @MainActor in
            await store.setWeatherPlace(nil)
            if store.weatherError == nil {
                store.showToast("已恢复默认天气地点：北京", kind: .info)
            }
        }
    }

    // MARK: - AI 行为

    private func saveAISettings() {
        let base = aiBaseUrl.trimmed
        if !base.isEmpty {
            let lower = base.lowercased()
            if !(lower.hasPrefix("http://") || lower.hasPrefix("https://")) {
                aiFormError = "接口地址无效：请填写以 http:// 或 https:// 开头的地址。"
                return
            }
        }
        aiFormError = nil
        store.setAISettings(baseUrl: aiBaseUrl, model: aiModel, apiKey: aiKey)
        let saved = store.state.settings.ai
        aiBaseUrl = saved.baseUrl
        aiModel = saved.model
        aiKey = saved.apiKey
        aiTestResult = nil
        if saved.baseUrl.isEmpty || saved.model.isEmpty {
            store.showToast("已保存，但接口地址或模型为空，助手暂不可用", kind: .info)
        } else {
            store.showToast("AI 配置已保存", kind: .success)
        }
    }

    private func testAI() {
        let base = aiBaseUrl.trimmed
        let lower = base.lowercased()
        if base.isEmpty || !(lower.hasPrefix("http://") || lower.hasPrefix("https://")) {
            aiTestResult = TestOutcome(ok: false, text: "接口地址无效：请填写以 http:// 或 https:// 开头的地址。")
            return
        }
        let model = aiModel.trimmed
        if model.isEmpty {
            aiTestResult = TestOutcome(ok: false, text: "请填写模型名称。")
            return
        }
        guard !aiTesting else { return }
        aiTesting = true
        aiTestResult = nil
        let key = aiKey.trimmed
        Task { @MainActor in
            let result = await store.testAIConnection(baseUrl: base, model: model, apiKey: key)
            aiTesting = false
            aiTestResult = TestOutcome(ok: result.ok, text: result.message)
        }
    }

    // MARK: - 同步行为

    private func submitAuth(register: Bool) {
        guard !store.syncBusy else { return }
        let server = serverUrl
        let name = username
        let pass = password
        Task { @MainActor in
            if register {
                await store.register(serverUrl: server, username: name, password: pass)
            } else {
                await store.login(serverUrl: server, username: name, password: pass)
            }
        }
    }

    private func syncNow() {
        guard !store.syncBusy else { return }
        Task { @MainActor in
            await store.syncNow()
            if let message = store.syncMessage, store.syncError == nil {
                store.showToast(message, kind: .success)
            }
        }
    }

    private func logout() {
        guard !store.syncBusy else { return }
        Task { @MainActor in
            await store.logout()
            password = ""
            if let message = store.syncMessage {
                store.showToast(message, kind: .info)
            }
        }
    }

    // MARK: - 数据行为

    private func exportBackup() {
        guard let data = store.exportBackupData() else {
            store.showToast("导出失败：无法生成备份数据。", kind: .error)
            return
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        let name = "时迹备份-\(formatter.string(from: Date())).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
            SharePresenter.present(url: url)
        } catch {
            store.showToast("导出失败：\(error.localizedDescription)", kind: .error)
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            if (error as NSError).code == NSUserCancelledError { return }
            importError = "选择文件失败：\(error.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let data = try Data(contentsOf: url)
                let imported = try store.parseBackup(data: data)
                pendingImport = imported
                importError = nil
                // 等文件选择器完全收起后再弹确认框，避免系统弹窗互相打断。
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    if pendingImport != nil {
                        pendingConfirm = .importBackup
                    }
                }
            } catch {
                pendingImport = nil
                importError = (error as? LocalizedError)?.errorDescription ?? "读取文件失败：\(error.localizedDescription)"
            }
        }
    }

    private func performImport() {
        guard let imported = pendingImport else {
            pendingConfirm = nil
            return
        }
        let message = store.applyImported(imported)
        pendingImport = nil
        pendingConfirm = nil
        importError = nil
        router.tab = .overview
        router.resetForDataChange()
        store.showToast(message, kind: .success)
        dismiss()
    }

    private func performRestore() {
        pendingConfirm = nil
        store.restoreSeed()
        router.tab = .overview
        router.resetForDataChange()
        store.showToast("已恢复示例数据", kind: .success)
        dismiss()
    }

    private func performClear() {
        pendingConfirm = nil
        store.clearAllData()
        router.tab = .overview
        router.resetForDataChange()
        store.showToast("已清空全部数据", kind: .info)
        dismiss()
    }
}

// MARK: - 设置页私有组件

private enum ConfirmKind {
    case restore
    case clear
    case importBackup
}

private struct TestOutcome {
    let ok: Bool
    let text: String
}

private struct SettingsSection<Content: View>: View {
    let title: String
    let symbol: String
    let content: () -> Content

    init(_ title: String, symbol: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.symbol = symbol
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.primary)
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.ink)
                Spacer(minLength: 0)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
    }
}

private struct SmallActionButton: View {
    let title: String
    var filled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(filled ? Theme.primaryInk : Theme.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(filled ? Theme.primary : Theme.primarySoft)
                )
        }
        .buttonStyle(.plain)
    }
}

/// 外观选项卡：固定代表各自主题的缩略预览 + 名称 + 说明，选中态高亮。
private struct ThemeChoiceCard: View {
    let title: String
    let subtitle: String
    let preview: Theme.Preview
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(preview.bg)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(preview.line, lineWidth: 0.8)
                        )
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .fill(preview.primary)
                                .frame(width: 7, height: 7)
                            Capsule(style: .continuous)
                                .fill(preview.ink.opacity(0.7))
                                .frame(width: 30, height: 3.5)
                        }
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(preview.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(preview.line, lineWidth: 0.8)
                            )
                            .frame(height: 18)
                            .overlay(alignment: .leading) {
                                HStack(spacing: 3) {
                                    Capsule(style: .continuous)
                                        .fill(preview.primary.opacity(0.9))
                                        .frame(width: 13, height: 3)
                                    Capsule(style: .continuous)
                                        .fill(preview.accent.opacity(0.9))
                                        .frame(width: 8, height: 3)
                                }
                                .padding(.leading, 5)
                            }
                    }
                    .padding(8)
                }
                .frame(height: 58)
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(preview.primary)
                            .padding(5)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(Theme.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? Theme.primarySoft : Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Theme.primary : Theme.line, lineWidth: selected ? 1.6 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，\(subtitle)")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : [.isButton])
    }
}
