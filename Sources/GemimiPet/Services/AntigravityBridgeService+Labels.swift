import Foundation

/// Pure helpers that turn hook payloads into modes, progress and short labels.
extension AntigravityBridgeService {
    /// Detects Antigravity operational mode from slash commands (`/swarm`, `/boost`, `/plan`, `/goal`, `/browser`, `/teamwork`, `/grill-me`).
    public static func detectWorkMode(fromUserInput raw: String?) -> AntigravityWorkMode? {
        guard let raw, !raw.isEmpty else { return nil }
        let lowered = raw.lowercased()
        let patterns: [(String, AntigravityWorkMode)] = [
            (#"(?:^|\s)/swarm(?:\s|$|[，。,:：!?！？])"#, .swarm),
            (#"(?:^|\s)/teamwork(?:\s|$|[，。,:：!?！？])"#, .swarm),
            (#"(?:^|\s)/boost(?:\s|$|[，。,:：!?！？])"#, .boost),
            (#"(?:^|\s)/plan(?:\s|$|[，。,:：!?！？])"#, .plan),
            (#"(?:^|\s)/grill-me(?:\s|$|[，。,:：!?！？])"#, .plan),
            (#"(?:^|\s)/goal(?:\s|$|[，。,:：!?！？])"#, .goal),
            (#"(?:^|\s)/browser(?:\s|$|[，。,:：!?！？])"#, .browser)
        ]
        for (pattern, mode) in patterns {
            if lowered.range(of: pattern, options: .regularExpression) != nil {
                return mode
            }
        }
        return nil
    }

    public static func parseStepProgress(from args: [String: AnyDecodableValue]?) -> AntigravityStepProgress? {
        guard let steps = args?["steps"]?.arrayValue, !steps.isEmpty else { return nil }
        var completed = 0
        var activeTitle: String?
        for item in steps {
            guard let dict = item.objectValue else { continue }
            let status = (dict["status"]?.stringValue ?? "").lowercased()
            let title = summarizeGoalText(dict["title"]?.stringValue, maxLength: 22)
            if status == "done" {
                completed += 1
            } else if status == "in_progress" && activeTitle == nil {
                activeTitle = title
            }
        }
        return AntigravityStepProgress(completed: completed, total: steps.count, currentTitle: activeTitle)
    }

    public static func extractFirstQuestion(from args: [String: AnyDecodableValue]?) -> String? {
        guard let questions = args?["questions"]?.arrayValue,
              let first = questions.first?.objectValue,
              let q = first["question"]?.stringValue else {
            return nil
        }
        return summarizeGoalText(q, maxLength: 22)
    }

    static func extractWorkspacePath(from payload: AntigravityHookPayload) -> String? {
        if let first = payload.workspacePaths?.first, !first.isEmpty {
            return first
        }
        if let cwd = payload.cwd, !cwd.isEmpty {
            return cwd
        }
        return nil
    }

    public static func resolveWispKind(forSubagentType subType: String) -> SubagentWispKind {
        if subType.contains("research") {
            return .researchCyan
        }
        if subType.contains("browser") {
            return .browserAmber
        }
        if subType.contains("image") || subType.contains("artist") {
            return .creativePink
        }
        return .generalViolet
    }

    /// Cleans user prompts, `update_focus` phrases, and subagent briefs into a concise single-line telemetry summary (in-memory only).
    public static func summarizeGoalText(_ raw: String?, maxLength: Int = 24) -> String? {
        guard var text = raw, !text.isEmpty else { return nil }
        // Strip `@[Quote]` or `@[...]` mention tags
        if let mentionRegex = try? NSRegularExpression(pattern: "@\\[[^\\]]+\\]") {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = mentionRegex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
        }
        // Prefer the first substantial line if multi-line
        let rawLines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !rawLines.isEmpty else { return nil }

        var chosen = rawLines[0]
        if chosen.count < 6 && rawLines.count > 1 {
            chosen = rawLines.prefix(2).joined(separator: " ")
        }

        // Strip leading slash-command tokens (`/swarm`, `/boost`, `/plan`, `/goal`, `/browser`, `/teamwork`, `/grill-me`)
        if let slashRegex = try? NSRegularExpression(pattern: #"(?i)^/(?:swarm|boost|plan|goal|browser|teamwork|grill-me)\b\s*"#) {
            let range = NSRange(chosen.startIndex..<chosen.endIndex, in: chosen)
            chosen = slashRegex.stringByReplacingMatches(in: chosen, range: range, withTemplate: "")
        }

        // Strip leading markdown heading/bullet punctuation & inline backticks
        while let first = chosen.first, "#-*>•· ".contains(first) {
            chosen.removeFirst()
        }
        chosen = chosen.replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "\t", with: " ")
        while chosen.contains("  ") {
            chosen = chosen.replacingOccurrences(of: "  ", with: " ")
        }
        chosen = chosen.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !chosen.isEmpty else { return nil }

        if chosen.count > maxLength {
            return String(chosen.prefix(maxLength)) + "…"
        }
        return chosen
    }

    public static func friendlyToolLabel(_ toolName: String) -> String {
        switch toolName {
        case "edit_file", "write_file": return "改写代码"
        case "run_command": return "终端命令"
        case "read_file", "view_file", "view_file_outline", "view_code_item": return "查阅文件"
        case "grep_search", "codebase_search": return "检索代码"
        case "find_by_name", "list_dir": return "浏览目录"
        case "invoke_subagent": return "协同子Agent"
        case "run_workflow": return "编排工作流"
        case "search_web": return "检索资料"
        default:
            return toolName.isEmpty ? "分析上下文" : toolName.replacingOccurrences(of: "_", with: " ")
        }
    }

    public static func describeResearchAction(
        toolName: String,
        args: [String: AnyDecodableValue]?
    ) -> String {
        if toolName.contains("read_file") || toolName.contains("view_file") {
            if let path = args?["Path"]?.stringValue ?? args?["AbsolutePath"]?.stringValue, !path.isEmpty {
                return "查阅 \(URL(fileURLWithPath: path).lastPathComponent)"
            }
            return "查阅文件"
        }
        if toolName.contains("grep_search") || toolName.contains("codebase_search") {
            if let q = args?["Query"]?.stringValue, !q.isEmpty {
                let shortQ = q.count > 14 ? String(q.prefix(14)) + "…" : q
                return "检索 \(shortQ)"
            }
            return "检索代码"
        }
        if toolName.contains("find_by_name") || toolName.contains("list_dir") {
            return "扫描目录结构"
        }
        if toolName.contains("search_web") {
            return "检索外部资料"
        }
        return friendlyToolLabel(toolName)
    }
}
