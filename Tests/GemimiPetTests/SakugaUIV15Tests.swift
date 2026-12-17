import AppKit
import SwiftUI
import XCTest
@testable import GemimiPet

@MainActor
final class SakugaUIV15Tests: XCTestCase {

    override func setUp() {
        super.setUp()
        let app = NSApplication.shared
        if app.activationPolicy() == .prohibited {
            app.setActivationPolicy(.accessory)
        }
    }

    func testSakugaMenuBarSourceContainsZeroJapaneseCharacters() throws {
        let testFile = URL(fileURLWithPath: #filePath)
        let repoRoot = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let menuBarDir = repoRoot.appendingPathComponent("Sources/GemimiPet/Views/MenuBar")
        let files = try FileManager.default.contentsOfDirectory(at: menuBarDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }

        XCTAssertGreaterThanOrEqual(files.count, 3, "Expected SakugaFXEngine, SakugaControls, and NestDashboardView")

        for file in files {
            let content = try String(contentsOf: file, encoding: .utf8)
            for scalar in content.unicodeScalars {
                let v = scalar.value
                let isHiragana = (0x3040...0x309F).contains(v)
                let isKatakana = (0x30A0...0x30FF).contains(v)
                let isHalfwidthKatakana = (0xFF65...0xFF9F).contains(v)
                XCTAssertFalse(
                    isHiragana || isKatakana || isHalfwidthKatakana,
                    "Forbidden Japanese character '\(scalar)' found in \(file.lastPathComponent)"
                )
            }
        }
    }

    func testSakugaFXEngineHasZeroIdleTimerOverheadAndRespectsReduceMotion() {
        let engine = SakugaFXEngine()
        engine.reduceMotionOverride = false

        XCTAssertFalse(engine.isTicking, "Engine must stay completely idle at rest (0 CPU)")
        XCTAssertEqual(engine.activeEffectCount, 0)

        engine.spawnHaloRipple(at: CGPoint(x: 100, y: 100), life: 0.30, layer: .back)
        engine.spawnStardustBurst(at: CGPoint(x: 100, y: 100), count: 4, life: 0.38)
        engine.spawnSoftMist(at: CGPoint(x: 100, y: 100), count: 3, life: 0.36)

        XCTAssertTrue(engine.isTicking, "Engine should tick while active micro-VFX exist")
        XCTAssertGreaterThan(engine.activeEffectCount, 0)

        for _ in 0..<45 {
            engine.advance(by: 0.016)
        }

        XCTAssertEqual(engine.activeEffectCount, 0, "All finished micro-VFX must self-clean")
        XCTAssertFalse(engine.isTicking, "Engine timer must auto-invalidate once all micro-VFX finish")

        engine.reduceMotionOverride = true
        engine.spawnHaloRipple(at: CGPoint(x: 50, y: 50))
        engine.spawnBreezeArc(at: CGPoint(x: 50, y: 50))
        XCTAssertEqual(engine.activeEffectCount, 0)
        XCTAssertFalse(engine.isTicking)
    }

    func testPanelMaintainsPixelIdenticalDimensionsAcrossAllModesAndRendersAlignmentProofSheet() throws {
        // 1. Both-mode with active Antigravity workspace
        let activeState = GameState()
        activeState.save.dailyPulse.keystrokes = 7125
        activeState.save.dailyPulse.aiTasksCompleted = 5
        activeState.save.inputMode = .both
        activeState.save.widgetScalePercent = 100
        activeState.save.widgetOpacityPercent = 100
        activeState.save.clickThroughOpacityPercent = 25
        activeState.save.clickThroughLocked = false
        activeState.hasInputPermission = true
        activeState.agyActivity = .backgroundTask(label: "后台任务巡航")
        activeState.activeSessions = [
            "ws-1": AntigravitySessionSnapshot(
                id: "ws-1",
                workspace: "workspace",
                phase: .backgroundTask(label: "后台任务巡航"),
                workGoal: "Completing fast kernel compilation...",
                subagents: [
                    SubagentActivityDetail(
                        id: "s1",
                        role: "Kernel Builder",
                        goal: "Benchmarking",
                        kind: .researchCyan,
                        expiresAt: Date().addingTimeInterval(60)
                    )
                ],
                expiresAt: Date().addingTimeInterval(60)
            )
        ]

        // 2. Keyboard-only mode (must maintain IDENTICAL pixel height & width!)
        let keyboardState = GameState()
        keyboardState.save.dailyPulse.keystrokes = 7125
        keyboardState.save.dailyPulse.aiTasksCompleted = 5
        keyboardState.save.inputMode = .keyboardOnly
        keyboardState.save.widgetScalePercent = 100
        keyboardState.save.widgetOpacityPercent = 100
        keyboardState.save.clickThroughOpacityPercent = 78
        keyboardState.save.clickThroughLocked = false
        keyboardState.hasInputPermission = true
        keyboardState.activeSessions = [:]
        keyboardState.agyActivity = .idle

        // 3. AI-only idle mode (must maintain IDENTICAL pixel height & width!)
        let aiIdleState = GameState()
        aiIdleState.save.dailyPulse.keystrokes = 7125
        aiIdleState.save.dailyPulse.aiTasksCompleted = 5
        aiIdleState.save.inputMode = .antigravityOnly
        aiIdleState.save.widgetScalePercent = 100
        aiIdleState.save.widgetOpacityPercent = 100
        aiIdleState.save.clickThroughOpacityPercent = 78
        aiIdleState.save.clickThroughLocked = false
        aiIdleState.hasInputPermission = true
        aiIdleState.lastCompletedWorkspace = "pet"
        aiIdleState.activeSessions = [:]
        aiIdleState.agyActivity = .idle

        let monitor = GlobalTypingMonitor()

        let fx1 = SakugaFXEngine(); fx1.reduceMotionOverride = false
        let img1 = renderPanelImage(state: activeState, monitor: monitor, fx: fx1, colorScheme: .light)

        let fx2 = SakugaFXEngine(); fx2.reduceMotionOverride = false
        let img2 = renderPanelImage(state: keyboardState, monitor: monitor, fx: fx2, colorScheme: .light)

        let fx3 = SakugaFXEngine(); fx3.reduceMotionOverride = false
        fx3.spawnHaloRipple(at: CGPoint(x: 268, y: 368), startRadius: 8, endRadius: 24, lineWidth: 1.8, life: 0.36, color: SakugaPalette.violet, layer: .back)
        fx3.spawnStardustBurst(at: CGPoint(x: 268, y: 368), count: 5, speed: 44, radius: 2.8, life: 0.42)
        fx3.advance(by: 0.08)
        let img3 = renderPanelImage(state: aiIdleState, monitor: monitor, fx: fx3, colorScheme: .light)

        let fx4 = SakugaFXEngine(); fx4.reduceMotionOverride = false
        let img4 = renderPanelImage(state: activeState, monitor: monitor, fx: fx4, colorScheme: .dark)

        guard let cg1 = img1, let cg2 = img2, let cg3 = img3, let cg4 = img4 else {
            XCTFail("Failed to render panel proof images")
            return
        }

        // Strict zero-jump contract: EVERY mode & state MUST produce pixel-exact identical dimensions!
        let expectedW = Int(NestDashboardView.panelWidth * 2)
        let expectedH = Int(NestDashboardView.panelHeight * 2)
        for (name, img) in [("both-active-light", cg1), ("keyboard-light", cg2), ("ai-idle-fx", cg3), ("both-active-dark", cg4)] {
            XCTAssertEqual(img.width, expectedW, "\(name) width drifted from locked PanelGrid.panelWidth")
            XCTAssertEqual(img.height, expectedH, "\(name) height drifted from locked PanelGrid.panelHeight — window jump detected!")
        }

        let pad = 28
        let totalW = expectedW * 2 + pad * 3
        let totalH = expectedH * 2 + pad * 3
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: totalW,
            height: totalH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            XCTFail("Failed to allocate proof sheet context")
            return
        }
        ctx.setFillColor(CGColor(red: 0.90, green: 0.90, blue: 0.93, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

        ctx.draw(cg1, in: CGRect(x: pad, y: pad * 2 + expectedH, width: expectedW, height: expectedH))
        ctx.draw(cg2, in: CGRect(x: pad * 2 + expectedW, y: pad * 2 + expectedH, width: expectedW, height: expectedH))
        ctx.draw(cg3, in: CGRect(x: pad, y: pad, width: expectedW, height: expectedH))
        ctx.draw(cg4, in: CGRect(x: pad * 2 + expectedW, y: pad, width: expectedW, height: expectedH))

        let sheet = try XCTUnwrap(ctx.makeImage(), "Failed to compose 2x2 alignment proof sheet")
        XCTAssertEqual(sheet.width, totalW)
        XCTAssertEqual(sheet.height, totalH)

        if ProcessInfo.processInfo.environment["GEMIMI_DUMP_UI_PROOFS"] == "1" {
            let outDir = ProcessInfo.processInfo.environment["GEMIMI_PROOF_DIR"]
                ?? FileManager.default.temporaryDirectory.path
            let dirURL = URL(fileURLWithPath: outDir, isDirectory: true)
            try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            let outURL = dirURL.appendingPathComponent("grid_locked_panel_proof_sheet.png")
            let rep = NSBitmapImageRep(cgImage: sheet)
            if let png = rep.representation(using: .png, properties: [:]) {
                try png.write(to: outURL)
            }
        }
    }

    private func renderPanelImage(
        state: GameState,
        monitor: GlobalTypingMonitor,
        fx: SakugaFXEngine,
        colorScheme: ColorScheme
    ) -> CGImage? {
        let view = NestDashboardView(
            state: state,
            typingMonitor: monitor,
            onResetPosition: {},
            onQuitApp: {},
            fxEngine: fx,
            forceShowLaunchAtLoginForPreview: true,
            disableEntranceAnimationForPreview: true
        )
        .environment(\.colorScheme, colorScheme)
        .background(colorScheme == .dark ? Color(red: 0.11, green: 0.10, blue: 0.15) : Color(red: 0.965, green: 0.962, blue: 0.985))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        return renderer.cgImage
    }
}
