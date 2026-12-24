import SwiftUI
import UIKit

// MARK: - 新建 / 编辑知识笔记

struct NoteEditorView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss

    let noteId: String?

    @State private var loaded = false
    @State private var title = ""
    @State private var content = ""
    @State private var collection = ""
    @State private var projectId = ""
    @State private var tags: [String] = []
    @State private var tagInput = ""
    @State private var pinned = false
    @State private var showPreview = false
    @State private var errorText = ""
    @State private var showDeleteConfirm = false
    @State private var aiKind: String? = nil
    @State private var aiBusy = false
    @State private var aiResult = ""
    @State private var aiError = ""
    @State private var aiRunId = UUID()

    private struct NoteAiAction {
        let key: String
        let title: String
        let symbol: String
    }

    private static let noteAiActions: [NoteAiAction] = [
        NoteAiAction(key: "summary", title: "生成摘要", symbol: "text.alignleft"),
        NoteAiAction(key: "polish", title: "润色正文", symbol: "wand.and.stars"),
        NoteAiAction(key: "title", title: "起标题", symbol: "textformat"),
        NoteAiAction(key: "tags", title: "生成标签", symbol: "tag"),
        NoteAiAction(key: "continue", title: "续写", symbol: "text.append")
    ]

    init(noteId: String?) {
        self.noteId = noteId
    }

    private var isEditing: Bool { noteId != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !errorText.isEmpty {
                        NoticeText(text: errorText, isError: true)
                    }
                    titleCard
                    metaCard
                    contentCard
                    aiCard
                    if isEditing {
                        deleteButton
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg)
            .navigationTitle(isEditing ? "编辑笔记" : "新建笔记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundColor(Theme.inkSoft)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.semibold)
                        .foregroundColor(Theme.primary)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { dismissKeyboard() }
                        .foregroundColor(Theme.primary)
                }
            }
            .onAppear(perform: load)
            .confirmationDialog(
                "删除这篇笔记？",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("删除笔记", role: .destructive) { performDelete() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后无法恢复，笔记里的标签与内容都会一并移除。")
            }
        }
        .shijiTheme(store)
    }

    // MARK: 标题

    private var titleCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel("标题")
            ShijiTextField(
                placeholder: "给这篇笔记起个名字",
                text: $title,
                submitLabel: .next,
                onSubmit: { dismissKeyboard() }
            )
            .onChange(of: title) { newValue in
                if newValue.count > 120 {
                    title = String(newValue.prefix(120))
                }
            }
            Text("可留空；标题和正文至少填写一项，留空时显示「未命名笔记」。")
                .font(.system(size: 11))
                .foregroundColor(Theme.muted2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
    }

    // MARK: 栏目 / 标签 / 项目 / 置顶

    private var metaCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            collectionBlock
            RowDivider(leading: 0)
            tagBlock
            RowDivider(leading: 0)
            projectBlock
            RowDivider(leading: 0)
            pinnedBlock
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
    }

    private var collectionBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("栏目")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.muted)
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(ShijiConst.noteCollections, id: \.self) { name in
                    ChipButton(
                        title: name,
                        selected: collection == name,
                        dotColor: collectionTint(name)
                    ) {
                        collection = (collection == name) ? "" : name
                    }
                }
            }
            ShijiTextField(
                placeholder: "或输入自定义栏目（最多 40 字）",
                text: $collection,
                submitLabel: .done,
                onSubmit: { dismissKeyboard() }
            )
            .onChange(of: collection) { newValue in
                if newValue.count > 40 {
                    collection = String(newValue.prefix(40))
                }
            }
            Text("不选栏目也可以；自定义栏目会归入对应的栏目筛选里。")
                .font(.system(size: 11))
                .foregroundColor(Theme.muted2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var tagBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("标签")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.muted)
            if tags.isEmpty {
                Text("还没有标签，输入后按回车或点「添加」。")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.muted2)
            } else {
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(tags, id: \.self) { tag in
                        tagChip(tag)
                    }
                }
            }
            HStack(spacing: 8) {
                ShijiTextField(
                    placeholder: "输入标签，用逗号或空格分隔",
                    text: $tagInput,
                    submitLabel: .done,
                    onSubmit: { addTags() }
                )
                Button("添加") { addTags() }
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(Theme.primaryInk)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.primary)
                    )
                    .disabled(tagInput.trimmed.isEmpty)
                    .opacity(tagInput.trimmed.isEmpty ? 0.45 : 1)
            }
            Text("最多 8 个标签，每个不超过 24 字，自动去掉开头的 #。")
                .font(.system(size: 11))
                .foregroundColor(Theme.muted2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tagChip(_ tag: String) -> some View {
        HStack(spacing: 5) {
            Text("#\(tag)")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(Theme.primary)
                .lineLimit(1)
            Button {
                tags.removeAll { $0 == tag }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(Theme.primary.opacity(0.75))
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(Theme.primary.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("移除标签 \(tag)")
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(
            Capsule(style: .continuous)
                .fill(Theme.primarySoft)
        )
    }

    private var projectBlock: some View {
        let projects = store.state.projects
        return VStack(alignment: .leading, spacing: 8) {
            Text("关联项目")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.muted)
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ChipButton(title: "不关联", selected: projectId.isEmpty, dotColor: nil) {
                    projectId = ""
                }
                ForEach(projects) { project in
                    ChipButton(
                        title: project.name,
                        selected: projectId == project.id,
                        dotColor: Theme.projectColor(project.color)
                    ) {
                        projectId = project.id
                    }
                }
            }
            if projects.isEmpty {
                Text("还没有项目，可以到「项目」页新建，把笔记挂到项目里。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.muted2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var pinnedBlock: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("置顶")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(Theme.ink)
                Text("置顶的笔记会排在知识列表最前面。")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Toggle("", isOn: $pinned)
                .labelsHidden()
                .tint(Theme.primary)
        }
    }

    // MARK: 正文

    private var contentCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                FieldLabel("正文")
                Spacer()
                ChipButton(title: "编辑", selected: !showPreview, dotColor: nil) {
                    showPreview = false
                }
                ChipButton(title: "预览", selected: showPreview, dotColor: nil) {
                    showPreview = true
                    dismissKeyboard()
                }
            }
            if showPreview {
                previewPane
            } else {
                editorPane
            }
            Text("支持 Markdown 语法，预览里可以看排版效果。")
                .font(.system(size: 11))
                .foregroundColor(Theme.muted2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
    }

    private var editorPane: some View {
        ZStack(alignment: .topLeading) {
            if content.isEmpty {
                Text("写点什么…支持 # 标题、- 列表、**加粗**、`代码`、> 引用")
                    .font(.system(size: 14))
                    .foregroundColor(Theme.muted2)
                    .padding(.horizontal, 17)
                    .padding(.vertical, 15)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $content)
                .scrollContentBackground(.hidden)
                .fieldStyle(multiline: true)
                .frame(minHeight: 220)
                .onChange(of: content) { newValue in
                    if newValue.count > 20000 {
                        content = String(newValue.prefix(20000))
                    }
                }
        }
    }

    private var previewPane: some View {
        let source = content.trimmed
        return Group {
            if source.isEmpty {
                Text("还没有正文，切回「编辑」写点什么吧。")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.muted2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            } else {
                MarkdownView(source, baseSize: 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.bgSoft)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
        .frame(minHeight: 220, alignment: .topLeading)
    }

    private var deleteButton: some View {
        Button {
            showDeleteConfirm = true
        } label: {
            Label("删除这篇笔记", systemImage: "trash")
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(DangerButtonStyle())
    }

    // MARK: AI 写作

    private var aiCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.primary)
                Text("AI 写作")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(Theme.ink)
                Spacer(minLength: 4)
                if aiBusy {
                    HStack(spacing: 5) {
                        ProgressView()
                            .scaleEffect(0.65)
                            .tint(Theme.primary)
                        Text("生成中…")
                            .font(.system(size: 11))
                            .foregroundColor(Theme.muted)
                    }
                }
            }

            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(Self.noteAiActions, id: \.key) { action in
                    Button {
                        runNoteAi(action.key)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: action.symbol)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(action.title)
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .foregroundColor(aiBusy ? Theme.muted2 : Theme.primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Theme.primarySoft.opacity(aiBusy ? 0.45 : 1))
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(aiBusy)
                }
            }

            Text("AI 结果不会自动写入：点应用后只改编辑区，仍需「保存」才会生效。")
                .font(.system(size: 11))
                .foregroundColor(Theme.muted2)
                .fixedSize(horizontal: false, vertical: true)

            if !aiError.isEmpty {
                NoticeText(text: aiError, isError: true)
            }

            if aiKind != nil {
                aiResultPanel
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
    }

    private var aiResultPanel: some View {
        let kind = aiKind ?? ""
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("AI · \(aiActionLabel(kind))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.ink)
                Spacer(minLength: 4)
                Text(aiBusy ? "生成中…" : (aiResult.isEmpty ? "返回为空" : "已完成，可应用到笔记"))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(aiBusy ? Theme.primary : (aiResult.isEmpty ? Theme.muted : Theme.green))
            }

            if aiBusy {
                HStack(spacing: 7) {
                    ProgressView()
                        .scaleEffect(0.7)
                        .tint(Theme.primary)
                    Text("正在生成\(aiActionLabel(kind))…")
                        .font(.system(size: 12.5))
                        .foregroundColor(Theme.muted)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 6)
            } else if !aiResult.isEmpty {
                if kind == "title" || kind == "tags" {
                    Text(aiResult)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Theme.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    MarkdownView(aiResult, baseSize: 13.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text("AI 没有返回可用的内容，可以再试一次。")
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !aiBusy {
                HStack(spacing: 8) {
                    if !aiResult.isEmpty {
                        Button {
                            applyNoteAiResult()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.down.to.line")
                                    .font(.system(size: 9.5, weight: .bold))
                                Text(aiApplyTitle(kind))
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundColor(Theme.primaryInk)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(Capsule(style: .continuous).fill(Theme.primary))
                        }
                        .buttonStyle(.plain)
                    }
                    if !aiResult.isEmpty {
                        aiSmallButton(title: "复制", symbol: "doc.on.doc") {
                            UIPasteboard.general.string = aiResult
                            store.showToast("已复制 AI 结果", kind: .info)
                        }
                    }
                    aiSmallButton(title: "关闭", symbol: "xmark") {
                        closeNoteAiResult()
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.bgSoft)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    private func aiSmallButton(title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundColor(Theme.inkSoft)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Capsule(style: .continuous).fill(Theme.surface))
            .overlay(Capsule(style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func aiActionLabel(_ kind: String) -> String {
        Self.noteAiActions.first { $0.key == kind }?.title ?? "AI"
    }

    private func aiApplyTitle(_ kind: String) -> String {
        switch kind {
        case "summary":
            return "插入到正文"
        case "polish":
            return "替换正文"
        case "title":
            return "用作标题"
        case "tags":
            return "应用标签"
        case "continue":
            return "追加到正文"
        default:
            return "应用到笔记"
        }
    }

    private func runNoteAi(_ kind: String) {
        guard !aiBusy else { return }
        let cleanTitle = title.trimmed
        let cleanContent = content.trimmed
        guard !cleanTitle.isEmpty || !cleanContent.isEmpty else {
            aiError = "先写一点标题或正文，再让 AI 帮忙。"
            aiResult = ""
            aiKind = nil
            return
        }
        let ifText = kind == "title" || kind == "tags"
        let inputText: String
        switch kind {
        case "title":
            inputText = cleanTitle
        default:
            inputText = cleanContent
        }
        if !ifText && inputText.isEmpty {
            aiError = "这篇笔记还没有正文，先写几句再试。"
            aiResult = ""
            aiKind = nil
            return
        }
        guard store.isAIConfigured() else {
            aiError = "还没有配置 AI 接口，请先到「设置」里填写接口地址和模型名称。"
            aiResult = ""
            aiKind = nil
            return
        }
        let draft = NoteItem(
            id: noteId ?? "",
            title: title,
            content: content,
            collection: collection.trimmed,
            projectId: projectId,
            tags: tags,
            attachments: [],
            pinned: pinned,
            createdAt: 0,
            updatedAt: 0
        )
        let projectName = projectId.isEmpty ? nil : store.projectName(projectId)
        guard let messages = AIClient.noteAiMessages(action: kind, note: draft, projectName: projectName) else {
            aiError = "不支持的 AI 笔记操作。"
            return
        }

        let runId = UUID()
        aiRunId = runId
        aiKind = kind
        aiBusy = true
        aiResult = ""
        aiError = ""
        dismissKeyboard()

        Task { @MainActor in
            do {
                let reply = try await store.chatOnce(system: messages.system, user: messages.user)
                guard aiRunId == runId else { return }
                let normalized: String
                switch kind {
                case "title":
                    normalized = AIClient.parseTitleFromAi(reply)
                case "tags":
                    normalized = AIClient.parseTagsFromAi(reply).joined(separator: " ")
                default:
                    normalized = reply.trimmed
                }
                aiBusy = false
                if normalized.isEmpty {
                    aiResult = ""
                    aiError = "AI 没有返回可用的内容，可以再试一次。"
                } else {
                    aiResult = normalized
                    aiError = ""
                }
            } catch {
                guard aiRunId == runId else { return }
                aiBusy = false
                aiResult = ""
                aiError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    private func closeNoteAiResult() {
        aiRunId = UUID()
        aiBusy = false
        aiKind = nil
        aiResult = ""
        aiError = ""
    }

    private func applyNoteAiResult() {
        let result = aiResult.trimmed
        guard !result.isEmpty, let kind = aiKind else { return }
        switch kind {
        case "summary":
            // 与 Web `text.replace(/\r?\n+/g, ' ')` 一致：换行（含连续换行）合并成一个空格。
            let singleLine = result.replacingOccurrences(
                of: "\\r?\\n+",
                with: " ",
                options: .regularExpression
            )
            let base = trimEndOnly(content)
            let next = "\(base)\(base.isEmpty ? "" : "\n\n")> 摘要：\(singleLine)"
            guard next.count <= ShijiConst.noteMaxContent else {
                aiError = "应用后超过正文上限，请手动精简"
                store.showToast("应用后超过正文上限，请手动精简", kind: .error)
                return
            }
            content = next
        case "continue":
            let base = trimEndOnly(content)
            let next = "\(base)\(base.isEmpty ? "" : "\n\n")\(result)"
            guard next.count <= ShijiConst.noteMaxContent else {
                aiError = "续写后超过正文上限，请手动精简"
                store.showToast("续写后超过正文上限，请手动精简", kind: .error)
                return
            }
            content = next
        case "polish":
            guard result.count <= ShijiConst.noteMaxContent else {
                aiError = "润色结果超过正文上限，请改用复制"
                store.showToast("润色结果超过正文上限，请改用复制", kind: .error)
                return
            }
            content = result
            showPreview = false
        case "title":
            let clean = AIClient.parseTitleFromAi(result)
            if !clean.isEmpty {
                title = String(clean.prefix(ShijiConst.noteMaxTitle))
            }
        case "tags":
            let generated = AIClient.parseTagsFromAi(result)
            var merged = tags
            for rawTag in generated where merged.count < ShijiConst.noteTagMax {
                let clean = String(rawTag.prefix(ShijiConst.noteTagMaxLength))
                guard !clean.isEmpty else { continue }
                if !merged.contains(where: { $0.lowercased() == clean.lowercased() }) {
                    merged.append(clean)
                }
            }
            tags = merged
        default:
            break
        }
        let appliedNotice: String
        switch kind {
        case "summary":
            appliedNotice = "摘要已插入正文末尾，保存笔记后生效"
        case "polish":
            appliedNotice = "正文已替换为润色结果，保存笔记后生效"
        case "title":
            appliedNotice = "已应用为标题，保存笔记后生效"
        case "tags":
            appliedNotice = "标签已应用，保存笔记后生效"
        case "continue":
            appliedNotice = "续写已追加到正文，保存笔记后生效"
        default:
            appliedNotice = "已应用到编辑区，保存笔记后生效"
        }
        closeNoteAiResult()
        store.showToast(appliedNotice, kind: .info)
    }

    private func trimEndOnly(_ text: String) -> String {
        var end = text.endIndex
        while end > text.startIndex {
            let idx = text.index(before: end)
            if text[idx].isWhitespace {
                end = idx
            } else {
                break
            }
        }
        return String(text[..<end])
    }

    // MARK: 载入 / 标签 / 保存 / 删除

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let id = noteId, let note = store.state.notes.first(where: { $0.id == id }) {
            title = note.title
            content = note.content
            collection = note.collection
            projectId = note.projectId
            tags = note.tags
            pinned = note.pinned
            showPreview = false
        } else {
            title = ""
            content = ""
            collection = ""
            projectId = router.draftNoteProjectId ?? ""
            tags = []
            tagInput = ""
            pinned = false
            showPreview = false
        }
    }

    private func addTags() {
        let raw = tagInput.trimmed
        guard !raw.isEmpty else { return }
        let separators = CharacterSet(charactersIn: ",，、;；\n\t #")
        let parts = raw.components(separatedBy: separators)
            .map { $0.trimmed }
            .filter { !$0.isEmpty }
        guard !parts.isEmpty else {
            tagInput = ""
            return
        }
        var merged = tags
        for part in parts where merged.count < 8 {
            let clean = String(part.prefix(24))
            if !merged.contains(where: { $0.lowercased() == clean.lowercased() }) {
                merged.append(clean)
            }
        }
        tags = merged
        tagInput = ""
    }

    private func save() {
        let cleanTitle = title.trimmed
        let flattened = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let cleanContent = String(flattened.trimmed.prefix(20000))
        guard !cleanTitle.isEmpty || !cleanContent.isEmpty else {
            errorText = "标题和正文至少填写一项"
            return
        }
        let existing = noteId.flatMap { id in
            store.state.notes.first { $0.id == id }
        }
        let now = DateUtils.nowMs()
        let newId = "n_" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10))
        let item = NoteItem(
            id: existing?.id ?? newId,
            title: String(cleanTitle.prefix(120)),
            content: cleanContent,
            collection: String(collection.trimmed.prefix(40)),
            projectId: projectId,
            tags: tags,
            attachments: existing?.attachments ?? [],
            pinned: pinned,
            createdAt: existing?.createdAt ?? now,
            updatedAt: now
        )
        store.upsertNote(item)
        errorText = ""
        store.showToast(existing == nil ? "已新建笔记" : "笔记已更新", kind: .success)
        dismiss()
    }

    private func performDelete() {
        guard let id = noteId else { return }
        store.deleteNote(id)
        store.showToast("笔记已删除", kind: .info)
        dismiss()
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }
}
