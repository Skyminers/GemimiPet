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
