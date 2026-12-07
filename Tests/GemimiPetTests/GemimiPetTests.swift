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

    func testAllSixAnimeSpritesAndMetalPipelineLoadCleanly() {
        XCTAssertEqual(SpriteName.allCases.count, 6)
        for sprite in SpriteName.allCases {
            XCTAssertNotNil(SpriteCatalog.image(for: sprite), "Sprite \(sprite.rawValue) must load from Resources")
        }
        let coordinator = Live2DPetMetalView.Coordinator()
        if coordinator.device != nil {
            XCTAssertTrue(coordinator.isPipelineValid, "Two-pass Metal skeletal tail + rigid head shaders must compile cleanly")
        }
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
        state.save.restInterval = .sixty
        state.persistSave()

        let reloaded = GameState(saveFileURL: url, loadExisting: true)
        XCTAssertEqual(reloaded.save.totalKeystrokes, 2_048)
        XCTAssertEqual(reloaded.save.restInterval, .sixty)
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
        XCTAssertTrue(loaded.save.soundMuted)
        XCTAssertTrue(loaded.save.typingSoundEnabled)
        XCTAssertEqual(loaded.save.inputMode, .keyboardOnly, "Legacy antigravityLinkEnabled=false migrates to .keyboardOnly")
    }
}
