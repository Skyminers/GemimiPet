import AppKit
import Metal
import SQLite3
import SwiftUI
import XCTest
@testable import GemimiPet

@MainActor
final class AntigravityModesAndMultiSessionV16Tests: XCTestCase {

    override func setUp() {
        super.setUp()
        let app = NSApplication.shared
        if app.activationPolicy() == .prohibited {
            app.setActivationPolicy(.accessory)
        }
    }

    private func makeIsolatedEnv() -> (GameState, GardenerBrain, AntigravityBridgeService, URL) {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_v16_test_\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let saveURL = tempDir.appendingPathComponent("save.json")
        let state = GameState(saveFileURL: saveURL, loadExisting: false)
        let brain = GardenerBrain(state: state)
        let bridge = AntigravityBridgeService(state: state, brain: brain, baseDirectoryURL: tempDir)
        return (state, brain, bridge, tempDir)
    }

    // MARK: - 1. Slash-Command Mode Detection & Goal Cleaning

    func testSlashCommandModeDetectionAndCleanGoalStripping() {
        XCTAssertEqual(AntigravityBridgeService.detectWorkMode(fromUserInput: "/swarm 拆分重构渲染与测试"), .swarm)
        XCTAssertEqual(AntigravityBridgeService.detectWorkMode(fromUserInput: "/teamwork 并行优化模块"), .swarm)
        XCTAssertEqual(AntigravityBridgeService.detectWorkMode(fromUserInput: "/boost 深度排查 Metal 性能瓶颈"), .boost)
        XCTAssertEqual(AntigravityBridgeService.detectWorkMode(fromUserInput: "/plan 设计多会话并发架构"), .plan)
        XCTAssertEqual(AntigravityBridgeService.detectWorkMode(fromUserInput: "/grill-me 梳理交互细节"), .plan)
        XCTAssertEqual(AntigravityBridgeService.detectWorkMode(fromUserInput: "/goal 过夜跑完所有基准"), .goal)
        XCTAssertEqual(AntigravityBridgeService.detectWorkMode(fromUserInput: "/browser 打开页面核对布局"), .browser)
        XCTAssertNil(AntigravityBridgeService.detectWorkMode(fromUserInput: "修改 /plan/notes.md 里的排版"))
        XCTAssertNil(AntigravityBridgeService.detectWorkMode(fromUserInput: "普通对话问题"))

        XCTAssertEqual(AntigravityBridgeService.summarizeGoalText("/swarm 拆分重构渲染与测试"), "拆分重构渲染与测试")
        XCTAssertEqual(AntigravityBridgeService.summarizeGoalText("/boost 深度排查 Metal 性能瓶颈"), "深度排查 Metal 性能瓶颈")
    }

    // MARK: - 2. Swarm Tool Lifecycle (`title`, `add` sharded tasks, `kill`, 6-Wisp Formation)

    func testSwarmModeToolLifecycleWorkersAndSixWispFormation() throws {
        let (state, brain, bridge, tempDir) = makeIsolatedEnv()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        // 1. `/swarm` PreInvocation launches Swarm mode + `.swarmFormationCommand` + `.swarmNetwork` holo!
        let preJSON = #"{"hookEventName":"PreInvocation","conversationId":"sw1","workspacePaths":["/tmp/GemimiPet"],"lastUserInput":"/swarm 并行打磨多模式与测试"}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(preJSON.utf8)))

        XCTAssertEqual(state.activeWorkMode, .swarm)
        XCTAssertEqual(state.live2dBridge.currentWorkMode, .swarm)
        XCTAssertEqual(state.live2dBridge.currentHoloMode, .swarmNetwork)
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .swarmFormationCommand)
        XCTAssertEqual(state.focusedSession?.workGoal, "并行打磨多模式与测试")

        // 2. `swarm title` captures official Swarm Title
        let titleJSON = #"{"hookEventName":"PostToolUse","conversationId":"sw1","workspacePaths":["/tmp/GemimiPet"],"toolCall":{"id":"t0","name":"swarm","args":{"action":"title","title":"v1.6 模式升级编队"}}}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(titleJSON.utf8)))
        XCTAssertEqual(state.focusedSession?.swarmTitle, "v1.6 模式升级编队")

        // 3. `swarm add` with 4 sharded tasks spawns 4 named workers & 4 orbiting wisps!
        let addJSON = #"{"hookEventName":"PostToolUse","conversationId":"sw1","workspacePaths":["/tmp/GemimiPet"],"toolCall":{"id":"t1","name":"swarm","args":{"action":"add","name":"coder","brief":"实现模块","tasks":["Metal 着色器","状态引擎","UI 卡片","单测校验"]}}}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(addJSON.utf8)))

        XCTAssertEqual(state.focusedSession?.subagents.count, 4)
        XCTAssertEqual(state.focusedSession?.subagents.map(\.role), ["coder-1", "coder-2", "coder-3", "coder-4"])
        XCTAssertEqual(state.live2dBridge.activeWisps.count, 4)
        XCTAssertEqual(state.live2dBridge.currentSwarmNodeCount, 4)

        // 4. `swarm kill` removes killed worker cleanly & recalls its wisp
        let killJSON = #"{"hookEventName":"PostToolUse","conversationId":"sw1","workspacePaths":["/tmp/GemimiPet"],"toolCall":{"id":"t2","name":"swarm","args":{"action":"kill","name":"coder-2"}}}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(killJSON.utf8)))

        XCTAssertEqual(state.focusedSession?.subagents.count, 3)
        XCTAssertFalse(state.focusedSession?.subagents.contains(where: { $0.role == "coder-2" }) ?? true)
        XCTAssertEqual(state.live2dBridge.activeWisps.count, 3)
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .subagentRecall)
    }

    // MARK: - 3. Boost Overdrive, Plan Step Checklist (`update_steps`), & Awaiting User (`ask_question`)

    func testBoostOverdrivePlanStepsAndAwaitingUserStates() throws {
        let (state, brain, bridge, tempDir) = makeIsolatedEnv()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        // 1. `/boost` triggers `.boostOverdriveEngage`, `.boostOverdrive` holo & starry expression!
        let boostJSON = #"{"hookEventName":"PreInvocation","conversationId":"b1","workspacePaths":["/tmp/KernelLab"],"lastUserInput":"/boost 极速优化矩阵核"}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(boostJSON.utf8)))

        XCTAssertEqual(state.activeWorkMode, .boost)
        XCTAssertEqual(state.live2dBridge.currentWorkMode, .boost)
        XCTAssertEqual(state.live2dBridge.currentHoloMode, .boostOverdrive)
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .boostOverdriveEngage)
        XCTAssertGreaterThanOrEqual(state.starlightParticles.count, 6)

        // Editing code in `/boost` keeps the sleek `.boostOverdrive` holo active
        let editJSON = #"{"hookEventName":"PostToolUse","conversationId":"b1","workspacePaths":["/tmp/KernelLab"],"toolCall":{"id":"e1","name":"edit_file","args":{"Path":"/tmp/KernelLab/Gemm.cu"}}}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(editJSON.utf8)))
        XCTAssertEqual(state.live2dBridge.currentHoloMode, .boostOverdrive)

        // 2. `update_steps` parses exact `completed/total` + active `in_progress` step title!
        let stepsJSON = #"{"hookEventName":"PostToolUse","conversationId":"b1","workspacePaths":["/tmp/KernelLab"],"toolCall":{"id":"s1","name":"update_steps","args":{"steps":[{"title":"排查热点","status":"done"},{"title":"向量化内循环","status":"done"},{"title":"验证数值精度","status":"in_progress"},{"title":"回归基准","status":"pending"}]}}}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(stepsJSON.utf8)))
        XCTAssertEqual(state.focusedSession?.stepProgress?.completed, 2)
        XCTAssertEqual(state.focusedSession?.stepProgress?.total, 4)
        XCTAssertEqual(state.focusedSession?.stepProgress?.currentTitle, "验证数值精度")
        XCTAssertEqual(state.focusedSession?.stepProgress?.badgeText, "2/4")

        // 3. `ask_question` switches to `.awaitingUser`, sets `currentIsAwaitingUser`, and politely pauses typing
        let askJSON = #"{"hookEventName":"PreToolUse","conversationId":"b1","workspacePaths":["/tmp/KernelLab"],"toolCall":{"id":"q1","name":"ask_question","args":{"questions":[{"question":"是否开启 FP8 融合路径？","options":["开启","保持 FP16"]}]}}}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(askJSON.utf8)))
        XCTAssertTrue(state.focusedSession?.isAwaitingUser == true)
        XCTAssertTrue(state.live2dBridge.currentIsAwaitingUser)
        if case let .awaitingUser(prompt) = state.agyActivity {
            XCTAssertEqual(prompt, "是否开启 FP8 融合路径？")
        } else {
            XCTFail("Expected .awaitingUser phase, got \(state.agyActivity)")
        }
    }

    // MARK: - 4. Multi-Session Concurrency World (Anti-Thrash Hysteresis, Urgent Preemption, Unified Focus & Satellites)

    func testMultiSessionConcurrencyAntiThrashUrgentPreemptionAndSatelliteWisps() throws {
        let (state, brain, bridge, tempDir) = makeIsolatedEnv()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        // Session A: `AlphaSwarm` in `/swarm` (Tier 3) with 2 workers
        let swA = #"{"hookEventName":"PreInvocation","conversationId":"s-alpha","workspacePaths":["/tmp/AlphaSwarm"],"lastUserInput":"/swarm 并发架构升级"}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(swA.utf8)))
        let swAAdd = #"{"hookEventName":"PostToolUse","conversationId":"s-alpha","workspacePaths":["/tmp/AlphaSwarm"],"toolCall":{"id":"a1","name":"swarm","args":{"action":"add","name":"eng","n":2,"brief":"模块改造"}}}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(swAAdd.utf8)))
        XCTAssertEqual(state.focusedSession?.id, "s-alpha")
        XCTAssertEqual(state.live2dBridge.currentWorkMode, .swarm)

        // Session B: `BetaBoost` starts in `/boost` (SAME Tier 3) -> MUST NOT hijack Gemimi away from AlphaSwarm (anti-thrash!)
        let bB = #"{"hookEventName":"PreInvocation","conversationId":"s-beta","workspacePaths":["/tmp/BetaBoost"],"lastUserInput":"/boost 加速推理管线"}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(bB.utf8)))
        XCTAssertEqual(state.focusedSession?.id, "s-alpha", "Same-tier concurrent session must NOT cause whiplash hijack!")
        XCTAssertEqual(state.activeSessionCount, 2)
        // Yet BetaBoost MUST materialize as an orbiting satellite wisp (`session:s-beta`) so user sees concurrent world!
        XCTAssertTrue(state.live2dBridge.activeWisps.contains(where: { $0.id == "session:s-beta" }))
        XCTAssertEqual(state.live2dBridge.currentConcurrentSessions, 2)

        // Session C: `GammaDocs` starts in `/plan` (Tier 2) -> stays calmly in background as 2nd satellite wisp
        let pC = #"{"hookEventName":"PreInvocation","conversationId":"s-gamma","workspacePaths":["/tmp/GammaDocs"],"lastUserInput":"/plan 整理发布文档"}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(pC.utf8)))
        XCTAssertEqual(state.focusedSession?.id, "s-alpha")
        XCTAssertEqual(state.activeSessionCount, 3)
        XCTAssertTrue(state.live2dBridge.activeWisps.contains(where: { $0.id == "session:s-gamma" }))

        // Manual click switches focus cleanly to `s-beta` -> BOTH displayed card AND Metal bridge morph to `.boost`!
        state.selectSessionInCarousel(id: "s-beta")
        XCTAssertEqual(state.focusedSession?.id, "s-beta")
        XCTAssertEqual(state.displayedSession?.id, "s-beta")
        XCTAssertEqual(state.activeWorkMode, .boost)
        XCTAssertEqual(state.live2dBridge.currentWorkMode, .boost)
        XCTAssertEqual(state.live2dBridge.currentHoloMode, .boostOverdrive)

        // Urgent Tier 4: Background `s-gamma` encounters an ERROR -> immediately preempts focus so user sees the alert!
        let errC = #"{"hookEventName":"PostToolUse","conversationId":"s-gamma","workspacePaths":["/tmp/GammaDocs"],"toolCall":{"id":"c1","name":"run_command"},"error":"exit status 1"}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(errC.utf8)))
        XCTAssertEqual(state.focusedSession?.id, "s-gamma", "Urgent error in background session must immediately surface focus!")
        XCTAssertTrue(state.focusedSession?.hasActiveError() == true)

        // Switching back to `s-beta` turns background errored `s-gamma` satellite wisp into `.urgentCoral`!
        state.selectSessionInCarousel(id: "s-beta")
        let gammaWisp = state.live2dBridge.activeWisps.first(where: { $0.id == "session:s-gamma" })
        XCTAssertEqual(gammaWisp?.kind, .urgentCoral, "Background errored session must render as urgentCoral alert satellite wisp")

        // Background `s-gamma` completes (`Stop`) -> `s-beta` remains peacefully focused with `.boost` intact!
        let stopC = #"{"hookEventName":"Stop","conversationId":"s-gamma","workspacePaths":["/tmp/GammaDocs"],"terminationReason":"NO_TOOL_CALL","fullyIdle":true}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(stopC.utf8)))
        XCTAssertEqual(state.activeSessionCount, 2)
        XCTAssertEqual(state.focusedSession?.id, "s-beta", "Completing a background session must keep focused session undisturbed")
        XCTAssertEqual(state.live2dBridge.currentWorkMode, .boost)
        XCTAssertTrue(state.speechBubble?.contains("GammaDocs") == true)
    }

    // MARK: - 5. Real Metal GPU Visual Proof Sheet (All 6 Modes) & Multi-Session Constellation Card Proof

    func testNewModeSignatureMotionsSmoothnessAndVisualProofSheets() throws {
        // Verify new signature motions stay strictly C1-smooth and settle at 0 vertical offset
        for kind in [SignatureMotionKind.swarmFormationCommand, .boostOverdriveEngage] {
            let steps = 60
            var prev = Live2DPetMetalView.Coordinator.evaluateSignatureMotion(kind, elapsed: 0)
            for step in 1...steps {
                let t = kind.duration * Float(step) / Float(steps)
                let cur = Live2DPetMetalView.Coordinator.evaluateSignatureMotion(kind, elapsed: t)
                XCTAssertLessThan(abs(cur.headTiltOffset - prev.headTiltOffset), 0.015)
                XCTAssertLessThan(abs(cur.verticalOffset - prev.verticalOffset), 0.0035)
                prev = cur
            }
            XCTAssertEqual(prev.verticalOffset, 0.0, accuracy: 0.001)
        }

        // 1. Optional Metal GPU 6-Mode Visual Proof Sheet (`Normal | Swarm 6-Wisp | Boost Overdrive | Plan Blueprint | Goal Watch | Error Alert`)
        let coord = Live2DPetMetalView.Coordinator()
        if coord.device != nil {
            XCTAssertTrue(coord.isPipelineValid, "Upgraded v1.6 Metal shader with 6 wisps & mode HUDs must compile cleanly")

            if ProcessInfo.processInfo.environment["GEMIMI_DUMP_GPU_PROOFS"] == "1" {
                let outDir = ProcessInfo.processInfo.environment["GEMIMI_PROOF_DIR"]
                    ?? FileManager.default.temporaryDirectory.path
                try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

                let bg = MTLClearColorMake(0.11, 0.10, 0.18, 1.0)
                let size = 420
                let frames: [CGImage?] = [
                    coord.renderOffscreenProofCGImage(size: size, expression: .curiousFocus, time: 1.1, overrideHoloMode: .fileInspector, overrideWorkMode: .normal, overrideWisps: [.researchCyan], bgColor: bg),
                    coord.renderOffscreenProofCGImage(size: size, expression: .starryAwe, time: 1.4, overrideHoloMode: .swarmNetwork, overrideWorkMode: .swarm, overrideWisps: [.swarmGold, .researchCyan, .creativePink, .generalViolet, .browserAmber, .swarmGold], bgColor: bg),
                    coord.renderOffscreenProofCGImage(size: size, expression: .starryAwe, time: 1.7, overrideHoloMode: .boostOverdrive, overrideWorkMode: .boost, overrideWisps: [.researchCyan, .swarmGold], bgColor: bg),
                    coord.renderOffscreenProofCGImage(size: size, expression: .curiousPonder, time: 1.2, overrideHoloMode: .planBlueprint, overrideWorkMode: .plan, overrideWisps: [.generalViolet], bgColor: bg),
                    coord.renderOffscreenProofCGImage(size: size, expression: .gentleSmile, time: 1.5, overrideHoloMode: .deepAnalysis, overrideWorkMode: .goal, overrideWisps: [.browserAmber, .researchCyan], overrideIsAwaitingUser: true, bgColor: bg),
                    coord.renderOffscreenProofCGImage(size: size, expression: .softSurprised, time: 1.9, overrideHoloMode: .amberGlitch, overrideWorkMode: .normal, overrideWisps: [.urgentCoral, .browserAmber], bgColor: bg)
                ]
                let valid = frames.compactMap { $0 }
                XCTAssertEqual(valid.count, 6)
                let cols = 3, rows = 2
                let ctx = try XCTUnwrap(CGContext(
                    data: nil, width: size * cols, height: size * rows, bitsPerComponent: 8, bytesPerRow: size * cols * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ))
                for (i, cg) in valid.enumerated() {
                    let col = i % cols
                    let row = rows - 1 - (i / cols)
                    ctx.draw(cg, in: CGRect(x: col * size, y: row * size, width: size, height: size))
                }
                let rep = NSBitmapImageRep(cgImage: try XCTUnwrap(ctx.makeImage()))
                try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(
                    to: URL(fileURLWithPath: "\(outDir)/metal_v16_modes_6frame.png")
                )
            }
        }

        // 2. Render Minimalist Health Pill, Hover Swarm Radar, Chibi Cat-Star Familiars & 70%-Scale / 50%-Opacity Proofs!
        let (state, brain, _, tempDir) = makeIsolatedEnv()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }
        let monitor = GlobalTypingMonitor()
        let petView = TypingSpritePetView(
            state: state,
            brain: brain,
            typingMonitor: monitor,
            onOpenPopover: {},
            onQuitApp: {},
            onBeginDragWindow: {},
            onUpdateDragWindow: {},
            onEndDragWindow: {}
        )

        let now = Date()
        let swarmWorkers: [SubagentActivityDetail] = [
            SubagentActivityDetail(id: "w1", role: "fasg-v15", goal: "1.75x Hid27 certified!", kind: .swarmGold, status: .working, justSpokeUntil: now.addingTimeInterval(30), expiresAt: now.addingTimeInterval(60)),
            SubagentActivityDetail(id: "w2", role: "fft-v9", goal: "Push fft_conv past 77+", kind: .researchCyan, status: .working, expiresAt: now.addingTimeInterval(60)),
            SubagentActivityDetail(id: "w3", role: "kda-v13", goal: "Checkpoint saved cleanly", kind: .creativePink, status: .background, expiresAt: now.addingTimeInterval(60)),
            SubagentActivityDetail(id: "w4", role: "verifier", goal: "Ready for fft_v6 & sfa_v7", kind: .generalViolet, status: .waiting, expiresAt: now.addingTimeInterval(60)),
            SubagentActivityDetail(id: "w5", role: "monitor", goal: "PR9579 reboot alert!", kind: .browserAmber, status: .alert, expiresAt: now.addingTimeInterval(60))
        ]
        let boardPosts: [SwarmBoardEntry] = [
            SwarmBoardEntry(seq: 346, agent: "fasg-v15", summary: "CERTIFIED win — fasg_v10 1.75x Hid27!", kind: .breakthrough, timestamp: now.addingTimeInterval(-90)),
            SwarmBoardEntry(seq: 345, agent: "coordinator", summary: "PR9579 server rebooting, save checkpoints", kind: .urgent, timestamp: now.addingTimeInterval(-240))
        ]
        let s1 = AntigravitySessionSnapshot(
            id: "s1",
            workspace: "workspace",
            phase: .backgroundTask(label: "蜂群 · 3/5 运行"),
            workMode: .swarm,
            workGoal: "Rank-1 Optimization Swarm",
            swarmTitle: "Ascend 950PR Swarm",
            swarmGoalLine: "11 CERTIFIED wins today · Dual-account 8/10 slots active",
            swarmBoardRecent: boardPosts,
            swarmTotalAliveCount: 5,
            subagents: swarmWorkers,
            expiresAt: now.addingTimeInterval(60)
        )
        let s2 = AntigravitySessionSnapshot(
            id: "s2",
            workspace: "KernelLab",
            phase: .editingCode(fileName: "FlashAttn.cu"),
            workMode: .boost,
            workGoal: "极速优化矩阵核",
            stepProgress: AntigravityStepProgress(completed: 3, total: 5, currentTitle: "验证数值精度与延迟"),
            expiresAt: now.addingTimeInterval(60)
        )
        let ordered = [s1, s2]

        // Resting minimalist pill vs Expanded Hover Swarm Radar
        let pill1 = petView.opticalAntigravityTelemetryCard(session: s1, orderedSessions: ordered, currentIndex: 0, expanded: false).padding(10)
        let radar1 = petView.opticalAntigravityTelemetryCard(session: s1, orderedSessions: ordered, currentIndex: 0, expanded: true).padding(10)
        let pill2 = petView.opticalAntigravityTelemetryCard(session: s2, orderedSessions: ordered, currentIndex: 1, expanded: false).padding(10)

        let r1 = ImageRenderer(content: pill1); r1.scale = 2.0
        let r2 = ImageRenderer(content: radar1); r2.scale = 2.0
        let r3 = ImageRenderer(content: pill2); r3.scale = 2.0

        let cg1 = try XCTUnwrap(r1.cgImage)
        let cg2 = try XCTUnwrap(r2.cgImage)
        let cg3 = try XCTUnwrap(r3.cgImage)
        XCTAssertGreaterThan(cg1.width, 100)
        XCTAssertGreaterThan(cg2.height, cg1.height, "Expanded Hover Swarm Radar must be taller than resting minimalist health pill")
        XCTAssertGreaterThan(cg3.width, 100)

        // Verify the swarm status strip renders cleanly at 70% scale (spriteSize = 155, stageWidth = 254)
        let s70 = TypingSpritePetView.spriteSize(forScalePercent: 70)
        let w70 = TypingSpritePetView.widgetSize(forScalePercent: 70)
        let famView = SwarmFamiliarsView(
            familiars: swarmWorkers,
            workMode: .swarm,
            spriteSize: s70,
            stageWidth: w70.width,
            overrideTime: 1.4
        )
        let rFam = ImageRenderer(content: famView); rFam.scale = 2.0
        let cgFam = try XCTUnwrap(rFam.cgImage)
        XCTAssertGreaterThan(cgFam.width, 200)

        // Verify Menu Bar In-Place Swarm Radar renders cleanly inside fixed panel dimensions (0px window size jump!)
        state.activeSessions = ["s1": s1, "s2": s2]
        state.focusedSessionID = "s1"
        state.activeWorkMode = .swarm
        state.agyActivity = s1.phase
        let dash = NestDashboardView(
            state: state,
            typingMonitor: monitor,
            onResetPosition: {},
            onQuitApp: {},
            forceShowLaunchAtLoginForPreview: true,
            disableEntranceAnimationForPreview: true,
            initialShowSwarmRadar: true
        )
        let rDeck = ImageRenderer(content: dash); rDeck.scale = 2.0
        let cgDeckChecked = try XCTUnwrap(rDeck.cgImage)
        XCTAssertEqual(cgDeckChecked.width, Int(NestDashboardView.panelWidth * 2))
        XCTAssertEqual(cgDeckChecked.height, Int(NestDashboardView.panelHeight * 2))

        if ProcessInfo.processInfo.environment["GEMIMI_DUMP_UI_PROOFS"] == "1" {
            let outDir = ProcessInfo.processInfo.environment["GEMIMI_PROOF_DIR"]
                ?? FileManager.default.temporaryDirectory.path
            try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

            // Composite realistic 70%-Scale Desktop Stage Proof (4 panels: Swarm 100% | Swarm 50% Click-Through | Swarm Hover Radar | Boost 100%)
            let swarmCharCG = coord.renderOffscreenProofCGImage(size: Int(s70 * 2), expression: .starryAwe, time: 1.4, overrideHoloMode: .swarmNetwork, overrideWorkMode: .swarm, overrideWisps: [], bgColor: MTLClearColorMake(0, 0, 0, 0))
            let boostCharCG = coord.renderOffscreenProofCGImage(size: Int(s70 * 2), expression: .starryAwe, time: 1.7, overrideHoloMode: .boostOverdrive, overrideWorkMode: .boost, overrideWisps: [], bgColor: MTLClearColorMake(0, 0, 0, 0))

            let stageSwarmResting = ZStack(alignment: .bottom) {
                if let swarmCharCG {
                    Image(nsImage: NSImage(cgImage: swarmCharCG, size: NSSize(width: s70, height: s70)))
                        .resizable()
                        .frame(width: s70, height: s70)
                        .padding(.bottom, 4)
                }
                SwarmFamiliarsView(familiars: swarmWorkers, workMode: .swarm, spriteSize: s70, stageWidth: w70.width, overrideTime: 1.4)
                    .padding(.bottom, 4)
                petView.opticalAntigravityTelemetryCard(session: s1, orderedSessions: ordered, currentIndex: 0, expanded: false)
                    .padding(.bottom, s70 + 4)
            }
            .frame(width: w70.width, height: w70.height, alignment: .bottom)

            let stageSwarmHover = ZStack(alignment: .bottom) {
                if let swarmCharCG {
                    Image(nsImage: NSImage(cgImage: swarmCharCG, size: NSSize(width: s70, height: s70)))
                        .resizable()
                        .frame(width: s70, height: s70)
                        .padding(.bottom, 4)
                }
                SwarmFamiliarsView(familiars: swarmWorkers, workMode: .swarm, spriteSize: s70, stageWidth: w70.width, overrideTime: 1.4)
                    .padding(.bottom, 4)
                petView.opticalAntigravityTelemetryCard(session: s1, orderedSessions: ordered, currentIndex: 0, expanded: true)
                    .padding(.bottom, s70 + 4)
            }
            .frame(width: w70.width, height: w70.height, alignment: .bottom)

            let stageBoost = ZStack(alignment: .bottom) {
                if let boostCharCG {
                    Image(nsImage: NSImage(cgImage: boostCharCG, size: NSSize(width: s70, height: s70)))
                        .resizable()
                        .frame(width: s70, height: s70)
                        .padding(.bottom, 4)
                }
                SwarmFamiliarsView(familiars: [], workMode: .boost, spriteSize: s70, stageWidth: w70.width, overrideTime: 1.7)
                    .padding(.bottom, 4)
                petView.opticalAntigravityTelemetryCard(session: s2, orderedSessions: ordered, currentIndex: 1, expanded: false)
                    .padding(.bottom, s70 - 2)
            }
            .frame(width: w70.width, height: w70.height, alignment: .bottom)

            let proofBoard = HStack(alignment: .bottom, spacing: 18) {
                VStack(spacing: 6) {
                    Text("Swarm 70% · 平时态 (100%)").font(.system(size: 11, weight: .bold))
                    stageSwarmResting
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.94, green: 0.95, blue: 0.98)))
                }
                VStack(spacing: 6) {
                    Text("Swarm 70% · 穿透 50% 透明度").font(.system(size: 11, weight: .bold))
                    ZStack {
                        RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.96, green: 0.96, blue: 0.98))
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(0..<10, id: \.self) { i in
                                Text("func stepKernel_\(i)(buf: MTLBuffer) -> Int { return \(i * 16) }")
                                    .font(.system(size: 9, design: .monospaced))
                                    .foregroundStyle(Color.black.opacity(0.28))
                            }
                        }
                        .padding(12)
                        stageSwarmResting.opacity(0.50)
                    }
                    .frame(width: w70.width, height: w70.height)
                }
                VStack(spacing: 6) {
                    Text("Swarm 70% · 悬停雷达展开").font(.system(size: 11, weight: .bold))
                    stageSwarmHover
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.94, green: 0.95, blue: 0.98)))
                }
                VStack(spacing: 6) {
                    Text("Boost 70% · 超频护目镜").font(.system(size: 11, weight: .bold))
                    stageBoost
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.94, green: 0.95, blue: 0.98)))
                }
            }
            .padding(20)
            .background(Color.white)

            let rBoard = ImageRenderer(content: proofBoard); rBoard.scale = 2.0
            if let cgBoard = rBoard.cgImage {
                let rep = NSBitmapImageRep(cgImage: cgBoard)
                try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(
                    to: URL(fileURLWithPath: "\(outDir)/ui_v16_70pct_swarm_boost_proof.png")
                )
            }
            if let cgDeck = rDeck.cgImage {
                let rep = NSBitmapImageRep(cgImage: cgDeck)
                try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(
                    to: URL(fileURLWithPath: "\(outDir)/ui_v16_menubar_radar.png")
                )
            }
        }
    }

    // MARK: - 6. Live Read-Only SQLite + `members.json` + `plan.json` + `board.jsonl` Swarm Intelligence & Cleanup

    func testReadOnlySQLiteReconcilerDetectsAlreadyRunningSwarmWorkersAndCleansUpOnFinish() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_swarm_reconcile_\(UUID().uuidString)", isDirectory: true)
        let agyHome = tempDir.appendingPathComponent("antigravity", isDirectory: true)
        let supportDir = tempDir.appendingPathComponent("support", isDirectory: true)
        let swarmCID = "4ceddba7-353e-4c6b-a3c2-01da7e380bba"
        let petCID   = "e474b0d9-1f4d-4191-bdaa-ee5033ccce71"
        let swarmDir = agyHome
            .appendingPathComponent("brain/\(swarmCID)/.system_generated/swarm", isDirectory: true)
        try FileManager.default.createDirectory(at: swarmDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // 1. Write realistic `members.json`, `plan.json`, and initial historical `board.jsonl`
        let membersJSON = """
        {
          "title": "Ascend 950PR Optimization Swarm",
          "members": {
            "coordinator": {"role": "coordinator", "phase": "RUNNING", "killed": false, "conversation_id": "\(swarmCID)"},
            "mla-v9":      {"role": "worker", "phase": "RUNNING", "killed": false, "conversation_id": "worker-mla"},
            "sli-v12":     {"role": "worker", "phase": "RUNNING", "killed": false, "conversation_id": "worker-sli"},
            "sfa-v7":      {"role": "worker", "phase": "RUNNING", "killed": false, "conversation_id": "worker-sfa"},
            "old-fft":     {"role": "worker", "phase": "STOPPED", "killed": true,  "conversation_id": "worker-old"}
          }
        }
        """
        try membersJSON.write(to: swarmDir.appendingPathComponent("members.json"), atomically: true, encoding: .utf8)

        let planJSON = """
        {
          "goal": {
            "title": "Rank 1 across all ops",
            "line": "11 CERTIFIED wins today · Dual-account 8/10 slots active"
          },
          "threads": [
            {"id": "t-mla", "title": "MLA v9 (NPU 5)", "goal": "Smash 95+", "tasks": ["mla-v9"]}
          ],
          "tasks": {
            "mla-v9": "Optimize flash-mla L0C ring buffer",
            "sli-v12": "Fuse sli_v12 prologue vector pass",
            "sfa-v7": "Eliminate remaining cube==28 gates"
          }
        }
        """
        try planJSON.write(to: swarmDir.appendingPathComponent("plan.json"), atomically: true, encoding: .utf8)

        let localFmt = DateFormatter()
        localFmt.locale = Locale(identifier: "en_US_POSIX")
        localFmt.timeZone = .current
        localFmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let now = Date()
        let oldBoardLine = "{\"seq\":10,\"agent\":\"sli-v12\",\"text\":\"@coordinator Initial baseline complete\",\"time\":\"\(localFmt.string(from: now.addingTimeInterval(-3000)))\"}\n"
        let boardURL = swarmDir.appendingPathComponent("board.jsonl")
        try oldBoardLine.write(to: boardURL, atomically: true, encoding: .utf8)

        // 2. Populate realistic `conversation_summaries.db`:
        //    - coordinator parked IDLE+nfi=1
        //    - `mla-v9`: RUNNING -> `.working`
        //    - `sli-v12`: IDLE+nfi=1 -> `.background`
        //    - `sfa-v7`: IDLE+nfi=0 -> `.waiting` (must NOT fake "运行中"!)
        //    - concurrent `pet` session RUNNING
        let dbURL = agyHome.appendingPathComponent("conversation_summaries.db")
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(dbURL.path, &db), SQLITE_OK)
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let nowStr = fmt.string(from: now) + "+00:00"
        let coordStr = fmt.string(from: now.addingTimeInterval(-900)) + "+00:00"

        let setupSQL = """
        CREATE TABLE conversation_summaries (
            conversation_id text PRIMARY KEY,
            title text NOT NULL DEFAULT '',
            status text NOT NULL DEFAULT '',
            last_modified_time datetime NOT NULL,
            workspace_uris text NOT NULL,
            agent_name text NOT NULL DEFAULT '',
            parent_conversation_id text NOT NULL DEFAULT '',
            nesting_depth integer NOT NULL DEFAULT 0,
            not_fully_idle numeric NOT NULL DEFAULT 0,
            killed numeric NOT NULL DEFAULT 0
        );
        INSERT INTO conversation_summaries VALUES ('\(swarmCID)', 'CANN bench assistant', 'CASCADE_RUN_STATUS_IDLE', '\(coordStr)', '["file:///Users/dev/huawei/workspace"]', '', '', 0, 1, 0);
        INSERT INTO conversation_summaries VALUES ('worker-mla', '', 'CASCADE_RUN_STATUS_RUNNING', '\(nowStr)', '["file:///Users/dev/huawei/workspace"]', 'mla-v9', '\(swarmCID)', 1, 1, 0);
        INSERT INTO conversation_summaries VALUES ('worker-sli', '', 'CASCADE_RUN_STATUS_IDLE', '\(nowStr)', '["file:///Users/dev/huawei/workspace"]', 'sli-v12', '\(swarmCID)', 1, 1, 0);
        INSERT INTO conversation_summaries VALUES ('worker-sfa', '', 'CASCADE_RUN_STATUS_IDLE', '\(nowStr)', '["file:///Users/dev/huawei/workspace"]', 'sfa-v7', '\(swarmCID)', 1, 0, 0);
        INSERT INTO conversation_summaries VALUES ('\(petCID)', 'Gemimi Pet', 'CASCADE_RUN_STATUS_RUNNING', '\(nowStr)', '["file:///Users/dev/pet"]', '', '', 0, 1, 0);
        """
        XCTAssertEqual(sqlite3_exec(db, setupSQL, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)

        // 3. Initial reconcile: discovers Swarm, reads `plan.json` & true worker states, seeds `board.jsonl` WITHOUT spamming old messages!
        let saveURL = tempDir.appendingPathComponent("save.json")
        let state = GameState(saveFileURL: saveURL, loadExisting: false)
        let brain = GardenerBrain(state: state)
        let bridge = AntigravityBridgeService(
            state: state,
            brain: brain,
            baseDirectoryURL: supportDir,
            antigravityHomeURL: agyHome
        )
        defer {
            bridge.stop()
            brain.stop()
        }

        bridge.reconcileFromAntigravityStore(force: true, now: now)

        XCTAssertEqual(state.activeSessionCount, 2)
        let swarmSnap = try XCTUnwrap(state.activeSessions[swarmCID])
        XCTAssertEqual(swarmSnap.workMode, .swarm)
        XCTAssertEqual(swarmSnap.workspace, "workspace")
        XCTAssertEqual(swarmSnap.swarmGoalLine, "11 CERTIFIED wins today · Dual-account 8/10 slots active")
        XCTAssertEqual(swarmSnap.phase, .backgroundTask(label: "蜂群 · 2/3 运行"))
        XCTAssertEqual(swarmSnap.subagents.count, 3)
        XCTAssertNil(state.speechBubble, "Historical board messages must seed quietly on launch without spamming bubbles")

        let mla = try XCTUnwrap(swarmSnap.subagents.first(where: { $0.role == "mla-v9" }))
        let sli = try XCTUnwrap(swarmSnap.subagents.first(where: { $0.role == "sli-v12" }))
        let sfa = try XCTUnwrap(swarmSnap.subagents.first(where: { $0.role == "sfa-v7" }))
        XCTAssertEqual(mla.status, .working)
        XCTAssertEqual(sli.status, .background)
        XCTAssertEqual(sfa.status, .waiting, "IDLE+nfi=0 worker must be accurately marked .waiting, NEVER fake working!")
        XCTAssertTrue(mla.goal?.contains("L0C ring") == true, "Worker task should come from plan.json instead of generic '运行中'")

        // 4. Append a LIVE breakthrough post to `board.jsonl` -> emits celebratory bubble & marks worker `justSpoke`!
        let winLine = "{\"seq\":11,\"agent\":\"mla-v9\",\"text\":\"@coordinator **CERTIFIED win** — mla_v9 hits 96.4pt!\",\"time\":\"\(localFmt.string(from: now.addingTimeInterval(5)))\"}\n"
        try (oldBoardLine + winLine).write(to: boardURL, atomically: true, encoding: .utf8)
        bridge.reconcileFromAntigravityStore(force: false, now: now.addingTimeInterval(6))
        XCTAssertTrue(state.speechBubble?.contains("mla-v9") == true)
        XCTAssertTrue(state.speechBubble?.contains("✨") == true)
        let mlaAfterWin = try XCTUnwrap(state.activeSessions[swarmCID]?.subagents.first(where: { $0.role == "mla-v9" }))
        XCTAssertTrue(mlaAfterWin.isJustSpoke(at: now.addingTimeInterval(7)))

        // 5. Append a LIVE urgent stop to `board.jsonl` -> emits urgent alert, flags targeted worker `.alert`, upgrades attention tier to 4!
        let urgentLine = "{\"seq\":12,\"agent\":\"coordinator\",\"text\":\"@sfa-v7 [URGENT STOP] Server rebooting in 60s!\",\"time\":\"\(localFmt.string(from: now.addingTimeInterval(12)))\"}\n"
        try (oldBoardLine + winLine + urgentLine).write(to: boardURL, atomically: true, encoding: .utf8)
        bridge.reconcileFromAntigravityStore(force: false, now: now.addingTimeInterval(13))
        XCTAssertTrue(state.speechBubble?.contains("⚠️") == true)
        let sfaAlert = try XCTUnwrap(state.activeSessions[swarmCID]?.subagents.first(where: { $0.role == "sfa-v7" }))
        XCTAssertEqual(sfaAlert.status, .alert)
        XCTAssertEqual(state.activeSessions[swarmCID]?.attentionTier(at: now.addingTimeInterval(13)), 4)

        // 6. Verify child hook attribution with `rootConversationId`
        let waitJSON = #"{"hookEventName":"PostToolUse","conversationId":"worker-mla","rootConversationId":"\#(swarmCID)","workspacePaths":["/Users/dev/huawei/workspace"],"toolCall":{"id":"w1","name":"read_board","args":{}}}"#
        bridge.processPayload(try JSONDecoder().decode(AntigravityHookPayload.self, from: Data(waitJSON.utf8)))
        XCTAssertEqual(state.activeSessionCount, 2)

        // 7. Once Swarm finishes in SQLite (IDLE + not_fully_idle = 0), reconciler retires it cleanly!
        XCTAssertEqual(sqlite3_open(dbURL.path, &db), SQLITE_OK)
        let finishSQL = """
        UPDATE conversation_summaries SET status = 'CASCADE_RUN_STATUS_IDLE', not_fully_idle = 0 WHERE conversation_id = '\(swarmCID)' OR parent_conversation_id = '\(swarmCID)';
        """
        XCTAssertEqual(sqlite3_exec(db, finishSQL, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)

        bridge.reconcileFromAntigravityStore(force: true, now: now.addingTimeInterval(30))
        XCTAssertNil(state.activeSessions[swarmCID], "Finished Swarm must be retired automatically from active sessions")
        XCTAssertEqual(state.activeSessionCount, 1)
        XCTAssertEqual(state.focusedSession?.id, petCID)
    }
}
