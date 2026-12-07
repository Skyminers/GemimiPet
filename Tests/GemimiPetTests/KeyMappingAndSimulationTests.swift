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
        let leftHIDUsages: [UInt32] = [0x14, 0x1A, 0x15, 0x04, 0x09, 0x1D, 0xE1]
        for usage in leftHIDUsages {
            let impact = KeyZoneImpact.fromHIDUsage(usage)
            XCTAssertEqual(impact.hand, .right)
            XCTAssertGreaterThan(impact.keySpot.x, 0.52)
        }

        let leftMacKeys: [Int] = [kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_R, kVK_ANSI_A, kVK_ANSI_F, kVK_ANSI_Z, kVK_Tab]
        for vk in leftMacKeys {
            let impact = KeyZoneImpact.fromMacKeyCode(UInt16(vk))
            XCTAssertEqual(impact.hand, .right)
            XCTAssertGreaterThan(impact.keySpot.x, 0.52)
        }

        let rightHIDUsages: [UInt32] = [0x1C, 0x0C, 0x13, 0x0D, 0x0F, 0x10, 0x2A]
        for usage in rightHIDUsages {
            let impact = KeyZoneImpact.fromHIDUsage(usage)
            XCTAssertEqual(impact.hand, .left)
            XCTAssertLessThan(impact.keySpot.x, 0.58)
        }

        let rightMacKeys: [Int] = [kVK_ANSI_Y, kVK_ANSI_I, kVK_ANSI_P, kVK_ANSI_J, kVK_ANSI_L, kVK_Delete]
        for vk in rightMacKeys {
            let impact = KeyZoneImpact.fromMacKeyCode(UInt16(vk))
            XCTAssertEqual(impact.hand, .left)
            XCTAssertLessThan(impact.keySpot.x, 0.58)
        }

        XCTAssertEqual(KeyZoneImpact.fromHIDUsage(0x2C).keySpot, KeyZoneImpact.spacebarCenter)
        XCTAssertEqual(KeyZoneImpact.fromMacKeyCode(UInt16(kVK_Space)).keySpot, KeyZoneImpact.spacebarCenter)
        XCTAssertEqual(KeyZoneImpact.fromHIDUsage(0x28).keySpot, KeyZoneImpact.enterKeyCenter)
        XCTAssertEqual(KeyZoneImpact.fromMacKeyCode(UInt16(kVK_Return)).keySpot, KeyZoneImpact.enterKeyCenter)

        let clampedLow = KeyZoneImpact.isometricPoint(col: -10, row: -5)
        let clampedHigh = KeyZoneImpact.isometricPoint(col: 10, row: 5)
        XCTAssertEqual(clampedLow, KeyZoneImpact.isometricPoint(col: 0, row: 0))
        XCTAssertEqual(clampedHigh, KeyZoneImpact.isometricPoint(col: 1, row: 1))
    }

    func testParticleBufferCapAndComboExpiration() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        let brain = GardenerBrain(state: state)
        for i in 0..<120 {
            let usage: UInt32 = (i % 5 == 0) ? 0x28 : 0x04
            brain.handleKeyImpact(KeyZoneImpact.fromHIDUsage(usage))
        }

        XCTAssertLessThanOrEqual(state.starlightParticles.count, 31)
        XCTAssertEqual(state.typingCombo, 120)

        state.lastKeystrokeAt = Date().addingTimeInterval(-3.5)
        brain.step(dt: 0.20)
        XCTAssertEqual(state.typingCombo, 0)
    }
}
