import AppKit
import Foundation

/// What happened with the agents while the user was away or in full screen.
public struct AwayRecap: Equatable {
    public enum Kind: Int { case awaiting, failed, stalled, completed, ended }

    public struct Item: Equatable, Identifiable {
        public let kind: Kind
        public let sessionID: String
        public let workspace: String?
        public let detail: String
        public var id: String { "\(kind.rawValue)|\(sessionID)|\(detail)" }
    }

    public let since: Date
    public let until: Date
    public var items: [Item]

    public func count(_ kind: Kind) -> Int { items.filter { $0.kind == kind }.count }

    public var headline: String {
        let parts: [(Kind, String)] = [
            (.awaiting, "待确认"), (.failed, "中断"), (.stalled, "疑似卡住"), (.completed, "完工"), (.ended, "已结束")
        ]
        return parts.compactMap { kind, label in count(kind) > 0 ? "\(count(kind)) \(label)" : nil }.joined(separator: " · ")
    }
}

/// Decides when a session deserves the user's attention, and how loudly:
/// face first (raised by the bridge), then a nudge, and only then a system notification.
/// Stays quiet in full screen, and hands over a recap once the user is back.
@MainActor
public final class SessionWatch {
    public struct Environment {
        public var idleSeconds: @MainActor () -> TimeInterval
        public var isFullScreen: @MainActor () -> Bool
        public var isAntigravityFrontmost: @MainActor () -> Bool

        public static let live = Environment(
            idleSeconds: {
                guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
                return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
            },
            isFullScreen: {
                // These follow whichever app is active, not just this one.
                !NSApplication.shared.currentSystemPresentationOptions.isDisjoint(with: [.fullScreen, .hideMenuBar])
            },
            isAntigravityFrontmost: {
                AttentionNotifier.isAntigravity(NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
            }
        )
    }

    static let tickInterval: TimeInterval = 5
    static let awayAfter: TimeInterval = 5 * 60
    static let backWithin: TimeInterval = 10
    static let nudgeAfter: TimeInterval = 20
    static let notifyAfter: TimeInterval = 60
    static let stallAfter: TimeInterval = 10 * 60
    static let stallNotifyAfter: TimeInterval = 15 * 60
    static let repeatedFailureNudge = 3
    static let repeatedFailureNotify = 5
    static let recapLifetime: TimeInterval = 90

    private enum Stage: Int { case none, nudged, notified }

    private let state: GameState
    private let environment: Environment
    private var timer: Timer?

    private var lastTick: (at: Date, idle: TimeInterval)?
    private var awaySince: Date?
    private var quietSince: Date?
    private var recapSince: Date?
    private var recapExpiresAt: Date?
    private var waiting: [String: (since: Date, stage: Stage)] = [:]
    private var trouble: [String: Stage] = [:]

    public var onNotify: ((_ event: AttentionEvent, _ sessionID: String, _ workspace: String?) -> Void)?
    /// A session that was reported as stuck is moving again (or finished).
    public var onRecovered: ((_ sessionID: String) -> Void)?

    public init(state: GameState, environment: Environment = .live) {
        self.state = state
        self.environment = environment
    }

    public func start() {
        stop()
        let timer = Timer(timeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        lastTick = nil
        awaySince = nil
        quietSince = nil
        recapSince = nil
        waiting.removeAll()
        trouble.removeAll()
        state.isQuiet = false
        state.awayRecap = nil
        if !state.sessionConcerns.isEmpty { state.sessionConcerns = [:] }
    }

    public func sessionFailed(sessionID: String, workspace: String?) {
        guard !state.isQuiet else { return }
        onNotify?(.failed, sessionID, workspace)
    }

    public func tick(now: Date = Date()) {
        let userIsBack = trackAbsence(now: now)
        trackFullScreen(now: now)
        // The recap goes first: whatever it shows must not be raised a second time below.
        updateRecap(userIsBack: userIsBack, now: now)
        escalateWaiting(now: now)
        checkForTrouble(now: now)
    }

    // MARK: - Presence

    private func trackAbsence(now: Date) -> Bool {
        let idle = environment.idleSeconds()
        if awaySince == nil {
            if let last = lastTick, now.timeIntervalSince(last.at) >= Self.awayAfter {
                // The Mac slept: no ticks at all, so the gap itself is the absence.
                awaySince = last.at.addingTimeInterval(-last.idle)
            } else if idle >= Self.awayAfter {
                awaySince = now.addingTimeInterval(-idle)
            }
        }
        lastTick = (now, idle)
        let isBack = idle < Self.backWithin
        if isBack, let since = awaySince {
            awaySince = nil
            recapSince = min(recapSince ?? since, since)
        }
        return isBack
    }

    private func trackFullScreen(now: Date) {
        let quiet = state.save.quietInFullScreen && environment.isFullScreen() && !environment.isAntigravityFrontmost()
        if quiet {
            quietSince = quietSince ?? now
        } else if let since = quietSince {
            quietSince = nil
            recapSince = min(recapSince ?? since, since)
        }
        state.isQuiet = quiet
    }

    // MARK: - Escalation

    private func escalateWaiting(now: Date) {
        let runs = state.journal.openRuns
        waiting = waiting.filter { runs[$0.key]?.awaitingSince == $0.value.since }
        for (id, run) in runs {
            guard let since = run.awaitingSince else { continue }
            var entry = waiting[id] ?? (since, .none)
            defer { waiting[id] = entry }
            guard !state.isQuiet, !environment.isAntigravityFrontmost() else { continue }
            let waited = now.timeIntervalSince(since)
            if waited >= Self.notifyAfter, entry.stage != .notified {
                entry.stage = .notified
                onNotify?(.awaitingUser(prompt: state.activeSessions[id]?.focusDetail), id, run.workspace)
            } else if waited >= Self.nudgeAfter, entry.stage == .none {
                entry.stage = .nudged
                nudge("\(tag(run.workspace))还在等你拍板喵，方便时看一眼~", expression: .curiousPonder)
            }
        }
    }

    private func checkForTrouble(now: Date) {
        var concerns: [String: String] = [:]
        for (id, run) in state.journal.openRuns where run.awaitingSince == nil {
            let failures = run.commandFailures.values.max() ?? 0
            let silent = now.timeIntervalSince(run.lastProgressAt)
            let severity: Stage
            let event: AttentionEvent
            if failures >= Self.repeatedFailureNudge {
                concerns[id] = "同一命令已失败 \(failures) 次"
                event = .repeatedFailure(count: failures)
                severity = failures >= Self.repeatedFailureNotify ? .notified : .nudged
            } else if silent >= Self.stallAfter, isExpectedToMove(state.activeSessions[id]) {
                let minutes = Int(silent / 60)
                concerns[id] = "\(minutes) 分钟没有新进展"
                event = .stalled(minutes: minutes)
                severity = silent >= Self.stallNotifyAfter ? .notified : .nudged
            } else {
                continue
            }
            let reached = trouble[id] ?? .none
            guard severity.rawValue > reached.rawValue, !state.isQuiet, !environment.isAntigravityFrontmost() else { continue }
            trouble[id] = severity
            if severity == .notified {
                onNotify?(event, id, run.workspace)
            } else {
                nudge("\(tag(run.workspace))\(concerns[id] ?? "")，可能卡住了喵？", expression: .curiousPonder)
            }
        }
        for (id, stage) in trouble where concerns[id] == nil {
            trouble.removeValue(forKey: id)
            // A failure or a new question reuses the session's notification slot; leave those alone.
            let run = state.journal.openRuns[id]
            let failed = run == nil && state.journal.records.last { $0.sessionID == id }?.outcome == .failed
            if stage == .notified, !failed, run?.awaitingSince == nil { onRecovered?(id) }
        }
        if state.sessionConcerns != concerns { state.sessionConcerns = concerns }
    }

    /// Background jobs are meant to sit there quietly; only foreground work should keep producing events.
    private func isExpectedToMove(_ session: AntigravitySessionSnapshot?) -> Bool {
        switch session?.phase {
        case .thinking, .editingCode, .runningCommand, .researching: return true
        case .idle, .backgroundTask, .awaitingUser, nil: return false
        }
    }

    private func nudge(_ text: String, expression: FacialExpression) {
        state.live2dBridge.playSignatureMotion(.backgroundTaskLaunch)
        state.live2dBridge.triggerEarFlutter(.both)
        state.announce(text, mood: .happy, expression: expression, duration: 4.5)
    }

    private func tag(_ workspace: String?) -> String { workspace.map { "[\($0)] " } ?? "" }

    // MARK: - Recap

    private func updateRecap(userIsBack: Bool, now: Date) {
        if let since = recapSince, userIsBack, !state.isQuiet {
            recapSince = nil
            present(makeRecap(since: since, now: now), now: now)
        } else if var recap = state.awayRecap {
            // Answered in the meantime: stop asking.
            recap.items.removeAll { $0.kind == .awaiting && isAnswered($0.sessionID) }
            let expired = (recapExpiresAt.map { now >= $0 } ?? true) && !state.isCarouselHoverPaused
            if expired || recap.items.isEmpty {
                state.awayRecap = nil
            } else if recap != state.awayRecap {
                state.awayRecap = recap
            }
        }
    }

    private func isAnswered(_ sessionID: String) -> Bool {
        if let run = state.journal.openRuns[sessionID] { return run.awaitingSince == nil }
        return state.journal.records.last { $0.sessionID == sessionID }?.outcome != .unanswered
    }

    func makeRecap(since: Date, now: Date) -> AwayRecap {
        var items: [AwayRecap.Item] = []
        for run in state.journal.openRuns.values {
            if run.awaitingSince != nil {
                let prompt = state.activeSessions[run.sessionID]?.focusDetail ?? "等你确认"
                items.append(.init(kind: .awaiting, sessionID: run.sessionID, workspace: run.workspace, detail: prompt))
            } else if let concern = state.sessionConcerns[run.sessionID] {
                items.append(.init(kind: .stalled, sessionID: run.sessionID, workspace: run.workspace, detail: concern))
            }
        }
        for record in state.journal.records.reversed() where record.endedAt >= since {
            let kind: AwayRecap.Kind
            switch record.outcome {
            case .completed: kind = .completed
            case .failed: kind = .failed
            case .ended: kind = .ended
            case .unanswered:
                guard state.journal.openRuns[record.sessionID] == nil else { continue }
                kind = .awaiting
            case .canceled: continue
            }
            let took = ActivityJournal.durationLabel(record.duration)
            let detail = kind == .awaiting ? "等你确认" : (record.goal ?? "用时 \(took)")
            items.append(.init(kind: kind, sessionID: record.sessionID, workspace: record.workspace, detail: detail))
        }
        // One line per identical outcome keeps `ForEach` ids unique.
        var seen = Set<String>()
        items = items.filter { seen.insert($0.id).inserted }
        items.sort { ($0.kind.rawValue, $0.workspace ?? "", $0.id) < ($1.kind.rawValue, $1.workspace ?? "", $1.id) }
        return AwayRecap(since: since, until: now, items: items)
    }

    private func present(_ recap: AwayRecap, now: Date) {
        guard !recap.items.isEmpty else { return }
        state.awayRecap = recap
        recapExpiresAt = now.addingTimeInterval(Self.recapLifetime)
        // The card already says it; no need to nudge about the same sessions again.
        for (id, run) in state.journal.openRuns {
            if let since = run.awaitingSince { waiting[id] = (since, .notified) }
        }
        for item in recap.items where item.kind == .stalled { trouble[item.sessionID] = .notified }
        let needsUser = recap.items.contains { $0.kind.rawValue <= AwayRecap.Kind.stalled.rawValue }
        state.live2dBridge.flashEarPosture(.listeningForward, duration: 3.0)
        state.live2dBridge.flashExpression(needsUser ? .gentleSmile : .happySmile, duration: 2.6)
    }
}
