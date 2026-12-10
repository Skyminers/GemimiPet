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

        // Finish Session A -> increments `aiTasksCompleted` AND keeps Session B alive!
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

    func testNaturalIdleBreakDrinkRefillAndMidnightRollover() {
        let (state, brain, _, tempDir) = makeIsolatedCompanion()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        let baseNow = Date()
        state.drinkFillLevel = 0.45
        // Step away from keyboard for 6 minutes (> 5 min natural break!) -> drink refills to 1.0!
        let afterBreak = baseNow.addingTimeInterval(26 * 60)
        brain.step(dt: 6 * 60, now: afterBreak)
        XCTAssertEqual(state.drinkFillLevel, 1.0, accuracy: 0.001)

        // Verify midnight rollover resets dailyPulse while preserving cumulative totalKeystrokes
        state.save.totalKeystrokes = 500
        state.save.dailyPulse.keystrokes = 120
        let tomorrow = baseNow.addingTimeInterval(36 * 3600)
        state.rolloverDailyPulseIfNeeded(now: tomorrow)
        XCTAssertEqual(state.save.dailyPulse.keystrokes, 0)
        XCTAssertEqual(state.save.totalKeystrokes, 500)
    }
}
