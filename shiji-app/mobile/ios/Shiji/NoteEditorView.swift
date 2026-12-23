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
