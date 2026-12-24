import SwiftUI
import UIKit

// MARK: - AI 助手

struct AssistantView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss

    @State private var draft = ""
    @State private var includeWorkspace = true
    @State private var includeAllNotes = false
    @State private var selectedNoteIds: Set<String> = []
    @State private var notice: String? = nil
    @State private var noticeIsError = false
    @FocusState private var inputFocused: Bool

    private static let quickPrompts: [String] = AIClient.quickPrompts

    private var selectedNotes: [NoteItem] {
        store.state.notes.filter { selectedNoteIds.contains($0.id) }
    }

    private var contextNotes: [NoteItem] {
        if includeAllNotes { return store.state.notes }
        return selectedNotes
    }

    private var canSend: Bool {
        !draft.trimmed.isEmpty && !store.aiBusy
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                contextBar
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 0.5)
                messagesArea
                if let error = store.aiError {
                    errorBanner(error)
                }
                inputBar
            }
            .background(Theme.bg)
            .navigationTitle("AI 助手")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.inkSoft)
                    }
                    .accessibilityLabel("关闭")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Menu {
                        Button(role: .destructive) {
                            store.clearChat()
                            flash("已清空对话")
                        } label: {
                            Label("清空对话", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Theme.inkSoft)
                    }
                    .accessibilityLabel("更多操作")
                }
            }
        }
        .shijiTheme(store)
    }

    // MARK: 上下文开关

    private var contextBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ChipButton(title: "工作区摘要", selected: includeWorkspace, dotColor: Theme.primary) {
                        includeWorkspace.toggle()
                    }
                    ChipButton(title: "全部笔记", selected: includeAllNotes, dotColor: Theme.gold) {
                        includeAllNotes.toggle()
                        if includeAllNotes {
                            selectedNoteIds = []
                        }
                    }
                    Menu {
                        if store.state.notes.isEmpty {
                            Text("还没有笔记")
                        } else {
                            ForEach(store.state.notes) { note in
                                Button {
                                    toggleNote(note.id)
                                } label: {
                                    Label(
                                        note.title,
                                        systemImage: selectedNoteIds.contains(note.id) ? "checkmark.circle.fill" : "circle"
                                    )
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "text.book.closed")
                                .font(.system(size: 10, weight: .semibold))
                            Text(selectedNoteIds.isEmpty ? "选笔记" : "已选 \(selectedNotes.count) 篇")
                                .font(.system(size: 12.5, weight: selectedNoteIds.isEmpty ? .medium : .semibold))
                        }
                        .foregroundColor(selectedNoteIds.isEmpty ? Theme.muted : Theme.primary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(
                            Capsule(style: .continuous)
                                .fill(selectedNoteIds.isEmpty ? Theme.surface : Theme.primarySoft)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(selectedNoteIds.isEmpty ? Theme.line : Color.clear, lineWidth: 1)
                        )
                    }
                }
                .padding(.vertical, 1)
            }
            Text(contextSummary)
                .font(.system(size: 10.5))
                .foregroundColor(Theme.muted2)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var contextSummary: String {
        var parts: [String] = []
        parts.append(includeWorkspace ? "带上工作区摘要" : "不带工作区摘要")
        if includeAllNotes {
            parts.append("全部 \(store.state.notes.count) 篇笔记")
        } else if !selectedNotes.isEmpty {
            parts.append("\(selectedNotes.count) 篇笔记")
        } else {
            parts.append("不带笔记")
        }
        return "当前上下文：" + parts.joined(separator: " · ")
    }

    private func toggleNote(_ id: String) {
        includeAllNotes = false
        if selectedNoteIds.contains(id) {
            selectedNoteIds.remove(id)
        } else {
            selectedNoteIds.insert(id)
        }
    }

    // MARK: 消息区

    private var messagesArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if store.chatMessages.isEmpty {
                        welcomeCard
                    }
                    ForEach(store.chatMessages) { message in
                        MessageBubble(
                            message: message,
                            onCopy: { copyMessage(message) },
                            onSaveNote: { saveMessageAsNote(message) },
                            onApplyActions: { applyActions(message) },
                            onDismissActions: { dismissActions(message) }
                        )
                    }
                    if store.aiBusy {
                        TypingBubble()
                    }
                    Color.clear
                        .frame(height: 1)
                        .id("assistant-bottom")
                }
                .padding(.horizontal, 14)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: store.chatMessages.count) { _ in
                scrollToBottom(proxy, animated: true)
            }
            .onChange(of: store.aiBusy) { busy in
                if busy {
                    scrollToBottom(proxy, animated: true)
                }
            }
            .onAppear {
                scrollToBottom(proxy, animated: false)
            }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool) {
        DispatchQueue.main.async {
            if animated {
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("assistant-bottom", anchor: .bottom)
                }
            } else {
                proxy.scrollTo("assistant-bottom", anchor: .bottom)
            }
        }
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Theme.primarySoft)
                        .frame(width: 40, height: 40)
                    Image(systemName: "sparkles")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Theme.primary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("问问时迹助手")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Theme.ink)
                    Text("整理笔记、规划日程、新增项目和任务、记一笔开销，都可以直接说；涉及写入的操作会先让你确认。")
                        .font(.system(size: 12.5))
                        .foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !store.isAIConfigured() {
                VStack(alignment: .leading, spacing: 8) {
                    NoticeText(text: "还没有配置 AI 接口。请先在「设置」里填写接口地址和模型名称。", isError: true)
                    Button {
                        router.dismissThenPresent(.settings)
                    } label: {
                        HStack(spacing: 4) {
                            Text("去设置")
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

            VStack(alignment: .leading, spacing: 7) {
                Text("试试这些")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(Theme.muted)
                ForEach(Self.quickPrompts, id: \.self) { prompt in
                    Button {
                        draft = prompt
                        inputFocused = true
                    } label: {
                        HStack(spacing: 8) {
                            Text(prompt)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(Theme.ink)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 6)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(Theme.muted2)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Theme.line, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .fill(Theme.bgSoft.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    // MARK: 错误与输入

    private func errorBanner(_ text: String) -> some View {
        NoticeText(text: text, isError: true)
            .padding(.horizontal, 14)
            .padding(.bottom, 6)
    }

    private var inputBar: some View {
        VStack(spacing: 6) {
            if let notice = notice {
                HStack(spacing: 6) {
                    Image(systemName: noticeIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text(notice)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundColor(noticeIsError ? Theme.red : Theme.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule(style: .continuous).fill(noticeIsError ? Theme.red.opacity(0.10) : Theme.primarySoft))
                .transition(.opacity)
            }

            HStack(alignment: .bottom, spacing: 8) {
                TextField("问点什么…（可让它新增日程、任务或记账）", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .font(.system(size: 14.5))
                    .foregroundColor(Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Theme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Theme.line, lineWidth: 1)
                    )
                    .submitLabel(.send)
                    .focused($inputFocused)
                    .onSubmit { sendCurrent() }
                    .disabled(store.aiBusy)
                    .accessibilityLabel("输入问题")

                Button {
                    sendCurrent()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(canSend ? Theme.primaryInk : Theme.muted2)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(canSend ? Theme.primary : Theme.bgSoft))
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .accessibilityLabel("发送")
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .background(Theme.bg)
        .overlay(
            Rectangle()
                .fill(Theme.line)
                .frame(height: 0.5),
            alignment: .top
        )
    }

    // MARK: 行为

    private func sendCurrent() {
        let text = draft.trimmed
        guard !text.isEmpty, !store.aiBusy else { return }
        draft = ""
        inputFocused = false
        let notes = contextNotes
        let useWorkspace = includeWorkspace
        Task {
            let ok = await store.sendChat(prompt: text, selectedNotes: notes, includeWorkspace: useWorkspace)
            if !ok, draft.trimmed.isEmpty {
                draft = text
            }
        }
    }

    private func copyMessage(_ message: ChatMessage) {
        UIPasteboard.general.string = message.content
        flash("已复制到剪贴板")
    }

    private func saveMessageAsNote(_ message: ChatMessage) {
        if let title = store.saveAssistantReplyAsNote(message.content) {
            flash("已存为笔记「\(title)」")
        } else {
            flash("这条回复是空的，没法存为笔记")
        }
    }

    private func applyActions(_ message: ChatMessage) {
        guard !store.aiBusy else {
            flash("正在生成回复，请稍后再执行操作", isError: true)
            return
        }
        guard let outcome = store.applyAssistantActions(messageId: message.id) else { return }
        flash(outcome.message, isError: !outcome.ok)
    }

    private func dismissActions(_ message: ChatMessage) {
        store.dismissAssistantActions(messageId: message.id)
        flash("已忽略这些操作")
    }

    private func flash(_ text: String, isError: Bool = false) {
        withAnimation(.easeOut(duration: 0.15)) {
            notice = text
            noticeIsError = isError
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
            if notice == text {
                withAnimation(.easeOut(duration: 0.2)) {
                    notice = nil
                    noticeIsError = false
                }
            }
        }
    }
}

// MARK: - 消息气泡

struct MessageBubble: View {
    let message: ChatMessage
    let onCopy: () -> Void
    let onSaveNote: () -> Void
    let onApplyActions: () -> Void
    let onDismissActions: () -> Void

    private var isUser: Bool { message.role == "user" }

    var body: some View {
        if isUser {
            userBubble
        } else {
            assistantBubble
        }
    }

    private var userBubble: some View {
        HStack(alignment: .top, spacing: 0) {
            Spacer(minLength: 48)
            Text(message.content)
                .font(.system(size: 14.5))
                .foregroundColor(Theme.primaryInk)
                .lineSpacing(4)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .fixedSize(horizontal: false, vertical: true)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.primary)
                )
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var assistantBubble: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Theme.primarySoft)
                        .frame(width: 26, height: 26)
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.primary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    if !message.content.trimmed.isEmpty {
                        MarkdownView(message.content)
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Theme.surface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Theme.line, lineWidth: 1)
                            )
                    }
                    if !message.actions.isEmpty || !message.actionsError.isEmpty {
                        actionsCard
                    }
                }
            }
            HStack(spacing: 8) {
                Spacer()
                    .frame(width: 34)
                actionButton(title: "复制", symbol: "doc.on.doc", action: onCopy)
                actionButton(title: "存为笔记", symbol: "square.and.pencil", action: onSaveNote)
                Spacer(minLength: 0)
                Text(DateUtils.timeLabel(message.createdAt))
                    .font(.system(size: 10.5))
                    .foregroundColor(Theme.muted2)
            }
        }
    }

    private var actionsCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.primary)
                Text("可执行操作")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(Theme.ink)
                Spacer(minLength: 4)
                if !actionsStateTitle.isEmpty {
                    Text(actionsStateTitle)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(actionsStateColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule(style: .continuous).fill(actionsStateColor.opacity(0.12)))
                }
            }

            ForEach(Array(message.actions.enumerated()), id: \.offset) { index, action in
                actionRow(index: index, action: action)
            }

            if !message.actionsError.isEmpty {
                HStack(alignment: .top, spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text(message.actionsError)
                        .font(.system(size: 11.5))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundColor(Theme.red)
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.red.opacity(0.08))
                )
            }

            if !message.actions.isEmpty && message.actionsState == "pending" {
                HStack(spacing: 8) {
                    Button(action: onApplyActions) {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                            Text("确认执行")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundColor(Theme.primaryInk)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule(style: .continuous).fill(Theme.primary))
                    }
                    .buttonStyle(.plain)

                    Button(action: onDismissActions) {
                        Text("忽略")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Theme.inkSoft)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule(style: .continuous).fill(Theme.surface))
                            .overlay(Capsule(style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.bgSoft.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
    }

    private func actionRow(index: Int, action: AssistantAction) -> some View {
        let result = index < message.actionResults.count ? message.actionResults[index] : nil
        return HStack(alignment: .top, spacing: 7) {
            Image(systemName: actionResultSymbol(result))
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(actionResultColor(result))
                .frame(width: 16, height: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(AssistantActionProtocol.summary(action))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let result = result {
                    Text(result.text)
                        .font(.system(size: 11.5))
                        .foregroundColor(result.ok ? Theme.green : Theme.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func actionResultSymbol(_ result: AssistantActionResult?) -> String {
        guard let result = result else { return "clock" }
        return result.ok ? "checkmark.circle.fill" : "xmark.circle.fill"
    }

    private func actionResultColor(_ result: AssistantActionResult?) -> Color {
        guard let result = result else { return Theme.primary }
        return result.ok ? Theme.green : Theme.red
    }

    private var actionsStateTitle: String {
        switch message.actionsState {
        case "applied":
            return "已执行"
        case "dismissed":
            return "已忽略"
        case "failed":
            return "执行失败"
        case "pending":
            return "待确认"
        default:
            return ""
        }
    }

    private var actionsStateColor: Color {
        switch message.actionsState {
        case "applied":
            return Theme.green
        case "failed":
            return Theme.red
        case "dismissed":
            return Theme.muted
        default:
            return Theme.primary
        }
    }

    private func actionButton(title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundColor(Theme.inkSoft)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule(style: .continuous).fill(Theme.surface))
            .overlay(Capsule(style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 思考中

struct TypingBubble: View {
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ZStack {
                Circle()
                    .fill(Theme.primarySoft)
                    .frame(width: 26, height: 26)
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.primary)
            }
            HStack(spacing: 7) {
                ProgressView()
                    .scaleEffect(0.7)
                    .tint(Theme.primary)
                Text("正在思考…")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.muted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 1)
            )
            Spacer(minLength: 0)
        }
    }
}
