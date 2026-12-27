import Foundation

public enum HakimiMood: String, Codable, CaseIterable {
    case idle
    case happy
    case proud
    case blush
    case cpuOverheat
    case hiss
    case typing
    case sleeping
}

/// High-level Antigravity orchestration mode detected from slash commands (`/swarm`, `/boost`, `/plan`, `/goal`, `/browser`) or tool telemetry.
public enum AntigravityWorkMode: String, Codable, CaseIterable, Equatable {
    case normal
    case swarm     // /swarm · /teamwork · swarm tool multi-agent hive coordination
    case boost     // /boost · deep overdrive synthesis & high-velocity execution
    case plan      // /plan · /grill-me · architectural blueprint & step planning
    case goal      // /goal · long-horizon autonomous sentinel & scheduled patrol
    case browser   // /browser · live webview visual browsing & interactive navigation

    /// Short Chinese mode tag displayed on cards & status bar (`nil` in default `.normal` mode to stay minimal).
    public var shortBadge: String? {
        switch self {
        case .normal: return nil
        case .swarm: return "蜂群"
        case .boost: return "极速"
        case .plan: return "规划"
        case .goal: return "守望"
        case .browser: return "浏览"
        }
    }

    public var symbolName: String {
        switch self {
        case .normal: return "sparkles"
        case .swarm: return "hexagon.fill"
        case .boost: return "bolt.fill"
        case .plan: return "map.fill"
        case .goal: return "moon.stars.fill"
        case .browser: return "globe"
        }
    }

    /// Priority weight used when resolving concurrent multi-session focus (high-intensity modes stand out cleanly).
    public var priorityBoost: Int {
        switch self {
        case .swarm, .boost: return 1
        case .normal, .plan, .goal, .browser: return 0
        }
    }
}

public struct AntigravityStepProgress: Equatable {
    public var completed: Int
    public var total: Int
    public var currentTitle: String?

    public init(completed: Int, total: Int, currentTitle: String? = nil) {
        self.completed = max(0, completed)
        self.total = max(0, total)
        self.currentTitle = currentTitle
    }

    public var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completed) / Double(total)))
    }

    public var badgeText: String {
        "\(completed)/\(total)"
    }
}

public struct DailyPulseStats: Codable, Equatable {
    public var dateKey: String
    public var keystrokes: Int
    public var aiTasksCompleted: Int

    public init(
        dateKey: String = Self.todayKey(),
        keystrokes: Int = 0,
        aiTasksCompleted: Int = 0
    ) {
        self.dateKey = dateKey
        self.keystrokes = keystrokes
        self.aiTasksCompleted = aiTasksCompleted
    }

    enum CodingKeys: String, CodingKey {
        case dateKey, keystrokes, aiTasksCompleted
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.dateKey = try c.decodeIfPresent(String.self, forKey: .dateKey) ?? Self.todayKey()
        self.keystrokes = try c.decodeIfPresent(Int.self, forKey: .keystrokes) ?? 0
        self.aiTasksCompleted = try c.decodeIfPresent(Int.self, forKey: .aiTasksCompleted) ?? 0
    }

    public static func todayKey(for date: Date = Date(), calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }
}

public enum SwarmWorkerStatus: String, Codable, Equatable, CaseIterable {
    case working     // Actively running a turn (`CASCADE_RUN_STATUS_RUNNING`)
    case background  // Waiting on a background command / child task (`not_fully_idle = 1`)
    case waiting     // Alive in swarm, parked cleanly waiting on board
    case stalled     // Marked running/background yet silent for an extended window
    case alert       // Flagged by urgent/abort/error board event

    public var shortLabel: String {
        switch self {
        case .working: return "运行中"
        case .background: return "后台"
        case .waiting: return "待命"
        case .stalled: return "停滞"
        case .alert: return "告警"
        }
    }

    public var sortPriority: Int {
        switch self {
        case .alert: return 4
        case .stalled: return 3
        case .working: return 2
        case .background: return 1
        case .waiting: return 0
        }
    }
}

public enum SwarmBoardEventKind: String, Codable, Equatable {
    case urgent        // URGENT STOP, ABORT, REVERT, CRASH, BLOCKED, FAIL, ERROR
    case breakthrough  // CERTIFIED, WIN, RANK-1, PASSED, [done], SUBMITTED
    case handoff       // Normal checkpoint / coordination / board message

    public var shortTag: String {
        switch self {
        case .urgent: return "告警"
        case .breakthrough: return "突破"
        case .handoff: return "动态"
        }
    }
}

public struct SwarmBoardEntry: Equatable, Identifiable {
    public var id: String { "\(seq)" }
    public var seq: Int
    public var agent: String
    public var summary: String
    public var kind: SwarmBoardEventKind
    public var timestamp: Date?

    public init(
        seq: Int,
        agent: String,
        summary: String,
        kind: SwarmBoardEventKind,
        timestamp: Date? = nil
    ) {
        self.seq = seq
        self.agent = agent
        self.summary = summary
        self.kind = kind
        self.timestamp = timestamp
    }

    public func relativeTimeLabel(now: Date = Date()) -> String {
        guard let ts = timestamp else { return "" }
        let sec = max(0, Int(now.timeIntervalSince(ts)))
        if sec < 45 { return "刚刚" }
        if sec < 3600 { return "\(sec / 60)m前" }
        if sec < 86400 { return "\(sec / 3600)h前" }
        return "\(sec / 86400)d前"
    }
}

public struct SwarmThreadSummary: Equatable, Identifiable {
    public var id: String
    public var title: String
    public var goal: String?
    public var taskIDs: [String]

    public init(id: String, title: String, goal: String? = nil, taskIDs: [String] = []) {
        self.id = id
        self.title = title
        self.goal = goal
        self.taskIDs = taskIDs
    }
}

public struct SubagentActivityDetail: Equatable, Identifiable {
    public var id: String
    public var role: String
    public var goal: String?
    public var kind: SubagentWispKind
    public var status: SwarmWorkerStatus
    public var lastActiveAt: Date?
    public var justSpokeUntil: Date?
    public var updatedAt: Date
    public var expiresAt: Date

    public init(
        id: String,
        role: String,
        goal: String?,
        kind: SubagentWispKind,
        status: SwarmWorkerStatus = .working,
        lastActiveAt: Date? = nil,
        justSpokeUntil: Date? = nil,
        updatedAt: Date = Date(),
        expiresAt: Date
    ) {
        self.id = id
        self.role = role
        self.goal = goal
        self.kind = kind
        self.status = status
        self.lastActiveAt = lastActiveAt
        self.justSpokeUntil = justSpokeUntil
        self.updatedAt = updatedAt
        self.expiresAt = expiresAt
    }

    public func isJustSpoke(at now: Date = Date()) -> Bool {
        if let until = justSpokeUntil, now < until {
            return true
        }
        return false
    }
}

public struct AntigravitySessionSnapshot: Equatable, Identifiable {
    public var id: String // conversationId
    public var workspace: String?
    public var phase: AntigravityActivityPhase
    public var workMode: AntigravityWorkMode
    public var workGoal: String?
    public var focusDetail: String?
    public var swarmTitle: String?
    public var swarmGoalLine: String?
    public var swarmThreads: [SwarmThreadSummary]
    public var swarmBoardRecent: [SwarmBoardEntry]
    public var swarmTotalAliveCount: Int
    public var stepProgress: AntigravityStepProgress?
    public var subagents: [SubagentActivityDetail]
    public var isAwaitingUser: Bool
    public var lastErrorSummary: String?
    public var errorAlertUntil: Date?
    public var updatedAt: Date
    public var expiresAt: Date

    public init(
        id: String,
        workspace: String?,
        phase: AntigravityActivityPhase,
        workMode: AntigravityWorkMode = .normal,
        workGoal: String? = nil,
        focusDetail: String? = nil,
        swarmTitle: String? = nil,
        swarmGoalLine: String? = nil,
        swarmThreads: [SwarmThreadSummary] = [],
        swarmBoardRecent: [SwarmBoardEntry] = [],
        swarmTotalAliveCount: Int = 0,
        stepProgress: AntigravityStepProgress? = nil,
        subagents: [SubagentActivityDetail] = [],
        isAwaitingUser: Bool = false,
        lastErrorSummary: String? = nil,
        errorAlertUntil: Date? = nil,
        updatedAt: Date = Date(),
        expiresAt: Date
    ) {
        self.id = id
        self.workspace = workspace
        self.phase = phase
        self.workMode = workMode
        self.workGoal = workGoal
        self.focusDetail = focusDetail
        self.swarmTitle = swarmTitle
        self.swarmGoalLine = swarmGoalLine
        self.swarmThreads = swarmThreads
        self.swarmBoardRecent = swarmBoardRecent
        self.swarmTotalAliveCount = max(swarmTotalAliveCount, subagents.count)
        self.stepProgress = stepProgress
        self.subagents = subagents
        self.isAwaitingUser = isAwaitingUser
        self.lastErrorSummary = lastErrorSummary
        self.errorAlertUntil = errorAlertUntil
        self.updatedAt = updatedAt
        self.expiresAt = expiresAt
    }

    public var swarmWorkingCount: Int {
        subagents.filter { $0.status == .working || $0.status == .background }.count
    }

    public var swarmAlertCount: Int {
        subagents.filter { $0.status == .alert || $0.status == .stalled }.count
    }

    public func hasActiveError(at now: Date = Date()) -> Bool {
        if let until = errorAlertUntil, now < until {
            return true
        }
        return false
    }

    public func hasUrgentSwarmBoard(at now: Date = Date()) -> Bool {
        guard workMode == .swarm, let latest = swarmBoardRecent.first, latest.kind == .urgent else {
            return false
        }
        if let ts = latest.timestamp {
            return now.timeIntervalSince(ts) < 600
        }
        return true
    }

    /// Multi-session concurrency attention tier (4 = urgent error/approval, 3 = active edit/cmd/swarm/boost, 2 = active thought/research, 1 = calm background cruise).
    public func attentionTier(at now: Date = Date()) -> Int {
        if hasActiveError(at: now) || isAwaitingUser || hasUrgentSwarmBoard(at: now) {
            return 4
        }
        switch phase {
        case .awaitingUser:
            return 4
        case .editingCode, .runningCommand:
            return 3
        case .thinking, .researching:
            return (workMode == .swarm || workMode == .boost) ? 3 : 2
        case .backgroundTask:
            return (workMode == .swarm) ? 3 : 1
        case .idle:
            return 0
        }
    }

    /// Best concise goal text to display: prioritizes live `focusDetail` (`update_focus`) over `swarmGoalLine` / `swarmTitle` / `stepProgress` / user prompt `workGoal`.
    public var primaryGoalText: String? {
        if let focus = focusDetail, !focus.isEmpty {
            return focus
        }
        if let line = swarmGoalLine, !line.isEmpty {
            return line
        }
        if let swarmTitle, !swarmTitle.isEmpty {
            return swarmTitle
        }
        if let goal = workGoal, !goal.isEmpty {
            return goal
        }
        if let stepTitle = stepProgress?.currentTitle, !stepTitle.isEmpty {
            return stepTitle
        }
        return nil
    }
}
