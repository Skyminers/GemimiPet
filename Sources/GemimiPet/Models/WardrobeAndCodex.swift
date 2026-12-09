import Foundation

public enum HakimiMood: String, Codable, CaseIterable {
    case idle
    case happy
    case proud
    case blush
    case hungry
    case cpuOverheat
    case hiss
    case typing
    case gardening
    case sleeping
    case eating
    case dragged
    case squished
}

public enum TypingSoundTheme: String, Codable, CaseIterable, Identifiable {
    case off
    case creamyThock
    case starlightMusicBox

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .off: return "关闭"
        case .creamyThock: return "麻将音"
        case .starlightMusicBox: return "八音盒"
        }
    }
}

public enum FocusDurationOption: Int, Codable, CaseIterable, Identifiable {
    case fifteen = 15
    case twentyFive = 25
    case thirtyFive = 35
    case fortyFive = 45
    case sixty = 60

    public var id: Int { rawValue }

    public var label: String {
        "\(rawValue)分"
    }

    public var durationSeconds: TimeInterval {
        TimeInterval(rawValue * 60)
    }
}

public enum RestIntervalOption: Int, Codable, CaseIterable, Identifiable {
    case thirty = 30
    case fortyFive = 45
    case sixty = 60

    public var id: Int { rawValue }

    public var label: String {
        "\(rawValue)分"
    }

    public func next() -> RestIntervalOption {
        switch self {
        case .thirty: return .fortyFive
        case .fortyFive: return .sixty
        case .sixty: return .thirty
        }
    }
}

public struct DailyPulseStats: Codable, Equatable {
    public var dateKey: String
    public var keystrokes: Int
    public var activeFlowSeconds: Double
    public var aiTasksCompleted: Int
    public var focusSessionsCompleted: Int
    public var gitCommitsToday: Int

    public init(
        dateKey: String = Self.todayKey(),
        keystrokes: Int = 0,
        activeFlowSeconds: Double = 0,
        aiTasksCompleted: Int = 0,
        focusSessionsCompleted: Int = 0,
        gitCommitsToday: Int = 0
    ) {
        self.dateKey = dateKey
        self.keystrokes = keystrokes
        self.activeFlowSeconds = activeFlowSeconds
        self.aiTasksCompleted = aiTasksCompleted
        self.focusSessionsCompleted = focusSessionsCompleted
        self.gitCommitsToday = gitCommitsToday
    }

    enum CodingKeys: String, CodingKey {
        case dateKey, keystrokes, activeFlowSeconds, aiTasksCompleted, focusSessionsCompleted, gitCommitsToday
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.dateKey = try c.decodeIfPresent(String.self, forKey: .dateKey) ?? Self.todayKey()
        self.keystrokes = try c.decodeIfPresent(Int.self, forKey: .keystrokes) ?? 0
        self.activeFlowSeconds = try c.decodeIfPresent(Double.self, forKey: .activeFlowSeconds) ?? 0
        self.aiTasksCompleted = try c.decodeIfPresent(Int.self, forKey: .aiTasksCompleted) ?? 0
        self.focusSessionsCompleted = try c.decodeIfPresent(Int.self, forKey: .focusSessionsCompleted) ?? 0
        self.gitCommitsToday = try c.decodeIfPresent(Int.self, forKey: .gitCommitsToday) ?? 0
    }

    public var flowMinutes: Int {
        Int((activeFlowSeconds / 60.0).rounded(.down))
    }

    public var formattedFlowDuration: String {
        let mins = flowMinutes
        if mins >= 60 {
            return "\(mins / 60)h \(mins % 60)m"
        }
        return "\(mins)m"
    }

    public static func todayKey(for date: Date = Date(), calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }
}

public struct SubagentActivityDetail: Equatable, Identifiable {
    public var id: String
    public var role: String
    public var goal: String?
    public var kind: SubagentWispKind
    public var updatedAt: Date
    public var expiresAt: Date

    public init(
        id: String,
        role: String,
        goal: String?,
        kind: SubagentWispKind,
        updatedAt: Date = Date(),
        expiresAt: Date
    ) {
        self.id = id
        self.role = role
        self.goal = goal
        self.kind = kind
        self.updatedAt = updatedAt
        self.expiresAt = expiresAt
    }
}

public struct AntigravitySessionSnapshot: Equatable, Identifiable {
    public var id: String // conversationId
    public var workspace: String?
    public var phase: AntigravityActivityPhase
    public var workGoal: String?
    public var focusDetail: String?
    public var subagents: [SubagentActivityDetail]
    public var updatedAt: Date
    public var expiresAt: Date

    public init(
        id: String,
        workspace: String?,
        phase: AntigravityActivityPhase,
        workGoal: String? = nil,
        focusDetail: String? = nil,
        subagents: [SubagentActivityDetail] = [],
        updatedAt: Date = Date(),
        expiresAt: Date
    ) {
        self.id = id
        self.workspace = workspace
        self.phase = phase
        self.workGoal = workGoal
        self.focusDetail = focusDetail
        self.subagents = subagents
        self.updatedAt = updatedAt
        self.expiresAt = expiresAt
    }

    /// Best concise goal text to display: prioritizes live `focusDetail` (`update_focus`) over user prompt `workGoal`.
    public var primaryGoalText: String? {
        if let focus = focusDetail, !focus.isEmpty {
            return focus
        }
        if let goal = workGoal, !goal.isEmpty {
            return goal
        }
        return nil
    }
}
