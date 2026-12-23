import Foundation
import SwiftUI

// MARK: - Markdown 渲染

/// 轻量 Markdown 块解析：标题、段落、无序/有序列表、待办、引用、代码块、分隔线。
/// 说明：不使用第三方库，行内格式交给 AttributedString(markdown:) 处理（粗体/斜体/行内代码/链接）。
enum MarkdownBlock {
    case heading(level: Int, text: String)
    case paragraph(String)
    case bullet(String)
    case numbered(marker: String, text: String)
    case todo(checked: Bool, text: String)
    case quote(String)
    case code(String)
    case divider
    case spacer

    static func parse(_ source: String) -> [MarkdownBlock] {
        let normalized = source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        var blocks: [MarkdownBlock] = []
        var paragraphBuf: [String] = []
        var codeBuf: [String] = []
        var inCode = false

        func flushParagraph() {
            guard !paragraphBuf.isEmpty else { return }
            blocks.append(.paragraph(paragraphBuf.joined(separator: "\n")))
            paragraphBuf.removeAll()
        }

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)

            if line.hasPrefix("```") {
                if inCode {
                    blocks.append(.code(codeBuf.joined(separator: "\n")))
                    codeBuf.removeAll()
                    inCode = false
                } else {
                    flushParagraph()
                    inCode = true
                }
                continue
            }
            if inCode {
                codeBuf.append(rawLine)
                continue
            }
            if line.isEmpty {
                flushParagraph()
                if let last = blocks.last, case .spacer = last {
                    continue
                }
                blocks.append(.spacer)
                continue
            }
            if line == "---" || line == "***" || line == "___" {
                flushParagraph()
                blocks.append(.divider)
                continue
            }
            if let heading = parseHeading(line) {
                flushParagraph()
                blocks.append(.heading(level: heading.level, text: heading.text))
                continue
            }
            if line.hasPrefix("> ") || line == ">" {
                flushParagraph()
                let body = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
                blocks.append(.quote(body))
                continue
            }
            if let todo = parseTodo(line) {
                flushParagraph()
                blocks.append(.todo(checked: todo.checked, text: todo.text))
                continue
            }
            if let bullet = parseBullet(line) {
                flushParagraph()
                blocks.append(.bullet(bullet))
                continue
            }
            if let numbered = parseNumbered(line) {
                flushParagraph()
                blocks.append(.numbered(marker: numbered.marker, text: numbered.text))
                continue
            }
            paragraphBuf.append(line)
        }

        if inCode {
            blocks.append(.code(codeBuf.joined(separator: "\n")))
        }
        flushParagraph()

        if let first = blocks.first, case .spacer = first {
            blocks.removeFirst()
        }
        if let last = blocks.last, case .spacer = last {
            blocks.removeLast()
        }
        return blocks
    }

    static func parseHeading(_ line: String) -> (level: Int, text: String)? {
        var level = 0
        for ch in line {
            if ch == "#" {
                level += 1
            } else {
                break
            }
        }
        guard level >= 1, level <= 4 else { return nil }
        let rest = String(line.dropFirst(level))
        guard rest.hasPrefix(" ") else { return nil }
        let title = rest.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return nil }
        return (level, title)
    }

    static func parseTodo(_ line: String) -> (checked: Bool, text: String)? {
        let prefixes = ["- [ ] ", "- [x] ", "- [X] ", "* [ ] ", "* [x] ", "* [X] "]
        for prefix in prefixes where line.hasPrefix(prefix) {
            let checked = prefix.contains("[x]") || prefix.contains("[X]")
            let text = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return nil }
            return (checked, text)
        }
        return nil
    }

    static func parseBullet(_ line: String) -> String? {
        for prefix in ["- ", "* ", "• ", "· "] where line.hasPrefix(prefix) {
            let text = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : text
        }
        return nil
    }

    static func parseNumbered(_ line: String) -> (marker: String, text: String)? {
        var idx = line.startIndex
        var digits = ""
        while idx < line.endIndex, line[idx].isNumber, digits.count < 4 {
            digits.append(line[idx])
            idx = line.index(after: idx)
        }
        guard !digits.isEmpty, idx < line.endIndex, line[idx] == "." else { return nil }
        let afterDot = line.index(after: idx)
        guard afterDot < line.endIndex, line[afterDot] == " " else { return nil }
        let text = String(line[afterDot...]).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (digits + ".", text)
    }
}

struct MarkdownView: View {
    let text: String
    var baseSize: CGFloat = 14

    init(_ text: String, baseSize: CGFloat = 14) {
        self.text = text
        self.baseSize = baseSize
    }

    var body: some View {
        let blocks = MarkdownBlock.parse(text)
        return VStack(alignment: .leading, spacing: 8) {
            if blocks.isEmpty {
                Text("")
            } else {
                ForEach(blocks.indices, id: \.self) { index in
                    self.blockView(blocks[index])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            MarkdownView.inline(text, size: headingSize(level), weight: .bold, color: Theme.ink)
                .padding(.top, 2)
                .fixedSize(horizontal: false, vertical: true)
        case .paragraph(let text):
            MarkdownView.inline(text, size: baseSize, color: Theme.ink)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        case .bullet(let text):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("•")
                    .font(.system(size: baseSize - 2, weight: .bold))
                    .foregroundColor(Theme.primary)
                MarkdownView.inline(text, size: baseSize, color: Theme.ink)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 2)
        case .numbered(let marker, let text):
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(marker)
                    .font(.system(size: baseSize - 1, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.accent)
                MarkdownView.inline(text, size: baseSize, color: Theme.ink)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 2)
        case .todo(let checked, let text):
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: checked ? "checkmark.square.fill" : "square")
                    .font(.system(size: baseSize - 1, weight: .semibold))
                    .foregroundColor(checked ? Theme.primary : Theme.muted2)
                    .padding(.top, 2)
                MarkdownView.inline(text, size: baseSize, color: checked ? Theme.muted : Theme.ink)
                    .strikethrough(checked, color: Theme.muted)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 2)
        case .quote(let text):
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Theme.primary.opacity(0.45))
                    .frame(width: 3)
                MarkdownView.inline(text, size: baseSize - 0.5, color: Theme.inkSoft)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 1)
        case .code(let text):
            Text(text)
                .font(.system(size: baseSize - 1.5, design: .monospaced))
                .foregroundColor(Theme.ink)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.bgSoft)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Theme.line, lineWidth: 1)
                )
        case .divider:
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
                .padding(.vertical, 2)
        case .spacer:
            Color.clear.frame(height: 2)
        }
    }

    private func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: return baseSize + 5
        case 2: return baseSize + 3
        case 3: return baseSize + 1.5
        default: return baseSize + 0.5
        }
    }

    /// 行内 Markdown → Text：粗体、斜体、行内代码、链接由系统解析。
    static func inline(_ text: String, size: CGFloat, weight: Font.Weight = .regular, color: Color = Theme.ink) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let attr = try? AttributedString(markdown: text, options: options) {
            return Text(attr)
                .font(.system(size: size, weight: weight))
                .foregroundColor(color)
        }
        return Text(text)
            .font(.system(size: size, weight: weight))
            .foregroundColor(color)
    }
}

/// 去掉 Markdown 记号后取前 `limit` 个字符，用于卡片摘要。
func plainPreviewText(_ content: String, limit: Int = 120) -> String {
    let normalized = content
        .replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")
    let lines = normalized
        .components(separatedBy: "\n")
        .map { raw -> String in
            var s = raw.trimmingCharacters(in: .whitespaces)
            while s.hasPrefix("#") {
                s.removeFirst()
            }
            if s.hasPrefix("- [ ] ") || s.hasPrefix("- [x] ") || s.hasPrefix("- [X] ")
                || s.hasPrefix("* [ ] ") || s.hasPrefix("* [x] ") || s.hasPrefix("* [X] ") {
                s = String(s.dropFirst(6))
            } else if s.hasPrefix("- ") || s.hasPrefix("* ") || s.hasPrefix("• ") || s.hasPrefix("· ") {
                s = String(s.dropFirst(2))
            } else if s.hasPrefix("> ") {
                s = String(s.dropFirst(2))
            }
            s = s.replacingOccurrences(of: "```", with: "")
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "__", with: "")
                .replacingOccurrences(of: "`", with: "")
            return s.trimmingCharacters(in: .whitespaces)
        }
        .filter { !$0.isEmpty }
    let joined = lines.joined(separator: " ")
    if joined.count <= limit { return joined }
    return String(joined.prefix(limit)) + "…"
}
