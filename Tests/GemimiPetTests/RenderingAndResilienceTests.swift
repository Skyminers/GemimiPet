import simd
import XCTest
@testable import GemimiPet

@MainActor
final class RenderingAndResilienceTests: XCTestCase {

    func testSkeletalTailRibbonPreservesConstantWidthAndViewportBounds() {
        let coordinator = Live2DPetMetalView.Coordinator()

        for step in 0..<24 {
            let phase = -Float.pi + (2.0 * Float.pi * Float(step) / 24.0)
            let verts = coordinator.buildSkeletalTailRibbon(overridePhase: phase, overrideAmp: 0.28)

            XCTAssertEqual(verts.count, 38)

            var referenceWidth: Float?
            for i in stride(from: 0, to: verts.count, by: 2) {
                let leftNDC = verts[i].position
                let rightNDC = verts[i + 1].position

                XCTAssertGreaterThanOrEqual(leftNDC.x, -1.0, "Tail left edge clipped viewport at phase \(phase)")
                XCTAssertLessThanOrEqual(rightNDC.x, 1.0)
                XCTAssertGreaterThanOrEqual(min(leftNDC.y, rightNDC.y), -1.0)
                XCTAssertLessThanOrEqual(max(leftNDC.y, rightNDC.y), 1.0)

                let width = simd_distance(leftNDC, rightNDC)
                if let ref = referenceWidth {
                    XCTAssertEqual(width, ref, accuracy: 1e-4, "Tail bone cross-section width must remain strictly constant")
                } else {
                    referenceWidth = width
                }
            }
        }
    }

    func testDialogueBankCoversEveryMoodNonEmptyAndHasNoLegacyFarmingTerms() {
        let legacyTerms = ["花盆", "种子", "猫草", "小鱼干", "收成", "浇水", "施肥", "农场", "作物"]
        for mood in HakimiMood.allCases {
            let lines = DialogueBank.lines(for: mood)
            XCTAssertFalse(lines.isEmpty, "Mood \(mood) must have dialogue lines")
            for line in lines {
                XCTAssertFalse(line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                for forbidden in legacyTerms {
                    XCTAssertFalse(line.contains(forbidden), "Found legacy farming term '\(forbidden)' in line: \(line)")
                }
            }
        }
    }

    func testCorruptSaveResilience() throws {
        let corruptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_corrupt_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: corruptURL) }

        try Data("{corrupt_json_payload".utf8).write(to: corruptURL)
        let recovered = GameState(saveFileURL: corruptURL, loadExisting: true)
        XCTAssertEqual(recovered.save.inputMode, .both)
        XCTAssertTrue(recovered.save.restReminderEnabled)
    }

    func testSoundCallbackRoutingAndMutedPlaybackSafety() {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_audio_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let state = GameState(saveFileURL: tempURL, loadExisting: false)
        let brain = GardenerBrain(state: state)
        var emittedSounds: [SoundEffectKind] = []
        state.onSoundEvent = { emittedSounds.append($0) }

        brain.handleKeystrokePulse()
        XCTAssertEqual(emittedSounds.last, .typePop)

        state.handlePetClickOrPoke()
        XCTAssertEqual(emittedSounds.last, .purr)

        let synth = CuteSoundSynthesizer()
        let allEffects: [SoundEffectKind] = [
            .meow, .purr, .hiss, .coin, .levelUp, .pop, .boing, .squish,
            .typePop, .typeSpace, .typeEnter, .cozySip, .unlockCard, .agyComplete, .agyAlert
        ]
        for fx in allEffects {
            synth.play(fx, muted: true, typingSoundEnabled: true)
        }
        synth.play(.typePop, muted: false, typingSoundEnabled: false)
    }
}
