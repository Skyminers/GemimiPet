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

    func testPerKeyDistinctnessMugClearanceAndExactStarOriginLock() {
        // 1. Distinct rows & columns must map to distinct keycaps and stay clear of the latte mug (`x <= 0.745`)
        let qSpot = KeyZoneImpact.fromHIDUsage(0x14).keySpot
        let aSpot = KeyZoneImpact.fromHIDUsage(0x04).keySpot
        let zSpot = KeyZoneImpact.fromHIDUsage(0x1D).keySpot
        let wSpot = KeyZoneImpact.fromHIDUsage(0x1A).keySpot
        let eSpot = KeyZoneImpact.fromHIDUsage(0x08).keySpot

        XCTAssertNotEqual(qSpot, aSpot)
        XCTAssertNotEqual(aSpot, zSpot)
        XCTAssertNotEqual(qSpot, wSpot)
        XCTAssertNotEqual(wSpot, eSpot)

        for usage: UInt32 in 0x04...0x38 {
            let spot = KeyZoneImpact.fromHIDUsage(usage).keySpot
            XCTAssertLessThanOrEqual(spot.x, 0.745, "Key usage \(usage) encroached into the latte mug region")
            XCTAssertGreaterThanOrEqual(spot.x, 0.345)
        }

        // 2. Exact 1:1 coordinate parity between HID usage and macOS virtual keycode for individual letters
        let pairs: [(UInt32, Int)] = [
            (0x14, kVK_ANSI_Q), (0x1A, kVK_ANSI_W), (0x08, kVK_ANSI_E), (0x15, kVK_ANSI_R),
            (0x04, kVK_ANSI_A), (0x16, kVK_ANSI_S), (0x07, kVK_ANSI_D), (0x09, kVK_ANSI_F),
            (0x1D, kVK_ANSI_Z), (0x13, kVK_ANSI_P), (0x0F, kVK_ANSI_L), (0x10, kVK_ANSI_M)
        ]
        for (hid, vk) in pairs {
            XCTAssertEqual(
                KeyZoneImpact.fromHIDUsage(hid).keySpot,
                KeyZoneImpact.fromMacKeyCode(UInt16(vk)).keySpot
            )
        }

        // 3. Multi-key glow persistence & exact 1:1 origin match between pressed keycap glow and rising starlight
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }
        let brain = GardenerBrain(state: state)

        let sequence: [UInt32] = [0x14, 0x2C, 0x13] // Q -> Space -> P
        for usage in sequence {
            let impact = KeyZoneImpact.fromHIDUsage(usage)
            brain.handleKeyImpact(impact)
            guard let latestGlow = state.keyGlowPulses.last,
                  let latestStar = state.starlightParticles.last else {
                return XCTFail("Expected keycap glow and starlight particle on key press")
            }
            XCTAssertEqual(latestGlow.spot, impact.keySpot)
            XCTAssertEqual(latestStar.startX, impact.keySpot.x, accuracy: 1e-6)
            XCTAssertEqual(latestStar.startY, impact.keySpot.y - 0.006, accuracy: 1e-6)
        }
        XCTAssertEqual(state.keyGlowPulses.count, 3, "Rapid typing must preserve simultaneous fading keycap glows")
    }
}
