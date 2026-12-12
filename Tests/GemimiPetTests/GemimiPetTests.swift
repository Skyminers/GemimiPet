import XCTest
@testable import GemimiPet

@MainActor
final class GemimiPetTests: XCTestCase {

    private func makeIsolatedState() -> (GameState, URL) {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_v2_test_\(UUID().uuidString).json")
        let state = GameState(saveFileURL: tempURL, loadExisting: false)
        return (state, tempURL)
    }

    func testAllElevenAnimeSpritesExpressionsAndMetalPipelineLoadCleanly() {
        XCTAssertEqual(SpriteName.allCases.count, 16)
        for sprite in SpriteName.allCases {
            XCTAssertNotNil(SpriteCatalog.image(for: sprite), "Sprite \(sprite.rawValue) must load from Resources")
        }
        for expr in FacialExpression.allCases {
            XCTAssertNotNil(SpriteCatalog.image(for: expr.spriteName), "Expression \(expr.rawValue) sprite must exist")
        }
        let coordinator = Live2DPetMetalView.Coordinator()
        if coordinator.device != nil {
            XCTAssertTrue(coordinator.isPipelineValid, "Two-pass Metal skeletal tail + decoupled facial shader must compile cleanly")
        }
    }

    func testProgressivePettingAndContextualExpressionTransitions() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }
        let brain = GardenerBrain(state: state)

        // 1. Progressive petting: 1st -> gentleSmile/happySmile/starryAwe, 2nd -> playfulWink, 3rd -> shyBlush, 4th -> pout
        state.handlePetClickOrPoke()
        XCTAssertTrue([FacialExpression.gentleSmile, .happySmile, .starryAwe].contains(state.activeExpression))
        state.handlePetClickOrPoke()
        XCTAssertEqual(state.activeExpression, .playfulWink)
        state.handlePetClickOrPoke()
        XCTAssertEqual(state.currentMood, .blush)
        XCTAssertEqual(state.activeExpression, .shyBlush)
        state.handlePetClickOrPoke()
        XCTAssertEqual(state.currentMood, .hiss)
        XCTAssertEqual(state.activeExpression, .pout)

        // 2. Clear override -> Antigravity research shows `.curiousFocus`
        state.moodOverrideUntil = nil
        state.setAntigravityActivity(.researching(label: "查阅代码"), ttl: 10)
        XCTAssertEqual(state.activeExpression, .curiousFocus)

        // 3. Clear Antigravity -> Typing combo escalates `.neutral` -> `.curiousFocus` -> `.starryAwe`
        state.clearAllAntigravitySessions()
        var noonComps = DateComponents()
        noonComps.year = 2026; noonComps.month = 12; noonComps.day = 7; noonComps.hour = 14
        let noon = Calendar.current.date(from: noonComps)!

        state.refreshBaselineExpression(now: noon)
        XCTAssertEqual(state.activeExpression, .neutral)

        for i in 0..<15 {
            brain.handleKeyImpact(KeyZoneImpact.fromHIDUsage(0x04), now: noon.addingTimeInterval(Double(i) * 0.1))
        }
        state.refreshBaselineExpression(now: noon.addingTimeInterval(1.5))
        XCTAssertEqual(state.activeExpression, .curiousFocus)

        for i in 15..<42 {
            brain.handleKeyImpact(KeyZoneImpact.fromHIDUsage(0x04), now: noon.addingTimeInterval(Double(i) * 0.1))
        }
        state.refreshBaselineExpression(now: noon.addingTimeInterval(4.2))
        XCTAssertEqual(state.activeExpression, .starryAwe)

        // 4. Resting mood maps cleanly to serene closed-eye `.cozyPeace` while baseline idle stays bright `.neutral`
        state.typingCombo = 0
        state.idleGapSeconds = 60.0
        state.refreshBaselineExpression(now: noon.addingTimeInterval(70.0))
        XCTAssertEqual(state.activeExpression, .neutral)
        XCTAssertEqual(GameState.expression(for: .sleeping), .cozyPeace)
    }

    func testKeystrokesAlternateHandsSpawnStardustAndTrackDailyPulse() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        let brain = GardenerBrain(state: state)

        brain.handleKeystrokePulse()
        XCTAssertEqual(state.tapHand, .left)
        XCTAssertEqual(state.starlightParticles.count, 1)

        brain.handleKeystrokePulse()
        XCTAssertEqual(state.tapHand, .right)
        XCTAssertEqual(state.starlightParticles.count, 2)

        for _ in 0..<58 {
            brain.handleKeystrokePulse()
        }

        XCTAssertEqual(state.typingCombo, 60)
        XCTAssertEqual(state.save.dailyPulse.keystrokes, 60)
        XCTAssertEqual(state.save.totalKeystrokes, 60)
    }

    func testRapidPokePoutsAndSaveRoundTrip() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        for _ in 0..<4 {
            state.handlePetClickOrPoke()
        }
        XCTAssertEqual(state.currentMood, .hiss)

        state.save.totalKeystrokes = 2_048
        state.save.clickThroughOpacityPercent = 62
        state.persistSave()

        let reloaded = GameState(saveFileURL: url, loadExisting: true)
        XCTAssertEqual(reloaded.save.totalKeystrokes, 2_048)
        XCTAssertEqual(reloaded.save.clickThroughOpacityPercent, 62)
    }

    func testRealKeyZoneMappingAndEnterTripleStardustBurst() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        let brain = GardenerBrain(state: state)

        let impactA = KeyZoneImpact.fromHIDUsage(0x04)
        let impactS = KeyZoneImpact.fromHIDUsage(0x16)
        XCTAssertEqual(impactA.hand, .right)
        XCTAssertEqual(impactS.hand, .right)

        brain.handleKeyImpact(impactA)
        XCTAssertEqual(state.tapHand, .right)
        brain.handleKeyImpact(impactS)
        XCTAssertEqual(state.tapHand, .right)

        let impactBackspace = KeyZoneImpact.fromHIDUsage(0x2A)
        XCTAssertEqual(impactBackspace.hand, .left)
        brain.handleKeyImpact(impactBackspace)
        XCTAssertEqual(state.tapHand, .left)

        let impactSpace = KeyZoneImpact.fromHIDUsage(0x2C)
        XCTAssertEqual(impactSpace.kind, .spacebar)

        let countBefore = state.starlightParticles.count
        let impactEnter = KeyZoneImpact.fromHIDUsage(0x28)
        XCTAssertEqual(impactEnter.kind, .enterKey)
        brain.handleKeyImpact(impactEnter)
        XCTAssertEqual(state.starlightParticles.count - countBefore, 3)
    }

    func testLegacySaveMigrationDropsGameClutterAndPreservesKeystrokesAndPrefs() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("legacy_save_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let legacyJSON = """
        {"soundMuted":true,"typingSoundEnabled":true,"clickThroughLocked":false,"petNickname":"哈基米","totalKeystrokes":1400,"antigravityLinkEnabled":false,"starCoins":399,"bondLevel":3}
        """
        try legacyJSON.data(using: .utf8)?.write(to: tempURL)

        let loaded = GameState(saveFileURL: tempURL, loadExisting: true)
        XCTAssertEqual(loaded.save.totalKeystrokes, 1400)
        XCTAssertFalse(loaded.save.clickThroughLocked)
        XCTAssertEqual(loaded.save.widgetOpacityPercent, 100)
        XCTAssertEqual(loaded.save.clickThroughOpacityPercent, 78)
        XCTAssertEqual(loaded.save.inputMode, .keyboardOnly, "Legacy antigravityLinkEnabled=false migrates to .keyboardOnly")
    }
}
