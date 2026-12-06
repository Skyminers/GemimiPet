import simd
import XCTest
@testable import GemimiPet

@MainActor
final class RenderingAndResilienceTests: XCTestCase {

    func testSkeletalTailRibbonPreservesConstantWidthAndViewportBounds() {
        let coordinator = Live2DPetMetalView.Coordinator()

        // Sweep across 24 full-cycle tail phases (`-pi ... +pi`) at max typing wag amplitude
        for step in 0..<24 {
            let phase = -Float.pi + (2.0 * Float.pi * Float(step) / 24.0)
            let verts = coordinator.buildSkeletalTailRibbon(overridePhase: phase, overrideAmp: 0.28)

            // 18 bone segments -> 19 cross-sections -> 38 triangle-strip vertices
            XCTAssertEqual(verts.count, 38)

            var referenceWidth: Float?
            for i in stride(from: 0, to: verts.count, by: 2) {
                let leftNDC = verts[i].position
                let rightNDC = verts[i + 1].position

                // Every vertex must remain inside valid NDC viewport `[-1, 1]` (zero edge clipping!)
                XCTAssertGreaterThanOrEqual(leftNDC.x, -1.0, "Tail left edge clipped viewport at phase \(phase)")
                XCTAssertLessThanOrEqual(rightNDC.x, 1.0)
                XCTAssertGreaterThanOrEqual(min(leftNDC.y, rightNDC.y), -1.0)
                XCTAssertLessThanOrEqual(max(leftNDC.y, rightNDC.y), 1.0)

                // Verify strict isometric constant cross-section width along all 18 bones (0% scaling!)
                let width = simd_distance(leftNDC, rightNDC)
                if let ref = referenceWidth {
                    XCTAssertEqual(width, ref, accuracy: 1e-4, "Tail bone cross-section width must remain strictly constant")
                } else {
                    referenceWidth = width
                }
            }
        }
    }

    func testDialogueBankCoversEveryMoodNonEmpty() {
        for mood in HakimiMood.allCases {
            let line = DialogueBank.randomLine(for: mood)
            XCTAssertFalse(line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Mood \(mood) must have non-empty dialogue")
        }
    }

    func testCorruptAndMultiPlotSaveResilience() throws {
        let corruptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_corrupt_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: corruptURL) }

        // 1. Corrupt truncated JSON should gracefully initialize default SavePayload instead of crashing
        try Data("{corrupt_json_payload".utf8).write(to: corruptURL)
        let recovered = GameState(saveFileURL: corruptURL, loadExisting: true)
        XCTAssertEqual(recovered.save.plots.count, 1)
        XCTAssertEqual(recovered.save.bondLevel, 1)

        // 2. Old multi-plot save array should normalize cleanly down to 1 active desk flowerpot
        var multi = SavePayload()
        multi.plots = [
            CropPlot(id: 0, crop: .auroraMelon, progress: 0.72),
            CropPlot(id: 1, crop: .catGrass, progress: 0.30),
            CropPlot(id: 2, crop: .fishBerry, progress: 0.90)
        ]
        try JSONEncoder().encode(multi).write(to: corruptURL)
        let normalized = GameState(saveFileURL: corruptURL, loadExisting: true)
        XCTAssertEqual(normalized.save.plots.count, 1)
        XCTAssertEqual(normalized.activePlot.crop, .auroraMelon)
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

        // Ensure synthesizer handles muted & disabled-typing-sound gates across all effects safely
        let synth = CuteSoundSynthesizer()
        let allEffects: [SoundEffectKind] = [
            .meow, .purr, .hiss, .coin, .levelUp, .pop, .boing, .squish, .typePop, .unlockCard
        ]
        for fx in allEffects {
            synth.play(fx, muted: true, typingSoundEnabled: true)
        }
        synth.play(.typePop, muted: false, typingSoundEnabled: false)
    }
}
