import AppKit
import XCTest
@testable import GemimiPet

@MainActor
final class BreakthroughFeaturesV13Tests: XCTestCase {

    override func setUp() {
        super.setUp()
        let app = NSApplication.shared
        if app.activationPolicy() == .prohibited {
            app.setActivationPolicy(.accessory)
        }
    }

    private func makeIsolatedEnvironment() -> (GameState, GardenerBrain, AntigravityBridgeService, URL) {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_v13_test_\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let saveURL = tempDir.appendingPathComponent("save.json")
        let state = GameState(saveFileURL: saveURL, loadExisting: false)
        let brain = GardenerBrain(state: state)
        let bridge = AntigravityBridgeService(state: state, brain: brain, baseDirectoryURL: tempDir)
        return (state, brain, bridge, tempDir)
    }

    // MARK: - 1. Legacy Save Compatibility & Media Groove Debounce

    func testLegacySaveCompatibilityAndMediaGrooveDebounce() throws {
        // Legacy JSON containing removed sound/wellness keys must decode cleanly without error
        let legacyJSON = #"{"totalKeystrokes":88,"typingSoundEnabled":true,"soundMuted":true,"restReminderEnabled":true,"focusDuration":25}"#
        let decodedLegacy = try JSONDecoder().decode(SavePayload.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decodedLegacy.totalKeystrokes, 88)
        XCTAssertEqual(decodedLegacy.widgetOpacityPercent, 100)
        XCTAssertEqual(decodedLegacy.clickThroughOpacityPercent, 78)

        // CoreAudio groove state machine debounce
        let detector = SystemMediaGrooveDetector()
        var reported: [Bool] = []
        detector.onGrooveChanged = { reported.append($0) }

        // Ignored when self-sound played < 0.8s ago
        XCTAssertFalse(detector.processExternalAudioRunningSample(true, selfSoundElapsed: 0.25))
        XCTAssertFalse(detector.processExternalAudioRunningSample(true, selfSoundElapsed: 0.40))
        XCTAssertTrue(reported.isEmpty)

        // 2 consecutive external samples activate groove
        XCTAssertFalse(detector.processExternalAudioRunningSample(true, selfSoundElapsed: 5.0))
        XCTAssertTrue(detector.processExternalAudioRunningSample(true, selfSoundElapsed: 5.0))
        XCTAssertEqual(reported, [true])

        // 2 consecutive quiet samples exit groove
        XCTAssertTrue(detector.processExternalAudioRunningSample(false, selfSoundElapsed: 5.0))
        XCTAssertFalse(detector.processExternalAudioRunningSample(false, selfSoundElapsed: 5.0))
        XCTAssertEqual(reported, [true, false])
    }

    // MARK: - 2. 5-State Semantic Holo-Screen, Circadian Desk Lamp & Living Drink Prop

    func testSemanticHoloModesCircadianLightingAndLivingDrinkSipAndRefill() {
        let (state, brain, bridge, tempDir) = makeIsolatedEnvironment()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        // `run_command` switches 3D screen to `.terminalMatrix`
        bridge.processPayload(AntigravityHookPayload(
            hookEventName: "PostToolUse",
            conversationId: "c1",
            toolCall: .init(id: "t1", name: "run_command", args: nil)
        ))
        XCTAssertEqual(state.agyActivity, .runningCommand)
        XCTAssertEqual(state.live2dBridge.currentHoloMode, .terminalMatrix)

        // Circadian evaluation at 14:00, 21:00, 23:30, and 02:00
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        func makeDate(hour: Int, minute: Int = 0) -> Date {
            cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: hour, minute: minute))!
        }

        let noon = GameState.evaluateCircadianAmbient(for: makeDate(hour: 14), calendar: cal)
        XCTAssertEqual(noon.nightAmbient, 0.0, accuracy: 0.001)
        XCTAssertEqual(noon.chamomileTeaBlend, 0.0, accuracy: 0.001)
        XCTAssertFalse(noon.isLateNight)

        let dusk = GameState.evaluateCircadianAmbient(for: makeDate(hour: 21), calendar: cal)
        XCTAssertGreaterThan(dusk.nightAmbient, 0.4)
        XCTAssertLessThan(dusk.nightAmbient, 0.6)

        let lateNight = GameState.evaluateCircadianAmbient(for: makeDate(hour: 23, minute: 30), calendar: cal)
        XCTAssertEqual(lateNight.nightAmbient, 1.0, accuracy: 0.001)
        XCTAssertEqual(lateNight.chamomileTeaBlend, 0.0, accuracy: 0.001)
        XCTAssertTrue(lateNight.isLateNight)

        let afterMidnight = GameState.evaluateCircadianAmbient(for: makeDate(hour: 2, minute: 0), calendar: cal)
        XCTAssertEqual(afterMidnight.nightAmbient, 1.0, accuracy: 0.001)
        XCTAssertEqual(afterMidnight.chamomileTeaBlend, 1.0, accuracy: 0.001)

        // Living drink level sips down during active flow and refills on mug click!
        let startTime = makeDate(hour: 2, minute: 0)
        brain.handleUserKeyImpact(KeyZoneImpact.fromHIDUsage(0x04), now: startTime)
        brain.step(dt: 1350.0, now: startTime.addingTimeInterval(10)) // ~22.5 mins of flow
        XCTAssertLessThan(state.drinkFillLevel, 0.60)
        XCTAssertGreaterThanOrEqual(state.drinkFillLevel, 0.25)

        state.handleCozyMugClick(now: startTime.addingTimeInterval(12), calendar: cal)
        XCTAssertEqual(state.drinkFillLevel, 1.0, accuracy: 0.001)
        XCTAssertTrue(state.speechBubble?.contains("洋甘菊") == true)
    }

    // MARK: - 3. Multi-Agent Cat-Star Wisps Spawning & Hairclip Recall

    func testSubagentWispsSpawnFromToolCallsMultiSessionsAndRecallOnStop() {
        let (state, brain, bridge, tempDir) = makeIsolatedEnvironment()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        // Single session alone -> 0 wisps
        bridge.processPayload(AntigravityHookPayload(hookEventName: "PreInvocation", conversationId: "main"))
        XCTAssertTrue(state.live2dBridge.activeWisps.isEmpty)

        // `invoke_subagent` (`research` & `image-generator`) -> spawns cyan + pink wisps!
        bridge.processPayload(AntigravityHookPayload(
            hookEventName: "PostToolUse",
            conversationId: "main",
            toolCall: .init(
                id: "sub1",
                name: "invoke_subagent",
                args: ["TypeName": .string("research"), "Role": .string("Code Researcher")]
            )
        ))
        bridge.processPayload(AntigravityHookPayload(
            hookEventName: "PostToolUse",
            conversationId: "main",
            toolCall: .init(
                id: "sub2",
                name: "invoke_subagent",
                args: ["TypeName": .string("image-generator"), "Role": .string("Sprite Artist")]
            )
        ))
        XCTAssertEqual(state.live2dBridge.activeWisps.map(\.kind), [.researchCyan, .creativePink])

        // Second parallel session (`conversationId: "parallel-2"`) adds a 3rd wisp (capped cleanly at 3)
        bridge.processPayload(AntigravityHookPayload(
            hookEventName: "PostToolUse",
            conversationId: "parallel-2",
            toolCall: .init(id: "cmd1", name: "run_command", args: nil)
        ))
        XCTAssertEqual(state.live2dBridge.activeWisps.count, 3)

        // Stopping sessions recalls & clears wisps
        bridge.processPayload(AntigravityHookPayload(hookEventName: "Stop", conversationId: "parallel-2", fullyIdle: true))
        bridge.processPayload(AntigravityHookPayload(hookEventName: "Stop", conversationId: "main", fullyIdle: true))
        XCTAssertTrue(state.live2dBridge.activeWisps.isEmpty)
    }

    // MARK: - 4. Drag-and-Drop Purifier & Antigravity Diagnostic Prompt Formatter

    func testDropPayloadAnalyzerJSONPrettyPrintANSIStripAndMarkdownFileLinks() {
        // 1. Minified JSON -> sorted pretty JSON
        let messyJSON = #"{"z":true,"a":{"name":"Hakimi","stars":5}}"#
        let jsonOffer = DropPayloadAnalyzer.analyzeText(messyJSON, workspacePath: "/Users/dev/KeyboardPet")
        XCTAssertEqual(jsonOffer?.kind, .jsonPayload)
        XCTAssertTrue(jsonOffer?.purifiedClipboardText.contains("\n  \"a\"") == true)
        XCTAssertTrue(jsonOffer?.antigravityPromptText.contains("```json") == true)

        // 2. ANSI colored error stacktrace -> clean stripped text & error triage prompt
        let ansiError = "\u{001B}[31;1merror: fatal crash in shader\u{001B}[0m\r\n\n\n\n  at Live2D.swift:120"
        let errOffer = DropPayloadAnalyzer.analyzeText(ansiError)
        XCTAssertEqual(errOffer?.kind, .ansiOrErrorLog)
        XCTAssertFalse(errOffer?.purifiedClipboardText.contains("\u{001B}") ?? true)
        XCTAssertEqual(errOffer?.purifiedClipboardText, "error: fatal crash in shader\n\n  at Live2D.swift:120")
        XCTAssertTrue(errOffer?.antigravityPromptText.contains("排查以下报错") == true)

        // 3. File URLs -> clickable Markdown file:// links
        let urls = [URL(fileURLWithPath: "/Users/dev/KeyboardPet/Sources/Main.swift")]
        let fileOffer = DropPayloadAnalyzer.analyzeFileURLs(urls)
        XCTAssertEqual(fileOffer?.kind, .fileLinks(count: 1))
        XCTAssertEqual(fileOffer?.purifiedClipboardText, "[Main.swift](file:///Users/dev/KeyboardPet/Sources/Main.swift)")
    }

    func testSynchronousPasteboardExtractionAndAppKitIslandDragDestinationEndToEnd() throws {
        let (state, brain, _, tempDir) = makeIsolatedEnvironment()
        let monitor = GlobalTypingMonitor()
        let controller = DesktopIslandController(
            state: state,
            brain: brain,
            typingMonitor: monitor,
            onOpenPopover: {},
            onQuitApp: {}
        )
        defer {
            controller.panel.close()
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        controller.dragContainerView.layoutSubtreeIfNeeded()
        // Verify NSHostingView subview does not hijack registeredDraggedTypes away from IslandDragDestinationView
        for sub in controller.dragContainerView.subviews {
            XCTAssertTrue(
                sub.registeredDraggedTypes.isEmpty,
                "Child hosting view must not intercept CoreDrag types: \(sub.registeredDraggedTypes)"
            )
        }
        XCTAssertFalse(controller.dragContainerView.registeredDraggedTypes.isEmpty)

        // 1. Test Finder APFS file-reference URL (`file:///.file/id=...`) on NSPasteboard!
        let sampleFile = tempDir.appendingPathComponent("verify_mxfp8.py")
        try "print('ok')\n".write(to: sampleFile, atomically: true, encoding: .utf8)
        let fileRefNSURL = (sampleFile as NSURL).fileReferenceURL() as NSURL? ?? (sampleFile as NSURL)

        let pbFile = NSPasteboard.withUniqueName()
        pbFile.clearContents()
        pbFile.writeObjects([fileRefNSURL])

        let extractedFileOffer = DropPayloadAnalyzer.extractAndAnalyze(from: pbFile)
        XCTAssertEqual(extractedFileOffer?.kind, .fileLinks(count: 1))
        XCTAssertEqual(extractedFileOffer?.shortSummary, "verify_mxfp8.py")
        XCTAssertTrue(extractedFileOffer?.purifiedClipboardText.contains("verify_mxfp8.py](file://") == true)
        XCTAssertFalse(extractedFileOffer?.purifiedClipboardText.contains("/.file/id=") ?? true)

        // 2. Test JSON string on NSPasteboard via IslandDragDestinationView.performDragOperation!
        final class StubDragInfo: NSObject, NSDraggingInfo {
            let pb: NSPasteboard
            let win: NSWindow
            init(pb: NSPasteboard, win: NSWindow) { self.pb = pb; self.win = win }
            var draggingDestinationWindow: NSWindow? { win }
            var draggingSourceOperationMask: NSDragOperation { .copy }
            var draggingLocation: NSPoint { NSPoint(x: 110, y: 110) }
            var draggedImageLocation: NSPoint { NSPoint(x: 110, y: 110) }
            var draggedImage: NSImage? { nil }
            var draggingPasteboard: NSPasteboard { pb }
            var draggingSource: Any? { nil }
            var draggingSequenceNumber: Int { 42 }
            func slideDraggedImage(to screenPoint: NSPoint) {}
            var animatesToDestination: Bool = false
            var draggingFormation: NSDraggingFormation = .default
            var numberOfValidItemsForDrop: Int = 1
            func enumerateDraggingItems(
                options enumOpts: NSDraggingItemEnumerationOptions = [],
                for view: NSView?,
                classes classArray: [AnyClass],
                searchOptions searchOpts: [NSPasteboard.ReadingOptionKey: Any] = [:],
                using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
            ) {}
            var springLoadingHighlight: NSSpringLoadingHighlight { .none }
            func resetSpringLoading() {}
        }

        let pbJSON = NSPasteboard.withUniqueName()
        pbJSON.clearContents()
        pbJSON.setString(#"{"status":"ok","code":200}"#, forType: .string)

        let dragInfo = StubDragInfo(pb: pbJSON, win: controller.panel)
        XCTAssertEqual(controller.dragContainerView.draggingEntered(dragInfo), .copy)
        XCTAssertTrue(controller.dragContainerView.performDragOperation(dragInfo))

        // Pump main queue so the deferred zero-reentrancy UI callback delivers `pendingDropOffer` to `GameState`
        let exp = expectation(description: "Deferred drop offer delivered")
        DispatchQueue.main.async {
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.0)

        XCTAssertFalse(state.isDropTargeted)
        XCTAssertEqual(state.pendingDropOffer?.kind, .jsonPayload)
        XCTAssertEqual(state.pendingDropOffer?.kind.purifyButtonTitle, "✦ 美化 JSON")
    }

    func testEveryNewV13FeatureTriggersItsDedicatedSignatureMotion() {
        let (state, brain, bridge, tempDir) = makeIsolatedEnvironment()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        // 1. Validate mathematical smoothness & safe bounds of all 9 signature motion curves
        for kind in SignatureMotionKind.allCases {
            let start = Live2DPetMetalView.Coordinator.evaluateSignatureMotion(kind, elapsed: 0)
            let end = Live2DPetMetalView.Coordinator.evaluateSignatureMotion(kind, elapsed: kind.duration)
            XCTAssertLessThan(abs(start.headTiltOffset), 0.002, "\(kind) must ramp in smoothly from 0")
            XCTAssertLessThan(abs(end.headTiltOffset), 0.002, "\(kind) must settle cleanly back to 0")

            for frac in [Float(0.15), 0.35, 0.55, 0.80] {
                let sample = Live2DPetMetalView.Coordinator.evaluateSignatureMotion(kind, elapsed: kind.duration * frac)
                XCTAssertTrue(sample.headTiltOffset.isFinite && abs(sample.headTiltOffset) <= 0.085)
                XCTAssertTrue(sample.verticalOffset.isFinite && abs(sample.verticalOffset) <= 0.010)
                if let look = sample.lookOverride {
                    XCTAssertTrue(abs(look.x) <= 1.0 && abs(look.y) <= 1.0)
                }
            }
        }

        // 2. Subagent summon & recall
        bridge.processPayload(AntigravityHookPayload(
            hookEventName: "PostToolUse",
            conversationId: "main",
            toolCall: .init(id: "s1", name: "invoke_subagent", args: ["TypeName": .string("research")])
        ))
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .subagentSummon)

        _ = state.removeAntigravitySession(id: "main")
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .subagentRecall)

        // 3. Tool error startle & completion victory cheer
        bridge.processPayload(AntigravityHookPayload(
            hookEventName: "PostToolUse",
            conversationId: "main",
            toolCall: .init(id: "c1", name: "run_command", args: nil),
            error: "exit status 1"
        ))
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .holoGlitchStartle)

        bridge.processPayload(AntigravityHookPayload(
            hookEventName: "Stop",
            conversationId: "main",
            terminationReason: "NO_TOOL_CALL",
            fullyIdle: true
        ))
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .holoVictoryCheer)

        // 4. Living mug refill savor
        state.handleCozyMugClick()
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .drinkRefillSavor)

        // 5. Drag hover anticipation -> receive inspect -> purify magic burst
        state.setDropTargeted(true)
        XCTAssertTrue(state.live2dBridge.isDropHoverAnticipating)
        state.setDropTargeted(false)
        XCTAssertFalse(state.live2dBridge.isDropHoverAnticipating)

        let offer = DropPayloadAnalyzer.analyzeText(#"{"ok":true}"#)!
        state.presentDropOffer(offer)
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .dropReceivedInspect)

        state.starlightParticles.removeAll()
        state.executeDropPurifyCopy()
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .dropMagicPurify)
        XCTAssertEqual(state.starlightParticles.count, 6)
    }

    func testBackgroundTaskLaunchAnimationAndFullyIdleFalseSentinelWatch() throws {
        let (state, brain, bridge, tempDir) = makeIsolatedEnvironment()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        // 1. Background `run_command` (`IsDaemon: true` or `WaitMsBeforeAsync <= 1000`) triggers `.backgroundTaskLaunch`!
        let daemonJSON = #"{"hookEventName":"PostToolUse","conversationId":"bg1","workspacePaths":["/tmp/Pet"],"toolCall":{"id":"t1","name":"run_command","args":{"IsDaemon":true,"WaitMsBeforeAsync":500,"toolSummary":"Dev server startup"}}}"#
        let daemonPayload = try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(daemonJSON.utf8))
        bridge.processPayload(daemonPayload)

        XCTAssertEqual(state.agyActivity, .backgroundTask(label: "Dev server sta…"))
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .backgroundTaskLaunch)
        XCTAssertEqual(state.live2dBridge.currentHoloMode, .terminalMatrix)
        XCTAssertTrue(state.live2dBridge.activeWisps.contains(where: { $0.kind == .browserAmber }))
        XCTAssertGreaterThanOrEqual(state.starlightParticles.count, 6)

        // 2. `Stop` with `fullyIdle: false` on a normal turn transitions cleanly into background sentinel watch!
        state.clearAllAntigravitySessions()
        state.starlightParticles.removeAll()
        bridge.processPayload(AntigravityHookPayload(
            hookEventName: "PreInvocation",
            conversationId: "bg2",
            workspacePaths: ["/tmp/Pet"]
        ))
        bridge.processPayload(AntigravityHookPayload(
            hookEventName: "Stop",
            conversationId: "bg2",
            terminationReason: "NO_TOOL_CALL",
            fullyIdle: false
        ))
        XCTAssertEqual(state.agyActivity, .backgroundTask(label: "后台任务巡航"))
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .backgroundTaskLaunch)

        // 3. Final `Stop` with `fullyIdle: true` completes the background task with victory cheer!
        bridge.processPayload(AntigravityHookPayload(
            hookEventName: "Stop",
            conversationId: "bg2",
            terminationReason: "NO_TOOL_CALL",
            fullyIdle: true
        ))
        XCTAssertEqual(state.agyActivity, .idle)
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .holoVictoryCheer)
    }

    func testOpacityPercentageClampingPersistenceAndProminentWellnessAlerts() throws {
        let (state, brain, _, tempDir) = makeIsolatedEnvironment()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        // 1. Legacy save without `widgetOpacityPercent` / `clickThroughOpacityPercent` defaults cleanly (`100%` normal, `78%` click-through)
        let legacyData = Data(#"{"totalKeystrokes":12}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(SavePayload.self, from: legacyData)
        XCTAssertEqual(decodedLegacy.widgetOpacityPercent, 100)
        XCTAssertEqual(decodedLegacy.clickThroughOpacityPercent, 78)

        // 2. Independent Clamping `[25...100]` & effective opacity switching between Normal vs Click-Through modes!
        state.setWidgetOpacityPercent(5)
        XCTAssertEqual(state.save.widgetOpacityPercent, 25)
        XCTAssertEqual(state.effectiveWidgetOpacity, 0.25, accuracy: 0.001)

        state.setWidgetOpacityPercent(180)
        XCTAssertEqual(state.save.widgetOpacityPercent, 100)
        state.setWidgetOpacityPercent(92)
        XCTAssertEqual(state.effectiveWidgetOpacity, 0.92, accuracy: 0.001)

        // Adjusting click-through opacity MUST NOT overwrite normal opacity, and takes exact effect when click-through is ON!
        state.setClickThroughOpacityPercent(10)
        XCTAssertEqual(state.save.clickThroughOpacityPercent, 25)
        XCTAssertEqual(state.save.widgetOpacityPercent, 92)
        state.setClickThroughOpacityPercent(200)
        XCTAssertEqual(state.save.clickThroughOpacityPercent, 100)
        state.setClickThroughOpacityPercent(42)
        XCTAssertEqual(state.effectiveWidgetOpacity, 0.92, accuracy: 0.001, "While click-through is OFF, normal opacity stays active")

        state.save.clickThroughLocked = true
        XCTAssertEqual(state.effectiveWidgetOpacity, 0.42, accuracy: 0.001, "While click-through is ON, independent click-through opacity takes exact effect")
        state.setClickThroughOpacityPercent(64)
        XCTAssertEqual(state.effectiveWidgetOpacity, 0.64, accuracy: 0.001)
        XCTAssertEqual(state.save.widgetOpacityPercent, 92)
        state.save.clickThroughLocked = false
        XCTAssertEqual(state.effectiveWidgetOpacity, 0.92, accuracy: 0.001)

        // 2b. Verify DesktopIslandController syncs NSPanel.alphaValue and ignoresMouseEvents independently in both modes!
        let monitor = GlobalTypingMonitor()
        let controller = DesktopIslandController(
            state: state,
            brain: brain,
            typingMonitor: monitor,
            onOpenPopover: {},
            onQuitApp: {}
        )
        defer { controller.panel.close() }
        XCTAssertFalse(controller.panel.ignoresMouseEvents)
        XCTAssertEqual(Double(controller.panel.alphaValue), 0.92, accuracy: 0.01)

        state.setWidgetOpacityPercent(84)
        XCTAssertEqual(Double(controller.panel.alphaValue), 0.84, accuracy: 0.01)

        state.save.clickThroughLocked = true
        XCTAssertTrue(controller.panel.ignoresMouseEvents)
        state.setClickThroughOpacityPercent(38)
        XCTAssertEqual(Double(controller.panel.alphaValue), 0.38, accuracy: 0.01)
        XCTAssertEqual(state.save.widgetOpacityPercent, 84)

        // 2c. Regression check for @Published willSet Option-peek inversion bug:
        // Holding Option MUST unlock immediately (not on release!), and releasing MUST re-lock immediately!
        controller.handleOptionModifierFlags(.option)
        XCTAssertTrue(state.isOptionPeekActive)
        XCTAssertFalse(controller.panel.ignoresMouseEvents, "Pressing Option while click-through locked must IMMEDIATELY unlock mouse events")
        XCTAssertFalse(controller.dragContainerView.isClickThroughEnabled)

        controller.handleOptionModifierFlags([])
        XCTAssertFalse(state.isOptionPeekActive)
        XCTAssertTrue(controller.panel.ignoresMouseEvents, "Releasing Option must IMMEDIATELY restore click-through lock")
        XCTAssertTrue(controller.dragContainerView.isClickThroughEnabled)

        // Second consecutive hold & release cycle must NOT invert!
        controller.handleOptionModifierFlags(.option)
        XCTAssertFalse(controller.panel.ignoresMouseEvents, "Second Option hold must unlock again, never invert")
        // Pressing Option + Command shortcut must NOT keep peek unlocked
        controller.handleOptionModifierFlags([.option, .command])
        XCTAssertTrue(controller.panel.ignoresMouseEvents, "Option+Command shortcut must restore click-through")
        controller.handleOptionModifierFlags([])
        XCTAssertTrue(controller.panel.ignoresMouseEvents)

        state.save.clickThroughLocked = false
        XCTAssertFalse(controller.panel.ignoresMouseEvents)
        state.setWidgetOpacityPercent(88)
        XCTAssertEqual(Double(controller.panel.alphaValue), 0.88, accuracy: 0.01)

        // 2d. Verify ClickThroughHintTracker detects frequent clicks, hover re-entries & petting strokes probabilistically with cooldown!
        let charRect = CGRect(x: 1000, y: 100, width: 160, height: 180)
        let inside = NSPoint(x: 1080, y: 190)
        let outsideSky = NSPoint(x: 1080, y: 310) // Empty headroom above head must NOT trigger

        var tracker = ClickThroughHintTracker()
        // Clicking empty sky above head never triggers
        XCTAssertFalse(tracker.recordClick(at: outsideSky, characterRect: charRect, now: 10.0, roll: { 0.0 }))
        XCTAssertFalse(tracker.recordClick(at: outsideSky, characterRect: charRect, now: 10.4, roll: { 0.0 }))
        XCTAssertFalse(tracker.recordClick(at: outsideSky, characterRect: charRect, now: 10.8, roll: { 0.0 }))

        // 3 clicks on Gemimi within 3.5s -> triggers when probability roll passes
        XCTAssertFalse(tracker.recordClick(at: inside, characterRect: charRect, now: 20.0, roll: { 0.1 }))
        XCTAssertFalse(tracker.recordClick(at: inside, characterRect: charRect, now: 20.5, roll: { 0.1 }))
        XCTAssertTrue(tracker.recordClick(at: inside, characterRect: charRect, now: 21.0, roll: { 0.1 }), "3 clicks over Gemimi should trigger hint when roll < clickProbability")

        // Immediate burst during 45s cooldown must NOT spam
        XCTAssertFalse(tracker.recordClick(at: inside, characterRect: charRect, now: 25.0, roll: { 0.0 }))
        XCTAssertFalse(tracker.recordClick(at: inside, characterRect: charRect, now: 25.3, roll: { 0.0 }))
        XCTAssertFalse(tracker.recordClick(at: inside, characterRect: charRect, now: 25.6, roll: { 0.0 }), "Cooldown must suppress repeated hints")

        // After cooldown: probabilistic miss applies backoff without locking out for 45s
        XCTAssertFalse(tracker.recordClick(at: inside, characterRect: charRect, now: 70.0, roll: { 0.99 }))
        XCTAssertFalse(tracker.recordClick(at: inside, characterRect: charRect, now: 70.3, roll: { 0.99 }))
        XCTAssertFalse(tracker.recordClick(at: inside, characterRect: charRect, now: 70.6, roll: { 0.99 }), "Roll above probability must skip cleanly")

        // Repeated hover entries onto Gemimi (>=3 in 6s) after miss backoff -> triggers hint
        var hoverTracker = ClickThroughHintTracker()
        XCTAssertFalse(hoverTracker.recordMouseMove(at: outsideSky, characterRect: charRect, now: 1.0, roll: { 0.1 }))
        XCTAssertFalse(hoverTracker.recordMouseMove(at: inside, characterRect: charRect, now: 1.2, roll: { 0.1 }))
        XCTAssertFalse(hoverTracker.recordMouseMove(at: outsideSky, characterRect: charRect, now: 1.4, roll: { 0.1 }))
        XCTAssertFalse(hoverTracker.recordMouseMove(at: inside, characterRect: charRect, now: 1.6, roll: { 0.1 }))
        XCTAssertFalse(hoverTracker.recordMouseMove(at: outsideSky, characterRect: charRect, now: 1.8, roll: { 0.1 }))
        XCTAssertTrue(hoverTracker.recordMouseMove(at: inside, characterRect: charRect, now: 2.0, roll: { 0.1 }), "3 hover re-entries over Gemimi should trigger hint")

        // Back-and-forth petting strokes inside silhouette -> triggers hint
        var strokeTracker = ClickThroughHintTracker()
        XCTAssertFalse(strokeTracker.recordMouseMove(at: NSPoint(x: 1030, y: 190), characterRect: charRect, now: 1.0, roll: { 0.1 }))
        XCTAssertFalse(strokeTracker.recordMouseMove(at: NSPoint(x: 1070, y: 190), characterRect: charRect, now: 1.2, roll: { 0.1 }))
        XCTAssertFalse(strokeTracker.recordMouseMove(at: NSPoint(x: 1030, y: 190), characterRect: charRect, now: 1.4, roll: { 0.1 }))
        XCTAssertFalse(strokeTracker.recordMouseMove(at: NSPoint(x: 1070, y: 190), characterRect: charRect, now: 1.6, roll: { 0.1 }))
        XCTAssertTrue(strokeTracker.recordMouseMove(at: NSPoint(x: 1030, y: 190), characterRect: charRect, now: 1.8, roll: { 0.1 }), "Back-and-forth petting strokes in click-through mode should trigger hint")

        // Every hint line must mention Option + menu/click-through and stay concise for 2-line speech cloud
        XCTAssertGreaterThanOrEqual(DialogueBank.clickThroughHintLines.count, 4)
        for line in DialogueBank.clickThroughHintLines {
            XCTAssertTrue(line.contains("Option"), "Hint must mention Option key: \(line)")
            XCTAssertTrue(line.contains("菜单"), "Hint must mention menu bar option: \(line)")
            XCTAssertLessThanOrEqual(line.count, 32, "Hint should fit cleanly within 2-line speech cloud: \(line)")
        }
    }

    func testRichWorkGoalSubagentTelemetryAndMultiWorkspaceCarousel() throws {
        let (state, brain, bridge, tempDir) = makeIsolatedEnvironment()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        // 1. Clean goal summarization strips mentions, markdown syntax, and collapses lines
        let rawGoal = "@[Quote]\n## **优化 AI 状态卡片**与多工作区轮播逻辑\n更多细节第二行"
        let summarized = AntigravityBridgeService.summarizeGoalText(rawGoal, maxLength: 18)
        XCTAssertEqual(summarized, "优化 AI 状态卡片与多工作区轮播逻…")

        // 2. Workspace A with `lastUserInput`, `update_focus`, and `invoke_subagent` (`Role` + `Prompt`)
        let wsAJSON = #"{"hookEventName":"PreInvocation","conversationId":"ws-a","workspacePaths":["/tmp/AlphaApp"],"lastUserInput":"重构认证流并补齐单测"}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(wsAJSON.utf8)))
        XCTAssertEqual(state.activeSessions["ws-a"]?.workGoal, "重构认证流并补齐单测")
        XCTAssertEqual(state.activeSessions["ws-a"]?.primaryGoalText, "重构认证流并补齐单测")

        let focusJSON = #"{"hookEventName":"PostToolUse","conversationId":"ws-a","workspacePaths":["/tmp/AlphaApp"],"toolCall":{"id":"f1","name":"update_focus","args":{"focus":"Inspecting OAuth refresh race"}}}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(focusJSON.utf8)))
        XCTAssertEqual(state.activeSessions["ws-a"]?.primaryGoalText, "Inspecting OAuth refresh r…")

        let subJSON = #"{"hookEventName":"PostToolUse","conversationId":"ws-a","workspacePaths":["/tmp/AlphaApp"],"toolCall":{"id":"s1","name":"invoke_subagent","args":{"TypeName":"research","Role":"Auth Auditor","Prompt":"Check token expiry handling across middleware"}}}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(subJSON.utf8)))
        XCTAssertEqual(state.activeSessions["ws-a"]?.subagents.count, 1)
        XCTAssertEqual(state.activeSessions["ws-a"]?.subagents.first?.role, "Auth Auditor")
        XCTAssertEqual(state.activeSessions["ws-a"]?.subagents.first?.goal, "Check token expiry han…")

        // 3. Add Workspace B -> stable alphabetical ordering (`AlphaApp` -> `BetaService`) & calm 15s auto-carousel rotation!
        let wsBJSON = #"{"hookEventName":"PreInvocation","conversationId":"ws-b","workspacePaths":["/tmp/BetaService"],"lastUserInput":"排查支付回调超时"}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(wsBJSON.utf8)))
        XCTAssertEqual(state.orderedActiveSessions.map(\.workspace), ["AlphaApp", "BetaService"])
        XCTAssertEqual(state.displayedSession?.workspace, "AlphaApp")

        let t0 = Date()
        // Short step (5s) must NOT rotate prematurely (avoid stealing attention!)
        brain.step(dt: 5.0, now: t0)
        XCTAssertEqual(state.displayedSession?.workspace, "AlphaApp")

        // Hovering pauses rotation even across a full 16s span
        state.isCarouselHoverPaused = true
        brain.step(dt: 16.0, now: t0.addingTimeInterval(5.0))
        XCTAssertEqual(state.displayedSession?.workspace, "AlphaApp")
        state.isCarouselHoverPaused = false

        // Once 15s accumulates unpaused, carousel calmly advances to `BetaService`
        brain.step(dt: 10.2, now: t0.addingTimeInterval(15.2))
        XCTAssertEqual(state.displayedSession?.workspace, "BetaService")
        XCTAssertEqual(state.displayedSession?.primaryGoalText, "排查支付回调超时")

        // 4. Manual select holds chosen workspace for 25s & Stop on one workspace safely wraps index to remaining workspace
        state.selectSessionInCarousel(id: "ws-a", now: t0)
        XCTAssertEqual(state.displayedSession?.workspace, "AlphaApp")
        brain.step(dt: 16.0, now: t0.addingTimeInterval(10.0)) // Still within 25s manual hold window!
        XCTAssertEqual(state.displayedSession?.workspace, "AlphaApp")

        bridge.processPayload(AntigravityHookPayload(hookEventName: "Stop", conversationId: "ws-a", fullyIdle: true))
        XCTAssertEqual(state.orderedActiveSessions.count, 1)
        XCTAssertEqual(state.displayedSession?.workspace, "BetaService")
    }
}
