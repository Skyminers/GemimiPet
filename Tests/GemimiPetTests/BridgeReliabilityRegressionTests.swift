import SQLite3
import XCTest
@testable import GemimiPet

@MainActor
final class BridgeReliabilityRegressionTests: XCTestCase {
    private var tempDir: URL!
    private var agyHome: URL!
    private var state: GameState!
    private var brain: GardenerBrain!
    private var bridge: AntigravityBridgeService!

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("gemimi_reliability_\(UUID().uuidString)", isDirectory: true)
        agyHome = tempDir.appendingPathComponent("antigravity", isDirectory: true)
        try FileManager.default.createDirectory(at: agyHome, withIntermediateDirectories: true)
        state = GameState(saveFileURL: tempDir.appendingPathComponent("save.json"), loadExisting: false)
        brain = GardenerBrain(state: state)
        bridge = AntigravityBridgeService(state: state, brain: brain, baseDirectoryURL: tempDir, antigravityHomeURL: agyHome)
    }

    override func tearDown() async throws {
        bridge.stop()
        brain.stop()
        try? FileManager.default.removeItem(at: tempDir)
    }

    private func send(_ json: String) throws {
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(json.utf8)))
    }

    private func append(_ data: Data) throws {
        let handle = try FileHandle(forWritingTo: bridge.eventsFileURL)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }

    private func inode() throws -> UInt64 {
        let attrs = try FileManager.default.attributesOfItem(atPath: bridge.eventsFileURL.path)
        return try XCTUnwrap(attrs[.systemFileNumber] as? UInt64)
    }

    private func writeSummaryRow(id: String, status: String, modified: Date) {
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(agyHome.appendingPathComponent("conversation_summaries.db").path, &db), SQLITE_OK)
        defer { sqlite3_close(db) }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let sql = """
        CREATE TABLE IF NOT EXISTS conversation_summaries (
            conversation_id text PRIMARY KEY, title text NOT NULL DEFAULT '', status text NOT NULL DEFAULT '',
            last_modified_time datetime NOT NULL, workspace_uris text NOT NULL, agent_name text NOT NULL DEFAULT '',
            parent_conversation_id text NOT NULL DEFAULT '', nesting_depth integer NOT NULL DEFAULT 0,
            not_fully_idle numeric NOT NULL DEFAULT 0, killed numeric NOT NULL DEFAULT 0);
        INSERT OR REPLACE INTO conversation_summaries VALUES
            ('\(id)', 'T', '\(status)', '\(fmt.string(from: modified))', '["file:///tmp/Demo"]', '', '', 0, 0, 0);
        """
        XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK)
    }

    // MARK: Event stream

    func testCompactionKeepsInodeSoFileWatcherStaysAlive() throws {
        bridge.start()
        let before = try inode()
        let filler = String(repeating: "x", count: 20_000)
        try append(Data("{\"hookEventName\":\"PreInvocation\",\"conversationId\":\"c1\",\"cwd\":\"/tmp/A\",\"lastUserInput\":\"\(filler)\"}\n".utf8))
        bridge.drainPendingEvents()
        XCTAssertEqual(try Data(contentsOf: bridge.eventsFileURL).count, 0, "Consumed events must be compacted away")
        XCTAssertEqual(try inode(), before, "Compaction must not swap the inode out from under the watcher")

        // The watcher alone (well before the 1.8s fallback poll) must still deliver the next event.
        try append(Data("{\"hookEventName\":\"PreInvocation\",\"conversationId\":\"c2\",\"cwd\":\"/tmp/B\"}\n".utf8))
        let deadline = Date().addingTimeInterval(0.6)
        while state.activeSessions["c2"] == nil && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        XCTAssertNotNil(state.activeSessions["c2"])
    }

    func testMalformedEventDoesNotDropTheRestOfTheBatch() throws {
        bridge.start()
        var batch = Data([0xE8, 0x9C, 0x0A]) // truncated UTF-8 line
        batch.append(Data("{\"hookEventName\":\"PreInvocation\",\"conversationId\":\"ok\",\"cwd\":\"/tmp/A\"}\n".utf8))
        try append(batch)
        bridge.drainPendingEvents()
        XCTAssertNotNil(state.activeSessions["ok"])
    }

    func testBoardTailSurvivesSeekingIntoMultibyteCharacter() throws {
        let dir = agyHome.appendingPathComponent("brain/s1/.system_generated/swarm", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{\"members\":{}}".utf8).write(to: dir.appendingPathComponent("members.json"))
        let last = "{\"seq\":2,\"agent\":\"w\",\"text\":\"收到\"}\n"
        // Try all three alignments of a 3-byte character against the 24 KB tail offset.
        for pad in 0..<3 {
            let first = "{\"seq\":1,\"agent\":\"w\",\"text\":\"" + String(repeating: "a", count: pad) + String(repeating: "蜂", count: 12_000) + "\"}\n"
            try Data((first + last).utf8).write(to: dir.appendingPathComponent("board.jsonl"))
            let records = AntigravityBridgeService.readSwarmBoardEntries(artifactDirectoryPath: nil, antigravityHome: agyHome, sessionID: "s1")
            XCTAssertEqual(records.map(\.entry.seq), [2], "pad \(pad)")
        }
    }

    func testRepoPluginMatchesInstalledPlugin() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("integrations/antigravity/gemimi-pet")
        let files = Dictionary(uniqueKeysWithValues: AntigravityBridgeService.bundledPluginFiles().map { ($0.path, $0.contents) })
        for path in ["plugin.json", "hooks.json", "hooks/notify_pet.sh"] {
            let repo = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            XCTAssertEqual(repo.trimmingCharacters(in: .whitespacesAndNewlines), files[path], path)
        }
    }

    func testConcurrentLargeHookEventsNeverInterleave() throws {
        let home = tempDir.appendingPathComponent("home")
        let support = home.appendingPathComponent("Library/Application Support/GemimiPet")
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try Data("1".utf8).write(to: support.appendingPathComponent("agy_listening.flag"))
        let script = tempDir.appendingPathComponent("notify.sh")
        let contents = try XCTUnwrap(AntigravityBridgeService.bundledPluginFiles().first { $0.path == "hooks/notify_pet.sh" }).contents
        try Data(contents.utf8).write(to: script)
        let input = tempDir.appendingPathComponent("event.json")
        try Data("{\"body\":\"\(String(repeating: "蜂", count: 8_000))\"}\n".utf8).write(to: input)

        let procs = try (0..<8).map { _ -> Process in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = [script.path, "post_tool"]
            p.environment = ["HOME": home.path]
            p.standardInput = try FileHandle(forReadingFrom: input)
            p.standardOutput = FileHandle.nullDevice
            try p.run()
            return p
        }
        procs.forEach { $0.waitUntilExit() }
        let lines = try Data(contentsOf: support.appendingPathComponent("agy_events.jsonl")).split(separator: UInt8(ascii: "\n"))
        XCTAssertEqual(lines.count, 8)
        for line in lines {
            XCTAssertNoThrow(try JSONSerialization.jsonObject(with: Data(line)))
        }
    }

    // MARK: Session lifecycle

    func testSubagentStopDoesNotCompleteRootSession() throws {
        try send(#"{"hookEventName":"PreInvocation","conversationId":"root","rootConversationId":"root","cwd":"/tmp/A"}"#)
        try send(#"{"hookEventName":"Stop","conversationId":"kid","rootConversationId":"root","terminationReason":"NO_TOOL_CALL","fullyIdle":true}"#)
        XCTAssertNotNil(state.activeSessions["root"])
        XCTAssertEqual(state.save.dailyPulse.aiTasksCompleted, 0)
        try send(#"{"hookEventName":"Stop","conversationId":"root","rootConversationId":"root","terminationReason":"NO_TOOL_CALL","fullyIdle":true}"#)
        XCTAssertNil(state.activeSessions["root"])
        XCTAssertEqual(state.save.dailyPulse.aiTasksCompleted, 1)
    }

    func testPendingQuestionSurvivesReconcileAndSubagentsUntilAnswered() throws {
        let now = Date()
        writeSummaryRow(id: "root", status: "CASCADE_RUN_STATUS_RUNNING", modified: now)
        try send(#"{"hookEventName":"PreToolUse","conversationId":"root","cwd":"/tmp/A","toolCall":{"name":"ask_question","args":{"questions":[{"question":"选哪个方案？"}]}}}"#)
        try send(#"{"hookEventName":"PreInvocation","conversationId":"kid","rootConversationId":"root","cwd":"/tmp/A"}"#)
        try send(#"{"hookEventName":"PostToolUse","conversationId":"root","cwd":"/tmp/A","toolCall":{"name":"read_file"}}"#)
        bridge.reconcileFromAntigravityStore(force: true, now: now.addingTimeInterval(170))
        XCTAssertEqual(state.activeSessions["root"]?.phase, .awaitingUser(prompt: "选哪个方案？"))
        XCTAssertEqual(state.activeSessions["root"]?.isAwaitingUser, true)

        try send(#"{"hookEventName":"PostToolUse","conversationId":"root","cwd":"/tmp/A","toolCall":{"name":"ask_question"}}"#)
        XCTAssertEqual(state.activeSessions["root"]?.isAwaitingUser, false)
        XCTAssertNil(state.activeSessions["root"]?.focusDetail, "Answered question must not linger as the goal line")
    }

    func testStoppedSessionIsNotResurrectedByLaggingSummaryRow() throws {
        let now = Date()
        writeSummaryRow(id: "root", status: "CASCADE_RUN_STATUS_RUNNING", modified: now.addingTimeInterval(-1))
        try send(#"{"hookEventName":"PreInvocation","conversationId":"root","cwd":"/tmp/A"}"#)
        try send(#"{"hookEventName":"Stop","conversationId":"root","terminationReason":"NO_TOOL_CALL","fullyIdle":true}"#)
        bridge.reconcileFromAntigravityStore(force: true, now: now.addingTimeInterval(1))
        XCTAssertNil(state.activeSessions["root"])

        // Genuinely new activity after the stop is picked up again.
        writeSummaryRow(id: "root", status: "CASCADE_RUN_STATUS_RUNNING", modified: now.addingTimeInterval(8))
        bridge.reconcileFromAntigravityStore(force: true, now: now.addingTimeInterval(9))
        XCTAssertNotNil(state.activeSessions["root"])
    }

    func testFocusHysteresisStopsTwoBusySessionsFromPingPonging() {
        let t = Date()
        state.upsertAntigravitySession(id: "a", workspace: "A", phase: .thinking(workspace: "A"), ttl: 99, now: t)
        state.upsertAntigravitySession(id: "b", workspace: "B", phase: .runningCommand, ttl: 99, now: t.addingTimeInterval(7))
        XCTAssertEqual(state.focusedSession?.id, "b")
        state.upsertAntigravitySession(id: "b", workspace: "B", phase: .thinking(workspace: "B"), ttl: 99, now: t.addingTimeInterval(8))
        state.upsertAntigravitySession(id: "a", workspace: "A", phase: .runningCommand, ttl: 99, now: t.addingTimeInterval(9))
        XCTAssertEqual(state.focusedSession?.id, "b", "Must hold focus inside the hysteresis window")
        state.upsertAntigravitySession(id: "a", workspace: "A", phase: .runningCommand, ttl: 99, now: t.addingTimeInterval(14))
        XCTAssertEqual(state.focusedSession?.id, "a")
    }

    func testTwoFullSwarmsKeepTheirOwnWisps() {
        for sid in ["a", "b"] {
            state.upsertAntigravitySession(id: sid, workspace: sid, phase: .backgroundTask(label: "x"), workMode: .swarm, ttl: 99)
            state.syncReconciledSubagents(sessionID: sid, workers: (0..<6).map {
                .init(id: "\(sid)\($0)", role: "\(sid)\($0)", goal: nil, kind: .swarmGold)
            })
        }
        XCTAssertEqual(state.spawnedWisps.filter { $0.parentSessionID == "a" }.count, 6)
        XCTAssertEqual(state.spawnedWisps.filter { $0.parentSessionID == "b" }.count, 6)
        XCTAssertLessThanOrEqual(state.live2dBridge.activeWisps.count, 6)
    }

    func testBoardClassificationIgnoresSubstringsAndNegations() {
        let expected: [(String, SwarmBoardEventKind)] = [
            ("Refactor window layout", .handoff), ("Join the chat room", .handoff), ("第一步先读代码", .handoff),
            ("验证未通过，继续改", .handoff), ("All tests passed, 0 failed", .breakthrough), ("全部通过，0 失败", .breakthrough),
            ("CERTIFIED win — 1.75x", .breakthrough), ("排名第一", .breakthrough), ("[done] merged", .breakthrough),
            ("10 failed", .urgent), ("OOM on NPU 3", .urgent), ("TypeError: x", .urgent), ("[URGENT STOP] now", .urgent), ("编译失败", .urgent)
        ]
        for (text, kind) in expected {
            XCTAssertEqual(AntigravityBridgeService.classifyBoardEvent(rawText: text), kind, text)
        }
    }

    func testPlanReviewWaitsAfterStopUntilNextUserTurn() throws {
        var log: [AttentionEvent?] = []
        bridge.onAttentionChanged = { _, _, event in log.append(event) }
        try send(#"{"hookEventName":"PreInvocation","conversationId":"root","cwd":"/tmp/A","invocationNum":0}"#)
        try send(#"{"hookEventName":"PostToolUse","conversationId":"root","cwd":"/tmp/A","toolCall":{"name":"write_file","args":{"Path":"/tmp/implementation_plan.md","ArtifactMetadata":{"RequestFeedback":true}}}}"#)
        try send(#"{"hookEventName":"PreInvocation","conversationId":"root","cwd":"/tmp/A","invocationNum":1}"#)
        XCTAssertEqual(state.activeSessions["root"]?.isAwaitingUser, false, "Agent is still talking")
        try send(#"{"hookEventName":"Stop","conversationId":"root","cwd":"/tmp/A","terminationReason":"NO_TOOL_CALL","fullyIdle":true}"#)
        XCTAssertEqual(state.activeSessions["root"]?.phase, .awaitingUser(prompt: "等你确认实施计划"))
        XCTAssertEqual(state.save.dailyPulse.aiTasksCompleted, 0)

        try send(#"{"hookEventName":"PreInvocation","conversationId":"root","cwd":"/tmp/A","invocationNum":0}"#)
        try send(#"{"hookEventName":"Stop","conversationId":"root","cwd":"/tmp/A","terminationReason":"NO_TOOL_CALL","fullyIdle":true}"#)
        XCTAssertNil(state.activeSessions["root"])
        XCTAssertEqual(state.save.dailyPulse.aiTasksCompleted, 1)
        XCTAssertEqual(log, [.awaitingUser(prompt: "等你确认实施计划"), nil])
    }

    func testAttentionOnlyFiresForFatalStopsNotFailedCommands() throws {
        var log: [AttentionEvent?] = []
        bridge.onAttentionChanged = { _, _, event in log.append(event) }
        try send(#"{"hookEventName":"PostToolUse","conversationId":"root","cwd":"/tmp/A","toolCall":{"name":"run_command"},"error":"exit status 1"}"#)
        XCTAssertEqual(log, [])
        try send(#"{"hookEventName":"Stop","conversationId":"root","cwd":"/tmp/A","terminationReason":"ERROR"}"#)
        XCTAssertEqual(log, [.failed])
        XCTAssertTrue(AttentionNotifier.shouldNotify(enabled: true, frontmostBundleID: "com.apple.Safari"))
        XCTAssertFalse(AttentionNotifier.shouldNotify(enabled: true, frontmostBundleID: "com.google.antigravity"))
        XCTAssertFalse(AttentionNotifier.shouldNotify(enabled: false, frontmostBundleID: nil))
    }

    func testBackgroundWorkIsCappedAt60FPSButUserInputIsNot() {
        typealias C = Live2DPetMetalView.Coordinator
        XCTAssertEqual(C.targetFPS(isVisible: true, inMotion: true, aiWorking: true, userInteracting: false, displayMax: 120), 60)
        XCTAssertEqual(C.targetFPS(isVisible: true, inMotion: true, aiWorking: true, userInteracting: true, displayMax: 120), 120)
        XCTAssertEqual(C.targetFPS(isVisible: true, inMotion: true, aiWorking: false, userInteracting: false, displayMax: 120), 120)
        XCTAssertEqual(C.targetFPS(isVisible: false, inMotion: true, aiWorking: true, userInteracting: true, displayMax: 120), 8)
    }

    // MARK: Expressions

    /// Plays `seconds` of the real face state machine and returns each face she lands on, in order.
    private func facesShown(seconds: Double, coordinator: Live2DPetMetalView.Coordinator) -> [FacialExpression] {
        var faces: [FacialExpression] = []
        for _ in 0..<Int(seconds * 60) {
            coordinator.baseMoodPose = (state.currentMood == .hiss || state.currentMood == .cpuOverheat) ? .pout : .idle
            let face = coordinator.advanceRigStateMachine(dt: 1.0 / 60.0).committedFace
            if face != faces.last { faces.append(face) }
        }
        return faces
    }

    func testSpeechKeepsTheIntendedFace() throws {
        let common = #""cwd":"/tmp/A""#
        let cases: [(String, [FacialExpression])] = [
            (#"{"hookEventName":"PreToolUse","conversationId":"q",\#(common),"toolCall":{"name":"ask_question"}}"#, [.neutral, .gentleSmile]),
            (#"{"hookEventName":"PreInvocation","conversationId":"p",\#(common),"lastUserInput":"/plan x"}"#, [.neutral, .curiousPonder]),
            (#"{"hookEventName":"PreInvocation","conversationId":"b",\#(common),"lastUserInput":"/browser x"}"#, [.neutral, .curiousFocus]),
            (#"{"hookEventName":"PostToolUse","conversationId":"e",\#(common),"toolCall":{"name":"run_command"},"error":"exit 1"}"#, [.neutral, .softSurprised, .pout])
        ]
        for (json, expected) in cases {
            state.clearAllAntigravitySessions()
            let coordinator = Live2DPetMetalView.Coordinator()
            state.live2dBridge.coordinator = coordinator
            try send(json)
            XCTAssertEqual(facesShown(seconds: 2.5, coordinator: coordinator), expected, json)
        }
    }

    func testVictoryHopHasTheSameVisibleHeightAtEveryScale() {
        for width: Float in [155, 222, 300] {
            let points = 0.0056 * Live2DPetMetalView.Coordinator.motionGain(spriteWidth: width) * width
            XCTAssertEqual(points, 4.5, accuracy: 0.1)
        }
    }

    // MARK: Companion

    func testDrinkDrainsAtRealTickRate() {
        let now = Date()
        state.upsertAntigravitySession(id: "a", workspace: "A", phase: .runningCommand, ttl: 99_999, now: now)
        for i in 0..<(4 * 60 * 10) { // 10 minutes of real 0.25s ticks
            brain.step(dt: 0.25, now: now.addingTimeInterval(Double(i) * 0.25))
        }
        XCTAssertEqual(state.drinkFillLevel, 1.0 - 600.0 / 2700.0, accuracy: 0.01)
    }

    func testDozingKeepsEyesClosedAndEndsWhenAgentStartsWorking() {
        state.idleGapSeconds = 301
        let now = Date()
        for i in 0..<4 { brain.step(dt: 0.25, now: now.addingTimeInterval(Double(i) * 0.25)) }
        XCTAssertTrue(state.isCozyDozing)
        XCTAssertEqual(state.activeExpression, .cozyPeace)
        state.upsertAntigravitySession(id: "a", workspace: "A", phase: .runningCommand, ttl: 99, now: now)
        brain.step(dt: 0.25, now: now.addingTimeInterval(2))
        XCTAssertFalse(state.isCozyDozing)
    }

    func testPurifyKeepsJSONNumbersAndTextBetweenTerminalLinks() throws {
        let json = #"{"a":1.1,"big":12345678901234567890123,"n":3,"t":true,"z":null,"s":"a/b\n中","e":{},"l":[0.7,[]]}"#
        let out = try XCTUnwrap(DropPayloadAnalyzer.analyzeText(json)).purifiedClipboardText
        XCTAssertTrue(out.contains("\"a\" : 1.1,"), out)
        XCTAssertTrue(out.contains("12345678901234567890123"), out)
        XCTAssertTrue(out.contains("\"t\" : true"), out)
        XCTAssertTrue(out.contains("a/b\\n中"), out)
        XCTAssertTrue(out.contains("    0.7,"), out)
        let original = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? NSDictionary
        XCTAssertEqual(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? NSDictionary, original)

        let links = "\u{1B}]8;;http://x\u{1B}\\link\u{1B}]8;;\u{1B}\\ keep me \u{1B}]0;title\u{07}end"
        XCTAssertEqual(DropPayloadAnalyzer.stripANSICodesAndNormalize(links), "link keep me end")
    }

    func testWindowBelongsToScreenWithLargestOverlap() {
        let screens = [NSRect(x: 0, y: 0, width: 1000, height: 800), NSRect(x: 1000, y: 0, width: 1000, height: 800)]
        XCTAssertEqual(DesktopIslandController.bestScreenIndex(for: NSRect(x: 900, y: 0, width: 300, height: 300), screenFrames: screens), 1)
        XCTAssertEqual(DesktopIslandController.bestScreenIndex(for: NSRect(x: 800, y: 0, width: 300, height: 300), screenFrames: screens), 0)
        XCTAssertNil(DesktopIslandController.bestScreenIndex(for: NSRect(x: 5000, y: 0, width: 300, height: 300), screenFrames: screens))
    }
}
