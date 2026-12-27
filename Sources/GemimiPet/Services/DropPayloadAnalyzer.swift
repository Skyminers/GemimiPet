import AppKit
import Foundation

public struct StardustDropOffer: Equatable, Identifiable {
    public enum Kind: Equatable {
        case jsonPayload
        case ansiOrErrorLog
        case fileLinks(count: Int)
        case plainSnippet

        public var purifyButtonTitle: String {
            switch self {
            case .jsonPayload: return "✦ 美化 JSON"
            case .ansiOrErrorLog: return "✦ 净化日志"
            case .fileLinks: return "✦ 复制链接"
            case .plainSnippet: return "✦ 规整复制"
            }
        }
    }

    public let id = UUID()
    public let kind: Kind
    public let shortSummary: String
    public let purifiedClipboardText: String
    public let antigravityPromptText: String
    public let expiresAt: Date

    public init(
        kind: Kind,
        shortSummary: String,
        purifiedClipboardText: String,
        antigravityPromptText: String,
        expiresAt: Date = Date().addingTimeInterval(9.0)
    ) {
        self.kind = kind
        self.shortSummary = shortSummary
        self.purifiedClipboardText = purifiedClipboardText
        self.antigravityPromptText = antigravityPromptText
        self.expiresAt = expiresAt
    }
}

/// 100% local, zero-network developer drop analyzer & clipboard sanitizer.
public enum DropPayloadAnalyzer {

    /// Synchronously extracts dropped files, text/JSON/logs, or raw screenshot images directly from AppKit's live `draggingPasteboard`.
    /// Executing synchronously inside `performDragOperation` avoids async `NSItemProvider` lifetime & CoreDrag IPC reentrancy bugs.
    public static func extractAndAnalyze(
        from pasteboard: NSPasteboard,
        workspacePath: String? = nil,
        now: Date = Date()
    ) -> StardustDropOffer? {
        // 1. Local File URLs (resolves Finder APFS `file:///.file/id=...` reference URLs to clean POSIX paths)
        var resolvedFileURLs: [URL] = []
        if let objURLs = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL], !objURLs.isEmpty {
            resolvedFileURLs = objURLs.map { url in
                ((url as NSURL).filePathURL ?? url).standardizedFileURL
            }
        }
        if resolvedFileURLs.isEmpty,
           let legacyPaths = pasteboard.propertyList(
               forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")
           ) as? [String], !legacyPaths.isEmpty {
            resolvedFileURLs = legacyPaths.map { URL(fileURLWithPath: $0).standardizedFileURL }
        }
        if resolvedFileURLs.isEmpty, let items = pasteboard.pasteboardItems {
            for item in items {
                if let rawData = item.data(forType: .fileURL),
                   let rawURL = URL(dataRepresentation: rawData, relativeTo: nil) {
                    let cleanURL = ((rawURL as NSURL).filePathURL ?? rawURL).standardizedFileURL
                    if cleanURL.isFileURL {
                        resolvedFileURLs.append(cleanURL)
                    }
                }
            }
        }
        if !resolvedFileURLs.isEmpty {
            return analyzeFileURLs(resolvedFileURLs, workspacePath: workspacePath, now: now)
        }

        // 2. Plain Text / UTF-8 Text / JSON / Terminal Stacktrace / RTF / HTML / Web URL
        let textTypes: [NSPasteboard.PasteboardType] = [
            .string,
            NSPasteboard.PasteboardType("public.utf8-plain-text"),
            NSPasteboard.PasteboardType("public.plain-text"),
            NSPasteboard.PasteboardType("public.text")
        ]
        for t in textTypes {
            if let str = pasteboard.string(forType: t),
               !str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return analyzeText(str, workspacePath: workspacePath, now: now)
            }
        }
        if let strings = pasteboard.readObjects(forClasses: [NSString.self], options: nil) as? [String] {
            let joined = strings.joined(separator: "\n")
            if !joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return analyzeText(joined, workspacePath: workspacePath, now: now)
            }
        }
        if let rtfData = pasteboard.data(forType: .rtf),
           let attr = NSAttributedString(rtf: rtfData, documentAttributes: nil),
           !attr.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return analyzeText(attr.string, workspacePath: workspacePath, now: now)
        }
        if let htmlData = pasteboard.data(forType: .html),
           let attr = NSAttributedString(html: htmlData, documentAttributes: nil),
           !attr.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return analyzeText(attr.string, workspacePath: workspacePath, now: now)
        }
        if let urlStr = pasteboard.string(forType: .URL),
           !urlStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return analyzeText(urlStr, workspacePath: workspacePath, now: now)
        }

        // 3. Raw In-Memory Image / Screenshot Data (`.png` or `.tiff` dragged straight from browser/chat/preview)
        if let pngData = pasteboard.data(forType: .png), !pngData.isEmpty {
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("hakimi_drop_\(Int(now.timeIntervalSince1970 * 1000)).png")
            if (try? pngData.write(to: tempURL, options: .atomic)) != nil {
                return analyzeFileURLs([tempURL], workspacePath: workspacePath, now: now)
            }
        }
        if let tiffData = pasteboard.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiffData),
           let pngData = rep.representation(using: .png, properties: [:]) {
            let tempURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("hakimi_drop_\(Int(now.timeIntervalSince1970 * 1000)).png")
            if (try? pngData.write(to: tempURL, options: .atomic)) != nil {
                return analyzeFileURLs([tempURL], workspacePath: workspacePath, now: now)
            }
        }

        return nil
    }

    /// Strips ANSI CSI/OSC terminal color & cursor escape sequences and normalizes CRLF / excessive blank lines.
    public static func stripANSICodesAndNormalize(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        // Strip CSI sequences: ESC [ ... final-byte (@ through ~)
        if let csiRegex = try? NSRegularExpression(pattern: "\u{001B}\\[[0-9;?]*[ -/]*[@-~]") {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = csiRegex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
        }
        // Strip OSC sequences: ESC ] ... terminated by BEL or ST (ESC \), never running past the next escape
        if let oscRegex = try? NSRegularExpression(pattern: "\u{001B}\\][^\u{0007}\u{001B}]*(?:\u{0007}|\u{001B}\\\\)") {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = oscRegex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
        }
        // Collapse 3+ consecutive newlines down to 2
        if let blankRegex = try? NSRegularExpression(pattern: "\n{3,}") {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = blankRegex.stringByReplacingMatches(in: text, range: range, withTemplate: "\n\n")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Same layout as `JSONSerialization`'s `.prettyPrinted + .sortedKeys`, but prints doubles in shortest round-trip form
    /// (`JSONSerialization` turns `1.1` into `1.1000000000000001`, silently corrupting the user's data).
    static func prettyPrintJSON(_ value: Any, indent: Int = 0) -> String? {
        let pad = String(repeating: "  ", count: indent + 1)
        let closePad = String(repeating: "  ", count: indent)
        switch value {
        case let dict as [String: Any]:
            if dict.isEmpty { return "{}" }
            var rows: [String] = []
            for key in dict.keys.sorted() {
                guard let k = prettyPrintJSON(key), let item = dict[key], let v = prettyPrintJSON(item, indent: indent + 1) else { return nil }
                rows.append("\(pad)\(k) : \(v)")
            }
            return "{\n" + rows.joined(separator: ",\n") + "\n\(closePad)}"
        case let array as [Any]:
            if array.isEmpty { return "[]" }
            var rows: [String] = []
            for item in array {
                guard let v = prettyPrintJSON(item, indent: indent + 1) else { return nil }
                rows.append(pad + v)
            }
            return "[\n" + rows.joined(separator: ",\n") + "\n\(closePad)]"
        case let number as NSNumber where CFGetTypeID(number) != CFBooleanGetTypeID()
            && !(number is NSDecimalNumber) && CFNumberIsFloatType(number):
            let text = "\(number.doubleValue)"
            return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
        default:
            guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes]) else { return nil }
            return String(data: data, encoding: .utf8)
        }
    }

    public static func analyzeText(
        _ rawText: String,
        workspacePath: String? = nil,
        now: Date = Date()
    ) -> StardustDropOffer? {
        let stripped = stripANSICodesAndNormalize(rawText)
        guard !stripped.isEmpty else { return nil }

        // If the dropped text is actually a single local file path on disk, treat it as a file drop!
        if !stripped.contains("\n") {
            let candidatePath = (stripped as NSString).expandingTildeInPath
            if candidatePath.hasPrefix("/"), FileManager.default.fileExists(atPath: candidatePath) {
                return analyzeFileURLs([URL(fileURLWithPath: candidatePath)], workspacePath: workspacePath, now: now)
            }
        }

        let wsContext: String
        if let ws = workspacePath, !ws.isEmpty {
            wsContext = "（当前工作区：`\(ws)`）"
        } else {
            wsContext = ""
        }

        // 1. Check if valid JSON object or array
        if (stripped.hasPrefix("{") && stripped.hasSuffix("}")) || (stripped.hasPrefix("[") && stripped.hasSuffix("]")),
           let rawData = stripped.data(using: .utf8),
           let jsonObj = try? JSONSerialization.jsonObject(with: rawData, options: []),
           (jsonObj is NSDictionary || jsonObj is NSArray),
           let prettyJSON = prettyPrintJSON(jsonObj) {
            let clippedForPrompt = prettyJSON.count > 12_000
                ? String(prettyJSON.prefix(12_000)) + "\n// ... truncated ..."
                : prettyJSON
            let prompt = """
            请帮我分析这份 JSON 数据结构并检查是否存在异常字段\(wsContext)：

            ```json
            \(clippedForPrompt)
            ```
            """
            return StardustDropOffer(
                kind: .jsonPayload,
                shortSummary: "JSON · \(prettyJSON.split(separator: "\n").count) 行",
                purifiedClipboardText: prettyJSON,
                antigravityPromptText: prompt,
                expiresAt: now.addingTimeInterval(15.0)
            )
        }

        // 2. Check if ANSI terminal output or error/stacktrace log
        let hadANSI = rawText.contains("\u{001B}[")
        let lower = stripped.lowercased()
        let looksLikeError = hadANSI
            || lower.contains("error:")
            || lower.contains("exception")
            || lower.contains("traceback")
            || lower.contains("fatal error")
            || lower.contains("failed")
            || lower.contains("panic:")

        let lineCount = max(1, stripped.split(separator: "\n", omittingEmptySubsequences: false).count)
        let clipped = stripped.count > 12_000
            ? String(stripped.prefix(12_000)) + "\n... (truncated)"
            : stripped

        if looksLikeError {
            let prompt = """
            请帮我排查以下报错日志/堆栈的根因并给出修复建议\(wsContext)：

            ```text
            \(clipped)
            ```
            """
            return StardustDropOffer(
                kind: .ansiOrErrorLog,
                shortSummary: "报错日志 · \(lineCount) 行",
                purifiedClipboardText: stripped,
                antigravityPromptText: prompt,
                expiresAt: now.addingTimeInterval(15.0)
            )
        }

        // 3. General code/text snippet
        let prompt = """
        请帮我审阅并分析以下代码或文本片段\(wsContext)：

        ```
        \(clipped)
        ```
        """
        return StardustDropOffer(
            kind: .plainSnippet,
            shortSummary: "文本片段 · \(lineCount) 行",
            purifiedClipboardText: stripped,
            antigravityPromptText: prompt,
            expiresAt: now.addingTimeInterval(9.5)
        )
    }

    public static func analyzeFileURLs(
        _ urls: [URL],
        workspacePath: String? = nil,
        now: Date = Date()
    ) -> StardustDropOffer? {
        let validURLs = urls.compactMap { raw -> URL? in
            let resolved = ((raw as NSURL).filePathURL ?? raw).standardizedFileURL
            return resolved.path.isEmpty ? nil : resolved
        }
        guard !validURLs.isEmpty else { return nil }

        let markdownLinks = validURLs.map { url -> String in
            let name = url.lastPathComponent
            let encodedPath = url.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? url.path
            return "[\(name)](file://\(encodedPath))"
        }
        let purified = markdownLinks.joined(separator: "\n")

        let summary: String
        if validURLs.count == 1 {
            summary = validURLs[0].lastPathComponent
        } else {
            summary = "\(validURLs[0].lastPathComponent) 等 \(validURLs.count) 个文件"
        }

        let imageExts: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "tiff", "heic", "pdf"]
        let allImages = validURLs.allSatisfy { imageExts.contains($0.pathExtension.lowercased()) }

        let prompt: String
        if allImages {
            let bulletList = validURLs.map { "- `\($0.path)`" }.joined(separator: "\n")
            prompt = """
            请帮我查看并分析以下截图/图片文件中的内容或问题：
            \(bulletList)
            """
        } else {
            let bulletList = markdownLinks.map { "- \($0)" }.joined(separator: "\n")
            prompt = """
            请帮我查阅并分析以下文件，排查潜在问题或总结核心逻辑：
            \(bulletList)
            """
        }

        return StardustDropOffer(
            kind: .fileLinks(count: validURLs.count),
            shortSummary: summary,
            purifiedClipboardText: purified,
            antigravityPromptText: prompt,
            expiresAt: now.addingTimeInterval(9.5)
        )
    }

    @MainActor
    public static func copyToPasteboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    @MainActor
    @discardableResult
    public static func activateAntigravityApp() -> Bool {
        // 1. Check already-running applications matching Antigravity
        for app in NSWorkspace.shared.runningApplications {
            let name = (app.localizedName ?? "").lowercased()
            let bid = (app.bundleIdentifier ?? "").lowercased()
            if name.contains("antigravity") || bid.contains("antigravity") {
                app.activate()
                return true
            }
        }
        // 2. Fallback to standard /Applications or ~/Applications bundle path
        let candidates = [
            "/Applications/Antigravity.app",
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Antigravity.app").path
        ]
        for path in candidates where FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.openApplication(
                at: URL(fileURLWithPath: path),
                configuration: NSWorkspace.OpenConfiguration(),
                completionHandler: nil
            )
            return true
        }
        return false
    }
}
