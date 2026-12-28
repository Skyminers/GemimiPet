import Foundation

/// One finished stretch of agent work.
public struct ActivityRecord: Codable, Equatable, Identifiable {
    public enum Outcome: String, Codable {
        case completed, failed, canceled
        /// The session went away without telling us how it ended.
        case ended
        /// It was waiting on the user and the wait ran out.
        case unanswered
    }

    public var id = UUID()
    public var sessionID: String
    public var workspace: String?
    /// A digest of the user's prompt: kept in memory only, never written to disk.
    public var goal: String?
    public var startedAt: Date
    public var endedAt: Date
    public var waitingSeconds: TimeInterval
    public var outcome: Outcome

    public var duration: TimeInterval { max(0, endedAt.timeIntervalSince(startedAt)) }

    enum CodingKeys: String, CodingKey {
        case id, sessionID, workspace, startedAt, endedAt, waitingSeconds, outcome
    }
}

/// Remembers what each Antigravity session did today: when it ran, how long it waited for the user, how it ended.
@MainActor
public final class ActivityJournal {
    public struct OpenRun: Equatable {
        public let sessionID: String
        public var workspace: String?
        public var goal: String?
        public var startedAt: Date
        public var waitedSeconds: TimeInterval = 0
        public var awaitingSince: Date?
        public var lastProgressAt: Date
        /// Consecutive failures per terminal command since its last success or the user's last message.
        public var commandFailures: [String: Int] = [:]

        public func waitingSeconds(at now: Date) -> TimeInterval {
            waitedSeconds + (awaitingSince.map { max(0, now.timeIntervalSince($0)) } ?? 0)
        }
    }

    /// Long enough for a recap to span a night away; the timeline itself only shows today.
    static let retention: TimeInterval = 48 * 3600
    static let resumeWindow: TimeInterval = 15 * 60
    static let shortestUnexplainedRun: TimeInterval = 60

    public private(set) var records: [ActivityRecord] = []
    public private(set) var openRuns: [String: OpenRun] = [:]
    private let fileURL: URL?

    public init(fileURL: URL?, loadExisting: Bool = true, now: Date = Date()) {
        self.fileURL = fileURL
        if loadExisting, let fileURL, let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([ActivityRecord].self, from: data) {
            records = decoded.filter { now.timeIntervalSince($0.endedAt) < Self.retention }
        }
    }

    // MARK: - Recording

    /// Follows a session's current state, opening a run the first time it is seen.
    public func observe(_ session: AntigravitySessionSnapshot, now: Date = Date()) {
        var run = openRuns[session.id] ?? makeRun(for: session, now: now)
        run.workspace = session.workspace ?? run.workspace
        run.goal = session.workGoal ?? run.goal
        if session.isAwaitingUser {
            run.awaitingSince = run.awaitingSince ?? now
        } else if run.awaitingSince != nil {
            run.waitedSeconds = run.waitingSeconds(at: now)
            run.awaitingSince = nil
            run.lastProgressAt = now
        }
        openRuns[session.id] = run
    }

    private func makeRun(for session: AntigravitySessionSnapshot, now: Date) -> OpenRun {
        var run = OpenRun(sessionID: session.id, startedAt: now, lastProgressAt: now)
        // A session that merely dropped off the radar for a while is still the same piece of work.
        if let index = records.lastIndex(where: { $0.sessionID == session.id }),
           records[index].outcome == .ended,
           now.timeIntervalSince(records[index].endedAt) < Self.resumeWindow {
            let previous = records.remove(at: index)
            run.startedAt = previous.startedAt
            run.waitedSeconds = previous.waitingSeconds
        }
        return run
    }

    public func noteProgress(sessionID: String, at date: Date = Date()) {
        guard let run = openRuns[sessionID], date > run.lastProgressAt else { return }
        openRuns[sessionID]?.lastProgressAt = date
    }

    public func noteCommandResult(sessionID: String, command: String, failed: Bool) {
        if failed {
            openRuns[sessionID]?.commandFailures[command, default: 0] += 1
        } else {
            openRuns[sessionID]?.commandFailures.removeValue(forKey: command)
        }
    }

    public func noteUserTurn(sessionID: String) {
        openRuns[sessionID]?.commandFailures.removeAll()
    }

    public func close(sessionID: String, workspace: String? = nil, outcome: ActivityRecord.Outcome, now: Date = Date()) {
        if let run = openRuns.removeValue(forKey: sessionID) {
            let resolved: ActivityRecord.Outcome = (outcome == .ended && run.awaitingSince != nil) ? .unanswered : outcome
            if resolved == .ended, now.timeIntervalSince(run.startedAt) < Self.shortestUnexplainedRun { return }
            append(ActivityRecord(
                sessionID: sessionID, workspace: run.workspace ?? workspace, goal: run.goal,
                startedAt: run.startedAt, endedAt: now, waitingSeconds: run.waitingSeconds(at: now), outcome: resolved
            ), now: now)
        } else if outcome != .ended {
            // The verdict arrived after the session had already expired from view.
            if let index = records.lastIndex(where: { $0.sessionID == sessionID }), records[index].outcome == .ended {
                var record = records.remove(at: index)
                record.outcome = outcome
                record.endedAt = now
                append(record, now: now)
            } else {
                append(ActivityRecord(
                    sessionID: sessionID, workspace: workspace, startedAt: now, endedAt: now, waitingSeconds: 0, outcome: outcome
                ), now: now)
            }
        }
    }

    public func closeAll(now: Date = Date()) {
        for id in openRuns.keys.sorted() { close(sessionID: id, outcome: .ended, now: now) }
    }

    private func append(_ record: ActivityRecord, now: Date) {
        records.append(record)
        records.removeAll { now.timeIntervalSince($0.endedAt) >= Self.retention }
        guard let fileURL, let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    // MARK: - Reading

    public struct TodaySummary: Equatable {
        public var completed = 0
        public var workedSeconds: TimeInterval = 0
        public var waitingSeconds: TimeInterval = 0
    }

    /// Today's finished work, newest first.
    public func todayRecords(now: Date = Date(), calendar: Calendar = .current) -> [ActivityRecord] {
        records.filter { calendar.isDate($0.endedAt, inSameDayAs: now) }.sorted { $0.endedAt > $1.endedAt }
    }

    /// Work and waiting are kept apart, and only the part that falls after midnight counts.
    public func todaySummary(now: Date = Date(), calendar: Calendar = .current) -> TodaySummary {
        let midnight = calendar.startOfDay(for: now)
        var summary = TodaySummary()
        func add(start: Date, end: Date, waiting: TimeInterval) {
            let inToday = max(0, end.timeIntervalSince(max(start, midnight)))
            let waited = min(waiting, inToday)
            summary.waitingSeconds += waited
            summary.workedSeconds += inToday - waited
        }
        for record in todayRecords(now: now, calendar: calendar) {
            if record.outcome == .completed { summary.completed += 1 }
            add(start: record.startedAt, end: record.endedAt, waiting: record.waitingSeconds)
        }
        for run in openRuns.values {
            add(start: run.startedAt, end: now, waiting: run.waitingSeconds(at: now))
        }
        return summary
    }

    public nonisolated static func durationLabel(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 1 { return "<1分" }
        if minutes < 60 { return "\(minutes)分" }
        return minutes % 60 == 0 ? "\(minutes / 60)时" : "\(minutes / 60)时\(minutes % 60)分"
    }
}
