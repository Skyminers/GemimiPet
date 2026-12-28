import Foundation
import SQLite3

/// Read-only access to Antigravity's summary database and swarm files.
extension AntigravityBridgeService {
    public struct SwarmMemberSummary: Equatable {
        public let name: String
        public let conversationID: String
        public let role: String
        public let phase: String
        public let killed: Bool

        public var phaseLabel: String {
            switch phase.uppercased() {
            case "RUNNING", "WORKING": return "运行中"
            case "WAITING": return "待命中"
            default: return "协同中"
            }
        }
    }

    public struct SwarmMembersSnapshot: Equatable {
        public let title: String?
        public let aliveWorkers: [SwarmMemberSummary]
    }

    struct LocalSummaryRow {
        let id: String
        let status: String
        let notFullyIdle: Bool
        let killed: Bool
        let nestingDepth: Int
        let parentID: String
        let agentName: String
        let lastModified: Date?
        let workspaceName: String?
        let title: String?

        var isRunning: Bool {
            status == "CASCADE_RUN_STATUS_RUNNING"
        }
    }

    public struct SwarmPlanSnapshot: Equatable {
        public let goalTitle: String?
        public let goalLine: String?
        public let threads: [SwarmThreadSummary]
        public let tasks: [String: String]
    }

    public struct SwarmBoardRawRecord {
        public let entry: SwarmBoardEntry
        public let rawText: String
    }

    nonisolated public static func stableFamiliarKind(forWorkerName name: String) -> SubagentWispKind {
        let palette: [SubagentWispKind] = [.swarmGold, .researchCyan, .creativePink, .generalViolet, .browserAmber]
        var hash: UInt64 = 5381
        for byte in name.lowercased().utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return palette[Int(hash % UInt64(palette.count))]
    }

    static func resolveSwarmDirectoryURL(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String
    ) -> URL? {
        if let art = artifactDirectoryPath, !art.isEmpty {
            let dir = URL(fileURLWithPath: art, isDirectory: true)
                .appendingPathComponent(".system_generated/swarm", isDirectory: true)
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("members.json").path) {
                return dir
            }
        }
        if let home = antigravityHome, !sessionID.isEmpty, sessionID != "default" {
            let dir = home
                .appendingPathComponent("brain", isDirectory: true)
                .appendingPathComponent(sessionID, isDirectory: true)
                .appendingPathComponent(".system_generated/swarm", isDirectory: true)
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("members.json").path) {
                return dir
            }
        }
        return nil
    }

    public static func hasSwarmDirectory(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String
    ) -> Bool {
        resolveSwarmDirectoryURL(
            artifactDirectoryPath: artifactDirectoryPath,
            antigravityHome: antigravityHome,
            sessionID: sessionID
        ) != nil
    }

    static func resolveSwarmMembersURL(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String
    ) -> URL? {
        resolveSwarmDirectoryURL(
            artifactDirectoryPath: artifactDirectoryPath,
            antigravityHome: antigravityHome,
            sessionID: sessionID
        )?.appendingPathComponent("members.json")
    }

    public static func readSwarmMembersInfo(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String
    ) -> SwarmMembersSnapshot? {
        guard let url = resolveSwarmMembersURL(
            artifactDirectoryPath: artifactDirectoryPath,
            antigravityHome: antigravityHome,
            sessionID: sessionID
        ),
              let data = try? Data(contentsOf: url),
              let rootObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let title = summarizeGoalText(rootObj["title"] as? String, maxLength: 24)
        var aliveWorkers: [SwarmMemberSummary] = []
        if let membersDict = rootObj["members"] as? [String: [String: Any]] {
            for (name, info) in membersDict {
                let role = (info["role"] as? String) ?? "worker"
                let killed = (info["killed"] as? Bool) ?? false
                if role.lowercased() == "coordinator" || killed { continue }
                let cid = (info["conversation_id"] as? String) ?? ""
                let phase = (info["phase"] as? String) ?? "RUNNING"
                aliveWorkers.append(SwarmMemberSummary(
                    name: name,
                    conversationID: cid,
                    role: role,
                    phase: phase,
                    killed: killed
                ))
            }
        }
        aliveWorkers.sort { $0.name.lowercased() < $1.name.lowercased() }
        return SwarmMembersSnapshot(title: title, aliveWorkers: aliveWorkers)
    }

    public static func readSwarmPlanInfo(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String
    ) -> SwarmPlanSnapshot? {
        guard let dir = resolveSwarmDirectoryURL(
            artifactDirectoryPath: artifactDirectoryPath,
            antigravityHome: antigravityHome,
            sessionID: sessionID
        ) else { return nil }
        let planURL = dir.appendingPathComponent("plan.json")
        guard let data = try? Data(contentsOf: planURL),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        var goalTitle: String?
        var goalLine: String?
        if let goalObj = obj["goal"] as? [String: Any] {
            goalTitle = summarizeGoalText(goalObj["title"] as? String, maxLength: 36)
            goalLine = summarizeGoalText(goalObj["line"] as? String, maxLength: 56)
        }

        var threads: [SwarmThreadSummary] = []
        if let rawThreads = obj["threads"] as? [[String: Any]] {
            for th in rawThreads.prefix(6) {
                let id = (th["id"] as? String) ?? UUID().uuidString
                guard let title = summarizeGoalText(th["title"] as? String, maxLength: 34) else { continue }
                let goal = summarizeGoalText(th["goal"] as? String, maxLength: 44)
                let taskIDs = (th["tasks"] as? [String]) ?? []
                threads.append(SwarmThreadSummary(id: id, title: title, goal: goal, taskIDs: taskIDs))
            }
        }

        var tasks: [String: String] = [:]
        if let rawTasks = obj["tasks"] as? [String: Any] {
            for (k, v) in rawTasks {
                if let s = v as? String, let clean = summarizeGoalText(s, maxLength: 42) {
                    tasks[k] = clean
                } else if let dict = v as? [String: Any],
                          let s = (dict["title"] as? String) ?? (dict["goal"] as? String) ?? (dict["summary"] as? String),
                          let clean = summarizeGoalText(s, maxLength: 42) {
                    tasks[k] = clean
                }
            }
        }

        return SwarmPlanSnapshot(goalTitle: goalTitle, goalLine: goalLine, threads: threads, tasks: tasks)
    }

    nonisolated public static func classifyBoardEvent(rawText: String) -> SwarmBoardEventKind {
        func matches(_ pattern: String, in text: String) -> Bool {
            text.range(of: pattern, options: .regularExpression) != nil
        }
        // Drop explicitly negated phrases first ("0 failed", "无报错", "未通过") so they don't count as the thing they deny.
        let text = rawText.uppercased()
            .replacingOccurrences(
                of: #"(?<![A-Z0-9.])(?:0|NO|ZERO)\s+(?:TESTS?\s+)?(?:FAILED|FAILURES?|CRASH(?:ES)?|ERRORS?)(?![A-Z])"#,
                with: " ", options: .regularExpression
            )
            .replacingOccurrences(
                of: #"(?<![A-Z])NOT\s+(?:YET\s+)?(?:PASSED|VERIFIED|CERTIFIED|SUBMITTED)|(?:无|没有|(?<![0-9.])0\s*个?)\s*(?:报错|失败|崩溃|阻塞)|(?:未|不|没)(?:有)?(?:认证)?(?:通过|达标|完工|突破)"#,
                with: " ", options: .regularExpression
            )

        // ASCII markers need a word start, or "OOM" fires on "ROOM" and "WIN" on "WINDOW".
        let urgent = #"(?<![A-Z])(?:URGENT|ABORT|REVERT|CRITICAL|CRASH|FATAL|BLOCKED|REBOOT|FAILED|OOM(?![A-Z]))|ERROR:|紧急|报错|失败|阻塞|崩溃|回滚|停止"#
        if matches(urgent, in: text) {
            return .urgent
        }
        let breakthrough = #"(?<![A-Z])(?:CERTIFIED|RANK[- ]1(?![0-9])|BREAKTHROUGH|SUBMITTED|NEW BEST|PASSED|VERIFIED|WINS?(?![A-Z]))|\[DONE\]|突破|通过|完工|达标|第一(?![步个次轮版批阶])"#
        if matches(breakthrough, in: text) {
            return .breakthrough
        }
        return .handoff
    }

    nonisolated public static func cleanBoardDigest(_ rawText: String, maxLength: Int = 46) -> String {
        // Take first non-empty line, strip leading `@mentions`, markdown bold/backticks/brackets noise, then clamp cleanly.
        let firstLine = rawText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? rawText

        var tokens = firstLine.split(whereSeparator: \.isWhitespace).map(String.init)
        while let first = tokens.first, first.hasPrefix("@") {
            tokens.removeFirst()
        }
        var joined = tokens.isEmpty ? firstLine : tokens.joined(separator: " ")
        joined = joined
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "### ", with: "")
            .replacingOccurrences(of: "## ", with: "")
            .replacingOccurrences(of: "# ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if joined.count > maxLength {
            return String(joined.prefix(maxLength - 1)) + "…"
        }
        return joined
    }

    /// Reads the tail of `.system_generated/swarm/board.jsonl` in O(1) time (last 24KB) and returns up to `limit` newest entries (newest first).
    public static func readSwarmBoardEntries(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String,
        limit: Int = 6
    ) -> [SwarmBoardRawRecord] {
        guard let dir = resolveSwarmDirectoryURL(
            artifactDirectoryPath: artifactDirectoryPath,
            antigravityHome: antigravityHome,
            sessionID: sessionID
        ) else { return [] }
        let boardURL = dir.appendingPathComponent("board.jsonl")
        guard let handle = try? FileHandle(forReadingFrom: boardURL) else { return [] }
        defer { try? handle.close() }

        let fileSize = (try? handle.seekToEnd()) ?? 0
        guard fileSize > 0 else { return [] }
        let tailBytes: UInt64 = 24_576
        let startOffset = fileSize > tailBytes ? (fileSize - tailBytes) : 0
        try? handle.seek(toOffset: startOffset)
        guard let data = try? handle.readToEnd() else { return [] }

        // Split raw bytes: the tail offset can land inside a multi-byte (e.g. Chinese) character, which fails whole-buffer UTF-8 decoding
        var lines = data.split(separator: UInt8(ascii: "\n"))
        if startOffset > 0 && !lines.isEmpty {
            // Drop partial first line when seeking mid-file
            lines.removeFirst()
        }

        var records: [SwarmBoardRawRecord] = []
        for rawLine in lines.reversed() {
            guard let obj = try? JSONSerialization.jsonObject(with: Data(rawLine)) as? [String: Any],
                  let seq = obj["seq"] as? Int,
                  let agent = obj["agent"] as? String,
                  let body = obj["text"] as? String else {
                continue
            }
            let kind = classifyBoardEvent(rawText: body)
            let summary = cleanBoardDigest(body, maxLength: 46)
            let ts = (obj["time"] as? String).flatMap { parseLocalBoardTimestamp($0) }
            records.append(SwarmBoardRawRecord(
                entry: SwarmBoardEntry(
                    seq: seq,
                    agent: agent,
                    summary: summary,
                    kind: kind,
                    timestamp: ts
                ),
                rawText: body
            ))
            if records.count >= limit { break }
        }
        return records
    }

    static func matchPlanTask(forWorker workerName: String, plan: SwarmPlanSnapshot?) -> String? {
        guard let plan, !plan.tasks.isEmpty else { return nil }
        let lower = workerName.lowercased()
        if let exact = plan.tasks[workerName] { return exact }
        if let ciExact = plan.tasks.first(where: { $0.key.lowercased() == lower })?.value {
            return ciExact
        }
        // Match leading prefix token before `-` (e.g. `fft-v9-crusher` -> `fft-v6`, `kda-v13-megakda` -> `kda`, `sfa-v7` -> `sfa`)
        let prefix = lower.split(separator: "-").first.map(String.init) ?? lower
        guard prefix.count >= 2 else { return nil }
        if let match = plan.tasks.first(where: {
            let tk = $0.key.lowercased()
            return tk.hasPrefix(prefix + "-") || tk == prefix || $0.value.lowercased().contains(prefix)
        })?.value {
            return match
        }
        if let threadMatch = plan.threads.first(where: {
            $0.title.lowercased().contains(prefix) || $0.tasksMatch(prefix: prefix)
        }) {
            return threadMatch.title
        }
        return nil
    }

    static func queryActiveSummaryRows(dbURL: URL) -> [LocalSummaryRow] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let db else {
            if let db { sqlite3_close(db) }
            return []
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 40)

        let sql = """
            SELECT conversation_id, status, not_fully_idle, killed, nesting_depth,
                   parent_conversation_id, agent_name, last_modified_time, workspace_uris, title
            FROM conversation_summaries
            WHERE killed = 0 AND (status = 'CASCADE_RUN_STATUS_RUNNING' OR not_fully_idle = 1)
            ORDER BY last_modified_time DESC
            LIMIT 40
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }

        var rows: [LocalSummaryRow] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let row = decodeSummaryRow(stmt) {
                rows.append(row)
            }
        }
        return rows
    }

    static func querySummaryRows(dbURL: URL, conversationIDs: [String]) -> [LocalSummaryRow] {
        let unique = Array(Set(conversationIDs)).prefix(24)
        guard !unique.isEmpty else { return [] }
        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let db else {
            if let db { sqlite3_close(db) }
            return []
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 40)

        let placeholders = unique.enumerated().map { "?\($0.offset + 1)" }.joined(separator: ",")
        let sql = """
            SELECT conversation_id, status, not_fully_idle, killed, nesting_depth,
                   parent_conversation_id, agent_name, last_modified_time, workspace_uris, title
            FROM conversation_summaries
            WHERE conversation_id IN (\(placeholders))
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }

        for (idx, cid) in unique.enumerated() {
            sqlite3_bind_text(stmt, Int32(idx + 1), cid, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
        var rows: [LocalSummaryRow] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let row = decodeSummaryRow(stmt) {
                rows.append(row)
            }
        }
        return rows
    }

    static func querySingleSummaryRow(dbURL: URL, conversationID: String) -> LocalSummaryRow? {
        querySummaryRows(dbURL: dbURL, conversationIDs: [conversationID]).first
    }

    static func decodeSummaryRow(_ stmt: OpaquePointer) -> LocalSummaryRow? {
        func colStr(_ idx: Int32) -> String {
            guard let ptr = sqlite3_column_text(stmt, idx) else { return "" }
            return String(cString: ptr)
        }
        let cid = colStr(0)
        guard !cid.isEmpty else { return nil }
        let status = colStr(1)
        let nfi = sqlite3_column_int(stmt, 2) != 0
        let killed = sqlite3_column_int(stmt, 3) != 0
        let depth = Int(sqlite3_column_int(stmt, 4))
        let parentID = colStr(5)
        let agentName = colStr(6)
        let modStr = colStr(7)
        let wsURIsRaw = colStr(8)
        let titleRaw = colStr(9)

        let workspaceName = extractWorkspaceName(fromWorkspaceURIsJSON: wsURIsRaw)
        let lastMod = parseSQLiteTimestamp(modStr)
        return LocalSummaryRow(
            id: cid,
            status: status,
            notFullyIdle: nfi,
            killed: killed,
            nestingDepth: depth,
            parentID: parentID,
            agentName: agentName,
            lastModified: lastMod,
            workspaceName: workspaceName,
            title: titleRaw.isEmpty ? nil : titleRaw
        )
    }

    static func extractWorkspaceName(fromWorkspaceURIsJSON raw: String) -> String? {
        guard !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let uris = try? JSONDecoder().decode([String].self, from: data),
              let first = uris.first, !first.isEmpty else {
            return nil
        }
        if let url = URL(string: first), !url.lastPathComponent.isEmpty {
            return url.lastPathComponent
        }
        return URL(fileURLWithPath: first).lastPathComponent
    }

    static let sqliteSpaceFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return fmt
    }()

    static let sqliteISOFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return fmt
    }()

    static let localBoardFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = .current
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return fmt
    }()

    static func parseSQLiteTimestamp(_ raw: String) -> Date? {
        guard raw.count >= 19 else { return nil }
        let core = String(raw.prefix(19))
        return core.contains("T")
            ? sqliteISOFormatter.date(from: core)
            : sqliteSpaceFormatter.date(from: core)
    }

    static func parseLocalBoardTimestamp(_ raw: String) -> Date? {
        guard raw.count >= 19 else { return nil }
        let core = String(raw.prefix(19))
        return localBoardFormatter.date(from: core) ?? parseSQLiteTimestamp(raw)
    }
}

private extension SwarmThreadSummary {
    func tasksMatch(prefix: String) -> Bool {
        taskIDs.contains { $0.lowercased().hasPrefix(prefix) }
    }
}
