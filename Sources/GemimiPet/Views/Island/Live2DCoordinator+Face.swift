import MetalKit
import simd

/// Expression state machine: picks the target face and steps the blink-bridged switch.
extension Live2DPetMetalView.Coordinator {
    func resolveTargetFacialExpression() -> FacialExpression {
        if startleRemaining > 0 {
            return .softSurprised
        }
        if baseMoodPose == .pout {
            return .pout
        }
        if flashExpressionRemaining > 0, let flash = flashExpression {
            return flash
        }
        if contextExpression != .neutral {
            return contextExpression
        }
        if idleMicroExpressionRemaining > 0, let idleExpr = idleMicroExpression {
            return idleExpr
        }
        return .neutral
    }

    func isFacialRigAnimating() -> Bool {
        faceSwitchProgress < 1.0 || speechTalkRemaining > 0 || blinkProgress >= 0 || cozySquintRemaining > 0
    }

    internal struct FrameRigResolution {
        var breathLift: Float
        var useDetachedLayerRig: Bool
        var eyeScaleL: Float
        var eyeScaleR: Float
        var useSmilePlane: Float
        var finalMouthScale: Float
        var switchNodOffset: Float
        var faceOverlayActive: Float
        var isGenuineChord: Bool
        var crispPawL: Float
        var crispPawR: Float
        var committedFace: FacialExpression
        var pendingFace: FacialExpression?
        var faceSwitchProgress: Float
        var rigUpperLidL: Float
        var rigUpperLidR: Float
        var headAnglePos: Float
        var displayedPose: SpriteName
    }

    internal func advanceRigStateMachine(dt: Float, view: MTKView? = nil) -> FrameRigResolution {
        let desiredFace = resolveTargetFacialExpression()

        // 1. Advance Seamless Zero-Crossfade 60-120 FPS Facial Expression Transitions (interruption-friendly on rapid clicks!)
        if desiredFace != committedFace {
            if pendingFace == nil {
                if committedFace.morphsDirectly(to: desiredFace) {
                    committedFace = desiredFace
                    ensureHighRefreshFPS(view)
                } else {
                    transitionFromFace = committedFace
                    pendingFace = desiredFace
                    faceSwitchProgress = 0.0
                    faceSwitchDuration = desiredFace.switchDuration
                    ensureHighRefreshFPS(view)
                }
            } else if let curPendingFace = pendingFace {
                if faceSwitchProgress < faceSwitchApex {
                    pendingFace = desiredFace
                } else if desiredFace != curPendingFace {
                    // Rapid click arrived while eyes were re-opening -> smoothly mirror back into blink close with ZERO pause!
                    transitionFromFace = committedFace
                    pendingFace = desiredFace
                    faceSwitchProgress = max(0.0, min(faceSwitchApex - 0.02, faceSwitchApex * 2.0 - faceSwitchProgress))
                    faceSwitchDuration = min(0.26, desiredFace.switchDuration)
                }
            }
        } else if let pending = pendingFace, pending == committedFace {
            pendingFace = nil
        }

        if faceSwitchProgress < 1.0 {
            let prevProg = faceSwitchProgress
            faceSwitchProgress = min(1.0, faceSwitchProgress + dt / faceSwitchDuration)
            if prevProg < faceSwitchApex && faceSwitchProgress >= faceSwitchApex, let target = pendingFace {
                committedFace = target
                if target == .pout {
                    releaseTapHandImmediately()
                }
                if !target.usesParametricOpenEyeRig {
                    rigUpperLidL = 0
                    rigUpperLidR = 0
                    rigLowerLidL = 0
                    rigLowerLidR = 0
                } else if !transitionFromFace.usesParametricOpenEyeRig {
                    let tRig = target.rigParameters
                    rigUpperLidL = tRig.upperLidDropL
                    rigUpperLidR = tRig.upperLidDropR
                    rigLowerLidL = tRig.lowerLidLiftL
                    rigLowerLidR = tRig.lowerLidLiftR
                }
            }
            if faceSwitchProgress >= 1.0 {
                pendingFace = nil
            }
        }

        let holdParametricLidsDuringClose = (faceSwitchProgress < faceSwitchApex && committedFace.usesParametricOpenEyeRig)
        let rigTargetFace = holdParametricLidsDuringClose ? committedFace : (pendingFace ?? committedFace)
        let breathLift = stepLivingPhysics(
            dt: dt,
            activeFace: rigTargetFace,
            view: view
        )

        // 2. Resolve Independent Per-Hand Artist Typing State (non-pressing hand stays CALMLY resting on keys — NEVER lifts!)
        let leftPressed: Bool
        let rightPressed: Bool
        if committedFace == .pout || (baseMoodPose == .pout && startleRemaining <= 0) {
            handPressHoldL = 0
            handPressHoldR = 0
            handLiftGapL = 0
            handLiftGapR = 0
            typingHoldRemaining = 0
            leftPressed = false
            rightPressed = false
            displayedPose = .pout
        } else {
            leftPressed = (handPressHoldL > 0 && handLiftGapL <= 0)
            rightPressed = (handPressHoldR > 0 && handLiftGapR <= 0)
            if leftPressed && !rightPressed {
                displayedPose = .tapLeft
            } else if rightPressed && !leftPressed {
                displayedPose = .tapRight
            } else if microExpressionRemaining > 0, let micro = microExpressionPose {
                displayedPose = micro
            } else {
                displayedPose = (startleRemaining > 0) ? .idle : baseMoodPose
            }
        }

        // Detached Pass 2 cat ears & ahoge stay 100% LIVE at 60-120 FPS on EVERY sprite (`idle`, `tapLeft`, `tapRight`, chord, AND `pout`!)
        let useDetachedLayerRig = hasDetachedEarAssets

        var eyeScaleL: Float = 1.0
        var eyeScaleR: Float = 1.0
        var switchMouthScale: Float = 1.0
        var switchNodOffset: Float = 0.0
        let targetForPlane = pendingFace ?? committedFace
        let useSmilePlane: Float = (committedFace.usesSmileLashPlane
            || transitionFromFace.usesSmileLashPlane
            || targetForPlane.usesSmileLashPlane) ? 1.0 : 0.0

        if faceSwitchProgress < 1.0 {
            let p = faceSwitchProgress
            switchNodOffset = sin(Float.pi * p) * targetForPlane.switchNod * Self.motionGain(spriteWidth: spriteWidth)
            let isPureLeftWink = (!transitionFromFace.isRightEyeClosed && !targetForPlane.isRightEyeClosed)
                && (transitionFromFace == .playfulWink || targetForPlane == .playfulWink)
            let isClosedToClosedSwap = (transitionFromFace.isLeftEyeClosed && targetForPlane.isLeftEyeClosed
                && transitionFromFace.isRightEyeClosed && targetForPlane.isRightEyeClosed
                && transitionFromFace != targetForPlane)

            if p < faceSwitchApex {
                let u = smoothstep(0.0, 1.0, p / faceSwitchApex)
                eyeScaleL = isClosedToClosedSwap ? mixFloat(1.0, 0.36, u) : (committedFace.isLeftEyeClosed ? 1.0 : mixFloat(1.0, 0.16, u))
                eyeScaleR = isClosedToClosedSwap ? mixFloat(1.0, 0.36, u) : (committedFace.isRightEyeClosed ? 1.0 : (isPureLeftWink ? mixFloat(1.0, 0.88, u) : mixFloat(1.0, 0.16, u)))
                switchMouthScale = mixFloat(1.0, 0.42, u)
            } else {
                let u = smoothstep(0.0, 1.0, (p - faceSwitchApex) / (1.0 - faceSwitchApex))
                let overshoot = 1.0 + sin(Float.pi * u) * 0.022
                eyeScaleL = isClosedToClosedSwap ? mixFloat(0.36, 1.0, u) : (committedFace.isLeftEyeClosed ? 1.0 : min(1.02, mixFloat(0.16, 1.0, u) * overshoot))
                eyeScaleR = isClosedToClosedSwap ? mixFloat(0.36, 1.0, u) : (committedFace.isRightEyeClosed ? 1.0 : (isPureLeftWink ? mixFloat(0.88, 1.0, u) : min(1.02, mixFloat(0.16, 1.0, u) * overshoot)))
                switchMouthScale = mixFloat(0.42, 1.0, u) + sin(Float.pi * u) * targetForPlane.switchMouthOvershoot
            }
        }

        let naturalBlinkClose = computeBlinkWeight()
        if naturalBlinkClose > 0.005 && displayedPose != .pout {
            let blinkScale = mixFloat(1.0, 0.16, naturalBlinkClose)
            if !committedFace.isLeftEyeClosed {
                eyeScaleL = min(eyeScaleL, blinkScale)
            }
            if !committedFace.isRightEyeClosed {
                eyeScaleR = min(eyeScaleR, blinkScale)
            }
        }

        var finalMouthScale = switchMouthScale
        if speechTalkRemaining > 0 && displayedPose != .pout {
            let norm = 1.0 - (speechTalkRemaining / max(0.5, speechTalkTotal))
            let env = sin(Float.pi * min(1.0, norm / 0.18) * 0.5) * smoothstep(1.0, 0.78, norm)
            let wave = 0.65 + 0.48 * sin(elapsedTime * 13.0) * (0.65 + 0.35 * cos(elapsedTime * 5.5))
            finalMouthScale *= mixFloat(1.0, simd_clamp(wave, 0.46, 1.12), env)
        } else if committedFace == .happySmile || committedFace == .starryAwe {
            finalMouthScale *= (0.97 + 0.03 * sin(elapsedTime * 2.8))
        }

        let isLiveBaseBody = (displayedPose != .pout)
        let faceOverlayActive: Float = (isLiveBaseBody && committedFace != .neutral && committedFace.spriteName != .idle) ? 1.0 : 0.0
        let isGenuineChord = isLiveBaseBody && leftPressed && rightPressed
        let crispPawL: Float = (isLiveBaseBody && leftPressed) ? 1.0 : 0.0
        let crispPawR: Float = (isLiveBaseBody && rightPressed) ? 1.0 : 0.0

        return FrameRigResolution(
            breathLift: breathLift,
            useDetachedLayerRig: useDetachedLayerRig,
            eyeScaleL: eyeScaleL,
            eyeScaleR: eyeScaleR,
            useSmilePlane: useSmilePlane,
            finalMouthScale: finalMouthScale,
            switchNodOffset: switchNodOffset,
            faceOverlayActive: faceOverlayActive,
            isGenuineChord: isGenuineChord,
            crispPawL: crispPawL,
            crispPawR: crispPawR,
            committedFace: committedFace,
            pendingFace: pendingFace,
            faceSwitchProgress: faceSwitchProgress,
            rigUpperLidL: rigUpperLidL,
            rigUpperLidR: rigUpperLidR,
            headAnglePos: headAnglePos,
            displayedPose: displayedPose
        )
    }
}
