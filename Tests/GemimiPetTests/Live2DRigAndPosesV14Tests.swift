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
        XCTAssertEqual(SpriteName.allCases.count, 16)
        for sprite in SpriteName.allCases {
            XCTAssertNotNil(SpriteCatalog.image(for: sprite), "Sprite \(sprite.rawValue) must load from Resources")
        }

        XCTAssertEqual(Live2DLayerAsset.allCases.count, 11)
        for layer in Live2DLayerAsset.allCases {
            XCTAssertNotNil(SpriteCatalog.image(for: layer), "Live2D facial/ear layer \(layer.rawValue) must load from Resources")
        }

        let coordinator = Live2DPetMetalView.Coordinator()
        if coordinator.device != nil {
            XCTAssertTrue(coordinator.isPipelineValid, "Three-pass Metal pipeline (tail + detached ears/ahoge + 2.5D character) must compile cleanly")
        }
    }

    func testParametricMicroExpressionsAsymmetricSmugHalfLiddedAndDrowsyFight() {
        XCTAssertEqual(FacialExpression.allCases.count, 16)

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

    // Every expression pair, split by starting face so the parts can run in parallel.
    func testExpressionPairsConvergePart1() { checkExpressionPairs(part: 0) }
    func testExpressionPairsConvergePart2() { checkExpressionPairs(part: 1) }
    func testExpressionPairsConvergePart3() { checkExpressionPairs(part: 2) }
    func testExpressionPairsConvergePart4() { checkExpressionPairs(part: 3) }

    private func checkExpressionPairs(part: Int) {
        let allFaces = FacialExpression.allCases
        let dt: Float = 1.0 / 60.0

        for (index, fromFace) in allFaces.enumerated() where index % 4 == part {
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
            let scratchDir = ProcessInfo.processInfo.environment["GEMIMI_PROOF_DIR"]
                ?? FileManager.default.temporaryDirectory.path
            try FileManager.default.createDirectory(atPath: scratchDir, withIntermediateDirectories: true)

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

            // Sheet 3: 5 Brand-New Everyday Soft Expressions (`Gentle Smile | Curious Ponder | Sleepy Yawn | Tasty Lick | Soft Surprised`)
            let dailyFaces: [FacialExpression] = [.gentleSmile, .curiousPonder, .sleepyYawn, .tastyLick, .softSurprised]
            var dailyImgs: [CGImage] = []
            for expr in dailyFaces {
                if let img = coord.renderOffscreenProofCGImage(size: 360, expression: expr, bodyPose: .idle) {
                    dailyImgs.append(img)
                }
            }
            if dailyImgs.count == 5 {
                try saveStrip(dailyImgs, cols: 5, path: "\(scratchDir)/metal_daily_5_new_expressions_5frame.png")
            }

            // Hero 1024x1024 transparent production 3-pass Metal render (for README banner & showcase)
            let clearBG = MTLClearColorMake(0.0, 0.0, 0.0, 0.0)
            if let heroCG = coord.renderOffscreenProofCGImage(
                size: 1024,
                expression: .neutral,
                bodyPose: .idle,
                headYaw: -0.06,
                headPitch: 0.02,
                headTilt: 0.012,
                time: 0.55,
                bgColor: clearBG
            ) {
                let rep = NSBitmapImageRep(cgImage: heroCG)
                try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(
                    to: URL(fileURLWithPath: "\(scratchDir)/metal_gemimi_hero_1024.png")
                )
            }
        }
    }

    func testEarRootsHaveZeroWhiteGapAtRestAndExtremeTiltsOnWhiteAndDarkBackgrounds() throws {
        let coord = Live2DPetMetalView.Coordinator()
        guard coord.device != nil else { return }

        let size = 640
        let whiteBG = MTLClearColorMake(1.0, 1.0, 1.0, 1.0)
        let darkBG  = MTLClearColorMake(0.08, 0.09, 0.14, 1.0)

        func rgbaBytes(_ cg: CGImage) throws -> [UInt8] {
            var buf = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            let ctx = try XCTUnwrap(CGContext(
                data: &buf, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            return buf
        }

        // 1. Render real 3-pass Metal GPU frames at native 640px on PURE WHITE and DARK backgrounds
        let restWhite   = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle, headYaw: 0, headPitch: 0, headTilt: 0, time: 0.0, earTiltL: 0, earTiltR: 0, bgColor: whiteBG))
        let restDark    = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle, headYaw: 0, headPitch: 0, headTilt: 0, time: 0.0, earTiltL: 0, earTiltR: 0, bgColor: darkBG))
        let droopWhite  = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle, headYaw: 0, headPitch: 0, headTilt: 0, earTiltL: -0.26, earTiltR: 0.26, bgColor: whiteBG))
        let droopDark   = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle, headYaw: 0, headPitch: 0, headTilt: 0, earTiltL: -0.26, earTiltR: 0.26, bgColor: darkBG))
        let perkWhite   = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle, headYaw: 0, headPitch: 0, headTilt: 0, earTiltL: 0.26, earTiltR: -0.26, bgColor: whiteBG))
        let perkDark    = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle, headYaw: 0, headPitch: 0, headTilt: 0, earTiltL: 0.26, earTiltR: -0.26, bgColor: darkBG))
        let yawWhite    = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle, headYaw: 0.85, headPitch: 0.40, headTilt: 0.055, earTiltL: -0.20, earTiltR: 0.20, bgColor: whiteBG))
        let tapLWhite   = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .tapLeft, headYaw: 0, headPitch: 0, headTilt: 0, earTiltL: -0.22, earTiltR: 0.22, bgColor: whiteBG))
        let poutWhite   = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .pout, bodyPose: .pout, headYaw: 0, headPitch: 0, headTilt: 0, earTiltL: -0.22, earTiltR: 0.22, bgColor: whiteBG))

        let bRestW  = try rgbaBytes(restWhite)
        let bDroopW = try rgbaBytes(droopWhite)
        let bDroopD = try rgbaBytes(droopDark)
        let bPerkW  = try rgbaBytes(perkWhite)
        let bPerkD  = try rgbaBytes(perkDark)

        // 2. Compare rest Metal GPU frame against pristine artist `hakimi_idle.png` composited over pure white across the full ear-root/crown band (`x=140..495, y=70..185`)
        let masterImg = try XCTUnwrap(SpriteCatalog.image(for: .idle))
        let masterCG = try XCTUnwrap(masterImg.cgImage(forProposedRect: nil, context: nil, hints: nil))
        var bMasterW = [UInt8](repeating: 0, count: size * size * 4)
        let mCtx = try XCTUnwrap(CGContext(
            data: &bMasterW, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        mCtx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        mCtx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        mCtx.draw(masterCG, in: CGRect(x: 0, y: 0, width: size, height: size))

        var crownSumDiff = 0.0
        var crownCount = 0.0
        var glaringWhiteNotchPixels = 0
        for y in 70..<185 {
            for x in 140..<495 {
                let i = (y * size + x) * 4
                let dr = abs(Int(bRestW[i]) - Int(bMasterW[i]))
                let dg = abs(Int(bRestW[i + 1]) - Int(bMasterW[i + 1]))
                let db = abs(Int(bRestW[i + 2]) - Int(bMasterW[i + 2]))
                crownSumDiff += Double(dr + dg + db)
                crownCount += 3.0
                let restLum = (Int(bRestW[i]) + Int(bRestW[i + 1]) + Int(bRestW[i + 2])) / 3
                let masterLum = (Int(bMasterW[i]) + Int(bMasterW[i + 1]) + Int(bMasterW[i + 2])) / 3
                if restLum - masterLum > 55 {
                    glaringWhiteNotchPixels += 1
                }
            }
        }
        let meanCrownDiff = crownSumDiff / max(1.0, crownCount)
        XCTAssertLessThan(meanCrownDiff, 2.5, "Rest Metal GPU ear/crown composite must match master hakimi_idle.png cleanly (meanDiff=\(meanCrownDiff))")
        XCTAssertLessThan(glaringWhiteNotchPixels, 20, "Rest Metal GPU ear roots must have ZERO white artifact patches (found \(glaringWhiteNotchPixels))")

        // 3. Verify ZERO background bleed-through (white-vs-dark diff > 45) inside BOTH ear-root attachment junctions even at EXTREME ±0.26 rad tilt!
        func countBleedPixels(_ whiteBuf: [UInt8], _ darkBuf: [UInt8], xRange: Range<Int>, yRange: Range<Int>) -> Int {
            var count = 0
            for y in yRange {
                for x in xRange {
                    let i = (y * size + x) * 4
                    let lumW = (Int(whiteBuf[i]) + Int(whiteBuf[i + 1]) + Int(whiteBuf[i + 2])) / 3
                    let lumD = (Int(darkBuf[i]) + Int(darkBuf[i + 1]) + Int(darkBuf[i + 2])) / 3
                    if lumW - lumD > 45 { count += 1 }
                }
            }
            return count
        }

        // Left & right inner ear-root junction cores (strictly inside head-crown-to-ear contact band)
        let droopLeftRootBleed  = countBleedPixels(bDroopW, bDroopD, xRange: 225..<255, yRange: 96..<128)
        let droopRightRootBleed = countBleedPixels(bDroopW, bDroopD, xRange: 376..<406, yRange: 92..<124)
        let perkLeftOuterBleed  = countBleedPixels(bPerkW, bPerkD, xRange: 162..<190, yRange: 174..<196)
        let perkRightOuterBleed = countBleedPixels(bPerkW, bPerkD, xRange: 446..<468, yRange: 156..<174)

        XCTAssertEqual(droopLeftRootBleed, 0, "Left ear inner root must stay 100% sealed (ZERO white gap) under -0.26 rad airplane droop")
        XCTAssertEqual(droopRightRootBleed, 0, "Right ear inner root must stay 100% sealed (ZERO white gap) under +0.26 rad airplane droop")
        XCTAssertEqual(perkLeftOuterBleed, 0, "Left ear outer root must stay 100% sealed under +0.26 rad inward perk")
        XCTAssertEqual(perkRightOuterBleed, 0, "Right ear outer root must stay 100% sealed under -0.26 rad inward perk")

        // 4. Emit zoomed 6-panel real Metal GPU proof sheet when `GEMIMI_DUMP_GPU_PROOFS=1`
        if ProcessInfo.processInfo.environment["GEMIMI_DUMP_GPU_PROOFS"] == "1" {
            let scratchDir = ProcessInfo.processInfo.environment["GEMIMI_PROOF_DIR"]
                ?? FileManager.default.temporaryDirectory.path
            try FileManager.default.createDirectory(atPath: scratchDir, withIntermediateDirectories: true)
            let cropRect = CGRect(x: 105, y: 15, width: 430, height: 225)
            let frames = [restWhite, restDark, droopWhite, perkWhite, yawWhite, poutWhite]
            let cw = 430, ch = 225, cols = 2, rows = 3
            let sCtx = try XCTUnwrap(CGContext(
                data: nil, width: cw * cols, height: ch * rows, bitsPerComponent: 8, bytesPerRow: cw * cols * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            for (idx, cg) in frames.enumerated() {
                if let cropped = cg.cropping(to: cropRect) {
                    let col = idx % cols
                    let row = rows - 1 - (idx / cols)
                    sCtx.draw(cropped, in: CGRect(x: col * cw, y: row * ch, width: cw, height: ch))
                }
            }
            let outCG = try XCTUnwrap(sCtx.makeImage())
            let rep = NSBitmapImageRep(cgImage: outCG)
            try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(
                to: URL(fileURLWithPath: "\(scratchDir)/metal_ear_root_spotless_proof_6frame.png")
            )
            // Also keep tapLeft verified silently in scope
            XCTAssertEqual(tapLWhite.width, size)
        }
    }

    func testElasticDuangEarFlickAndListeningAirplanePosturesWithZeroGapGPUProof() throws {
        // 1. Verify snappy 0.46s real-kitten 4-phase curve: 先敏捷向下探 -> 65ms 欻的一下收回 -> duang #1 -> duang #2 -> settle
        let dip    = Live2DPetMetalView.Coordinator.evaluateElasticEarFlick(elapsed: 0.095)
        let snap   = Live2DPetMetalView.Coordinator.evaluateElasticEarFlick(elapsed: 0.160)
        let d1Down = Live2DPetMetalView.Coordinator.evaluateElasticEarFlick(elapsed: 0.225)
        let d1Up   = Live2DPetMetalView.Coordinator.evaluateElasticEarFlick(elapsed: 0.290)
        let d2Down = Live2DPetMetalView.Coordinator.evaluateElasticEarFlick(elapsed: 0.350)
        let d2Up   = Live2DPetMetalView.Coordinator.evaluateElasticEarFlick(elapsed: 0.405)
        let end    = Live2DPetMetalView.Coordinator.evaluateElasticEarFlick(elapsed: Live2DPetMetalView.Coordinator.elasticEarFlickDuration)

        XCTAssertLessThan(dip.lift, -0.26, "Phase 1 (先向下探) must briskly fold downward in 3D")
        XCTAssertLessThan(dip.scaleAlong, 0.78, "Phase 1 must foreshorten ear in 3D depth")
        XCTAssertLessThan(dip.tipBend, -0.10, "Phase 1 ear tip must droop softly")
        XCTAssertGreaterThan(snap.lift, 0.14, "Phase 2 (欻的一下收回) must snap crisply upright in ~65ms")
        XCTAssertGreaterThan(snap.scaleAlong, 1.04, "Phase 2 upward snap should open & lift ear")
        XCTAssertLessThan(d1Down.lift, -0.10, "Phase 3 (duang #1) must bounce back down")
        XCTAssertGreaterThan(d1Up.lift, 0.06, "Phase 3 (duang #1) must spring back up")
        XCTAssertLessThan(d2Down.lift, -0.03, "Phase 4 (duang #2) must give a delicate second flutter")
        XCTAssertGreaterThan(d2Up.lift, 0.015, "Phase 4 (duang #2) must pop lightly before settling")
        XCTAssertEqual(end.lift, 0.0, accuracy: 0.001)
        XCTAssertEqual(end.tipBend, 0.0, accuracy: 0.001)

        // Verify C1 smoothness at 60Hz (crisp 65ms feline snap without discontinuities)
        var prev = Live2DPetMetalView.Coordinator.evaluateElasticEarFlick(elapsed: 0.0)
        for step in 1...30 {
            let t = Live2DPetMetalView.Coordinator.elasticEarFlickDuration * Float(step) / 30.0
            let cur = Live2DPetMetalView.Coordinator.evaluateElasticEarFlick(elapsed: t)
            XCTAssertLessThan(abs(cur.lift - prev.lift), 0.19, "Snappy 0.46s kitten flick must stay C1-smooth at 60Hz (step \(step))")
            prev = cur
        }

        // 2. Verify 2.5D Listening Forward vs Airplane Back postures
        let listenL = Live2DPetMetalView.Coordinator.evaluateEarPosture(.listeningForward, time: 0.0, isLeft: true)
        let listenR = Live2DPetMetalView.Coordinator.evaluateEarPosture(.listeningForward, time: 0.0, isLeft: false)
        let planeL  = Live2DPetMetalView.Coordinator.evaluateEarPosture(.airplaneBack, time: 0.0, isLeft: true)
        let planeR  = Live2DPetMetalView.Coordinator.evaluateEarPosture(.airplaneBack, time: 0.0, isLeft: false)
        XCTAssertGreaterThan(listenL.lift, 0.12)
        XCTAssertGreaterThan(listenL.scaleAlong, 1.05, "Listening posture must lift/stretch ears forward")
        XCTAssertLessThan(planeL.lift, -0.20)
        XCTAssertLessThan(planeL.scaleAlong, 0.90, "Airplane posture must foreshorten ears backward in 2.5D")

        // 3. Render real 3-pass Metal GPU frames on PURE WHITE and DARK backgrounds & assert ZERO white-gap root bleed!
        let coord = Live2DPetMetalView.Coordinator()
        guard coord.device != nil else { return }

        let size = 640
        let whiteBG = MTLClearColorMake(1.0, 1.0, 1.0, 1.0)
        let darkBG  = MTLClearColorMake(0.08, 0.09, 0.14, 1.0)

        func rgbaBytes(_ cg: CGImage) throws -> [UInt8] {
            var buf = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            let ctx = try XCTUnwrap(CGContext(
                data: &buf, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            return buf
        }
        func countBleed(_ wBuf: [UInt8], _ dBuf: [UInt8], xRange: Range<Int>, yRange: Range<Int>) -> Int {
            var c = 0
            for y in yRange {
                for x in xRange {
                    let i = (y * size + x) * 4
                    let lumW = (Int(wBuf[i]) + Int(wBuf[i + 1]) + Int(wBuf[i + 2])) / 3
                    let lumD = (Int(dBuf[i]) + Int(dBuf[i + 1]) + Int(dBuf[i + 2])) / 3
                    if lumW - lumD > 45 { c += 1 }
                }
            }
            return c
        }

        let planeW  = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .shyBlush, bodyPose: .idle, earSampleL: planeL, earSampleR: planeR, bgColor: whiteBG))
        let planeD  = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .shyBlush, bodyPose: .idle, earSampleL: planeL, earSampleR: planeR, bgColor: darkBG))
        let listenW = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .curiousFocus, bodyPose: .idle, earSampleL: listenL, earSampleR: listenR, bgColor: whiteBG))
        let listenD = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .curiousFocus, bodyPose: .idle, earSampleL: listenL, earSampleR: listenR, bgColor: darkBG))

        let bPlaneW  = try rgbaBytes(planeW),  bPlaneD  = try rgbaBytes(planeD)
        let bListenW = try rgbaBytes(listenW), bListenD = try rgbaBytes(listenD)

        XCTAssertEqual(countBleed(bPlaneW,  bPlaneD,  xRange: 225..<255, yRange: 96..<128), 0, "Airplane left ear inner root must have 0 white gap")
        XCTAssertEqual(countBleed(bPlaneW,  bPlaneD,  xRange: 376..<406, yRange: 92..<124), 0, "Airplane right ear inner root must have 0 white gap")
        XCTAssertEqual(countBleed(bListenW, bListenD, xRange: 162..<190, yRange: 174..<196), 0, "Listening left ear outer root must have 0 white gap")
        XCTAssertEqual(countBleed(bListenW, bListenD, xRange: 446..<468, yRange: 156..<174), 0, "Listening right ear outer root must have 0 white gap")

        if ProcessInfo.processInfo.environment["GEMIMI_DUMP_GPU_PROOFS"] == "1" {
            let scratchDir = ProcessInfo.processInfo.environment["GEMIMI_PROOF_DIR"]
                ?? FileManager.default.temporaryDirectory.path
            try FileManager.default.createDirectory(atPath: scratchDir, withIntermediateDirectories: true)
            let restW    = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle, earSampleL: EarMotionSample(), earSampleR: EarMotionSample(), bgColor: whiteBG))
            let dipW     = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle, earSampleL: dip, earSampleR: dip, bgColor: whiteBG))
            let snapW    = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .happySmile, bodyPose: .idle, earSampleL: snap, earSampleR: snap, bgColor: whiteBG))
            let d1DownW  = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .gentleSmile, bodyPose: .idle, earSampleL: d1Down, earSampleR: d1Down, bgColor: whiteBG))
            let d1UpW    = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .gentleSmile, bodyPose: .idle, earSampleL: d1Up, earSampleR: d1Up, bgColor: whiteBG))
            let singleLW = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .curiousPonder, bodyPose: .idle, earSampleL: dip, earSampleR: EarMotionSample(), bgColor: whiteBG))

            // 2 rows x 4 cols zoomed upper-head sheet on PURE WHITE:
            // Row 1 (top): Phase 1 先向下探 | Phase 2 欻的一下收回 | Phase 3 duang#1下 | Phase 3 duang#1上
            // Row 0 (bot): 常态静止 | 立起向前倾听 (listening) | 往后压飞机耳 (airplane) | 单耳忽闪 (left probe)
            let frames = [dipW, snapW, d1DownW, d1UpW, restW, listenW, planeW, singleLW]
            let cropRect = CGRect(x: 95, y: 12, width: 450, height: 245)
            let cw = 450, ch = 245, cols = 4, rows = 2
            let sCtx = try XCTUnwrap(CGContext(
                data: nil, width: cw * cols, height: ch * rows, bitsPerComponent: 8, bytesPerRow: cw * cols * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            for (idx, cg) in frames.enumerated() {
                if let cropped = cg.cropping(to: cropRect) {
                    let col = idx % cols
                    let row = rows - 1 - (idx / cols)
                    sCtx.draw(cropped, in: CGRect(x: col * cw, y: row * ch, width: cw, height: ch))
                }
            }
            let outCG = try XCTUnwrap(sCtx.makeImage())
            let rep = NSBitmapImageRep(cgImage: outCG)
            try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(
                to: URL(fileURLWithPath: "\(scratchDir)/metal_ear_duang_and_postures_8frame.png")
            )

            // Also dump a zoomed 4-panel face proof sheet for drowsy/half-lidded/mid-blink eyes (verifying lid-coupled pupil follow & spotless lashes!)
            let fDrowsy   = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .drowsyFight, bodyPose: .idle, bgColor: whiteBG))
            let fHalf     = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .halfLidded, bodyPose: .idle, bgColor: whiteBG))
            let fMidBlink = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .neutral, bodyPose: .idle, overrideEyeScaleL: 0.48, overrideEyeScaleR: 0.48, bgColor: whiteBG))
            let fYawn     = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: size, expression: .sleepyYawn, bodyPose: .idle, bgColor: whiteBG))
            let faceCrop  = CGRect(x: 185, y: 190, width: 280, height: 195)
            let fcw = 280, fch = 195
            let fCtx = try XCTUnwrap(CGContext(
                data: nil, width: fcw * 4, height: fch, bitsPerComponent: 8, bytesPerRow: fcw * 4 * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            for (idx, cg) in [fDrowsy, fHalf, fMidBlink, fYawn].enumerated() {
                if let cropped = cg.cropping(to: faceCrop) {
                    fCtx.draw(cropped, in: CGRect(x: idx * fcw, y: 0, width: fcw, height: fch))
                }
            }
            let fOutCG = try XCTUnwrap(fCtx.makeImage())
            let fRep = NSBitmapImageRep(cgImage: fOutCG)
            try XCTUnwrap(fRep.representation(using: .png, properties: [:])).write(
                to: URL(fileURLWithPath: "\(scratchDir)/metal_drowsy_eye_fix_proof.png")
            )
        }
    }

    func testSpatialTouchWakeupScaleOptionPeekZeroIdleChurnAndStarPendantProof() throws {
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("GemimiPetV15Polish_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let saveURL = tempDir.appendingPathComponent("save_v2.json")
        let state = GameState(saveFileURL: saveURL, loadExisting: false)
        let brain = GardenerBrain(state: state)
        let t0 = Date()

        // 1. Verify ZERO spurious `@Published` emissions during calm steady-state `GardenerBrain.step` ticks!
        state.currentMood = .happy
        state.activeExpression = .neutral
        // Warm up initial circadian sync tick once
        brain.step(dt: 0.25, now: t0)

        var changeEmissions = 0
        let sub = state.objectWillChange.sink { _ in
            changeEmissions += 1
        }
        for i in 1...12 {
            brain.step(dt: 0.25, now: t0.addingTimeInterval(Double(i) * 0.25))
        }
        XCTAssertEqual(changeEmissions, 0, "Calm idle ticks must trigger ZERO spurious @Published SwiftUI re-renders!")

        // Also verify active typing step ticks do NOT spam @Published `save`!
        state.lastKeystrokeAt = t0.addingTimeInterval(4.0)
        changeEmissions = 0
        for i in 1...16 {
            brain.step(dt: 0.25, now: t0.addingTimeInterval(4.0 + Double(i) * 0.25))
        }
        XCTAssertEqual(changeEmissions, 0, "Steady active companion ticks must emit ZERO spurious @Published saves!")
        _ = sub

        // 2. Verify Widget Scale clamping (`70...135`), sizing & persistence + Option-Peek click-through override
        state.setWidgetScalePercent(50)
        XCTAssertEqual(state.save.widgetScalePercent, 70)
        state.setWidgetScalePercent(180)
        XCTAssertEqual(state.save.widgetScalePercent, 135)
        state.setWidgetScalePercent(115)
        XCTAssertEqual(TypingSpritePetView.spriteSize(forScalePercent: 115), 255)

        state.setWidgetOpacityPercent(95)
        state.setClickThroughOpacityPercent(60)
        state.save.clickThroughLocked = true
        state.isOptionPeekActive = false
        XCTAssertEqual(state.effectiveWidgetOpacity, 0.60, accuracy: 0.001)
        state.isOptionPeekActive = true
        XCTAssertEqual(state.effectiveWidgetOpacity, 0.95, accuracy: 0.001)
        state.isOptionPeekActive = false
        state.save.clickThroughLocked = false
        state.persistSave()

        let reloaded = GameState(saveFileURL: saveURL, loadExisting: true)
        XCTAssertEqual(reloaded.save.widgetScalePercent, 115)

        // 3. Verify Anatomical Spatial Touch Zones (tailTip / chin / leftCheek / rightCheek / 4-poke pout)
        XCTAssertEqual(GameState.classifyTouchZone(nx: 0.16, ny: 0.52), .tailTip)
        XCTAssertEqual(GameState.classifyTouchZone(nx: 0.51, ny: 0.56), .chin)
        XCTAssertEqual(GameState.classifyTouchZone(nx: 0.36, ny: 0.48), .leftCheek)
        XCTAssertEqual(GameState.classifyTouchZone(nx: 0.65, ny: 0.48), .rightCheek)
        XCTAssertEqual(GameState.classifyTouchZone(nx: 0.50, ny: 0.25), .crown)

        state.handleSpatialPetTouch(nx: 0.16, ny: 0.52, now: t0.addingTimeInterval(10))
        XCTAssertEqual(state.activeExpression, .softSurprised)

        state.handleSpatialPetTouch(nx: 0.51, ny: 0.56, now: t0.addingTimeInterval(13))
        XCTAssertEqual(state.activeExpression, .cozyPeace)

        state.handleSpatialPetTouch(nx: 0.36, ny: 0.48, now: t0.addingTimeInterval(16))
        XCTAssertEqual(state.activeExpression, .shyBlush)

        // 4. Verify Long-Absence (>8 min) Doze -> Crisp First-Keystroke Wake-Up Reflex!
        state.speechBubble = nil
        state.lastKeystrokeAt = nil
        state.typingCombo = 0
        brain.step(dt: 500.0, now: t0.addingTimeInterval(520))
        XCTAssertTrue(state.isCozyDozing)
        brain.step(dt: 3.0, now: t0.addingTimeInterval(523))
        XCTAssertTrue(state.popups.contains { if case .sleepZzz = $0.style { return true }; return false })

        brain.handleUserKeyImpact(KeyZoneImpact.fromHIDUsage(0x04), now: t0.addingTimeInterval(524))
        XCTAssertFalse(state.isCozyDozing)
        XCTAssertFalse(state.popups.contains { if case .sleepZzz = $0.style { return true }; return false }, "Wake-up must immediately clear sleep zZz popups")
        XCTAssertNotNil(state.speechBubble, "Returning after >=8 min absence must greet user warmly on first keystroke")

        // 5. Render zoomed 3-panel Metal GPU proof of Star Hairclip Twin-Pendant Micro-Sway!
        let coord = Live2DPetMetalView.Coordinator()
        guard coord.device != nil else { return }
        let whiteBG = MTLClearColorMake(1.0, 1.0, 1.0, 1.0)
        let pLeft  = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: 640, expression: .neutral, overridePendulumX: -0.055, bgColor: whiteBG))
        let pRest  = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: 640, expression: .neutral, overridePendulumX:  0.000, bgColor: whiteBG))
        let pRight = try XCTUnwrap(coord.renderOffscreenProofCGImage(size: 640, expression: .neutral, overridePendulumX:  0.055, bgColor: whiteBG))

        if ProcessInfo.processInfo.environment["GEMIMI_DUMP_GPU_PROOFS"] == "1" {
            let scratchDir = ProcessInfo.processInfo.environment["GEMIMI_PROOF_DIR"]
                ?? FileManager.default.temporaryDirectory.path
            try FileManager.default.createDirectory(atPath: scratchDir, withIntermediateDirectories: true)
            let cropRect = CGRect(x: 385, y: 120, width: 145, height: 175)
            let cw = 145, ch = 175
            let ctx = try XCTUnwrap(CGContext(
                data: nil, width: cw * 3, height: ch, bitsPerComponent: 8, bytesPerRow: cw * 3 * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            for (idx, cg) in [pLeft, pRest, pRight].enumerated() {
                if let cropped = cg.cropping(to: cropRect) {
                    ctx.draw(cropped, in: CGRect(x: idx * cw, y: 0, width: cw, height: ch))
                }
            }
            let rep = NSBitmapImageRep(cgImage: try XCTUnwrap(ctx.makeImage()))
            try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(
                to: URL(fileURLWithPath: "\(scratchDir)/metal_star_pendant_sway_proof.png")
            )
        }
    }
}
