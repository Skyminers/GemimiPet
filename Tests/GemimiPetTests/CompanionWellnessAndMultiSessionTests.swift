import XCTest
@testable import GemimiPet

@MainActor
final class CompanionWellnessAndMultiSessionTests: XCTestCase {

    private func makeIsolatedCompanion() -> (GameState, GardenerBrain, AntigravityBridgeService, URL) {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_wellness_\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let saveURL = tempDir.appendingPathComponent("save.json")
        let state = GameState(saveFileURL: saveURL, loadExisting: false)
        let brain = GardenerBrain(state: state)
        let bridge = AntigravityBridgeService(state: state, brain: brain, baseDirectoryURL: tempDir)
        return (state, brain, bridge, tempDir)
    }

    func testMultiSessionAntigravityRadarKeepsAccompanyingRemainingSessions() {
        let (state, brain, bridge, tempDir) = makeIsolatedCompanion()
        defer {
            brain.stop()
            bridge.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        state.setInputMode(.antigravityOnly)
        var emittedSounds: [SoundEffectKind] = []
        state.onSoundEvent = { emittedSounds.append($0) }

        // Start Session A (`KeyboardPet`) and Session B (`BackendService`) concurrently
        bridge.processPayload(
            AntigravityHookPayload(
                hookEventName: "PreInvocation",
                conversationId: "conv-A",
                workspacePaths: ["/Users/dev/KeyboardPet"]
            )
        )
        bridge.processPayload(
            AntigravityHookPayload(
                hookEventName: "PostToolUse",
                conversationId: "conv-B",
                workspacePaths: ["/Users/dev/BackendService"],
                toolCall: .init(id: "t1", name: "edit_file", args: ["Path": .string("/Users/dev/BackendService/Auth.swift")])
            )
        )

        XCTAssertEqual(state.activeSessionCount, 2)
        XCTAssertEqual(state.agyActivity, .editingCode(fileName: "Auth.swift"))

        // Finish Session A -> chimes `.agyComplete`, increments `aiTasksCompleted`, AND keeps Session B alive!
        bridge.processPayload(
            AntigravityHookPayload(
                hookEventName: "Stop",
                conversationId: "conv-A",
                workspacePaths: ["/Users/dev/KeyboardPet"],
                terminationReason: "NO_TOOL_CALL",
                fullyIdle: true
            )
        )

        XCTAssertEqual(state.save.dailyPulse.aiTasksCompleted, 1)
        XCTAssertEqual(emittedSounds.last, .agyComplete)
        XCTAssertEqual(state.activeSessionCount, 1, "Session B must remain active after Session A finishes")
        XCTAssertEqual(state.agyActivity, .editingCode(fileName: "Auth.swift"))
        XCTAssertEqual(state.live2dBridge.currentAIMode, .codingSprint)

        // Finish Session B -> now activeSessionCount drops to 0 and Hakimi returns to `.idle`
        bridge.processPayload(
            AntigravityHookPayload(
                hookEventName: "Stop",
                conversationId: "conv-B",
                workspacePaths: ["/Users/dev/BackendService"],
                terminationReason: "NO_TOOL_CALL",
                fullyIdle: true
            )
        )
        XCTAssertEqual(state.activeSessionCount, 0)
        XCTAssertEqual(state.agyActivity, .idle)
        XCTAssertEqual(state.live2dBridge.currentAIMode, .none)
        XCTAssertEqual(state.save.dailyPulse.aiTasksCompleted, 2)
    }

    func testSmartIdleAwareEyeCareRestReminderAndMidnightRollover() {
        let (state, brain, _, tempDir) = makeIsolatedCompanion()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        state.save.restReminderEnabled = true
        state.save.restInterval = .thirty // 30 minutes = 1800s

        var chimeCount = 0
        state.onSoundEvent = { if $0 == .wellnessChime { chimeCount += 1 } }

        let baseNow = Date()
        // Simulate 20 minutes of active coding -> no reminder yet
        state.lastKeystrokeAt = baseNow
        brain.step(dt: 20 * 60, now: baseNow.addingTimeInterval(10))
        XCTAssertEqual(chimeCount, 0)
        XCTAssertEqual(state.continuousActiveSeconds, 20 * 60, accuracy: 0.1)

        // Now step away from keyboard for 6 minutes (> 5 min natural break!) -> continuousActiveSeconds resets to 0!
        let afterBreak = baseNow.addingTimeInterval(26 * 60)
        brain.step(dt: 6 * 60, now: afterBreak)
        XCTAssertEqual(state.continuousActiveSeconds, 0, accuracy: 0.01, "5+ minute idle break must reset sitting timer")

        // Resume active coding for 30 continuous minutes -> triggers gentle eye-care reminder once and resets!
        let resumeTime = afterBreak.addingTimeInterval(10)
        state.lastKeystrokeAt = resumeTime
        brain.step(dt: 30 * 60, now: resumeTime.addingTimeInterval(5))
        XCTAssertEqual(chimeCount, 1)
        XCTAssertTrue(state.speechBubble?.contains("歇歇眼睛") == true)
        XCTAssertEqual(state.continuousActiveSeconds, 0, accuracy: 0.01)

        // Verify midnight rollover resets dailyPulse while preserving cumulative totalKeystrokes
        state.save.totalKeystrokes = 500
        state.save.dailyPulse.keystrokes = 120
        let tomorrow = baseNow.addingTimeInterval(36 * 3600)
        state.rolloverDailyPulseIfNeeded(now: tomorrow)
        XCTAssertEqual(state.save.dailyPulse.keystrokes, 0)
        XCTAssertEqual(state.save.totalKeystrokes, 500)
    }

    func testPomodoroFocusCountdownAndCompletion() {
        let (state, brain, _, tempDir) = makeIsolatedCompanion()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        let start = Date()
        state.toggleFocusTimer(duration: 1500, now: start)
        XCTAssertTrue(state.isFocusTimerRunning(at: start))
        XCTAssertEqual(state.remainingFocusSeconds(at: start.addingTimeInterval(500)), 1000)

        // Advance past end of 25-minute Pomodoro
        brain.step(dt: 1.0, now: start.addingTimeInterval(1501))
        XCTAssertFalse(state.isFocusTimerRunning(at: start.addingTimeInterval(1501)))
        XCTAssertEqual(state.save.dailyPulse.focusSessionsCompleted, 1)
        XCTAssertTrue(state.speechBubble?.contains("25 分钟专注") == true)
    }
}
