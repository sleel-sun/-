import SwiftUI

// MARK: - 知识

enum NoteSort: String, CaseIterable, Identifiable {
    case recent
    case oldest
    case title

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recent: return "最近更新"
        case .oldest: return "最早更新"
        case .title: return "按标题"
        }
    }

    var symbol: String {
        switch self {
        case .recent: return "arrow.down"
        case .oldest: return "arrow.up"
        case .title: return "textformat"
        }
    }
}

/// 栏目对应的点缀色：与账本分类的灰调不同，这里是五种低饱和的墨色。
func collectionTint(_ name: String) -> Color {
    switch name {
    case "想法": return Theme.accent
    case "摘录": return Theme.gold
    case "阅读": return Theme.blue
    case "学习": return Theme.violet
    case "灵感": return Theme.green
    default: return Theme.primary
    }
}

struct KnowledgeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router

    @State private var query = ""
    @State private var collection = ""
    @State private var pinnedOnly = false
    @State private var tag: String? = nil
    @State private var sortMode: NoteSort = .recent

    private var notes: [NoteItem] { store.state.notes }

    private var allTags: [String] {
        var counts: [String: Int] = [:]
        for note in notes {
            for t in note.tags {
                counts[t, default: 0] += 1
            }
        }
        return counts.keys.sorted { a, b in
            let ca = counts[a] ?? 0
            let cb = counts[b] ?? 0
            if ca != cb { return ca > cb }
            return a < b
        }
    }

    private var displayed: [NoteItem] {
        let q = query.trimmed.lowercased()
        var list = notes.filter { note in
            if pinnedOnly && !note.pinned { return false }
            if !collection.isEmpty && note.collection != collection { return false }
            if let tag = tag, !note.tags.contains(tag) { return false }
            if q.isEmpty { return true }
            let haystack = "\(note.title) \(note.content) \(note.tags.joined(separator: " ")) \(note.collection)".lowercased()
            return haystack.contains(q)
        }
        let mode = sortMode
        list.sort { a, b in
            if a.pinned != b.pinned { return a.pinned }
            switch mode {
            case .recent:
                if a.updatedAt != b.updatedAt { return a.updatedAt > b.updatedAt }
                return a.createdAt > b.createdAt
            case .oldest:
                if a.updatedAt != b.updatedAt { return a.updatedAt < b.updatedAt }
                return a.createdAt < b.createdAt
            case .title:
                let cmp = a.title.localizedCompare(b.title)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return a.updatedAt > b.updatedAt
            }
        }
        return list
    }

    private var hasActiveFilter: Bool {
        !query.trimmed.isEmpty || !collection.isEmpty || pinnedOnly || tag != nil
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                PageTopBar(
                    title: "知识",
                    subtitle: "\(notes.count) 篇笔记 · 摘录与想法",
                    showsAdd: true,
                    addAccessibilityLabel: "写笔记"
                ) {
                    router.newNote()
                }

                VStack(alignment: .leading, spacing: 12) {
                    searchField
                    collectionRow
                    if !allTags.isEmpty {
                        tagRow
                    }
                    resultHeader
                    noteList
                }
                .pageContentPadding(bottom: 112)
            }
        }
        .background(Theme.bg)
    }

    // MARK: 搜索

    private var searchField: some View {
        HStack(spacing: 8) {
            ShijiTextField(
                placeholder: "搜索标题、内容或标签",
                text: $query,
                autocapitalization: .never,
                disableAutocorrection: true,
                submitLabel: .search
            )
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(Theme.muted2)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索")
            }
        }
    }

    // MARK: 栏目

    private var collectionRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ChipButton(title: "全部", selected: collection.isEmpty && !pinnedOnly, dotColor: nil) {
                    collection = ""
                    pinnedOnly = false
                }
                ChipButton(title: "置顶", selected: pinnedOnly, dotColor: Theme.gold) {
                    pinnedOnly = true
                    collection = ""
                }
                ForEach(ShijiConst.noteCollections, id: \.self) { name in
                    ChipButton(
                        title: name,
                        selected: collection == name && !pinnedOnly,
                        dotColor: collectionTint(name)
                    ) {
                        collection = name
                        pinnedOnly = false
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: 标签

    private var tagRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    tag = nil
                } label: {
                    Text("# 全部标签")
                        .font(.system(size: 11.5, weight: tag == nil ? .semibold : .medium))
                        .foregroundColor(tag == nil ? Theme.primary : Theme.muted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(tag == nil ? Theme.primarySoft : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(tag == nil ? Color.clear : Theme.line, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                ForEach(allTags, id: \.self) { t in
                    let selected = tag == t
                    Button {
                        tag = selected ? nil : t
                    } label: {
                        Text("#\(t)")
                            .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                            .foregroundColor(selected ? Theme.primary : Theme.muted)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(selected ? Theme.primarySoft : Color.clear)
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(selected ? Color.clear : Theme.line, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("标签 \(t)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: 结果头（数量 + 排序）

    private var resultHeader: some View {
        HStack(spacing: 8) {
            Text(resultSummary)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.muted)
            Spacer(minLength: 6)
            if hasActiveFilter {
                Button {
                    clearFilters()
                } label: {
                    Text("清除筛选")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Theme.primary)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.plain)
            }
            Menu {
                ForEach(NoteSort.allCases) { mode in
                    Button {
                        sortMode = mode
                    } label: {
                        if sortMode == mode {
                            Label(mode.title, systemImage: "checkmark")
                        } else {
                            Text(mode.title)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: sortMode.symbol)
                        .font(.system(size: 9, weight: .bold))
                    Text(sortMode.title)
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundColor(Theme.inkSoft)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule(style: .continuous).fill(Theme.surface))
                .overlay(Capsule(style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
            }
            .accessibilityLabel("排序方式：\(sortMode.title)")
        }
    }

    private var resultSummary: String {
        if hasActiveFilter {
            return "找到 \(displayed.count) 篇笔记"
        }
        return "共 \(notes.count) 篇 · 置顶优先"
    }

    // MARK: 笔记列表

    @ViewBuilder
    private var noteList: some View {
        if notes.isEmpty {
            EmptyHint(
                symbol: "books.vertical",
                title: "还没有笔记",
                message: "把想法、摘录和灵感记在这里，写作从此有了归处。",
                actionTitle: "写第一篇笔记"
            ) {
                router.newNote()
            }
            .cardStyle(padding: 8)
        } else if displayed.isEmpty {
            EmptyHint(
                symbol: "magnifyingglass",
                title: "没有找到相关笔记",
                message: "换个关键字，或者清除筛选条件再找找。",
                actionTitle: "清除筛选"
            ) {
                clearFilters()
            }
            .cardStyle(padding: 8)
        } else {
            VStack(spacing: 10) {
                ForEach(displayed) { note in
                    NoteCard(
                        note: note,
                        onOpen: { router.sheet = .noteEditor(note.id) },
                        onTogglePin: { store.toggleNotePinned(note.id) }
                    )
                }
            }
        }
    }

    private func clearFilters() {
        query = ""
        collection = ""
        pinnedOnly = false
        tag = nil
    }
}

// MARK: - 笔记卡片

struct NoteCard: View {
    let note: NoteItem
    let onOpen: () -> Void
    let onTogglePin: () -> Void

    private var preview: String {
        plainPreviewText(note.content)
    }

    private var updatedLabel: String {
        "更新于 \(DateUtils.fullDateLabel(DateUtils.dateStr(ms: note.updatedAt)))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                PillLabel(
                    text: note.collection,
                    fg: collectionTint(note.collection),
                    bg: collectionTint(note.collection).opacity(0.14),
                    size: 10.5
                )
                if note.pinned {
                    PillLabel(text: "置顶", fg: Theme.accent, bg: Theme.accentSoft, size: 10.5)
                }
                Spacer(minLength: 4)
                Button(action: onTogglePin) {
                    Image(systemName: note.pinned ? "pin.fill" : "pin")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(note.pinned ? Theme.accent : Theme.muted2)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Theme.bgSoft.opacity(note.pinned ? 1 : 0.6)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(note.pinned ? "取消置顶" : "置顶笔记")
            }

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(note.title)
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundColor(Theme.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if !preview.isEmpty {
                        Text(preview)
                            .font(.system(size: 12.5))
                            .foregroundColor(Theme.inkSoft)
                            .lineLimit(3)
                            .lineSpacing(3)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 6) {
                        if !note.tags.isEmpty {
                            Text(note.tags.prefix(3).map { "#\($0)" }.joined(separator: " "))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(Theme.primary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Text(updatedLabel)
                            .font(.system(size: 10.5))
                            .foregroundColor(Theme.muted2)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }
}
