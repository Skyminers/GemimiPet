import AppKit
import simd
import XCTest
@testable import GemimiPet

@MainActor
final class Live2DRigAndPosesV14Tests: XCTestCase {

    private func makeIsolatedEnv() -> (GameState, GardenerBrain, URL) {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_live2d_test_\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let saveURL = tempDir.appendingPathComponent("save.json")
        let state = GameState(saveFileURL: saveURL, loadExisting: false)
        let brain = GardenerBrain(state: state)
        return (state, brain, tempDir)
    }

    func testAllNineLive2DLayersElevenSpritesAndThreePassMetalPipelineCompileCleanly() {
        XCTAssertEqual(SpriteName.allCases.count, 11)
        for sprite in SpriteName.allCases {
            XCTAssertNotNil(SpriteCatalog.image(for: sprite), "Sprite \(sprite.rawValue) must load from Resources")
        }

        XCTAssertEqual(Live2DLayerAsset.allCases.count, 9)
        for layer in Live2DLayerAsset.allCases {
            XCTAssertNotNil(SpriteCatalog.image(for: layer), "Live2D facial/ear layer \(layer.rawValue) must load from Resources")
        }

        let coordinator = Live2DPetMetalView.Coordinator()
        if coordinator.device != nil {
            XCTAssertTrue(coordinator.isPipelineValid, "Three-pass Metal pipeline (tail + detached ears/ahoge + 2.5D character) must compile cleanly")
        }
    }

    func testParametricMicroExpressionsAsymmetricSmugHalfLiddedAndDrowsyFight() {
        XCTAssertEqual(FacialExpression.allCases.count, 11)

        let smug = FacialExpression.smugTease.rigParameters
        XCTAssertGreaterThan(smug.browLiftR, 0.5, "得意挑眉 must raise right eyebrow noticeably")
        XCTAssertLessThan(smug.browLiftL, 0.0, "得意挑眉 should stay asymmetric across left vs right brow")
        XCTAssertGreaterThanOrEqual(smug.mouthSmirk, 0.5, "得意挑眉 must include asymmetric corner smirk")

        let half = FacialExpression.halfLidded.rigParameters
        XCTAssertGreaterThan(half.upperLidDropL, 0.35)
        XCTAssertGreaterThanOrEqual(half.lowerLidLiftL, 0.12)

        let drowsy = FacialExpression.drowsyFight.rigParameters
        XCTAssertGreaterThan(drowsy.upperLidDropL, 0.45)
        XCTAssertLessThan(drowsy.lidSlantL, -0.18)
    }

    func testMugSipCrownPettingIdleDozePoutKeyboardLockAndUserKeystrokeWakeup() {
        let (state, brain, tempDir) = makeIsolatedEnv()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }

        let t0 = Date()

        // 1. Clicking mug refills drink & triggers cozy savor signature motion (hands stay cleanly on desk!)
        state.drinkFillLevel = 0.45
        state.handleCozyMugClick(now: t0)
        XCTAssertEqual(state.drinkFillLevel, 1.0, accuracy: 0.001)
        XCTAssertEqual(state.live2dBridge.lastSignatureMotion, .drinkRefillSavor)

        // 2. Crown petting spawns warm heart & keeps hands calm on desk
        let popupsBefore = state.popups.count
        state.handleCrownPetStroke(now: t0.addingTimeInterval(0.2))
        XCTAssertGreaterThan(state.popups.count, popupsBefore)

        // 3. Quiet idle (5+ min) transitions cleanly into closed-eye doze + `zZz` popups, and wakes on keystroke
        state.speechBubble = nil
        state.lastKeystrokeAt = nil
        state.typingCombo = 0
        brain.step(dt: 305.0, now: t0.addingTimeInterval(310))
        XCTAssertTrue(state.isCozyDozing)

        brain.step(dt: 3.0, now: t0.addingTimeInterval(313))
        XCTAssertTrue(state.popups.contains { if case .sleepZzz = $0.style { return true }; return false })

        brain.handleKeyImpact(KeyZoneImpact.fromHIDUsage(0x2C), now: t0.addingTimeInterval(314))
        XCTAssertFalse(state.isCozyDozing)

        // 4. CRITICAL REGRESSION: While in tsundere `.pout` (hand on cheek), AI MUST NEVER light keycaps, emit typing stars, or tap hands!
        state.keyGlowPulses.removeAll()
        state.starlightParticles.removeAll()
        state.previewMicroExpression(.pout, duration: 6.0, now: t0.addingTimeInterval(315))
        XCTAssertTrue(state.isHandsOffKeyboard)
        XCTAssertEqual(state.tapHand, .none)

        state.save.inputMode = .both
        state.upsertAntigravitySession(id: "s-pout-guard", workspace: "pet", phase: .editingCode(fileName: "Foo.swift"), ttl: 30.0, now: t0.addingTimeInterval(315.2))
        brain.fireAICadenceStep()
        brain.triggerAntigravityPulse(isCodeEdit: true)
        XCTAssertTrue(state.keyGlowPulses.isEmpty, "Autonomous AI must NEVER light up keycaps while Hakimi is resting her cheek in .pout")
        XCTAssertTrue(state.starlightParticles.isEmpty, "Autonomous AI must NEVER emit keyboard stardust while Hakimi is in .pout")
        XCTAssertEqual(state.tapHand, .none, "Autonomous AI must NEVER animate typing hands while Hakimi is in .pout")

        // Coordinator-level defensive guard: stray taps while baseMoodPose == .pout must stay strictly on .pout!
        let coord = Live2DPetMetalView.Coordinator()
        coord.baseMoodPose = .pout
        _ = coord.advanceRigStateMachine(dt: 1.0 / 60.0)
        coord.receiveDirectKeyTap(hand: .left, intensity: 1.0)
        let poutSnap = coord.advanceRigStateMachine(dt: 1.0 / 60.0)
        XCTAssertEqual(poutSnap.displayedPose, .pout, "Coordinator must stay strictly in .pout while hand is on cheek")
        XCTAssertEqual(poutSnap.crispPawL, 0.0)
        XCTAssertEqual(poutSnap.crispPawR, 0.0)

        // When the USER physically types, Hakimi wakes cleanly out of .pout back to keyboard!
        brain.handleKeyImpact(KeyZoneImpact.fromHIDUsage(0x04), now: t0.addingTimeInterval(316.0))
        XCTAssertFalse(state.isHandsOffKeyboard, "Physical user keystroke must cleanly wake Hakimi from .pout")
        XCTAssertNotEqual(state.tapHand, .none, "Physical user keystroke must activate typing hand immediately")

        // 5. Same-plate micro-expressions morph directly; cross-plate uses blink-bridge
        XCTAssertTrue(FacialExpression.neutral.morphsDirectly(to: .smugTease))
        XCTAssertTrue(FacialExpression.smugTease.morphsDirectly(to: .halfLidded))
        XCTAssertTrue(FacialExpression.halfLidded.morphsDirectly(to: .drowsyFight))
        XCTAssertFalse(FacialExpression.neutral.morphsDirectly(to: .happySmile))
        XCTAssertFalse(FacialExpression.neutral.morphsDirectly(to: .curiousFocus))
    }

    func testAll121FacialExpressionPairsConvergeSmoothlyWithZeroOverlap() {
        let allFaces = FacialExpression.allCases
        let dt: Float = 1.0 / 60.0

        for fromFace in allFaces {
            for toFace in allFaces {
                let coord = Live2DPetMetalView.Coordinator()
                coord.baseMoodPose = (fromFace == .pout) ? .pout : .idle
                coord.setContextExpression(fromFace)
                for _ in 0..<45 { _ = coord.advanceRigStateMachine(dt: dt) }

                coord.baseMoodPose = (toFace == .pout) ? .pout : .idle
                coord.setContextExpression(toFace)

                var reachedTarget = false
                for _ in 0..<60 {
                    let s = coord.advanceRigStateMachine(dt: dt)
                    XCTAssertTrue(s.useDetachedLayerRig, "Detached 60-120 FPS ears must stay live across \(fromFace) -> \(toFace)")
                    XCTAssertFalse(s.eyeScaleL.isNaN || s.eyeScaleR.isNaN || s.headAnglePos.isNaN)
                    if s.committedFace == toFace && s.pendingFace == nil && s.faceSwitchProgress >= 0.999 {
                        reachedTarget = true
                    }
                }
                XCTAssertTrue(reachedTarget, "Expression transition \(fromFace) -> \(toFace) failed to converge smoothly")
            }
        }
    }

    func testAll10SignatureMotionsSmoothnessAndAuthenticArtistTypingChordIsolation() {
        // 1. All 10 signature choreography curves stay C1-smooth and finish cleanly at 0 vertical offset
        for kind in SignatureMotionKind.allCases {
            let steps = 60
            var prev = Live2DPetMetalView.Coordinator.evaluateSignatureMotion(kind, elapsed: 0)
            for step in 1...steps {
                let t = kind.duration * Float(step) / Float(steps)
                let cur = Live2DPetMetalView.Coordinator.evaluateSignatureMotion(kind, elapsed: t)
                let dTilt = abs(cur.headTiltOffset - prev.headTiltOffset)
                let dVert = abs(cur.verticalOffset - prev.verticalOffset)
                XCTAssertLessThan(dTilt, 0.015, "Harsh tilt spike in \(kind) at step \(step): Δ=\(dTilt)")
                XCTAssertLessThan(dVert, 0.0035, "Harsh vertical spike in \(kind) at step \(step): Δ=\(dVert)")
                prev = cur
            }
            XCTAssertEqual(prev.verticalOffset, 0.0, accuracy: 0.001, "\(kind) must end cleanly at 0 verticalOffset")
        }

        // 2. Independent per-hand typing: 150ms alternating L -> R keeps each hand independent; 33ms overlapping L+R presses both hands cleanly!
        let dt: Float = 1.0 / 60.0
        let typeCoord = Live2DPetMetalView.Coordinator()
        typeCoord.receiveDirectKeyTap(hand: .left, intensity: 1.0)
        let leftSnap = typeCoord.advanceRigStateMachine(dt: dt)
        XCTAssertEqual(leftSnap.displayedPose, .tapLeft)
        XCTAssertEqual(leftSnap.crispPawL, 1.0)
        XCTAssertEqual(leftSnap.crispPawR, 0.0, "Left press must keep right hand calmly at rest")
        XCTAssertTrue(leftSnap.useDetachedLayerRig)
        for _ in 0..<10 { _ = typeCoord.advanceRigStateMachine(dt: dt) } // 167ms later -> left press finished cleanly!
        typeCoord.receiveDirectKeyTap(hand: .right, intensity: 1.0)
        let altSnap = typeCoord.advanceRigStateMachine(dt: dt)
        XCTAssertEqual(altSnap.displayedPose, .tapRight)
        XCTAssertFalse(altSnap.isGenuineChord, "167ms alternating taps must stay strictly single-handed")
        XCTAssertEqual(altSnap.crispPawL, 0.0, "Right press must keep left hand calmly at rest")
        XCTAssertEqual(altSnap.crispPawR, 1.0)

        // Genuine 33ms overlapping dual-hand chord
        typeCoord.receiveDirectKeyTap(hand: .left, intensity: 1.0)
        _ = typeCoord.advanceRigStateMachine(dt: dt)
        _ = typeCoord.advanceRigStateMachine(dt: dt) // 33ms later
        typeCoord.receiveDirectKeyTap(hand: .right, intensity: 1.0)
        let chordSnap = typeCoord.advanceRigStateMachine(dt: dt)
        XCTAssertTrue(chordSnap.isGenuineChord, "33ms overlapping taps must press both artist hands cleanly")
        XCTAssertEqual(chordSnap.crispPawL, 1.0)
        XCTAssertEqual(chordSnap.crispPawR, 1.0)

        // Rapid same-hand repeat triggers clean brief lift frame (`crispPawL == 0`) once press has held >= 95ms, & 30Hz key-repeat stays anti-twitch (<= 7 lifts in 660ms)!
        let liftCoord = Live2DPetMetalView.Coordinator()
        liftCoord.receiveDirectKeyTap(hand: .left, intensity: 1.0)
        for _ in 0..<6 { _ = liftCoord.advanceRigStateMachine(dt: dt) } // 100ms later (hand still pressed, past 95ms floor!)
        liftCoord.receiveDirectKeyTap(hand: .left, intensity: 1.0)
        let liftSnap = liftCoord.advanceRigStateMachine(dt: dt)
        XCTAssertEqual(liftSnap.crispPawL, 0.0, "Rapid same-hand re-tap must show brief clean lift frame")

        let repeatCoord = Live2DPetMetalView.Coordinator()
        var liftTransitions = 0
        var prevDown = false
        for step in 0..<40 { // 667ms at 60Hz, firing key-repeat every 33ms (30Hz!)
            if step % 2 == 0 {
                repeatCoord.receiveDirectKeyTap(hand: .left, intensity: 1.0)
            }
            let snap = repeatCoord.advanceRigStateMachine(dt: dt)
            let isDown = (snap.crispPawL > 0.5)
            if prevDown && !isDown { liftTransitions += 1 }
            prevDown = isDown
            XCTAssertEqual(snap.crispPawR, 0.0, "Right hand must stay completely calm during 30Hz left-hand key-repeat")
        }
        XCTAssertGreaterThanOrEqual(liftTransitions, 2, "Continuous repeat must still animate rhythmic presses")
        XCTAssertLessThanOrEqual(liftTransitions, 7, "30Hz key-repeat must be anti-twitch rate-limited (got \(liftTransitions) lifts)")

        // 3. 60-120 FPS lock & rapid 4-click stress test at 120Hz (zero ear snaps, smooth transitions)
        let targetFPS = Live2DPetMetalView.Coordinator.resolvedDisplayFPS()
        XCTAssertGreaterThanOrEqual(targetFPS, 60)
        XCTAssertLessThanOrEqual(targetFPS, 120)

        let (state, brain, tempDir) = makeIsolatedEnv()
        defer {
            brain.stop()
            try? FileManager.default.removeItem(at: tempDir)
        }
        let clickCoord = Live2DPetMetalView.Coordinator()
        state.live2dBridge.coordinator = clickCoord
        let dt120: Float = 1.0 / 120.0
        for clickIdx in 1...4 {
            state.handlePetClickOrPoke()
            for _ in 0..<36 {
                clickCoord.baseMoodPose = (state.currentMood == .hiss || state.currentMood == .cpuOverheat) ? .pout : .idle
                let snap = clickCoord.advanceRigStateMachine(dt: dt120)
                XCTAssertTrue(snap.useDetachedLayerRig, "Detached 60-120 FPS ears must stay live on click #\(clickIdx)")
                XCTAssertFalse(snap.headAnglePos.isNaN)
            }
        }
        XCTAssertEqual(clickCoord.advanceRigStateMachine(dt: dt120).displayedPose, .pout, "4th rapid click must settle into authentic artist .pout")
    }

    func testOffscreenMetalProofFramesShowParallaxMicroExpressionsAndMotionlessKeyboard() throws {
        let coord = Live2DPetMetalView.Coordinator()
        guard coord.device != nil else { return }

        let size = 360
        let idleCG = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle))
        let tapLCG = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .tapLeft))
        let tapRCG = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .tapRight))
        let tiltCG = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle, headYaw: 0.75, headTilt: 0.055))
        let smugCG = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .smugTease, bodyPose: .idle))
        let poutCG = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .pout, bodyPose: .pout))

        func rgbaBytes(_ cg: CGImage) throws -> [UInt8] {
            var buf = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            let ctx = try XCTUnwrap(CGContext(
                data: &buf, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            return buf
        }

        func regionDiff(_ a: [UInt8], _ b: [UInt8], xRange: Range<Int>, yRange: Range<Int>) -> Double {
            var sum = 0.0
            var count = 0.0
            for y in yRange {
                for x in xRange {
                    let i = (y * size + x) * 4
                    sum += abs(Double(a[i]) - Double(b[i]))
                        + abs(Double(a[i + 1]) - Double(b[i + 1]))
                        + abs(Double(a[i + 2]) - Double(b[i + 2]))
                    count += 3.0
                }
            }
            return sum / max(1.0, count)
        }

        let bIdle = try rgbaBytes(idleCG)
        let bTapL = try rgbaBytes(tapLCG)
        let bTapR = try rgbaBytes(tapRCG)
        let bTilt = try rgbaBytes(tiltCG)
        let bSmug = try rgbaBytes(smugCG)
        let bPout = try rgbaBytes(poutCG)

        // 0. CRITICAL: Pressing Left hand MUST NOT lift or alter Right hand, and pressing Right hand MUST NOT lift or alter Left hand!
        let rightHandDiffDuringLeftTap = regionDiff(bIdle, bTapL, xRange: 210..<285, yRange: 210..<280)
        let leftHandDiffDuringRightTap = regionDiff(bIdle, bTapR, xRange: 105..<192, yRange: 225..<295)
        let leftHandDiffDuringLeftTap  = regionDiff(bIdle, bTapL, xRange: 105..<192, yRange: 225..<295)
        let rightHandDiffDuringRightTap = regionDiff(bIdle, bTapR, xRange: 210..<285, yRange: 210..<280)
        XCTAssertLessThan(rightHandDiffDuringLeftTap, 0.25, "Right hand MUST stay calmly on keyboard during left tap (got \(rightHandDiffDuringLeftTap))")
        XCTAssertLessThan(leftHandDiffDuringRightTap, 0.25, "Left hand MUST stay calmly on keyboard during right tap (got \(leftHandDiffDuringRightTap))")
        XCTAssertGreaterThan(leftHandDiffDuringLeftTap, 2.0, "Left hand must visibly press down during left tap")
        XCTAssertGreaterThan(rightHandDiffDuringRightTap, 2.0, "Right hand must visibly press down during right tap")

        // 1. Head/eyes show measurable parallax & micro-expression change
        let faceDiffTilt = regionDiff(bIdle, bTilt, xRange: 110..<250, yRange: 120..<210)
        let faceDiffSmug = regionDiff(bIdle, bSmug, xRange: 130..<240, yRange: 140..<195)
        XCTAssertGreaterThan(faceDiffTilt, 2.5, "Head tilt & 2.5D parallax must produce clear motion in head region")
        XCTAssertGreaterThan(faceDiffSmug, 1.5, "Parametric smugTease must produce measurable brow/lid/smirk delta")

        // 2. Keyboard region (strictly below `kbLineV`, e.g. x=115..275, y=300..345 in 360px space) stays 100% ROCK-SOLID motionless!
        let kbDiffTilt = regionDiff(bIdle, bTilt, xRange: 115..<275, yRange: 300..<345)
        let kbDiffPout = regionDiff(bIdle, bPout, xRange: 115..<275, yRange: 300..<345)
        XCTAssertLessThan(kbDiffTilt, 0.25, "Mechanical keyboard must remain 100% motionless during head tilt (got \(kbDiffTilt))")
        XCTAssertLessThan(kbDiffPout, 2.0, "Mechanical keyboard must remain motionless in .pout cheek-rest (got \(kbDiffPout))")

        // 3. Emit real Metal GPU proof sheets when `GEMIMI_DUMP_GPU_PROOFS=1` is set
        if ProcessInfo.processInfo.environment["GEMIMI_DUMP_GPU_PROOFS"] == "1" {
            let scratchDir = "/Users/sky_miner/.gemini/antigravity/brain/e474b0d9-1f4d-4191-bdaa-ee5033ccce71/scratch"

            func saveStrip(_ imgs: [CGImage], cols: Int, path: String) throws {
                let rows = (imgs.count + cols - 1) / cols
                let cw = imgs[0].width, ch = imgs[0].height
                let sheetW = cw * cols, sheetH = ch * rows
                let sCtx = try XCTUnwrap(CGContext(
                    data: nil, width: sheetW, height: sheetH, bitsPerComponent: 8, bytesPerRow: sheetW * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ))
                for (i, cg) in imgs.enumerated() {
                    let col = i % cols
                    let row = rows - 1 - (i / cols)
                    sCtx.draw(cg, in: CGRect(x: col * cw, y: row * ch, width: cw, height: ch))
                }
                let outCG = try XCTUnwrap(sCtx.makeImage())
                let rep = NSBitmapImageRep(cgImage: outCG)
                try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: path))
            }

            // Sheet 1: Authentic Artist Hands + Live Detached Ears (`Idle | Left Tap | Right Tap | Dual Chord | Pout`)
            let handSpecs: [(FacialExpression, SpriteName, Bool, Float, Float)] = [
                (.neutral, .idle,     false,  0.0,   0.0),
                (.neutral, .tapLeft,  false, -0.06,  0.04),
                (.neutral, .tapRight, false,  0.04, -0.06),
                (.neutral, .tapLeft,  true,  -0.08,  0.08),
                (.pout,    .pout,     false,  0.10, -0.10)
            ]
            var handImgs: [CGImage] = []
            for spec in handSpecs {
                if let img = coord.renderOffscreenProofCGImage(
                    size: 380, expression: spec.0, bodyPose: spec.1, chordActive: spec.2,
                    earTiltL: spec.3, earTiltR: spec.4
                ) {
                    handImgs.append(img)
                }
            }
            if handImgs.count == 5 {
                try saveStrip(handImgs, cols: 5, path: "\(scratchDir)/metal_planA_typing_and_pout_5frame.png")
            }

            // Sheet 2: Parametric Micro-Expressions & Geometric Real-Eyelash Blink (`Neutral | Smug | Half-Lidded | Drowsy | Mid-Blink | Happy`)
            let exprSpecs: [(FacialExpression, Float?)] = [
                (.neutral,     nil),
                (.smugTease,   nil),
                (.halfLidded,  nil),
                (.drowsyFight, nil),
                (.neutral,     0.42),
                (.happySmile,  nil)
            ]
            var exprImgs: [CGImage] = []
            for (expr, eyeSc) in exprSpecs {
                if let img = coord.renderOffscreenProofCGImage(
                    size: 360, expression: expr, bodyPose: .idle,
                    overrideEyeScaleL: eyeSc, overrideEyeScaleR: eyeSc
                ) {
                    exprImgs.append(img)
                }
            }
            if exprImgs.count == 6 {
                try saveStrip(exprImgs, cols: 6, path: "\(scratchDir)/metal_planA_expressions_and_blink_6frame.png")
            }
        }
    }
}
