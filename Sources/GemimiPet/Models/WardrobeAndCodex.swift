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

    public init(
        dateKey: String = Self.todayKey(),
        keystrokes: Int = 0,
        activeFlowSeconds: Double = 0,
        aiTasksCompleted: Int = 0,
        focusSessionsCompleted: Int = 0
    ) {
        self.dateKey = dateKey
        self.keystrokes = keystrokes
        self.activeFlowSeconds = activeFlowSeconds
        self.aiTasksCompleted = aiTasksCompleted
        self.focusSessionsCompleted = focusSessionsCompleted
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

public struct AntigravitySessionSnapshot: Equatable, Identifiable {
    public var id: String // conversationId
    public var workspace: String?
    public var phase: AntigravityActivityPhase
    public var updatedAt: Date
    public var expiresAt: Date

    public init(
        id: String,
        workspace: String?,
        phase: AntigravityActivityPhase,
        updatedAt: Date = Date(),
        expiresAt: Date
    ) {
        self.id = id
        self.workspace = workspace
        self.phase = phase
        self.updatedAt = updatedAt
        self.expiresAt = expiresAt
    }
}
