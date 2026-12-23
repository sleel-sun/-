import Foundation

// MARK: - 对话模型

struct ChatMessage: Codable, Identifiable, Equatable {
    var id: String
    var role: String // "user" | "assistant"
    var content: String
    var createdAt: Int64
}

struct AIFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

// MARK: - AI 客户端（非流式 Chat Completions）

final class AIClient {
    static let systemPromptBase = "你是「时迹」里的中文 AI 助手，帮助用户整理笔记、规划日程和项目、管理日常安排。回答简洁、具体、可执行，使用 Markdown。"

    private let urlSession: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 120
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.urlSession = URLSession(configuration: config)
    }

    // MARK: 提示词

    static func systemPrompt(selectedNotes: [NoteItem], workspaceDigest: String?) -> String {
        var parts: [String] = [systemPromptBase]
        if let digest = workspaceDigest, !digest.isEmpty {
            parts.append("以下是用户当前的工作区概览，供你参考：\n\(digest)")
        }
        if !selectedNotes.isEmpty {
            parts.append("以下是用户选中的笔记：\n\(noteContext(selectedNotes))")
        }
        return parts.joined(separator: "\n\n")
    }

    static func noteContext(_ notes: [NoteItem]) -> String {
        notes.prefix(8).map { note in
            var lines: [String] = ["《\(note.title)》"]
            if !note.collection.isEmpty { lines.append("栏目：\(note.collection)") }
            if !note.tags.isEmpty { lines.append("标签：\(note.tags.map { "#\($0)" }.joined(separator: " "))") }
            let body = note.content.trimmed
            if !body.isEmpty { lines.append("正文：\n\(body.truncated(4000))") }
            return lines.joined(separator: "\n")
        }.joined(separator: "\n\n---\n\n")
    }

    // MARK: 端点与请求体

    /// baseUrl 已以 /chat/completions 结尾则原样，否则追加 /chat/completions。
    static func endpoint(_ baseUrl: String) -> URL? {
        var base = baseUrl.trimmed
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty else { return nil }
        let lower = base.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else { return nil }
        if lower.hasSuffix("/chat/completions") {
            return URL(string: base)
        }
        return URL(string: base + "/chat/completions")
    }

    static func buildBody(system: String, messages: [ChatMessage], model: String) -> Data? {
        var payload: [[String: String]] = [["role": "system", "content": system]]
        for message in messages where message.role == "user" || message.role == "assistant" {
            payload.append(["role": message.role, "content": message.content])
        }
        let body: [String: Any] = [
            "model": model,
            "messages": payload,
            "stream": false,
        ]
        return try? JSONSerialization.data(withJSONObject: body)
    }

    // MARK: 对话

    func chat(system: String, messages: [ChatMessage], config: AISettings) async throws -> String {
        guard !config.baseUrl.isEmpty else {
            throw AIFailure("还没有填写 AI 接口地址，请先在「设置」里配置。")
        }
        guard !config.model.isEmpty else {
            throw AIFailure("还没有填写模型名称，请先在「设置」里配置。")
        }
        guard let url = Self.endpoint(config.baseUrl) else {
            throw AIFailure("AI 接口地址无效，请填写以 http:// 或 https:// 开头的地址。")
        }
        guard let body = Self.buildBody(system: system, messages: messages, model: config.model) else {
            throw AIFailure("无法构造 AI 请求。")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !config.apiKey.isEmpty {
            request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = body

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch let error as URLError {
            if error.code == .timedOut { throw AIFailure("AI 请求超时，请稍后再试。") }
            throw AIFailure("AI 请求失败：\(error.localizedDescription)。请检查接口地址与网络连接。")
        } catch {
            throw AIFailure("AI 请求失败：\(error.localizedDescription)。请检查接口地址与网络连接。")
        }

        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let detail = Self.errorDetail(from: data)
        switch status {
        case 401:
            throw AIFailure("AI 接口拒绝了请求：API Key 无效或没有权限（401）。")
        case 403:
            throw AIFailure("AI 接口拒绝了请求：没有访问该模型的权限（403）。")
        case 404:
            throw AIFailure("AI 接口地址或模型不存在（404），请检查接口地址和模型名。")
        case 429:
            throw AIFailure("AI 接口限流或额度已用尽（429），请稍后再试。")
        default:
            break
        }
        guard (200..<300).contains(status) else {
            throw AIFailure("AI 接口返回错误（\(status)）：\(detail.isEmpty ? "未知错误" : detail)。")
        }
        guard let content = Self.extractContent(from: data) else {
            throw AIFailure("AI 接口没有返回内容。")
        }
        let cleaned = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            throw AIFailure("AI 接口没有返回内容。")
        }
        return cleaned
    }

    // MARK: 解析

    /// 解析 choices[0].message.content，兼容字符串数组。
    static func extractContent(from data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let first = choices.first else {
            return nil
        }
        if let message = first["message"] as? [String: Any] {
            if let content = message["content"] as? String { return content }
            if let parts = message["content"] as? [[String: Any]] {
                let texts = parts.compactMap { part -> String? in
                    if let text = part["text"] as? String { return text }
                    if let content = part["content"] as? String { return content }
                    return nil
                }
                if !texts.isEmpty { return texts.joined() }
            }
        }
        if let text = first["text"] as? String { return text }
        return nil
    }

    static func errorDetail(from data: Data) -> String {
        let raw = String(data: data, encoding: .utf8)?.trimmed.truncated(200) ?? ""
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return raw }
        if let error = obj["error"] as? [String: Any], let message = error["message"] as? String {
            return message.trimmed.truncated(200)
        }
        if let error = obj["error"] as? String { return error.trimmed.truncated(200) }
        if let message = obj["message"] as? String { return message.trimmed.truncated(200) }
        return raw
    }
}
