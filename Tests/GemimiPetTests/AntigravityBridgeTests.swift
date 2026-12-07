import XCTest
@testable import GemimiPet

@MainActor
final class AntigravityBridgeTests: XCTestCase {

    private func makeIsolatedBridge() -> (GameState, GardenerBrain, AntigravityBridgeService, URL) {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_agy_test_\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let saveURL = tempDir.appendingPathComponent("save.json")
        let state = GameState(saveFileURL: saveURL, loadExisting: false)
        let brain = GardenerBrain(state: state)
        let bridge = AntigravityBridgeService(state: state, brain: brain, baseDirectoryURL: tempDir)
        return (state, brain, bridge, tempDir)
    }

    func testJSONLEventStreamingCodeEditCompletionAndErrorAlerts() throws {
        let (state, brain, bridge, tempDir) = makeIsolatedBridge()
        defer {
            bridge.stop()
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        state.setInputMode(.both)
        var emittedSounds: [SoundEffectKind] = []
        state.onSoundEvent = { emittedSounds.append($0) }

        bridge.start()
        XCTAssertTrue(FileManager.default.fileExists(atPath: bridge.listeningFlagURL.path))

        // 1. PreInvocation -> pondering + `.deepAnalysis` holographic screen!
        let preLine = #"{"hookEventName":"PreInvocation","conversationId":"c1","workspacePaths":["/Users/test/KeyboardPet"]}"#
        try (preLine + "\n").write(to: bridge.eventsFileURL, atomically: false, encoding: .utf8)
        bridge.drainPendingEvents()
        XCTAssertEqual(state.agyActivity, .thinking(workspace: "KeyboardPet"))
        XCTAssertEqual(state.live2dBridge.currentAIMode, .pondering)
        XCTAssertEqual(state.live2dBridge.currentHoloMode, .deepAnalysis)

        // 1b. PostToolUse (`read_file`) -> `.researching("查阅 Main.swift")` + `.fileInspector` holographic screen!
        let readLine = #"{"hookEventName":"PostToolUse","conversationId":"c1","workspacePaths":["/Users/test/KeyboardPet"],"toolCall":{"name":"read_file","args":{"Path":"/Users/test/KeyboardPet/Sources/Main.swift"}}}\#n"#
        if let handle = try? FileHandle(forWritingTo: bridge.eventsFileURL) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(readLine.utf8))
            try? handle.close()
        }
        bridge.drainPendingEvents()
        XCTAssertEqual(state.agyActivity, .researching(label: "查阅 Main.swift"))
        XCTAssertEqual(state.live2dBridge.currentHoloMode, .fileInspector)

        // 1c. PostToolUse (`edit_file`) -> codingSprint + folds holographic screen away (`.hidden`)
        let editLine = #"{"hookEventName":"PostToolUse","conversationId":"c1","workspacePaths":["/Users/test/KeyboardPet"],"toolCall":{"name":"edit_file","args":{"Path":"/Users/test/KeyboardPet/Sources/GameState.swift"}}}\#n"#
        if let handle = try? FileHandle(forWritingTo: bridge.eventsFileURL) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(editLine.utf8))
            try? handle.close()
        }
        bridge.drainPendingEvents()
        for _ in 0..<18 {
            brain.fireAICadenceStep()
        }
        XCTAssertEqual(state.agyActivity, .editingCode(fileName: "GameState.swift"))
        XCTAssertEqual(state.live2dBridge.currentAIMode, .codingSprint)
        XCTAssertEqual(state.live2dBridge.currentHoloMode, .hidden)
        XCTAssertTrue(state.starlightParticles.contains { $0.colorIndex == 3 })

        // 2. PostToolUse with command error -> `.scanning` mode + `.agyAlert` + `.cpuOverheat`
        let errLine = #"{"hookEventName":"PostToolUse","conversationId":"c1","toolCall":{"name":"run_command"},"error":"exit status 1"}\#n"#
        if let handle = try? FileHandle(forWritingTo: bridge.eventsFileURL) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(errLine.utf8))
            try? handle.close()
        }
        bridge.drainPendingEvents()
        XCTAssertEqual(state.live2dBridge.currentAIMode, .scanning)
        XCTAssertEqual(emittedSounds.last, .agyAlert)
        XCTAssertEqual(state.currentMood, .cpuOverheat)

        // 3. Stop (NO_TOOL_CALL, fullyIdle: true) -> resets AI mode to `.none`, plays `.agyComplete` wind chime & proud bubble
        let stopLine = #"{"hookEventName":"Stop","conversationId":"c1","workspacePaths":["/Users/test/KeyboardPet"],"terminationReason":"NO_TOOL_CALL","fullyIdle":true}\#n"#
        if let handle = try? FileHandle(forWritingTo: bridge.eventsFileURL) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data(stopLine.utf8))
            try? handle.close()
        }
        bridge.drainPendingEvents()
        XCTAssertEqual(state.agyActivity, .idle)
        XCTAssertEqual(state.live2dBridge.currentAIMode, .none)
        XCTAssertEqual(emittedSounds.last, .agyComplete)
        XCTAssertTrue(state.speechBubble?.contains("完工") == true)

        // 4. Session TTL auto-expiration safety
        let now = Date()
        state.upsertAntigravitySession(id: "temp", workspace: "Demo", phase: .runningCommand, ttl: 5, now: now)
        XCTAssertEqual(state.live2dBridge.currentAIMode, .scanning)
        brain.step(dt: 0.2, now: now.addingTimeInterval(6))
        XCTAssertEqual(state.agyActivity, .idle)
        XCTAssertEqual(state.live2dBridge.currentAIMode, .none)
    }

    func testThreeInputModesIsolationAndDualModeChoreography() {
        let (state, brain, bridge, tempDir) = makeIsolatedBridge()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        var emittedSounds: [SoundEffectKind] = []
        state.onSoundEvent = { emittedSounds.append($0) }

        // MODE 1: `.keyboardOnly` -> user keyboard works; Antigravity events are completely ignored
        state.setInputMode(.keyboardOnly)
        brain.handleUserKeyImpact(KeyZoneImpact.fromHIDUsage(0x04)) // 'A'
        XCTAssertEqual(state.save.totalKeystrokes, 1)

        bridge.processPayload(AntigravityHookPayload(hookEventName: "PreInvocation", workspacePaths: ["/tmp/Demo"]))
        bridge.processPayload(AntigravityHookPayload(hookEventName: "Stop", terminationReason: "NO_TOOL_CALL", fullyIdle: true))
        XCTAssertEqual(state.agyActivity, .idle)
        XCTAssertEqual(state.live2dBridge.currentAIMode, .none)
        XCTAssertFalse(emittedSounds.contains(.agyComplete))

        // MODE 2: `.antigravityOnly` -> user keyboard is completely ignored; Antigravity continuous cadence drives taps!
        state.setInputMode(.antigravityOnly)
        let keysBefore = state.save.totalKeystrokes
        state.tapHand = .none
        brain.handleUserKeyImpact(KeyZoneImpact.fromHIDUsage(0x04))
        XCTAssertEqual(state.save.totalKeystrokes, keysBefore, "User keyboard must not register in antigravityOnly mode")
        XCTAssertEqual(state.tapHand, .none)

        bridge.processPayload(AntigravityHookPayload(hookEventName: "PreInvocation", workspacePaths: ["/tmp/Demo"]))
        XCTAssertEqual(state.agyActivity, .thinking(workspace: "Demo"))
        // Step through 25 beats of organic 8-act choreography -> spawns cyan starlight & varies poses!
        state.starlightParticles.removeAll()
        for _ in 0..<25 {
            brain.fireAICadenceStep()
        }
        XCTAssertGreaterThanOrEqual(state.starlightParticles.count, 5)

        // Switching to `.keyboardOnly` mid-session immediately halts AI activity & resets choreography mode
        state.setInputMode(.keyboardOnly)
        XCTAssertEqual(state.agyActivity, .idle)
        XCTAssertEqual(state.live2dBridge.currentAIMode, .none)

        // MODE 3: `.both` -> user typing takes priority for 0.85s, then AI cadence resumes smoothly!
        state.setInputMode(.both)
        bridge.processPayload(AntigravityHookPayload(hookEventName: "PreInvocation", workspacePaths: ["/tmp/Demo"]))
        brain.handleUserKeyImpact(KeyZoneImpact.fromHIDUsage(0x04)) // Recent user keystroke (< 0.85s ago)
        let particlesAfterUserKey = state.starlightParticles.count
        brain.fireAICadenceStep()
        XCTAssertEqual(
            state.starlightParticles.count,
            particlesAfterUserKey,
            "AI cadence must yield while user fingers are actively typing in `.both` mode"
        )

        // Backdate lastUserKeystrokeAt past 0.85s -> AI cadence resumes across acts and spawns stardust!
        state.starlightParticles.removeAll()
        state.lastUserKeystrokeAt = Date().addingTimeInterval(-1.2)
        for _ in 0..<18 {
            brain.fireAICadenceStep()
        }
        XCTAssertGreaterThan(state.starlightParticles.count, 0)
    }

    func testNonRepeatingEightActCatDirectorVariety() {
        let (state, brain, _, tempDir) = makeIsolatedBridge()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        state.setInputMode(.antigravityOnly)
        state.setAntigravityActivity(.editingCode(fileName: "Main.swift"), ttl: 60)

        var chosenHistory: [AICatMicroAct] = []
        let phases: [AntigravityActivityPhase] = [
            .thinking(workspace: "Pet"),
            .editingCode(fileName: "Main.swift"),
            .runningCommand
        ]

        for i in 0..<30 {
            brain.enqueueNextMicroAct(for: phases[i % phases.count])
            if let latest = brain.recentMicroActs.last {
                if chosenHistory.count >= 1 {
                    XCTAssertNotEqual(latest, chosenHistory[chosenHistory.count - 1], "Must never repeat previous micro-act")
                }
                if chosenHistory.count >= 2 {
                    XCTAssertNotEqual(latest, chosenHistory[chosenHistory.count - 2], "Must never repeat 2-steps-ago micro-act")
                }
                chosenHistory.append(latest)
            }
        }

        let uniqueActs = Set(chosenHistory)
        XCTAssertGreaterThanOrEqual(uniqueActs.count, 5, "Director should organically explore at least 5 distinct cat micro-acts")

        // Drain 60 beats across the queued acts to ensure every beat primitive executes cleanly
        for _ in 0..<60 {
            brain.fireAICadenceStep()
        }
        XCTAssertLessThanOrEqual(state.starlightParticles.count, 31)
    }

    func testShellHookExecutionWithMinimalPathAndIsolatedHome() throws {
        let fakeHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_fake_home_\(UUID().uuidString)", isDirectory: true)
        let supportDir = fakeHome.appendingPathComponent("Library/Application Support/GemimiPet", isDirectory: true)
        try FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        let saveURL = fakeHome.appendingPathComponent("save.json")
        let state = GameState(saveFileURL: saveURL, loadExisting: false)
        let brain = GardenerBrain(state: state)
        let bridge = AntigravityBridgeService(state: state, brain: brain, baseDirectoryURL: supportDir)
        defer {
            bridge.stop()
            brain.stop()
        }

        state.setInputMode(.both)
        bridge.start()

        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let pluginDir = repoRoot.appendingPathComponent("integrations/antigravity/gemimi-pet", isDirectory: true)
        let scriptPath = pluginDir.appendingPathComponent("hooks/notify_pet.sh").path
        XCTAssertTrue(FileManager.default.fileExists(atPath: scriptPath))
        let pluginJSONText = try String(contentsOf: pluginDir.appendingPathComponent("plugin.json"), encoding: .utf8)
        XCTAssertTrue(pluginJSONText.contains("\"version\": \"\(AntigravityBridgeService.currentPluginVersion)\""))

        // Execute via `/bin/sh ./hooks/notify_pet.sh` with a stripped custom PATH to prove cross-Mac resilience!
        func runHook(mode: String, jsonInput: String) throws -> String {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/sh")
            proc.arguments = ["./hooks/notify_pet.sh", mode]
            proc.currentDirectoryURL = pluginDir
            proc.environment = [
                "HOME": fakeHome.path,
                "PATH": "/opt/empty" // notify_pet.sh injects `/usr/bin:/bin` itself!
            ]
            let inPipe = Pipe()
            let outPipe = Pipe()
            proc.standardInput = inPipe
            proc.standardOutput = outPipe
            try proc.run()
            inPipe.fileHandleForWriting.write(Data(jsonInput.utf8))
            try inPipe.fileHandleForWriting.close()
            proc.waitUntilExit()
            XCTAssertEqual(proc.terminationStatus, 0)
            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }

        let postOut = try runHook(
            mode: "post_tool",
            jsonInput: "{\n  \"hookEventName\": \"PostToolUse\",\n  \"conversationId\": \"c99\",\n  \"toolCall\": {\"name\": \"read_file\", \"args\": {\"Path\": \"/tmp/App.swift\"}}\n}"
        )
        XCTAssertEqual(postOut, "{}")
        bridge.drainPendingEvents()
        XCTAssertEqual(state.agyActivity, .researching(label: "查阅 App.swift"))
        XCTAssertEqual(state.live2dBridge.currentHoloMode, .fileInspector)

        let stopOut = try runHook(
            mode: "stop",
            jsonInput: "{\"hookEventName\":\"Stop\",\"conversationId\":\"c99\",\"terminationReason\":\"NO_TOOL_CALL\",\"fullyIdle\":true}"
        )
        XCTAssertEqual(stopOut, #"{"decision":"stop"}"#)
        bridge.drainPendingEvents()
        XCTAssertEqual(state.agyActivity, .idle)
    }
}
