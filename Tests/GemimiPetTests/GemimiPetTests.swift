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

    func testAllFourAnimeSpritesLoadCleanly() {
        XCTAssertEqual(SpriteName.allCases.count, 6)
        for sprite in SpriteName.allCases {
            XCTAssertNotNil(SpriteCatalog.image(for: sprite), "Sprite \(sprite.rawValue) must load from Resources")
        }
        let coordinator = Live2DPetMetalView.Coordinator()
        if coordinator.device != nil {
            XCTAssertTrue(coordinator.isPipelineValid, "Two-pass Metal skeletal tail + rigid head shaders must compile cleanly")
        }
    }

    func testKeystrokesAlternateHandsSpawnStarlightAndMaturePot() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        let brain = GardenerBrain(state: state)
        state.activePlot = CropPlot(id: 0, crop: .catGrass, progress: 0.0)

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
        XCTAssertTrue(state.activePlot.isMature, "60 keystrokes should mature Cat Grass in the desk pot")
    }

    func testAutoHarvestAndManualHarvestEarnCoins() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        let brain = GardenerBrain(state: state)
        state.save.starCoins = 10
        state.save.hunger = 85
        state.save.cropBarn.removeAll()
        state.activePlot = CropPlot(id: 0, crop: .fishBerry, progress: 1.0)

        // Simulate ~3 seconds so auto-harvest triggers into Barn + drops harvestDewCoins
        for _ in 0..<(3 * 30) {
            brain.step(dt: 1.0 / 30.0)
        }

        XCTAssertEqual(state.save.totalHarvests, 1)
        XCTAssertGreaterThanOrEqual(state.save.cropBarn[.fishBerry, default: 0], 1)
        // Liquid coins + Barn fruit retail value equals or exceeds full sellPrice!
        XCTAssertGreaterThanOrEqual(
            state.save.starCoins + state.totalBarnRetailValue,
            10 + CropType.fishBerry.sellPrice
        )
    }

    func testRapidPokePoutsAndSaveRoundTrip() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        for _ in 0..<4 {
            state.handlePetClickOrPoke()
        }
        XCTAssertEqual(state.currentMood, .hiss)

        state.save.starCoins = 123
        state.persistSave()

        let reloaded = GameState(saveFileURL: url, loadExisting: true)
        XCTAssertEqual(reloaded.save.starCoins, 123)
    }

    func testRealKeyZoneMappingAndEnterTripleStarBurst() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        let brain = GardenerBrain(state: state)

        // Face-to-face perspective: User's left-zone 'A' (`0x04`) & 'S' (`0x16`) drive Hakimi's own left hand (viewer-right `.right`)!
        let impactA = KeyZoneImpact.fromHIDUsage(0x04)
        let impactS = KeyZoneImpact.fromHIDUsage(0x16)
        XCTAssertEqual(impactA.hand, .right)
        XCTAssertEqual(impactS.hand, .right)

        brain.handleKeyImpact(impactA)
        XCTAssertEqual(state.tapHand, .right)
        brain.handleKeyImpact(impactS)
        XCTAssertEqual(state.tapHand, .right)

        // User's right-zone Backspace (`0x2A`) drives Hakimi's own right hand (viewer-left `.left`)!
        let impactBackspace = KeyZoneImpact.fromHIDUsage(0x2A)
        XCTAssertEqual(impactBackspace.hand, .left)
        brain.handleKeyImpact(impactBackspace)
        XCTAssertEqual(state.tapHand, .left)

        // Spacebar (`0x2C`)
        let impactSpace = KeyZoneImpact.fromHIDUsage(0x2C)
        XCTAssertEqual(impactSpace.kind, .spacebar)

        // Enter (`0x28`) should spawn 3 starlight particles in one burst!
        let countBefore = state.starlightParticles.count
        let impactEnter = KeyZoneImpact.fromHIDUsage(0x28)
        XCTAssertEqual(impactEnter.kind, .enterKey)
        brain.handleKeyImpact(impactEnter)
        XCTAssertEqual(state.starlightParticles.count - countBefore, 3)
    }

    func testLegacySaveCompatibilityPreservesCoinsAndKeystrokes() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("legacy_save_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let legacyJSON = """
        {"snackInventory":["driedFish",2],"seedInventory":["fishBerry",2],"soundMuted":false,"unlockedMemes":[],"typingSoundEnabled":false,"mood":88,"clickThroughLocked":false,"bondLevel":3,"petNickname":"哈基米","geminiModelName":"gemini-2.5-flash","lastSavedAt":818231103.0,"hunger":75,"starCoins":399,"plots":[{"crop":"catGrass","id":0,"progress":0.65}],"preferredAutoSeed":"catGrass","autoHarvestEnabled":true,"totalKeystrokes":1400,"autoReplantEnabled":true,"totalHarvests":31,"bondXP":21,"totalFeeds":0,"compute":92}
        """
        try legacyJSON.data(using: .utf8)?.write(to: tempURL)

        let loaded = GameState(saveFileURL: tempURL, loadExisting: true)
        XCTAssertEqual(loaded.save.starCoins, 399)
        XCTAssertEqual(loaded.save.bondLevel, 3)
        XCTAssertEqual(loaded.save.totalKeystrokes, 1400)
    }
}
