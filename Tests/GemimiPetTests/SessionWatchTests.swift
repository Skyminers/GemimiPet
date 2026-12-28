import SwiftUI
import XCTest
@testable import GemimiPet

@MainActor
final class SessionWatchTests: XCTestCase {
    private var tempDir: URL!
    private var state: GameState!
    private var brain: GardenerBrain!
    private var bridge: AntigravityBridgeService!
    private var watch: SessionWatch!
    private var idle: TimeInterval = 0
    private var fullScreen = false
    private var antigravityInFront = false
    private var notified: [(event: AttentionEvent, session: String)] = []
    private var recovered: [String] = []
    private var start = Date()

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("gemimi_watch_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        state = GameState(saveFileURL: tempDir.appendingPathComponent("save.json"), loadExisting: false)
        brain = GardenerBrain(state: state)
        bridge = AntigravityBridgeService(state: state, brain: brain, baseDirectoryURL: tempDir)
        watch = SessionWatch(state: state, environment: .init(
            idleSeconds: { [unowned self] in idle },
            isFullScreen: { [unowned self] in fullScreen },
            isAntigravityFrontmost: { [unowned self] in antigravityInFront }
        ))
        watch.onNotify = { [unowned self] event, id, _ in notified.append((event, id)) }
        watch.onRecovered = { [unowned self] id in recovered.append(id) }
        start = Date()
    }

    override func tearDown() async throws {
        watch.stop(); bridge.stop(); brain.stop()
        try? FileManager.default.removeItem(at: tempDir)
    }

    private func send(_ event: String, id: String = "s1", _ extra: String = "") throws {
        let json = "{\"hookEventName\":\"\(event)\",\"conversationId\":\"\(id)\",\"cwd\":\"/tmp/Demo\"\(extra)}"
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(json.utf8)))
    }

    private func ask(id: String = "s1") throws {
        try send("PreToolUse", id: id, #","toolCall":{"name":"ask_question","args":{}}"#)
    }

    private func command(_ line: String, failed: Bool) throws {
        try send("PostToolUse", "\(failed ? #","error":"exit 1""# : ""),\"toolCall\":{\"name\":\"run_command\",\"args\":{\"CommandLine\":\"\(line)\"}}")
    }

    private func tick(after seconds: TimeInterval) { watch.tick(now: start.addingTimeInterval(seconds)) }

    // MARK: Escalation

    func testWaitingEscalatesFromFaceToNudgeToOneNotification() throws {
        try ask()
        state.speechBubble = nil
        tick(after: 5)
        XCTAssertNil(state.speechBubble)
        tick(after: 25)
        XCTAssertEqual(state.speechBubble?.contains("还在等你"), true)
        XCTAssertTrue(notified.isEmpty)
        tick(after: 65); tick(after: 70); tick(after: 200)
        XCTAssertEqual(notified.count, 1)
        XCTAssertEqual(notified.first?.session, "s1")
    }

    func testQuickAnswerNeverNotifiesAndNextQuestionStartsOver() throws {
        try ask()
        tick(after: 25)
        try send("PostToolUse", #","toolCall":{"name":"ask_question"}"#)
        tick(after: 100)
        XCTAssertTrue(notified.isEmpty)
        try ask()
        tick(after: 30)
        XCTAssertTrue(notified.isEmpty)
        tick(after: 70)
        XCTAssertEqual(notified.count, 1)
    }

    func testLookingAtAntigravityHoldsTheNotificationUntilTheUserLeaves() throws {
        antigravityInFront = true
        try ask()
        tick(after: 90)
        XCTAssertTrue(notified.isEmpty)
        antigravityInFront = false
        tick(after: 95)
        XCTAssertEqual(notified.count, 1)
    }

    func testSilentForegroundWorkIsFlaggedThenClearedByProgress() throws {
        try send("PreInvocation")
        // Minute by minute: a longer gap between ticks would mean the Mac was asleep.
        for minute in 0...9 { tick(after: Double(minute) * 60) }
        XCTAssertTrue(state.sessionConcerns.isEmpty)
        for minute in 10...11 { tick(after: Double(minute) * 60 + 5) }
        XCTAssertEqual(state.sessionConcerns["s1"], "11 分钟没有新进展")
        XCTAssertTrue(notified.isEmpty)
        for minute in 12...16 { tick(after: Double(minute) * 60 + 5) }
        XCTAssertEqual(notified.map(\.event), [.stalled(minutes: 15)])
        state.journal.noteProgress(sessionID: "s1", at: start.addingTimeInterval(16 * 60))
        tick(after: 16 * 60 + 10)
        XCTAssertTrue(state.sessionConcerns.isEmpty)
        XCTAssertEqual(recovered, ["s1"])
    }

    func testBackgroundWorkIsNeverCalledStuck() throws {
        try send("PreInvocation")
        try send("Stop", #","fullyIdle":false"#)
        guard case .backgroundTask = state.activeSessions["s1"]?.phase else { return XCTFail("expected background phase") }
        tick(after: 20 * 60)
        XCTAssertTrue(state.sessionConcerns.isEmpty)
    }

    func testSameCommandFailingRepeatedlyIsFlaggedButDifferentOnesAreNot() throws {
        try send("PreInvocation")
        for line in ["a", "b", "c"] { try command(line, failed: true) }
        tick(after: 5)
        XCTAssertTrue(state.sessionConcerns.isEmpty)
        try command("a", failed: true); try command("a", failed: true)
        tick(after: 10)
        XCTAssertEqual(state.sessionConcerns["s1"], "同一命令已失败 3 次")
        XCTAssertTrue(notified.isEmpty)
        try command("a", failed: true); try command("a", failed: true)
        tick(after: 15)
        XCTAssertEqual(notified.map(\.event), [.repeatedFailure(count: 5)])
        try command("a", failed: false)
        tick(after: 20)
        XCTAssertTrue(state.sessionConcerns.isEmpty)
    }

    // MARK: Recap

    func testComingBackShowsWhatHappenedMostUrgentFirst() throws {
        try send("PreInvocation", id: "done")
        try send("PreInvocation", id: "broken")
        try send("PreInvocation", id: "asks")
        idle = 6 * 60
        tick(after: 1)
        try send("Stop", id: "done")
        try send("Stop", id: "broken", #","terminationReason":"ERROR""#)
        try ask(id: "asks")
        tick(after: 2)
        XCTAssertNil(state.awayRecap, "Nobody is there to read it yet")
        idle = 0
        tick(after: 3)
        XCTAssertEqual(state.awayRecap?.items.map(\.kind), [.awaiting, .failed, .completed])
        XCTAssertEqual(state.awayRecap?.headline, "1 待确认 · 1 中断 · 1 完工")

        try send("PostToolUse", id: "asks", #","toolCall":{"name":"ask_question"}"#)
        tick(after: 8)
        XCTAssertEqual(state.awayRecap?.count(.awaiting), 0, "An answered question leaves the card")
        tick(after: 100)
        XCTAssertNil(state.awayRecap)
    }

    func testSleepCountsAsAwayAndNothingHappenedShowsNothing() throws {
        tick(after: 0)
        tick(after: 3600)
        XCTAssertNil(state.awayRecap)
        try send("PreInvocation")
        try send("Stop")
        tick(after: 3605)
        XCTAssertNil(state.awayRecap, "Finishing in front of the user needs no recap")
        tick(after: 7200)
        XCTAssertNil(state.awayRecap, "Work from before the absence isn't repeated")
    }

    func testUnansweredQuestionStillShowsAfterTheSessionExpired() throws {
        try ask()
        idle = 40 * 60
        state.pruneExpiredAntigravitySessions(now: start.addingTimeInterval(31 * 60))
        XCTAssertTrue(state.activeSessions.isEmpty)
        tick(after: 40 * 60)
        idle = 0
        tick(after: 40 * 60 + 5)
        XCTAssertEqual(state.awayRecap?.items.map(\.kind), [.awaiting])
    }

    func testFullScreenStaysQuietThenRecaps() throws {
        try send("PreInvocation")
        try send("PreInvocation", id: "s2")
        state.speechBubble = nil
        fullScreen = true
        tick(after: 0)
        try ask()
        try send("Stop", id: "s2", #","terminationReason":"ERROR""#)
        watch.sessionFailed(sessionID: "s2", workspace: "Demo")
        tick(after: 120)
        XCTAssertNil(state.speechBubble)
        XCTAssertTrue(notified.isEmpty)
        XCTAssertNil(state.awayRecap)
        fullScreen = false
        tick(after: 125)
        XCTAssertEqual(state.awayRecap?.items.map(\.kind), [.awaiting, .failed])
        tick(after: 130)
        XCTAssertTrue(notified.isEmpty, "The card already asked")

        state.save.quietInFullScreen = false
        fullScreen = true
        tick(after: 135)
        XCTAssertFalse(state.isQuiet)
    }

    // MARK: Journal

    private func session(_ id: String, awaiting: Bool = false) -> AntigravitySessionSnapshot {
        .init(id: id, workspace: "Demo", phase: .thinking(workspace: nil), workGoal: "secret goal", isAwaitingUser: awaiting, expiresAt: .distantFuture)
    }

    func testJournalSeparatesWorkFromWaitingAndKeepsPromptsOffDisk() throws {
        let url = tempDir.appendingPathComponent("log.json")
        let journal = ActivityJournal(fileURL: url)
        let noon = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        journal.observe(session("a"), now: noon)
        journal.observe(session("a", awaiting: true), now: noon.addingTimeInterval(600))
        journal.observe(session("a"), now: noon.addingTimeInterval(900))
        journal.close(sessionID: "a", outcome: .completed, now: noon.addingTimeInterval(1200))
        let summary = journal.todaySummary(now: noon.addingTimeInterval(1300))
        XCTAssertEqual(summary, .init(completed: 1, workedSeconds: 900, waitingSeconds: 300))
        XCTAssertFalse(try String(contentsOf: url, encoding: .utf8).contains("secret"))

        let reloaded = ActivityJournal(fileURL: url, now: noon.addingTimeInterval(1300))
        XCTAssertEqual(reloaded.records.map(\.sessionID), ["a"])
        XCTAssertTrue(ActivityJournal(fileURL: url, now: noon.addingTimeInterval(49 * 3600)).records.isEmpty)
    }

    func testJournalResumesASessionThatBrieflyVanished() {
        let journal = ActivityJournal(fileURL: nil)
        let t = Date()
        journal.observe(session("a"), now: t)
        journal.close(sessionID: "a", outcome: .ended, now: t.addingTimeInterval(300))
        journal.observe(session("a"), now: t.addingTimeInterval(500))
        XCTAssertTrue(journal.records.isEmpty)
        journal.close(sessionID: "a", outcome: .completed, now: t.addingTimeInterval(800))
        XCTAssertEqual(journal.records.map(\.duration), [800])

        journal.observe(session("blip"), now: t)
        journal.close(sessionID: "blip", outcome: .ended, now: t.addingTimeInterval(20))
        XCTAssertEqual(journal.records.count, 1)
    }

    func testMidnightSplitsTheDay() {
        let journal = ActivityJournal(fileURL: nil)
        let midnight = Calendar.current.startOfDay(for: Date())
        journal.observe(session("a"), now: midnight.addingTimeInterval(-3600))
        journal.close(sessionID: "a", outcome: .completed, now: midnight.addingTimeInterval(600))
        XCTAssertEqual(journal.todaySummary(now: midnight.addingTimeInterval(700)).workedSeconds, 600)
    }

    // MARK: Rendering

    func testRecapCardAndTimelineRender() throws {
        let noon = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        let outcomes: [ActivityRecord.Outcome] = [.completed, .failed, .canceled, .unanswered]
        for (i, outcome) in outcomes.enumerated() {
            let t = noon.addingTimeInterval(Double(i) * 1500)
            state.journal.observe(session("r\(i)", awaiting: i == 3), now: t)
            state.journal.close(sessionID: "r\(i)", outcome: outcome, now: t.addingTimeInterval(1300))
        }
        try ask()
        state.sessionConcerns = [:]
        let recap = AwayRecap(since: noon, until: noon.addingTimeInterval(4000), items: [
            .init(kind: .awaiting, sessionID: "1", workspace: "GemimiPet", detail: "选择数据库迁移方案，保留旧表还是直接替换？"),
            .init(kind: .failed, sessionID: "2", workspace: "server", detail: "修复登录接口"),
            .init(kind: .stalled, sessionID: "3", workspace: "docs", detail: "12 分钟没有新进展"),
            .init(kind: .completed, sessionID: "4", workspace: "web", detail: "用时 8分"),
            .init(kind: .completed, sessionID: "5", workspace: "cli", detail: "用时 3分")
        ])
        state.awayRecap = recap
        let pet = TypingSpritePetView(
            state: state, brain: brain, typingMonitor: GlobalTypingMonitor(),
            onOpenPopover: {}, onQuitApp: {}, onBeginDragWindow: {}, onUpdateDragWindow: {}, onEndDragWindow: {}
        )
        try write(pet.background(Color.gray), "recap")
        for scheme in [ColorScheme.light, .dark] {
            let panel = NestDashboardView(
                state: state, typingMonitor: GlobalTypingMonitor(), onResetPosition: {}, onQuitApp: {},
                forceShowLaunchAtLoginForPreview: true, disableEntranceAnimationForPreview: true, initialShowTimeline: true
            )
            .environment(\.colorScheme, scheme)
            .background(scheme == .dark ? Color(white: 0.12) : Color(white: 0.97))
            try write(panel, "timeline_\(scheme)")
        }
        let home = NestDashboardView(
            state: state, typingMonitor: GlobalTypingMonitor(), onResetPosition: {}, onQuitApp: {},
            forceShowLaunchAtLoginForPreview: true, disableEntranceAnimationForPreview: true
        ).environment(\.colorScheme, .light).background(Color(white: 0.97))
        try write(home, "home")
    }

    /// Set `GEMIMI_SNAPSHOT_DIR` to keep the pictures for a look.
    private func write(_ view: some View, _ name: String) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.cgImage)
        XCTAssertGreaterThan(image.width, 200)
        guard let dir = ProcessInfo.processInfo.environment["GEMIMI_SNAPSHOT_DIR"] else { return }
        let png = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }
}
