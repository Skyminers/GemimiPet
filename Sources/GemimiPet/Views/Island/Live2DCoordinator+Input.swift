import AppKit
import MetalKit
import simd

/// What the rest of the app can ask of the character: moods, gestures, key taps, pets.
extension Live2DPetMetalView.Coordinator {
    func setAIChoreographyMode(_ mode: AIChoreographyMode) {
        self.aiMode = mode
        if mode == .none {
            self.aiCustomLook = nil
            self.aiCustomHeadTilt = nil
            self.aiTailMoodSpeed = 1.0
            self.microExpressionPose = nil
            self.microExpressionRemaining = 0
            self.targetHandLean = 0
        } else {
            ensureHighRefreshFPS()
        }
    }

    func setHoloScreenMode(_ mode: HoloScreenMode) {
        self.holoMode = mode
        if mode != .hidden {
            ensureHighRefreshFPS()
        }
    }

    func setAIExpressiveTargets(look: SIMD2<Float>?, headTilt: Float?, tailMoodSpeed: Float) {
        self.aiCustomLook = look
        self.aiCustomHeadTilt = headTilt
        self.aiTailMoodSpeed = tailMoodSpeed
        ensureHighRefreshFPS()
    }

    func receiveHeadNod(intensity: Float) {
        ensureHighRefreshFPS()
        // Gentle, soft nod velocity (never abrupt!)
        pressVelY = min(0.11, pressVelY + 0.085 * intensity)
    }

    func receiveCozySquintBlink(duration: Float) {
        ensureHighRefreshFPS()
        cozySquintTotal = max(0.35, duration)
        cozySquintRemaining = cozySquintTotal
    }

    static let elasticEarFlickDuration: Float = 0.46

    /// Pure 60-120fps C1-smooth evaluator for Hakimi's snappy real-kitten 3D ear flick ("忽闪忽闪"):
    /// Phase 1 (0.000-0.095s): 先敏捷向下探 (crisp 3D fold down `-0.32 rad`, 28% 3D depth compression)
    /// Phase 2 (0.095-0.160s): 欻的一下闪电收回! (65ms explosive feline snap upright `+0.17 rad`)
    /// Phase 3 (0.160-0.290s): duang～ #1 (light crisp rebound `-0.145 -> +0.095 rad`)
    /// Phase 4 (0.290-0.460s): duang～ #2 (delicate rapid micro-flutter `-0.055 -> +0.032 -> 0.0`)
    static func evaluateElasticEarFlick(elapsed: Float) -> EarMotionSample {
        let dur = elasticEarFlickDuration
        guard elapsed >= 0.0 && elapsed <= dur else { return EarMotionSample() }

        func smooth01(_ t: Float) -> Float {
            let c = simd_clamp(t, 0.0, 1.0)
            return c * c * (3.0 - 2.0 * c)
        }
        func seg(_ t: Float, _ t0: Float, _ t1: Float, _ v0: Float, _ v1: Float) -> Float {
            let s = smooth01((t - t0) / max(0.0001, t1 - t0))
            return v0 + (v1 - v0) * s
        }

        let lift: Float
        if elapsed < 0.095 {
            // Phase 1: 先敏捷向下探! (Quick agile 3D duck down)
            lift = seg(elapsed, 0.000, 0.095, 0.0, -0.32)
        } else if elapsed < 0.160 {
            // Phase 2: 欻的一下收回来! (65ms snappy feline recovery whip!)
            lift = seg(elapsed, 0.095, 0.160, -0.32, 0.17)
        } else if elapsed < 0.225 {
            // Phase 3a: duang #1 crisp light rebound down
            lift = seg(elapsed, 0.160, 0.225, 0.17, -0.145)
        } else if elapsed < 0.290 {
            // Phase 3b: duang #1 springy pop up
            lift = seg(elapsed, 0.225, 0.290, -0.145, 0.095)
        } else if elapsed < 0.350 {
            // Phase 4a: duang #2 delicate micro-dip
            lift = seg(elapsed, 0.290, 0.350, 0.095, -0.055)
        } else if elapsed < 0.405 {
            // Phase 4b: duang #2 light final pop
            lift = seg(elapsed, 0.350, 0.405, -0.055, 0.032)
        } else {
            // Crisp settle to neutral
            lift = seg(elapsed, 0.405, dur, 0.032, 0.0)
        }

        // Child Deformer: crisp plush ear-tip follow-through lagging ~20ms behind base snap
        let tipElapsed = elapsed - 0.020
        let tipBend: Float
        if tipElapsed <= 0.0 {
            tipBend = seg(elapsed, 0.0, 0.020, 0.0, -0.03)
        } else if tipElapsed < 0.095 {
            tipBend = seg(tipElapsed, 0.000, 0.095, -0.03, -0.16)
        } else if tipElapsed < 0.160 {
            tipBend = seg(tipElapsed, 0.095, 0.160, -0.16, 0.16)
        } else if tipElapsed < 0.225 {
            tipBend = seg(tipElapsed, 0.160, 0.225, 0.16, -0.10)
        } else if tipElapsed < 0.290 {
            tipBend = seg(tipElapsed, 0.225, 0.290, -0.10, 0.065)
        } else if tipElapsed < 0.350 {
            tipBend = seg(tipElapsed, 0.290, 0.350, 0.065, -0.035)
        } else if tipElapsed < 0.405 {
            tipBend = seg(tipElapsed, 0.350, 0.405, -0.035, 0.020)
        } else {
            tipBend = seg(tipElapsed, 0.405, dur - 0.020, 0.020, 0.0)
        }

        // Asymmetric 3D pitch foreshortening: folding backward/downward dramatically compresses ear height (up to -28%!)
        // while perking upright opens the ear tall & forward!
        let scaleAlong = (lift < 0.0) ? (1.0 + lift * 0.88) : (1.0 + lift * 0.45)
        let scaleAcross = (lift < 0.0) ? (1.0 - lift * 0.16) : (1.0 - lift * 0.12)
        return EarMotionSample(lift: lift, tipBend: tipBend, scaleAlong: scaleAlong, scaleAcross: scaleAcross)
    }

    /// Pure evaluator for Hakimi's two expressive 3D cat-ear postures:
    /// - `.listeningForward`: 整只耳朵立起 + 3D 耳窝向前张开（认真倾听用户心声）
    /// - `.airplaneBack`: 3D 立体向后折平（压缩 ~31% 高度 + 紫色耳背向前翻转收窄粉色耳窝 + 柔和立体阴影）
    static func evaluateEarPosture(_ posture: EarPosture, time: Float = 0.0, isLeft: Bool = true) -> EarMotionSample {
        switch posture {
        case .neutral:
            return EarMotionSample()
        case .listeningForward:
            let phase: Float = isLeft ? 0.0 : 0.75
            let microRadar: Float = sin(time * 2.3 + phase) * 0.020
            return EarMotionSample(
                lift: 0.20 + microRadar,
                tipBend: 0.07 + microRadar * 0.5,
                scaleAlong: 1.08,
                scaleAcross: 0.96
            )
        case .airplaneBack:
            let phase: Float = isLeft ? 0.0 : 0.4
            let softBreath: Float = sin(time * 1.4 + phase) * 0.012
            return EarMotionSample(
                lift: -0.34 + softBreath,
                tipBend: -0.10,
                scaleAlong: 0.69,
                scaleAcross: 1.06
            )
        }
    }

    /// Crisp unilateral Phase-2 recovery ("欻的一下收回来 → duang～两下") triggered when cursor pulls away from "聪明毛"!
    func receiveEarSnapRecovery(_ side: EarFlutterSide) {
        ensureHighRefreshFPS()
        let phase2Start: Float = 0.095
        switch side {
        case .left:
            earFlickDelayL = 0.0
            earFlickAgeL = phase2Start
            earFlickGainL = 0.95
        case .right:
            earFlickDelayR = 0.0
            earFlickAgeR = phase2Start
            earFlickGainR = 0.95
        case .both:
            earFlickDelayL = 0.0
            earFlickDelayR = 0.035
            earFlickAgeL = phase2Start
            earFlickAgeR = phase2Start
            earFlickGainL = 0.95
            earFlickGainR = 0.95
        }
    }

    func receiveEarFlutter(_ side: EarFlutterSide) {
        ensureHighRefreshFPS()
        // Trigger our signature `先向下探 → 欻的一下收回 → duang~duang~` elastic flick!
        // If already mid-flick near settle, restart crisply; if in early anticipation, boost energy smoothly.
        switch side {
        case .left:
            earFlickDelayL = 0.0
            earFlickAgeL = (earFlickAgeL >= 0.0 && earFlickAgeL < 0.14) ? earFlickAgeL : 0.0
            earFlickGainL = 1.0
            earVelL = min(6.5, earVelL + 3.2)
        case .right:
            earFlickDelayR = 0.0
            earFlickAgeR = (earFlickAgeR >= 0.0 && earFlickAgeR < 0.14) ? earFlickAgeR : 0.0
            earFlickGainR = 1.0
            earVelR = min(6.5, earVelR + 3.2)
        case .both:
            let leadLeft = Bool.random()
            earFlickDelayL = leadLeft ? 0.0 : 0.055
            earFlickDelayR = leadLeft ? 0.055 : 0.0
            earFlickAgeL = 0.0
            earFlickAgeR = 0.0
            earFlickGainL = 1.0
            earFlickGainR = 1.0
            earVelL = min(6.5, earVelL + 2.8)
            earVelR = min(6.5, earVelR + 2.8)
        }
    }

    func receiveFlashEarPosture(_ posture: EarPosture, duration: Float, flickAfter: Bool = false) {
        ensureHighRefreshFPS()
        flashEarPosture = posture
        flashEarPostureRemaining = max(0.4, duration)
        flickAfterPostureEnds = flickAfter
    }

    func setContextExpression(_ expression: FacialExpression) {
        if self.contextExpression != expression {
            self.contextExpression = expression
            ensureHighRefreshFPS()
        }
    }

    func receiveFlashExpression(_ expression: FacialExpression, duration: Float) {
        self.flashExpression = expression
        self.flashExpressionRemaining = max(0.45, duration)
        ensureHighRefreshFPS()
    }

    func receiveSpeechStarted(duration: Float) {
        self.speechTalkTotal = min(max(0.85, duration * 0.62), 2.1)
        self.speechTalkRemaining = self.speechTalkTotal
        ensureHighRefreshFPS()
    }

    func receiveMicroExpression(_ pose: SpriteName?, duration: Float) {
        microExpressionPose = pose
        microExpressionRemaining = (pose == nil) ? 0 : max(0.35, duration)
    }

    func releaseTapHandImmediately() {
        typingHoldRemaining = 0
        handPressHoldL = 0
        handPressHoldR = 0
        handLiftGapL = 0
        handLiftGapR = 0
        targetHandLean = 0
    }

    func setMusicGrooveActive(_ active: Bool) {
        isMusicGrooving = active
        if active {
            ensureHighRefreshFPS()
        }
    }

    func triggerHoloSuccessSweep(duration: Float) {
        holoSuccessRemaining = max(holoSuccessRemaining, max(0.8, duration))
        ensureHighRefreshFPS()
    }

    func triggerHoloAlertGlitch(duration: Float) {
        holoGlitchRemaining = max(holoGlitchRemaining, max(1.0, duration))
        ensureHighRefreshFPS()
    }

    func setDrinkFillLevel(_ level: Float) {
        targetDrinkFill = simd_clamp(level, 0.25, 1.0)
    }

    func setCircadianAmbient(nightAmbient: Float, chamomileTeaBlend: Float) {
        targetNightAmbient = simd_clamp(nightAmbient, 0.0, 1.0)
        targetChamomileBlend = simd_clamp(chamomileTeaBlend, 0.0, 1.0)
    }

    func setSubagentWisps(_ specs: [SubagentWispSpec]) {
        let incomingIDs = Set(specs.map(\.id))
        // Mark missing active wisps for graceful arc-back recall into Hakimi's star hairclip!
        for idx in wispSlots.indices {
            if !incomingIDs.contains(wispSlots[idx].id) && !wispSlots[idx].recalling {
                wispSlots[idx].recalling = true
                wispSlots[idx].recallProgress = 0.0
                wispSlots[idx].lastOrbitPos = wispSlots[idx].currentPos
            }
        }
        // Update existing or spawn new wisps (capped at 6 concurrent shader slots for swarm + multi-session constellation)
        for (order, spec) in specs.prefix(6).enumerated() {
            if let existingIdx = wispSlots.firstIndex(where: { $0.id == spec.id }) {
                wispSlots[existingIdx].kind = spec.kind
                wispSlots[existingIdx].recalling = false
                wispSlots[existingIdx].recallProgress = 0.0
            } else if wispSlots.count < 6 {
                let seedPhase = Float(order) * (Float.pi * 2.0 / 6.0) + Float(abs(spec.id.hashValue % 100)) * 0.02
                wispSlots.append(LiveWispSlot(
                    id: spec.id,
                    kind: spec.kind,
                    phaseOffset: seedPhase,
                    spawnProgress: 0.0,
                    recalling: false,
                    recallProgress: 0.0,
                    lastOrbitPos: Self.hairclipAnchor,
                    currentPos: Self.hairclipAnchor,
                    alpha: 0.0
                ))
                receiveEarFlutter(.right)
            }
        }
        if !wispSlots.isEmpty {
            ensureHighRefreshFPS()
        }
    }

    func setAntigravityWorkMode(
        _ mode: AntigravityWorkMode,
        swarmNodeCount: Int,
        concurrentSessions: Int,
        isAwaitingUser: Bool
    ) {
        let modeChanged = (targetWorkMode != mode)
        targetWorkMode = mode
        targetSwarmNodeCount = max(0, min(6, swarmNodeCount))
        targetConcurrentSessions = max(0, concurrentSessions)
        targetIsAwaitingUser = isAwaitingUser
        if modeChanged || mode != .normal || isAwaitingUser || concurrentSessions > 1 {
            ensureHighRefreshFPS()
        }
    }

    func startSignatureMotion(_ kind: SignatureMotionKind) {
        activeSignatureMotion = kind
        startleRemaining = (kind == .holoGlitchStartle) ? Self.startleDuration : 0
        signatureElapsed = 0
        signatureBeatStage = 0
        ensureHighRefreshFPS()
    }

    func setDropHoverAnticipation(_ active: Bool) {
        isDropHovering = active
        if active {
            ensureHighRefreshFPS()
        }
    }

    func receivePetStroke(normalizedX: Float) {
        petStrokeBiasX = simd_clamp((normalizedX - 0.50) * 2.2, -1.0, 1.0)
        petStrokeHold = 1.4
        noteUserInteraction()
    }

    func receiveTailTickleWhip() {
        tailTickleBoost = 1.0
        pendulumVel = simd_clamp(pendulumVel + 0.45, -1.2, 1.2)
        noteUserInteraction()
    }

    func receiveDirectionalTilt(_ angleImpulse: Float) {
        pokeTiltVel = simd_clamp(pokeTiltVel + angleImpulse * 7.5, -0.62, 0.62)
        pendulumVel = simd_clamp(pendulumVel + angleImpulse * 5.2, -1.2, 1.2)
        noteUserInteraction()
    }

    /// Pure kinematic evaluator for every v1.3 signature choreography (C1-smooth in/out envelopes, zero snapping).
    /// Signature offsets are fractions of the sprite, so a small pet needs a larger share: the tallest hop is ~4.5pt at every size.
    static func motionGain(spriteWidth: Float) -> Float {
        5.2 * 155.0 / simd_clamp(spriteWidth, 155.0, 300.0)
    }

    static func evaluateSignatureMotion(_ kind: SignatureMotionKind, elapsed: Float) -> SignatureMotionSample {
        let dur = max(0.2, kind.duration)
        let u = simd_clamp(elapsed / dur, 0.0, 1.0)
        let envIn = min(1.0, u / 0.14)
        let envOut = min(1.0, (1.0 - u) / 0.18)
        let env = (envIn * envIn * (3.0 - 2.0 * envIn)) * (envOut * envOut * (3.0 - 2.0 * envOut))

        var s = SignatureMotionSample()
        switch kind {
        case .subagentSummon:
            if u < 0.28 {
                let k = u / 0.28
                s.headTiltOffset = 0.062 * sin(k * Float.pi * 0.5)
                s.verticalOffset = 0.0040 * sin(k * Float.pi)
                s.lookOverride = SIMD2<Float>(0.56, -0.48)
            } else if u < 0.65 {
                let k = (u - 0.28) / 0.37
                s.headTiltOffset = (0.062 * (1.0 - k) - 0.028 * k) * env
                s.verticalOffset = -0.0054 * sin(k * Float.pi)
                s.lookOverride = SIMD2<Float>(0.56 * (1.0 - k) + 0.18 * k, -0.48 * (1.0 - k) + 0.26 * k)
            } else {
                let k = (u - 0.65) / 0.35
                let sk = k * k * (3.0 - 2.0 * k)
                s.headTiltOffset = -0.028 * (1.0 - sk) * env
                s.verticalOffset = 0.0028 * abs(sin(k * Float.pi * 2.0)) * env
                s.lookOverride = SIMD2<Float>(0.18, 0.26)
            }
            s.tailAmpBoost = 0.065 * env
            s.tailSpeedBoost = 0.75 * env

        case .subagentRecall:
            let wave = sin(u * Float.pi)
            s.headTiltOffset = (-0.044 * cos(u * Float.pi) + 0.012) * env
            s.verticalOffset = -0.0040 * wave
            s.lookOverride = SIMD2<Float>(0.52, -0.44)
            s.tailAmpBoost = 0.055 * env
            s.tailSpeedBoost = 0.65 * env

        case .holoGlitchStartle:
            // Smooth C1 feline recoil + focused lean-in (removed harsh 38Hz tremor jitter!)
            let recoil = sin(u * Float.pi)
            s.headTiltOffset = (-0.044 * recoil - 0.016 * sin(u * Float.pi * 2.0) * env) * env
            s.verticalOffset = (-0.0036 * sin(min(1.0, u * 2.5) * Float.pi) + 0.0022 * u) * env
            s.lookOverride = SIMD2<Float>(0.16, 0.30)
            s.tailAmpBoost = 0.055 * env
            s.tailSpeedBoost = 0.72 * env

        case .holoVictoryCheer:
            let hops = abs(sin(u * Float.pi * 2.0))
            s.headTiltOffset = sin(u * Float.pi * 2.0) * 0.050 * env
            s.verticalOffset = -0.0056 * hops * env
            s.lookOverride = SIMD2<Float>(sin(u * Float.pi * 2.0) * 0.24, -0.20)
            s.tailAmpBoost = 0.085 * env
            s.tailSpeedBoost = 1.05 * env

        case .drinkRefillSavor:
            if u < 0.34 {
                let k = u / 0.34
                let sk = k * k * (3.0 - 2.0 * k)
                s.headTiltOffset = 0.048 * sk
                s.verticalOffset = 0.0036 * sk
                s.lookOverride = SIMD2<Float>(0.80, 0.44)
            } else if u < 0.78 {
                let k = (u - 0.34) / 0.44
                s.headTiltOffset = 0.048 + sin(k * Float.pi * 2.0) * 0.024
                s.verticalOffset = 0.0036 + sin(k * Float.pi * 2.0) * 0.0014
                s.lookOverride = SIMD2<Float>(0.74, 0.38)
            } else {
                let k = (u - 0.78) / 0.22
                let sk = k * k * (3.0 - 2.0 * k)
                s.headTiltOffset = 0.048 * (1.0 - sk)
                s.verticalOffset = 0.0036 * (1.0 - sk) - 0.0028 * sin(k * Float.pi)
                s.lookOverride = SIMD2<Float>(0.74 * (1.0 - sk), 0.38 * (1.0 - sk))
            }
            s.tailAmpBoost = 0.040 * env
            s.tailSpeedBoost = -0.22 * env

        case .dropReceivedInspect:
            if u < 0.28 {
                let k = u / 0.28
                s.headTiltOffset = 0.018 * sin(k * Float.pi)
                s.verticalOffset = 0.0055 * sin(k * Float.pi)
                s.lookOverride = SIMD2<Float>(0.16, 0.30)
            } else {
                let k = (u - 0.28) / 0.72
                s.headTiltOffset = -0.054 * sin(k * Float.pi * 2.0) * env
                s.verticalOffset = -0.0018 * sin(k * Float.pi) * env
                s.lookOverride = SIMD2<Float>(0.14 + sin(k * Float.pi * 2.0) * 0.40, 0.26)
            }
            s.tailAmpBoost = 0.055 * env
            s.tailSpeedBoost = 0.60 * env

        case .dropMagicPurify:
            let kLift = max(0.0, (u - 0.30) / 0.70)
            s.headTiltOffset = sin(u * Float.pi * 2.0) * 0.046 * env
            s.verticalOffset = (u < 0.30) ? (0.0034 * abs(sin(u / 0.30 * Float.pi * 2.0))) : (-0.0054 * sin(kLift * Float.pi))
            s.lookOverride = SIMD2<Float>(0.16, 0.22 - kLift * 0.36)
            s.tailAmpBoost = 0.075 * env
            s.tailSpeedBoost = 0.88 * env

        case .dropMagicLaunch:
            s.headTiltOffset = 0.054 * sin(u * Float.pi) * env
            s.verticalOffset = -0.0058 * sin(u * Float.pi)
            s.lookOverride = SIMD2<Float>(0.18, 0.24 - 0.86 * sin(min(1.0, u * 1.35) * Float.pi * 0.5))
            s.tailAmpBoost = 0.070 * env
            s.tailSpeedBoost = 0.90 * env

        case .backgroundTaskLaunch:
            if u < 0.22 {
                // Dual-key launch crouch press
                let k = u / 0.22
                s.headTiltOffset = -0.022 * sin(k * Float.pi)
                s.verticalOffset = 0.0044 * abs(sin(k * Float.pi * 2.0))
                s.lookOverride = SIMD2<Float>(0.12, 0.36)
            } else if u < 0.68 {
                // Buoyant lift-off gaze tracking the ascending orbital sentinel beacon!
                let k = (u - 0.22) / 0.46
                s.headTiltOffset = 0.056 * sin(k * Float.pi)
                s.verticalOffset = -0.0054 * sin(k * Float.pi)
                s.lookOverride = SIMD2<Float>(
                    0.12 + 0.34 * sin(k * Float.pi * 0.65),
                    0.34 - 0.88 * sin(min(1.0, k * 1.15) * Float.pi * 0.5)
                )
            } else {
                // Reassuring wink & calm radar-watch settle nod
                let k = (u - 0.68) / 0.32
                s.headTiltOffset = -0.026 * sin(k * Float.pi)
                s.verticalOffset = 0.0028 * sin(k * Float.pi)
                s.lookOverride = SIMD2<Float>(0.24 * (1.0 - k) + 0.16 * k, -0.25 * (1.0 - k) + 0.26 * k)
            }
            s.tailAmpBoost = 0.078 * env
            s.tailSpeedBoost = 0.95 * env

        case .swarmFormationCommand:
            // Confident commander survey: graceful left-to-right sweep inspecting orbiting swarm workers -> calm conductor nod!
            let sweep = sin(u * Float.pi * 2.0)
            s.headTiltOffset = sweep * 0.044 * env
            s.verticalOffset = (-0.0038 * sin(u * Float.pi) + 0.0020 * sin(u * Float.pi * 3.0)) * env
            s.lookOverride = SIMD2<Float>(0.14 + sweep * 0.52, -0.10 + 0.22 * (1.0 - sin(u * Float.pi)))
            s.tailAmpBoost = 0.070 * env
            s.tailSpeedBoost = 0.85 * env

        case .boostOverdriveEngage:
            // Crisp energized overdrive lock-in: buoyant upward surge -> slight forward focus dip -> sparkling poise!
            let lift = sin(u * Float.pi)
            s.headTiltOffset = (0.036 * sin(u * Float.pi * 2.0) - 0.012 * lift) * env
            s.verticalOffset = (-0.0052 * sin(min(1.0, u * 1.35) * Float.pi) + 0.0022 * sin(u * Float.pi)) * env
            s.lookOverride = SIMD2<Float>(0.16 + 0.18 * sin(u * Float.pi * 2.0), 0.16 - 0.30 * lift)
            s.tailAmpBoost = 0.088 * env
            s.tailSpeedBoost = 1.15 * env
        }
        return s
    }

    func receiveDirectKeyTap(hand: TapHand, intensity: Float = 1.0, keySpotX: Float? = nil) {
        // Only physical keystrokes carry a key position; Antigravity's simulated taps don't.
        if keySpotX != nil {
            noteUserInteraction()
        } else {
            ensureHighRefreshFPS()
        }

        // Never fire stray taps or keyboard bounce glow while Hakimi is pouting with her hand on her cheek!
        if baseMoodPose == .pout || committedFace == .pout || pendingFace == .pout {
            return
        }

        let clampedIntensity = simd_clamp(intensity, 0.65, 1.25)
        // Keep upper body & head serenely composed during sustained high-frequency flow typing (eliminates head/torso jitter!)
        let flowCalm: Float = 1.0 - typingGroove * 0.65
        let headroom = max(0.15, 1.0 - pressPosY / 0.0085)
        pressVelY = min(0.11, pressVelY + 0.068 * clampedIntensity * headroom * flowCalm)
        ahogeAngleVel = simd_clamp(ahogeAngleVel + (hand == .left ? -0.68 : 0.68) * clampedIntensity * flowCalm, -2.6, 2.6)

        // Independent per-hand hold + anti-twitch lift-cycle ceiling (~8Hz smooth rhythmic cadence even under 30Hz key-repeat!)
        // Also guarantee a fresh press stays visibly down for >= 85ms before any rapid same-hand re-tap triggers a lift pulse!
        let holdDuration: Float = (typingGroove > 0.35) ? 0.112 : 0.138
        if hand == .left {
            if handPressHoldL > 0.015 {
                if (elapsedTime - lastLiftCycleStartL) >= 0.095 && handLiftGapL <= 0 {
                    handLiftGapL = 0.046
                    lastLiftCycleStartL = elapsedTime
                }
            } else {
                lastLiftCycleStartL = elapsedTime
            }
            handPressHoldL = holdDuration + handLiftGapL
            strikeVelL = min(8.0, strikeVelL + 5.2 * clampedIntensity)
            targetHandLean = -0.0045 * clampedIntensity * flowCalm
            lastTapTimeL = elapsedTime
        } else {
            if handPressHoldR > 0.015 {
                if (elapsedTime - lastLiftCycleStartR) >= 0.095 && handLiftGapR <= 0 {
                    handLiftGapR = 0.046
                    lastLiftCycleStartR = elapsedTime
                }
            } else {
                lastLiftCycleStartR = elapsedTime
            }
            handPressHoldR = holdDuration + handLiftGapR
            strikeVelR = min(8.0, strikeVelR + 5.2 * clampedIntensity)
            targetHandLean = 0.0045 * clampedIntensity * flowCalm
            lastTapTimeR = elapsedTime
        }
        typingHoldRemaining = max(typingHoldRemaining, 0.24)
        keyGlow = min(1.15, max(keyGlow, 0.85 * clampedIntensity))
    }

    func receiveDirectPokeBounce() {
        ensureHighRefreshFPS()
        pokeTiltVel = simd_clamp(pokeTiltVel + (Bool.random() ? 0.42 : -0.42), -0.55, 0.55)
        receiveEarFlutter(.both)
    }
}
