import Carbon.HIToolbox
import XCTest
@testable import GemimiPet

@MainActor
final class KeyMappingAndSimulationTests: XCTestCase {

    private func makeIsolatedState() -> (GameState, URL) {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_sim_test_\(UUID().uuidString).json")
        let state = GameState(saveFileURL: tempURL, loadExisting: false)
        return (state, tempURL)
    }

    func testHIDAndMacKeyCodeParityAcrossAllZones() {
        // Left-hand physical keys (`Q, W, R, A, F, Z, Left-Shift`) -> Hakimi's left hand (viewer-right `.right`, x > 0.52)
        let leftHIDUsages: [UInt32] = [0x14, 0x1A, 0x15, 0x04, 0x09, 0x1D, 0xE1]
        for usage in leftHIDUsages {
            let impact = KeyZoneImpact.fromHIDUsage(usage)
            XCTAssertEqual(impact.hand, .right, "HID usage \(usage) should drive Hakimi's left hand (viewer-right)")
            XCTAssertGreaterThan(impact.keySpot.x, 0.52)
        }

        let leftMacKeys: [Int] = [kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_R, kVK_ANSI_A, kVK_ANSI_F, kVK_ANSI_Z, kVK_Tab]
        for vk in leftMacKeys {
            let impact = KeyZoneImpact.fromMacKeyCode(UInt16(vk))
            XCTAssertEqual(impact.hand, .right)
            XCTAssertGreaterThan(impact.keySpot.x, 0.52)
        }

        // Right-hand physical keys (`Y, I, P, J, L, M, Backspace`) -> Hakimi's right hand (viewer-left `.left`, x < 0.58)
        let rightHIDUsages: [UInt32] = [0x1C, 0x0C, 0x13, 0x0D, 0x0F, 0x10, 0x2A]
        for usage in rightHIDUsages {
            let impact = KeyZoneImpact.fromHIDUsage(usage)
            XCTAssertEqual(impact.hand, .left, "HID usage \(usage) should drive Hakimi's right hand (viewer-left)")
            XCTAssertLessThan(impact.keySpot.x, 0.58)
        }

        let rightMacKeys: [Int] = [kVK_ANSI_Y, kVK_ANSI_I, kVK_ANSI_P, kVK_ANSI_J, kVK_ANSI_L, kVK_Delete]
        for vk in rightMacKeys {
            let impact = KeyZoneImpact.fromMacKeyCode(UInt16(vk))
            XCTAssertEqual(impact.hand, .left)
            XCTAssertLessThan(impact.keySpot.x, 0.58)
        }

        // Spacebar & Enter exact calibrated coordinates
        XCTAssertEqual(KeyZoneImpact.fromHIDUsage(0x2C).keySpot, KeyZoneImpact.spacebarCenter)
        XCTAssertEqual(KeyZoneImpact.fromMacKeyCode(UInt16(kVK_Space)).keySpot, KeyZoneImpact.spacebarCenter)
        XCTAssertEqual(KeyZoneImpact.fromHIDUsage(0x28).keySpot, KeyZoneImpact.enterKeyCenter)
        XCTAssertEqual(KeyZoneImpact.fromMacKeyCode(UInt16(kVK_Return)).keySpot, KeyZoneImpact.enterKeyCenter)

        // Clamping safety for out-of-bounds col/row
        let clampedLow = KeyZoneImpact.isometricPoint(col: -10, row: -5)
        let clampedHigh = KeyZoneImpact.isometricPoint(col: 10, row: 5)
        XCTAssertEqual(clampedLow, KeyZoneImpact.isometricPoint(col: 0, row: 0))
        XCTAssertEqual(clampedHigh, KeyZoneImpact.isometricPoint(col: 1, row: 1))
    }

    func testStarvingPetPausesAutoHarvestUntilFed() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        let brain = GardenerBrain(state: state)
        state.save.hunger = 18.0 // Below 25% threshold!
        state.save.starCoins = 50
        state.activePlot = CropPlot(id: 0, crop: .catGrass, progress: 1.0)

        // Step 6 simulated seconds -> should NOT auto-harvest while starving, and mood becomes `.hungry`
        for _ in 0..<30 {
            brain.step(dt: 0.20)
        }
        XCTAssertEqual(state.save.totalHarvests, 0)
        XCTAssertEqual(state.currentMood, .hungry)

        // Feed snack -> hunger jumps above 25%, next ticks should auto-harvest!
        XCTAssertTrue(state.buyOrFeedSnack(.driedFish))
        XCTAssertGreaterThan(state.save.hunger, 25.0)

        for _ in 0..<15 {
            brain.step(dt: 0.20)
        }
        XCTAssertEqual(state.save.totalHarvests, 1)
    }

    func testOfflineCatchUpMaturesCropAndClampsHungerFloor() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_offline_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        var payload = SavePayload()
        payload.plots = [CropPlot(id: 0, crop: .catGrass, progress: 0.10)]
        payload.hunger = 50.0
        // Simulate app closed for 48 hours -> capped safely at 2h, crop matures, hunger floored at >= 35
        payload.lastSavedAt = Date().addingTimeInterval(-48 * 3600)

        let data = try JSONEncoder().encode(payload)
        try data.write(to: tempURL)

        let reloaded = GameState(saveFileURL: tempURL, loadExisting: true)
        XCTAssertEqual(reloaded.activePlot.progress, 1.0, accuracy: 0.001)
        XCTAssertTrue(reloaded.activePlot.isMature)
        XCTAssertGreaterThanOrEqual(reloaded.save.hunger, 35.0, "Offline decay must never starve Hakimi below 35%")
    }

    func testParticleBufferCapAndComboExpiration() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        let brain = GardenerBrain(state: state)
        for i in 0..<120 {
            let usage: UInt32 = (i % 5 == 0) ? 0x28 : 0x04 // Mix Enter bursts & normal taps
            brain.handleKeyImpact(KeyZoneImpact.fromHIDUsage(usage))
        }

        // Particle array must remain bounded (no memory leak during fast typing marathons)
        XCTAssertLessThanOrEqual(state.starlightParticles.count, 31)
        XCTAssertEqual(state.typingCombo, 120)

        // Backdate lastKeystrokeAt past 3.0s window -> next step resets typingCombo to 0
        state.lastKeystrokeAt = Date().addingTimeInterval(-3.5)
        brain.step(dt: 0.20)
        XCTAssertEqual(state.typingCombo, 0)
    }
}
