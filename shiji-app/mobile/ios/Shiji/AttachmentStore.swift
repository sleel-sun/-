import Foundation
import UIKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 附件元数据（字段与 Web 端 attachments.js 保持一致）

struct ShijiAttachment: Equatable, Identifiable {
    var id: String
    var name: String
    var type: String
    var size: Int
    var kind: String
    var createdAt: Int64

    var jsonValue: JSONValue {
        .object([
            "id": .string(id),
            "name": .string(name),
            "type": .string(type),
            "size": .number(Double(size)),
            "kind": .string(kind),
            "createdAt": .number(Double(createdAt))
        ])
    }

    init(id: String, name: String, type: String, size: Int, kind: String, createdAt: Int64) {
        self.id = id
        self.name = name
        self.type = type
        self.size = size
        self.kind = kind
        self.createdAt = createdAt
    }

    /// 从账目 / 笔记的 attachment JSON 解析；缺少 id 视为无效。
    init?(json: JSONValue) {
        guard let object = AttachmentStore.objectValue(json),
              let rawId = AttachmentStore.stringValue(object["id"]) else { return nil }
        let id = String(rawId.trimmed.prefix(AttachmentStore.maxIdLength))
        guard !id.isEmpty else { return nil }
        let rawName = AttachmentStore.stringValue(object["name"])?.trimmed ?? ""
        let name = String((rawName.isEmpty ? "未命名文件" : rawName).prefix(AttachmentStore.maxNameLength))
        let rawType = AttachmentStore.stringValue(object["type"])?.trimmed ?? ""
        let type = String((rawType.isEmpty ? "application/octet-stream" : rawType).prefix(AttachmentStore.maxTypeLength))
        let rawSize = AttachmentStore.numberValue(object["size"]) ?? 0
        let size = rawSize.isFinite && rawSize > 0 ? Int(rawSize.rounded()) : 0
        let rawKind = AttachmentStore.stringValue(object["kind"])?.trimmed ?? ""
        let kind = rawKind == "image" || type.lowercased().hasPrefix("image/") ? "image" : "file"
        let rawCreated = AttachmentStore.numberValue(object["createdAt"]) ?? 0
        let createdAt: Int64 = rawCreated.isFinite && rawCreated > 0 ? Int64(rawCreated) : DateUtils.nowMs()
        self.init(id: id, name: name, type: type, size: size, kind: kind, createdAt: createdAt)
    }
}

// MARK: - 附件本机存储与同步辅助

/// 账目 / 笔记附件文件：保存在 Application Support/Shiji/attachments/<id>/<name>。
/// 元数据随记录同步，文件内容通过同步接口的 files 字段上传 / 下载。
enum AttachmentStore {
    static let maxCount = 8
    static let maxBytes = 10 * 1024 * 1024
    static let maxNameLength = 120
    static let maxTypeLength = 100
    static let maxIdLength = 80

    // MARK: JSON 辅助

    static func objectValue(_ value: JSONValue?) -> [String: JSONValue]? {
        guard case .object(let object)? = value else { return nil }
        return object
    }

    static func stringValue(_ value: JSONValue?) -> String? {
        guard case .string(let string)? = value else { return nil }
        return string
    }

    static func numberValue(_ value: JSONValue?) -> Double? {
        guard case .number(let number)? = value else { return nil }
        return number
    }

    static func attachmentId(_ value: JSONValue) -> String? {
        guard let object = objectValue(value), let raw = stringValue(object["id"]) else { return nil }
        let id = String(raw.trimmed.prefix(maxIdLength))
        return id.isEmpty ? nil : id
    }

    // MARK: 校验与生成

    static func kindForType(_ type: String) -> String {
        type.lowercased().hasPrefix("image/") ? "image" : "file"
    }

    /// 与 Web 端 fileSizeLabel 一致。
    static func fileSizeLabel(_ bytes: Int) -> String {
        let value = Double(max(0, bytes))
        if value < 1024 { return "\(Int(value.rounded())) B" }
        if value < 1024 * 1024 {
            return value < 10 * 1024
                ? String(format: "%.1f KB", value / 1024)
                : String(format: "%.0f KB", value / 1024)
        }
        return String(format: "%.1f MB", value / (1024 * 1024))
    }

    /// 校验单个待添加文件；通过返回 nil，否则返回给用户看的错误文案。
    static func validate(name: String, type: String, size: Int, existingCount: Int) -> String? {
        let cleanName = String(name.trimmed.prefix(maxNameLength))
        let displayName = cleanName.isEmpty ? "未命名文件" : cleanName
        if existingCount >= maxCount {
            return "每笔账目最多保存 \(maxCount) 个附件。"
        }
        if size <= 0 {
            return "「\(displayName)」是空文件，无法添加。"
        }
        if size > maxBytes {
            return "「\(displayName)」超过 \(fileSizeLabel(maxBytes))，请压缩后再添加。"
        }
        return nil
    }

    static func makeMeta(name: String, type: String, size: Int) -> ShijiAttachment {
        let cleanName = String(name.trimmed.prefix(maxNameLength))
        let rawType = type.trimmed
        let cleanType = String((rawType.isEmpty ? "application/octet-stream" : rawType).prefix(maxTypeLength))
        return ShijiAttachment(
            id: newId(),
            name: cleanName.isEmpty ? "未命名文件" : cleanName,
            type: cleanType,
            size: max(0, size),
            kind: kindForType(cleanType),
            createdAt: DateUtils.nowMs()
        )
    }

    /// 与 Web 端相同的 id 形态：f + base36(毫秒时间) + 6 位随机。
    static func newId() -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        let suffix = String((0..<6).map { _ in alphabet.randomElement() ?? "0" })
        return "f" + base36(DateUtils.nowMs()) + suffix
    }

    private static func base36(_ value: Int64) -> String {
        let digits = Array("0123456789abcdefghijklmnopqrstuvwxyz")
        var n = max(0, value)
        if n == 0 { return "0" }
        var out = ""
        while n > 0 {
            out.append(digits[Int(n % 36)])
            n /= 36
        }
        return String(out.reversed())
    }

    /// 文件选择器的可选类型（与 Web 端 ATTACHMENT_ACCEPT 对应）。
    static var importContentTypes: [UTType] {
        var types: [UTType] = [.image, .pdf, .text, .json, .rtf]
        for ext in ["doc", "docx", "xls", "xlsx", "ppt", "pptx", "md", "markdown", "csv"] {
            if let type = UTType(filenameExtension: ext), !types.contains(type) {
                types.append(type)
            }
        }
        return types
    }

    // MARK: 本机存储

    static var rootURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return support
            .appendingPathComponent("Shiji", isDirectory: true)
            .appendingPathComponent("attachments", isDirectory: true)
    }

    /// 去掉路径分隔符等危险字符，避免目录穿越。
    static func safeComponent(_ raw: String, maxLength: Int = 80) -> String {
        let cleaned = raw.trimmed.map { ch -> Character in
            if ch.isLetter || ch.isNumber || ch == "." || ch == "-" || ch == "_" { return ch }
            return "_"
        }
        var value = String(cleaned.prefix(maxLength))
        if value.isEmpty || value == "." || value == ".." { value = "file" + value }
        return value
    }

    static func directory(for id: String) -> URL {
        rootURL.appendingPathComponent(safeComponent(id), isDirectory: true)
    }

    static func fileURL(for id: String) -> URL? {
        let dir = directory(for: id)
        guard let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return nil
        }
        return items.first { item in
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: item.path, isDirectory: &isDir) && !isDir.boolValue
        }
    }

    static func exists(id: String) -> Bool {
        fileURL(for: id) != nil
    }

    static func loadData(id: String) -> Data? {
        guard let url = fileURL(for: id) else { return nil }
        return try? Data(contentsOf: url)
    }

    static func save(data: Data, meta: ShijiAttachment) throws {
        let dir = directory(for: meta.id)
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if let old = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for item in old { try? fm.removeItem(at: item) }
        }
        let name = safeComponent(meta.name, maxLength: maxNameLength)
        let url = dir.appendingPathComponent(name, isDirectory: false)
        try data.write(to: url, options: .atomic)
    }

    static func delete(id: String) {
        try? FileManager.default.removeItem(at: directory(for: id))
    }

    static func clearAllFiles() {
        try? FileManager.default.removeItem(at: rootURL)
    }

    /// 删除不再被任何账目 / 笔记引用的附件目录。
    static func pruneUnreferenced(transactions: [TransactionItem], notes: [NoteItem]) {
        let keep = Set(referencedIds(transactions: transactions, notes: notes).map { safeComponent($0) })
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: nil) else { return }
        for dir in dirs where !keep.contains(dir.lastPathComponent) {
            try? fm.removeItem(at: dir)
        }
    }

    // MARK: 引用查找

    static func referencedIds(transactions: [TransactionItem], notes: [NoteItem]) -> [String] {
        var ids = Set<String>()
        for item in transactions {
            for value in item.attachments {
                if let id = attachmentId(value) { ids.insert(id) }
            }
        }
        for item in notes {
            for value in item.attachments {
                if let id = attachmentId(value) { ids.insert(id) }
            }
        }
        return ids.sorted()
    }

    static func findMeta(id: String, transactions: [TransactionItem], notes: [NoteItem]) -> ShijiAttachment? {
        for item in transactions {
            for value in item.attachments {
                if let meta = ShijiAttachment(json: value), meta.id == id { return meta }
            }
        }
        for item in notes {
            for value in item.attachments {
                if let meta = ShijiAttachment(json: value), meta.id == id { return meta }
            }
        }
        return nil
    }

    // MARK: dataURL 编解码

    static func dataURL(id: String, meta: ShijiAttachment) -> String? {
        guard let data = loadData(id: id) else { return nil }
        let mime = meta.type.isEmpty ? "application/octet-stream" : meta.type
        return "data:\(mime);base64,\(data.base64EncodedString())"
    }

    static func decodeDataURL(_ raw: String) -> (data: Data, mime: String)? {
        guard raw.hasPrefix("data:"), let comma = raw.firstIndex(of: ",") else { return nil }
        let header = String(raw[raw.index(raw.startIndex, offsetBy: 5)..<comma])
        let payload = String(raw[raw.index(after: comma)...])
        guard header.lowercased().contains("base64") else { return nil }
        let mime = header.split(separator: ";").first.map(String.init) ?? "application/octet-stream"
        guard let data = Data(base64Encoded: payload, options: .ignoreUnknownCharacters), !data.isEmpty else {
            return nil
        }
        return (data, mime)
    }

    // MARK: 同步：上传 / 下载

    /// 本地状态引用、本机存在、云端 files 里还没有的附件，打包为同步 files 载荷。
    static func uploadFiles(local: AppState, existing cloudFiles: [String: JSONValue]) -> [String: JSONValue] {
        var out: [String: JSONValue] = [:]
        for id in referencedIds(transactions: local.transactions, notes: local.notes) {
            if cloudFiles[id] != nil { continue }
            guard let meta = findMeta(id: id, transactions: local.transactions, notes: local.notes) else { continue }
            guard let data = loadData(id: id) else { continue }
            let mime = meta.type.isEmpty ? "application/octet-stream" : meta.type
            let entry: [String: JSONValue] = [
                "id": .string(id),
                "name": .string(meta.name),
                "type": .string(mime),
                "size": .number(Double(data.count)),
                "data": .string("data:\(mime);base64,\(data.base64EncodedString())")
            ]
            out[id] = .object(entry)
        }
        return out
    }

    /// 把云端 files 里、被当前记录引用且本机没有的附件写入本机；返回成功写入的数量。
    @discardableResult
    static func pullRemoteFiles(
        _ files: [String: JSONValue],
        transactions: [TransactionItem],
        notes: [NoteItem]
    ) -> Int {
        var pulled = 0
        for id in referencedIds(transactions: transactions, notes: notes) {
            guard let entry = files[id], let object = objectValue(entry) else { continue }
            if exists(id: id) { continue }
            guard let raw = stringValue(object["data"]), let decoded = decodeDataURL(raw) else { continue }
            if decoded.data.count > maxBytes { continue }
            let rawName = stringValue(object["name"])?.trimmed ?? ""
            let name = String((rawName.isEmpty ? "未命名文件" : rawName).prefix(maxNameLength))
            let rawType = stringValue(object["type"])?.trimmed ?? ""
            let type = String(((rawType.isEmpty ? decoded.mime : rawType)).prefix(maxTypeLength))
            let meta = ShijiAttachment(
                id: id,
                name: name,
                type: type.isEmpty ? "application/octet-stream" : type,
                size: decoded.data.count,
                kind: kindForType(type),
                createdAt: DateUtils.nowMs()
            )
            do {
                try save(data: decoded.data, meta: meta)
                pulled += 1
            } catch {
                continue
            }
        }
        return pulled
    }

    // MARK: 备份：导出 / 还原

    /// 从备份 JSON 中取 files 数组（[{id,name,type,size,data}]）。
    static func backupFiles(from data: Data) -> [JSONValue] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let filesRaw = root["files"],
              JSONSerialization.isValidJSONObject(filesRaw),
              let filesData = try? JSONSerialization.data(withJSONObject: filesRaw),
              let list = try? JSONDecoder().decode([JSONValue].self, from: filesData) else {
            return []
        }
        return list
    }

    /// 用备份里的文件整体替换本机附件目录；返回成功写入的数量。
    @discardableResult
    static func installBackupFiles(_ entries: [JSONValue]) -> Int {
        clearAllFiles()
        var count = 0
        for entry in entries {
            guard let object = objectValue(entry),
                  let rawId = stringValue(object["id"]) else { continue }
            let id = String(rawId.trimmed().prefix(maxIdLength))
            guard !id.isEmpty else { continue }
            guard let raw = stringValue(object["data"]), let decoded = decodeDataURL(raw) else { continue }
            if decoded.data.count > maxBytes { continue }
            let rawName = stringValue(object["name"])?.trimmed ?? ""
            let rawType = stringValue(object["type"])?.trimmed ?? decoded.mime
            let type = String((rawType.isEmpty ? "application/octet-stream" : rawType).prefix(maxTypeLength))
            let meta = ShijiAttachment(
                id: id,
                name: String((rawName.isEmpty ? "未命名文件" : rawName).prefix(maxNameLength)),
                type: type,
                size: decoded.data.count,
                kind: kindForType(type),
                createdAt: DateUtils.nowMs()
            )
            do {
                try save(data: decoded.data, meta: meta)
                count += 1
            } catch {
                continue
            }
        }
        return count
    }
}

// MARK: - 附件缩略图

struct AttachmentThumbView: View {
    let meta: ShijiAttachment
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.bgSoft)
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: meta.kind == "image" ? "photo" : "doc.text")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Theme.muted)
            }
        }
        .frame(width: 42, height: 42)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Theme.line, lineWidth: 1)
        )
        .task(id: meta.id) {
            guard meta.kind == "image", image == nil else { return }
            let id = meta.id
            let loaded: UIImage? = await Task.detached(priority: .utility) {
                guard let data = AttachmentStore.loadData(id: id),
                      let full = UIImage(data: data) else { return nil }
                return full.preparingThumbnail(of: CGSize(width: 84, height: 84))
            }.value
            image = loaded
        }
    }
}
