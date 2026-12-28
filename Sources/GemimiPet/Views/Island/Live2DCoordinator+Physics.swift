import AppKit
import MetalKit
import simd

/// Per-frame springs: breath, head, ears, tail, hands, wisps and holo screen.
extension Live2DPetMetalView.Coordinator {
    // MARK: - 18-Bone Constant-Length Skeletal Tail Ribbon Builder

    func buildSkeletalTailRibbon(overridePhase: Float? = nil, overrideAmp: Float? = nil) -> [TailVertex] {
        var verts = [TailVertex]()
        verts.reserveCapacity((Self.tailSegments + 1) * 2)
        fillSkeletalTailRibbon(into: &verts, overridePhase: overridePhase, overrideAmp: overrideAmp)
        return verts
    }

    func fillSkeletalTailRibbon(
        into verts: inout [TailVertex],
        overridePhase: Float? = nil,
        overrideAmp: Float? = nil
    ) {
        let n = Self.tailSegments
        verts.removeAll(keepingCapacity: true)

        let phase = overridePhase ?? tailPhase
        let amp = overrideAmp ?? tailAmp

        var jointUV = SIMD2<Float>(0.320, 0.775)
        let totalSpineLen: Float = 0.415
        let segLen = totalSpineLen / Float(n)
        let halfWidth: Float = 0.5 * totalSpineLen * (0.34 / 0.82)

        let baseSwing = amp * sin(phase)

        for i in 0...n {
            let s = Float(i) / Float(n)

            let restAngle: Float = 1.08 * pow(1.0 - s, 1.45) - typingGroove * 0.04
            // Smooth fluid S-wave phase propagation along spine
            let tipFollow = amp * 0.74 * sin(phase - s * 2.15) * pow(s, 0.88)
            let alpha = restAngle + baseSwing * 0.35 + tipFollow

            let dir = SIMD2<Float>(-sin(alpha), -cos(alpha))
            let norm = SIMD2<Float>(cos(alpha), -sin(alpha))

            let leftUVPos = jointUV - norm * halfWidth
            let rightUVPos = jointUV + norm * halfWidth

            let leftNDC = SIMD2<Float>(leftUVPos.x * 2.0 - 1.0, 1.0 - leftUVPos.y * 2.0)
            let rightNDC = SIMD2<Float>(rightUVPos.x * 2.0 - 1.0, 1.0 - rightUVPos.y * 2.0)

            let texV = 0.90 - s * 0.82
            verts.append(TailVertex(position: leftNDC, uv: SIMD2<Float>(0.36, texV)))
            verts.append(TailVertex(position: rightNDC, uv: SIMD2<Float>(0.70, texV)))

            if i < n {
                jointUV += dir * segLen
            }
        }
    }

    // MARK: - Living Breath, Multi-Spring Live2D Facial Rig & Critically-Damped Physics

    func stepLivingPhysics(
        dt: Float,
        activeFace: FacialExpression,
        view: MTKView?
    ) -> Float {
        elapsedTime += dt

        if handLiftGapL > 0 {
            handLiftGapL = max(0, handLiftGapL - dt)
        }
        if handLiftGapR > 0 {
            handLiftGapR = max(0, handLiftGapR - dt)
        }
        if handPressHoldL > 0 {
            handPressHoldL = max(0, handPressHoldL - dt)
        }
        if handPressHoldR > 0 {
            handPressHoldR = max(0, handPressHoldR - dt)
        }
        if handPressHoldL <= 0 && handPressHoldR <= 0 {
            targetHandLean *= exp(-dt * 12.0)
        }
        if microExpressionRemaining > 0 {
            microExpressionRemaining = max(0, microExpressionRemaining - dt)
            if microExpressionRemaining <= 0 {
                microExpressionPose = nil
            }
        }
        if flashExpressionRemaining > 0 {
            flashExpressionRemaining = max(0, flashExpressionRemaining - dt)
            if flashExpressionRemaining <= 0 {
                flashExpression = nil
            }
        }
        if idleMicroExpressionRemaining > 0 {
            idleMicroExpressionRemaining = max(0, idleMicroExpressionRemaining - dt)
            if idleMicroExpressionRemaining <= 0 {
                idleMicroExpression = nil
            }
        }
        startleRemaining = max(0, startleRemaining - dt)
        if speechTalkRemaining > 0 {
            speechTalkRemaining = max(0, speechTalkRemaining - dt)
        }
        if cozySquintRemaining > 0 {
            cozySquintRemaining = max(0, cozySquintRemaining - dt)
        }

        if typingHoldRemaining > 0 {
            typingHoldRemaining -= dt
            typingGroove = min(1.0, typingGroove + dt * 2.2)
            if typingHoldRemaining <= 0 {
                typingHoldRemaining = 0
                targetHandLean = 0
            }
        } else {
            typingGroove = max(0.0, typingGroove - dt * 1.1)
        }

        if activeBoostRemaining > 0 {
            activeBoostRemaining = max(0, activeBoostRemaining - dt)
        }
        userInteractionRemaining = max(0, userInteractionRemaining - dt)
        // Adaptive 60/120 FPS ProMotion governor (always >=60 FPS when visible; 120 FPS during active motion; 8 FPS when occluded!)
        fpsSyncCountdown -= dt
        if fpsSyncCountdown <= 0 {
            fpsSyncCountdown = 0.45
            syncOptimalDisplayFPS(view)
        }

        // Smooth drop-hover anticipation blend
        let targetDropHover: Float = isDropHovering ? 1.0 : 0.0
        dropHoverBlend += (targetDropHover - dropHoverBlend) * min(1.0, dt * 6.0)

        // Step Dedicated Signature Motion Choreography Timeline & One-Shot Beats
        var sigSample = SignatureMotionSample()
        if let motion = activeSignatureMotion {
            signatureElapsed += dt
            let dur = motion.duration
            let u = simd_clamp(signatureElapsed / dur, 0.0, 1.0)
            sigSample = Self.evaluateSignatureMotion(motion, elapsed: signatureElapsed)

            switch motion {
            case .subagentSummon:
                if signatureBeatStage == 0 && u >= 0.26 {
                    signatureBeatStage = 1
                    receiveEarFlutter(.right)
                    receiveFlashExpression(.gentleSmile, duration: 1.55)
                    ahogeWhipVelY = min(0.14, ahogeWhipVelY + 0.09)
                }
            case .subagentRecall:
                if signatureBeatStage == 0 && u >= 0.40 {
                    signatureBeatStage = 1
                    receiveEarFlutter(.both)
                    receiveFlashExpression(.playfulWink, duration: 1.45)
                }
            case .holoGlitchStartle:
                if signatureBeatStage == 0 {
                    signatureBeatStage = 1
                    receiveEarFlutter(.both)
                }
            case .holoVictoryCheer:
                if signatureBeatStage == 0 {
                    signatureBeatStage = 1
                    receiveEarFlutter(.left)
                    receiveFlashExpression(.happySmile, duration: 1.1)
                } else if signatureBeatStage == 1 && u >= 0.50 {
                    signatureBeatStage = 2
                    receiveEarFlutter(.right)
                    receiveFlashExpression(.playfulWink, duration: 1.5)
                }
            case .drinkRefillSavor:
                if signatureBeatStage == 0 && u >= 0.05 {
                    signatureBeatStage = 1
                    receiveFlashExpression(.tastyLick, duration: 0.72)
                } else if signatureBeatStage == 1 && u >= 0.36 {
                    signatureBeatStage = 2
                    receiveFlashExpression(.cozyPeace, duration: 0.85)
                } else if signatureBeatStage == 2 && u >= 0.78 {
                    signatureBeatStage = 3
                    receiveFlashExpression(.gentleSmile, duration: 1.8)
                    receiveEarFlutter(.both)
                }
            case .dropReceivedInspect:
                if signatureBeatStage == 0 && u >= 0.04 {
                    signatureBeatStage = 1
                    receiveEarFlutter(.both)
                    receiveFlashExpression(.softSurprised, duration: 0.95)
                } else if signatureBeatStage == 1 && u >= 0.42 {
                    signatureBeatStage = 2
                    receiveFlashExpression(.curiousPonder, duration: 1.45)
                }
            case .dropMagicPurify:
                if signatureBeatStage == 0 && u >= 0.05 {
                    signatureBeatStage = 1
                    receiveDirectKeyTap(hand: .left, intensity: 0.90)
                } else if signatureBeatStage == 1 && u >= 0.25 {
                    signatureBeatStage = 2
                    receiveDirectKeyTap(hand: .right, intensity: 1.05)
                    receiveEarFlutter(.both)
                    receiveFlashExpression(.happySmile, duration: 1.8)
                }
            case .dropMagicLaunch:
                if signatureBeatStage == 0 && u >= 0.06 {
                    signatureBeatStage = 1
                    receiveDirectKeyTap(hand: .right, intensity: 1.12)
                    receiveEarFlutter(.right)
                } else if signatureBeatStage == 1 && u >= 0.34 {
                    signatureBeatStage = 2
                    receiveFlashExpression(.playfulWink, duration: 1.9)
                }
            case .backgroundTaskLaunch:
                if signatureBeatStage == 0 && u >= 0.03 {
                    signatureBeatStage = 1
                    receiveDirectKeyTap(hand: .left, intensity: 0.95)
                } else if signatureBeatStage == 1 && u >= 0.14 {
                    signatureBeatStage = 2
                    receiveDirectKeyTap(hand: .right, intensity: 1.08)
                } else if signatureBeatStage == 2 && u >= 0.25 {
                    signatureBeatStage = 3
                    receiveEarFlutter(.both)
                    receiveFlashExpression(.softSurprised, duration: 0.90)
                    ahogeWhipVelY = min(0.15, ahogeWhipVelY + 0.10)
                } else if signatureBeatStage == 3 && u >= 0.68 {
                    signatureBeatStage = 4
                    receiveEarFlutter(.right)
                    receiveFlashExpression(.playfulWink, duration: 1.65)
                }
            case .swarmFormationCommand:
                if signatureBeatStage == 0 && u >= 0.08 {
                    signatureBeatStage = 1
                    receiveEarFlutter(.left)
                    receiveFlashExpression(.happySmile, duration: 1.8)
                } else if signatureBeatStage == 1 && u >= 0.45 {
                    signatureBeatStage = 2
                    receiveEarFlutter(.right)
                } else if signatureBeatStage == 2 && u >= 0.78 {
                    signatureBeatStage = 3
                    receiveHeadNod(intensity: 0.65)
                    receiveFlashExpression(.gentleSmile, duration: 1.4)
                }
            case .boostOverdriveEngage:
                if signatureBeatStage == 0 && u >= 0.05 {
                    signatureBeatStage = 1
                    receiveEarFlutter(.both)
                    receiveFlashExpression(.gentleSmile, duration: 2.2)
                    ahogeWhipVelY = min(0.16, ahogeWhipVelY + 0.12)
                } else if signatureBeatStage == 1 && u >= 0.36 {
                    signatureBeatStage = 2
                    receiveDirectKeyTap(hand: .right, intensity: 1.06)
                } else if signatureBeatStage == 2 && u >= 0.56 {
                    signatureBeatStage = 3
                    receiveDirectKeyTap(hand: .left, intensity: 1.06)
                }
            }

            if signatureElapsed >= dur {
                activeSignatureMotion = nil
                signatureElapsed = 0
                signatureBeatStage = 0
            }
        }
        let targetSigVertical = sigSample.verticalOffset * Self.motionGain(spriteWidth: spriteWidth) - dropHoverBlend * 0.0024
        signatureVerticalOffsetPos += (targetSigVertical - signatureVerticalOffsetPos) * min(1.0, dt * 30.0)

        // Enhanced 4-beat bar phrasing for external music groove (~102 BPM)
        let targetMusicBlend: Float = (isMusicGrooving && aiMode == .none && typingGroove < 0.15 && activeSignatureMotion == nil) ? 1.0 : 0.0
        musicGrooveBlend += (targetMusicBlend - musicGrooveBlend) * min(1.0, dt * 1.6)
        if musicGrooveBlend > 0.25 {
            musicBeatEarCountdown -= dt
            if musicBeatEarCountdown <= 0 {
                musicBeatEarCountdown = 0.59 // Every quarter-note beat at ~102 BPM!
                musicBarCounter = (musicBarCounter + 1) % 8
                if musicBarCounter % 2 == 1 {
                    // Beats 2 & 4: subtle alternating ear bounce!
                    let side: EarFlutterSide = (musicBarCounter % 4 == 1) ? .left : .right
                    switch side {
                    case .left: earVelL = min(6.2, earVelL + 3.4 * musicGrooveBlend)
                    case .right: earVelR = min(6.2, earVelR + 3.4 * musicGrooveBlend)
                    case .both: break
                    }
                }
                if musicBarCounter == 6 && flashExpressionRemaining <= 0 && idleMicroExpressionRemaining <= 0 {
                    // Every 2 bars: warm happy groove expression!
                    let musicFaces: [FacialExpression] = [.gentleSmile, .happySmile, .cozyPeace, .playfulWink]
                    idleMicroExpression = musicFaces.randomElement() ?? .gentleSmile
                    idleMicroExpressionRemaining = 2.0
                }
            }
        }

        if holoSuccessRemaining > 0 {
            holoSuccessRemaining = max(0, holoSuccessRemaining - dt)
        }
        if holoGlitchRemaining > 0 {
            holoGlitchRemaining = max(0, holoGlitchRemaining - dt)
        }

        // Smooth spring unfold/collapse for floating holographic screen (`~0.34s` silky projection; stays open during transient victory/glitch flash!)
        let shouldHoloBeOpen = (holoMode != .hidden) || (holoSuccessRemaining > 0.05) || (holoGlitchRemaining > 0.05)
        let targetHoloOpen: Float = shouldHoloBeOpen ? 1.0 : 0.0
        let holoAccel = (targetHoloOpen - holoOpenPos) * 56.0 - holoOpenVel * 14.5
        holoOpenVel += holoAccel * dt
        holoOpenPos = simd_clamp(holoOpenPos + holoOpenVel * dt, 0.0, 1.02)

        if shouldHoloBeOpen {
            let wantFile: Float = (holoMode == .fileInspector) ? 1.0 : 0.0
            let wantAna: Float = (holoMode == .deepAnalysis) ? 1.0 : 0.0
            let wantTerm: Float = (holoMode == .terminalMatrix || holoMode == .emeraldSuccess || holoMode == .amberGlitch
                || (holoMode == .hidden && (holoSuccessRemaining > 0 || holoGlitchRemaining > 0))) ? 1.0 : 0.0
            let wantSwarm: Float = (holoMode == .swarmNetwork) ? 1.0 : 0.0
            let wantBoost: Float = (holoMode == .boostOverdrive) ? 1.0 : 0.0
            let wantPlan: Float = (holoMode == .planBlueprint) ? 1.0 : 0.0
            let rate = min(1.0, dt * 6.5)
            holoFileBlend += (wantFile - holoFileBlend) * rate
            holoAnalysisBlend += (wantAna - holoAnalysisBlend) * rate
            holoTerminalBlend += (wantTerm - holoTerminalBlend) * rate
            holoSwarmBlend += (wantSwarm - holoSwarmBlend) * rate
            holoBoostBlend += (wantBoost - holoBoostBlend) * rate
            holoPlanBlend += (wantPlan - holoPlanBlend) * rate
        }

        // Smooth Antigravity mode aura interpolation (0.35s silky transitions, zero snapping)
        let modeRate = min(1.0, dt * 4.5)
        modeSwarmPos += ((targetWorkMode == .swarm ? 1.0 : 0.0) - modeSwarmPos) * modeRate
        modeBoostPos += ((targetWorkMode == .boost ? 1.0 : 0.0) - modeBoostPos) * modeRate
        modeGoalPos += ((targetWorkMode == .goal ? 1.0 : 0.0) - modeGoalPos) * modeRate
        modeAwaitingPos += ((targetIsAwaitingUser ? 1.0 : 0.0) - modeAwaitingPos) * modeRate

        // Elastic drop-in / lift-off springs for bespoke Mode Accessories (100% opaque — zero alpha crossfade!)
        let wantAccSwarm: Float = (targetWorkMode == .swarm) ? 1.0 : 0.0
        let swarmAccAccel = (wantAccSwarm - accSwarmPos) * 165.0 - accSwarmVel * 17.5
        accSwarmVel += swarmAccAccel * dt
        accSwarmPos = simd_clamp(accSwarmPos + accSwarmVel * dt, 0.0, 1.14)
        if wantAccSwarm == 0.0 && accSwarmPos < 0.01 && abs(accSwarmVel) < 0.05 {
            accSwarmPos = 0.0; accSwarmVel = 0.0
        }

        let wantAccBoost: Float = (targetWorkMode == .boost) ? 1.0 : 0.0
        let boostAccAccel = (wantAccBoost - accBoostPos) * 175.0 - accBoostVel * 18.0
        accBoostVel += boostAccAccel * dt
        accBoostPos = simd_clamp(accBoostPos + accBoostVel * dt, 0.0, 1.14)
        if wantAccBoost == 0.0 && accBoostPos < 0.01 && abs(accBoostVel) < 0.05 {
            accBoostPos = 0.0; accBoostVel = 0.0
        }

        // Smooth circadian lighting & living drink level interpolation
        nightAmbientPos += (targetNightAmbient - nightAmbientPos) * min(1.0, dt * 1.8)
        drinkFillPos += (targetDrinkFill - drinkFillPos) * min(1.0, dt * 3.5)
        chamomileBlendPos += (targetChamomileBlend - chamomileBlendPos) * min(1.0, dt * 1.8)

        // Step Multi-Agent & Multi-Session Constellation Wisps (up to 6 wisps: synchronized Swarm ring, Boost dual-helix, or outer multi-session satellites!)
        if !wispSlots.isEmpty {
            let orbitCenter = SIMD2<Float>(0.562, holoOpenPos > 0.25 ? 0.612 : 0.565)
            let activeCount = max(1, wispSlots.filter { !$0.recalling }.count)
            var activeOrdinal = 0
            var idx = 0
            while idx < wispSlots.count {
                var slot = wispSlots[idx]
                let isOuterSessionSatellite = slot.id.hasPrefix("session:")
                let orbitPos: SIMD2<Float>
                let theta: Float
                if modeSwarmPos > 0.35 && !isOuterSessionSatellite {
                    // Synchronized hexagonal swarm formation ring around the 3D holographic workspace!
                    let formationAngle = Float(activeOrdinal) * (Float.pi * 2.0 / Float(activeCount))
                    theta = elapsedTime * 1.42 + formationAngle
                    orbitPos = SIMD2<Float>(
                        orbitCenter.x + cos(theta) * 0.228,
                        orbitCenter.y + sin(theta) * 0.104 - cos(theta) * 0.028
                    )
                } else if modeBoostPos > 0.35 {
                    // Energetic Boost dual-helix high-tempo figure-8 orbit!
                    theta = elapsedTime * 2.48 + slot.phaseOffset
                    orbitPos = SIMD2<Float>(
                        orbitCenter.x + cos(theta) * 0.242,
                        orbitCenter.y + sin(theta * 2.0) * 0.072 - cos(theta) * 0.032
                    )
                } else if isOuterSessionSatellite {
                    // Wider serene outer-halo orbit distinguishing concurrent background workspaces from local subagents!
                    theta = elapsedTime * 1.18 + slot.phaseOffset
                    orbitPos = SIMD2<Float>(
                        orbitCenter.x + cos(theta) * 0.278,
                        orbitCenter.y - 0.025 + sin(theta * 1.25) * 0.112 - cos(theta) * 0.034
                    )
                } else {
                    theta = elapsedTime * 1.78 + slot.phaseOffset
                    orbitPos = SIMD2<Float>(
                        orbitCenter.x + cos(theta) * 0.235,
                        orbitCenter.y + sin(theta * 1.5) * 0.088 - cos(theta) * 0.032
                    )
                }
                if !slot.recalling { activeOrdinal += 1 }
                if slot.recalling {
                    slot.recallProgress = min(1.0, slot.recallProgress + dt / 0.40)
                    let u = smoothstep(0.0, 1.0, slot.recallProgress)
                    let arcLift = sin(Float.pi * u) * 0.075
                    var p = slot.lastOrbitPos * (1.0 - u) + Self.hairclipAnchor * u
                    p.y -= arcLift
                    slot.currentPos = p
                    slot.alpha = sin(Float.pi * (0.5 * (1.0 - u) + 0.15))
                    if slot.recallProgress >= 1.0 {
                        receiveEarFlutter(.right)
                        wispSlots.remove(at: idx)
                        continue
                    }
                } else {
                    slot.spawnProgress = min(1.0, slot.spawnProgress + dt / 0.46)
                    let u = smoothstep(0.0, 1.0, slot.spawnProgress)
                    let arcLift = sin(Float.pi * u) * 0.055
                    var p = Self.hairclipAnchor * (1.0 - u) + orbitPos * u
                    p.y -= arcLift
                    slot.currentPos = p
                    slot.lastOrbitPos = orbitPos
                    let depthGlow: Float = 0.84 + 0.16 * sin(theta)
                    slot.alpha = u * depthGlow
                }
                wispSlots[idx] = slot
                idx += 1
            }
        }

        // Calm proximity-gated cursor awareness + Real-Kitten "聪明毛" Unilateral Ear-Tip Proximity Reflex!
        // Throttled to 30Hz (`0.033s`) so we cut WindowServer IPC (`NSEvent.mouseLocation` + `win.frame`) by 75% with <33ms latency!
        earTipTriggerCooldownL = max(0.0, earTipTriggerCooldownL - dt)
        earTipTriggerCooldownR = max(0.0, earTipTriggerCooldownR - dt)
        mousePollAccum += dt
        if mousePollAccum >= 0.033 {
            mousePollAccum = 0
            let currentMouse = NSEvent.mouseLocation
            var nextProximity: Float = 0.0
            var nextMouseDist: Float = 9999.0
            var nextHoverL: Float = 0.0
            var nextHoverR: Float = 0.0
            let mouseMoveDist = hypot(currentMouse.x - prevMouseLocation.x, currentMouse.y - prevMouseLocation.y)

            if let view = hostedView, let win = view.window {
                let winFrame = win.frame
                nextMouseDist = Float(hypot(currentMouse.x - winFrame.midX, currentMouse.y - winFrame.midY))
                nextProximity = smoothstep(240.0, 85.0, nextMouseDist)
                cachedCursorDelta = SIMD2<Float>(
                    Float(currentMouse.x - winFrame.midX) / 240.0,
                    Float(winFrame.midY + 18.0 - currentMouse.y) / 210.0
                )

                if nextMouseDist < 245.0, view.bounds.width > 1.0, view.bounds.height > 1.0 {
                    let ptInWin = win.convertPoint(fromScreen: currentMouse)
                    let ptInView = view.convert(ptInWin, from: nil)
                    let mu = Float(ptInView.x / view.bounds.width)
                    let mv = Float(1.0 - ptInView.y / view.bounds.height)
                    // Left ear tip ("左耳聪明毛") around UV (0.242, 0.105), Right ear tip ("右耳聪明毛") around UV (0.728, 0.092)
                    let dEarL = hypot(mu - 0.242, mv - 0.105)
                    let dEarR = hypot(mu - 0.728, mv - 0.092)
                    nextHoverL = smoothstep(0.145, 0.045, dEarL)
                    nextHoverR = smoothstep(0.145, 0.045, dEarR)

                    let nowGrazingL = dEarL < 0.125
                    let nowGrazingR = dEarR < 0.125
                    if nowGrazingL && earFlickAgeL < 0.0 && earTipTriggerCooldownL <= 0.0 {
                        let isTeasing = !wasGrazingEarTipL || mouseMoveDist > 2.0
                        earTipTriggerCooldownL = isTeasing ? 0.56 : 0.92
                        receiveEarFlutter(.left)
                    } else if !nowGrazingL && wasGrazingEarTipL {
                        earTipTriggerCooldownL = min(earTipTriggerCooldownL, 0.16)
                    }
                    if nowGrazingR && earFlickAgeR < 0.0 && earTipTriggerCooldownR <= 0.0 {
                        let isTeasing = !wasGrazingEarTipR || mouseMoveDist > 2.0
                        earTipTriggerCooldownR = isTeasing ? 0.56 : 0.92
                        receiveEarFlutter(.right)
                    } else if !nowGrazingR && wasGrazingEarTipR {
                        earTipTriggerCooldownR = min(earTipTriggerCooldownR, 0.16)
                    }
                    wasGrazingEarTipL = nowGrazingL
                    wasGrazingEarTipR = nowGrazingR
                } else {
                    wasGrazingEarTipL = false
                    wasGrazingEarTipR = false
                }
            }

            cachedMouseDist = nextMouseDist
            cachedTargetProximity = nextProximity
            cachedTargetSmartHoverL = nextHoverL
            cachedTargetSmartHoverR = nextHoverR

            if mouseMoveDist > 2.5 {
                prevMouseLocation = currentMouse
                timeSinceMouseMoved = 0
                if nextMouseDist < 230 {
                    activeBoostRemaining = max(activeBoostRemaining, 0.9)
                    if idleSoulMood != .cursorFollow {
                        idleSoulMood = .cursorFollow
                        idleSoulCountdown = Float.random(in: 20.0...32.0)
                    }
                }
            } else {
                timeSinceMouseMoved += 0.033
            }
        }
        let mouseDist = cachedMouseDist
        _ = mouseDist
        cursorProximityPos += (cachedTargetProximity - cursorProximityPos) * min(1.0, dt * 3.2)
        smartHairHoverL += (cachedTargetSmartHoverL - smartHairHoverL) * min(1.0, dt * 16.0)
        smartHairHoverR += (cachedTargetSmartHoverR - smartHairHoverR) * min(1.0, dt * 16.0)
        smartHairTwitchL *= exp(-dt * 14.0)
        smartHairTwitchR *= exp(-dt * 14.0)

        // Serene Autonomous Idle Soul + Natural Everyday Daily Expression Variety (calm & cozy, never distracting!)
        if aiMode == .none && typingGroove < 0.05 && displayedPose != .pout && contextExpression == .neutral {
            idleSoulCountdown -= dt
            if idleSoulCountdown <= 0 {
                let roll = Float.random(in: 0...1)
                if roll < 0.56 {
                    idleSoulMood = .cursorFollow
                    idleSoulCountdown = Float.random(in: 18.0...30.0)
                } else if roll < 0.78 {
                    idleSoulMood = .gazeAtWarmMug
                    idleSoulCountdown = Float.random(in: 6.0...8.5)
                    if flashExpressionRemaining <= 0 {
                        idleMicroExpression = (Float.random(in: 0...1) < 0.65) ? .tastyLick : .gentleSmile
                        idleMicroExpressionRemaining = Float.random(in: 4.8...6.8)
                    }
                } else if roll < 0.89 {
                    idleSoulMood = .softLeftDaydream
                    idleSoulCountdown = Float.random(in: 5.5...8.0)
                    if flashExpressionRemaining <= 0 {
                        if nightAmbientPos > 0.45 && Float.random(in: 0...1) < 0.45 {
                            idleMicroExpression = .sleepyYawn
                        } else {
                            idleMicroExpression = (Float.random(in: 0...1) < 0.62) ? .curiousPonder : .gentleSmile
                        }
                        idleMicroExpressionRemaining = Float.random(in: 4.5...6.4)
                    }
                } else {
                    idleSoulMood = .softRightDaydream
                    idleSoulCountdown = Float.random(in: 5.5...8.0)
                    if flashExpressionRemaining <= 0 {
                        let pool: [FacialExpression] = (nightAmbientPos > 0.45)
                            ? [.sleepyYawn, .gentleSmile, .curiousPonder]
                            : [.curiousPonder, .gentleSmile, .tastyLick]
                        idleMicroExpression = pool.randomElement() ?? .gentleSmile
                        idleMicroExpressionRemaining = Float.random(in: 4.5...6.4)
                    }
                }
            }

            // Gentle everyday expression cadence even while quietly looking forward (`18–30s` apart, soft `4.2–6.2s` hold)
            if flashExpressionRemaining <= 0 && idleMicroExpressionRemaining <= 0 {
                nextDailyExprCountdown -= dt
                if nextDailyExprCountdown <= 0 {
                    nextDailyExprCountdown = Float.random(in: 18.0...30.0)
                    let dailyPool: [FacialExpression] = (nightAmbientPos > 0.45)
                        ? [.gentleSmile, .sleepyYawn, .sleepyYawn, .curiousPonder, .cozyPeace]
                        : [.gentleSmile, .gentleSmile, .curiousPonder, .tastyLick, .playfulWink, .happySmile]
                    idleMicroExpression = dailyPool.randomElement() ?? .gentleSmile
                    idleMicroExpressionRemaining = Float.random(in: 4.2...6.2)
                }
            }
        }

        // 1. Calm Serene Breathing Cycle (~5.6s period — noticeably gentle & soothing, never distracting!)
        let breathSpeed: Float = (activeFace == .cozyPeace) ? 0.78 : 1.12
        let rawBreath = 0.5 - 0.5 * cos(elapsedTime * breathSpeed)
        let breathWave = pow(rawBreath, 1.15)
        let musicDownbeat = (0.5 - 0.5 * cos(elapsedTime * 5.34)) * 0.0018 * musicGrooveBlend
        let shoulderBreathLift: Float = breathWave * 0.0020 + musicDownbeat

        // Smooth thermal blush, emotional head lift & continuous 14-parameter Live2D facial/ear rig springs!
        let targetBlush = activeFace.targetCheekWarmth
        let blushRate: Float = (targetBlush > cheekWarmthPos) ? 3.6 : 1.5
        cheekWarmthPos += (targetBlush - cheekWarmthPos) * min(1.0, dt * blushRate)
        emotionHeadLiftPos += (activeFace.emotionHeadLift - emotionHeadLiftPos) * min(1.0, dt * 6.5)
        let emotionTiltBias = activeFace.emotionHeadTiltBias

        // Step continuous parametric facial micro-expression targets (`halfLidded`, `smugTease`, `drowsyFight`, etc.)
        let targetRig = activeFace.rigParameters
        let rigRate = min(1.0, dt * 5.4)
        var drowsyLidWaveL: Float = 0
        var drowsyLidWaveR: Float = 0
        var drowsyHeadDip: Float = 0
        if activeFace == .drowsyFight {
            let cycle = fmod(elapsedTime * 0.24, 1.0)
            let droop = (cycle < 0.78) ? pow(cycle / 0.78, 1.35) : (1.0 - (cycle - 0.78) / 0.22)
            // Gentle sleepy breathing wave (capped <= 0.58 so pupils NEVER disappear into a creepy half-closed slit!)
            drowsyLidWaveL = droop * 0.10
            drowsyLidWaveR = droop * 0.09
            drowsyHeadDip = droop * 0.0030
        }
        rigUpperLidL += (simd_clamp(targetRig.upperLidDropL + drowsyLidWaveL, 0.0, 0.98) - rigUpperLidL) * rigRate
        rigUpperLidR += (simd_clamp(targetRig.upperLidDropR + drowsyLidWaveR, 0.0, 0.98) - rigUpperLidR) * rigRate
        rigLowerLidL += (targetRig.lowerLidLiftL - rigLowerLidL) * rigRate
        rigLowerLidR += (targetRig.lowerLidLiftR - rigLowerLidR) * rigRate
        rigLidSlantL += (targetRig.lidSlantL - rigLidSlantL) * rigRate
        rigLidSlantR += (targetRig.lidSlantR - rigLidSlantR) * rigRate
        rigBrowLiftL += (targetRig.browLiftL - rigBrowLiftL) * rigRate
        rigBrowLiftR += (targetRig.browLiftR - rigBrowLiftR) * rigRate
        rigBrowTiltL += (targetRig.browTiltL - rigBrowTiltL) * rigRate
        rigBrowTiltR += (targetRig.browTiltR - rigBrowTiltR) * rigRate
        let nightPupilBoost: Float = nightAmbientPos * 0.03
        rigPupilScale += (simd_clamp(targetRig.pupilScale + nightPupilBoost, 0.92, 1.12) - rigPupilScale) * min(1.0, dt * 4.0)
        rigMouthSmirk += (targetRig.mouthSmirk - rigMouthSmirk) * rigRate
        earBaseAngleL += (targetRig.earAngleBiasL - earBaseAngleL) * min(1.0, dt * 5.0)
        earBaseAngleR += (targetRig.earAngleBiasR - earBaseAngleR) * min(1.0, dt * 5.0)

        // Smooth restrained 2.5D head yaw & pitch coupled gently to gaze (NEVER warping or over-turning!)
        if petStrokeHold > 0 {
            petStrokeHold = max(0, petStrokeHold - dt)
        } else {
            petStrokeBiasX *= exp(-dt * 3.0)
        }
        let desiredYaw = simd_clamp(lookPos.x * 0.75 + headAnglePos * 3.2 + petStrokeBiasX * 0.30, -1.0, 1.0)
        let desiredPitch = simd_clamp(lookPos.y * 0.65 + (pressPosY + drowsyHeadDip) * 32.0, -1.0, 1.0)
        headYawPos += (desiredYaw - headYawPos) * min(1.0, dt * 4.5)
        headPitchPos += (desiredPitch - headPitchPos) * min(1.0, dt * 4.5)

        // Detached top ahoge calm inertial spring
        let ahogeRotAccel = -ahogeAnglePos * 30.0 - ahogeAngleVel * 7.8 - headAngleVel * 3.6
        ahogeAngleVel += ahogeRotAccel * dt
        ahogeAnglePos = simd_clamp(ahogeAnglePos + ahogeAngleVel * dt, -0.26, 0.26)

        // 2. Smooth Over-Damped Gaze Target (serene poise when cursor is away; polite gentle glance when nearby!)
        var targetLook = SIMD2<Float>(0, 0)
        if let sigLook = sigSample.lookOverride {
            targetLook = SIMD2<Float>(
                simd_clamp(sigLook.x, -1.0, 1.0),
                simd_clamp(sigLook.y, -1.0, 1.0)
            )
        } else if dropHoverBlend > 0.25 {
            targetLook = SIMD2<Float>(0.18 + sin(elapsedTime * 3.0) * 0.10, 0.22)
        } else if let explicitLook = aiCustomLook, aiMode != .none {
            targetLook = SIMD2<Float>(
                simd_clamp(explicitLook.x, -1.0, 1.0),
                simd_clamp(explicitLook.y, -1.0, 1.0)
            )
        } else {
            switch aiMode {
            case .pondering:
                targetLook = SIMD2<Float>(
                    0.12 + sin(elapsedTime * 0.45) * 0.28,
                    0.26 + cos(elapsedTime * 0.35) * 0.08
                )
            case .codingSprint:
                targetLook = SIMD2<Float>(
                    0.10 + sin(elapsedTime * 1.2) * 0.20,
                    0.42
                )
            case .scanning:
                let cycle = fmod(elapsedTime * 0.38, 1.0)
                let sweepX: Float = (cycle < 0.80)
                    ? (-0.30 + (cycle / 0.80) * 0.90)
                    : (0.60 - ((cycle - 0.80) / 0.20) * 0.90)
                let lineStepY: Float = 0.28 + Float(Int(elapsedTime * 0.38) % 2) * 0.08
                targetLook = SIMD2<Float>(sweepX, lineStepY)
            case .none:
                if activeFace == .shyBlush {
                    targetLook = SIMD2<Float>(-0.42, 0.24)
                } else if activeFace == .halfLidded {
                    targetLook = SIMD2<Float>(-0.56, 0.06)
                } else if activeFace == .smugTease {
                    targetLook = SIMD2<Float>(0.28, -0.10)
                } else if activeFace == .drowsyFight {
                    targetLook = SIMD2<Float>(0.0, 0.42 + drowsyLidWaveL * 0.70)
                } else {
                    switch idleSoulMood {
                    case .cursorFollow:
                        if cursorProximityPos > 0.02 {
                            let quietFade: Float = timeSinceMouseMoved > 6.0 ? 0.30 : 0.88
                            let atten = cursorProximityPos * quietFade
                            targetLook = SIMD2<Float>(
                                simd_clamp(cachedCursorDelta.x, -1.0, 1.0),
                                simd_clamp(cachedCursorDelta.y, -1.0, 1.0)
                            ) * atten
                        } else {
                            targetLook = SIMD2<Float>(0.0, 0.04)
                        }
                    case .gazeAtWarmMug:
                        targetLook = SIMD2<Float>(0.68, 0.38)
                    case .softLeftDaydream:
                        targetLook = SIMD2<Float>(-0.46, -0.16)
                    case .softRightDaydream:
                        targetLook = SIMD2<Float>(0.44, -0.14)
                    }
                }
            }
        }
        let lookAccel = (targetLook - lookPos) * 9.5 - lookVel * 6.4
        lookVel += lookAccel * dt
        lookPos += lookVel * dt

        // 3. Soft Poke Head-Tilt Spring (gentle slow perk)
        let pokeAccel = -pokeTiltPos * 24.0 - pokeTiltVel * 9.2
        pokeTiltVel += pokeAccel * dt
        pokeTiltPos = simd_clamp(pokeTiltPos + pokeTiltVel * dt, -0.048, 0.048)

        // 4. Unified Critically-Damped Head Tilt Spring (calm settled poise, silky transitions, ZERO jitter!)
        let baseDesiredTilt: Float
        if let explicitTilt = aiCustomHeadTilt, aiMode != .none {
            baseDesiredTilt = simd_clamp(explicitTilt, -0.060, 0.060) + sin(elapsedTime * 0.55) * 0.004
        } else {
            switch aiMode {
            case .pondering:
                baseDesiredTilt = sin(elapsedTime * 0.55) * 0.026
            case .codingSprint:
                baseDesiredTilt = sin(elapsedTime * 1.15) * 0.010
            case .scanning:
                baseDesiredTilt = sin(elapsedTime * 0.72) * 0.015
            case .none:
                let soulBias: Float
                switch idleSoulMood {
                case .cursorFollow: soulBias = 0.0
                case .gazeAtWarmMug: soulBias = 0.026
                case .softLeftDaydream: soulBias = -0.026
                case .softRightDaydream: soulBias = 0.024
                }
                let musicHeadSway = sin(elapsedTime * 2.67) * 0.024 * musicGrooveBlend
                baseDesiredTilt = soulBias + sin(elapsedTime * 0.42) * 0.005 * (1.0 - musicGrooveBlend * 0.6) + musicHeadSway
            }
        }
        let breathTilt = (breathWave - 0.5) * 0.003
        let dropHoverTilt = (-0.028 + sin(elapsedTime * 3.2) * 0.009) * dropHoverBlend
        let desiredTotalTilt = baseDesiredTilt + emotionTiltBias + breathTilt + lookPos.x * 0.022 + pokeTiltPos + targetHandLean + dropHoverTilt + sigSample.headTiltOffset
        // Everyday sway stays slow; a signature motion needs a neck quick enough to follow it.
        signatureNeckBlend += ((activeSignatureMotion == nil ? 0.0 : 1.0) - signatureNeckBlend) * min(1.0, dt * 8.0)
        let tiltAccel = (desiredTotalTilt - headAnglePos) * mixFloat(16.0, 90.0, signatureNeckBlend)
            - headAngleVel * mixFloat(8.2, 15.0, signatureNeckBlend)
        headAngleVel += tiltAccel * dt
        headAnglePos += headAngleVel * dt

        // 5. Cushioned Key-Press Vertical Dip Spring
        let pressAccel = -pressPosY * 120.0 - pressVelY * 21.0
        pressVelY += pressAccel * dt
        pressPosY = simd_clamp(pressPosY + pressVelY * dt, -0.003, 0.010)

        let whipAccel = -ahogeWhipPosY * 72.0 - ahogeWhipVelY * 14.5 - pressVelY * 0.55
        ahogeWhipVelY += whipAccel * dt
        ahogeWhipPosY = simd_clamp(ahogeWhipPosY + ahogeWhipVelY * dt, -0.008, 0.008)

        // 6. Calm Silk Hair Pendulum driven by smooth `headAngleVel`
        let breeze = sin(elapsedTime * 0.72) * 0.08
        let pendAccel = -pendulumPos * 16.0 - pendulumVel * 7.6 - headAngleVel * 7.0 + breeze * 2.0
        pendulumVel += pendAccel * dt
        pendulumPos = simd_clamp(pendulumPos + pendulumVel * dt, -0.65, 0.65)

        // 7. Smooth Decay Springs for Keystroke Accent & Elastic Lively Cat Ears
        let sAccelL = -strikeL * 95.0 - strikeVelL * 19.0
        strikeVelL += sAccelL * dt
        strikeL = simd_clamp(strikeL + strikeVelL * dt, 0.0, 1.0)

        let sAccelR = -strikeR * 95.0 - strikeVelR * 19.0
        strikeVelR += sAccelR * dt
        strikeR = simd_clamp(strikeR + strikeVelR * dt, 0.0, 1.0)

        // Elastic lively cat-ear springs + 4-phase `先下探 → 欻收回 → duang~duang~` flick & `立耳倾听` / `可爱飞机耳` postures!
        let eAccelL = -earPosL * 72.0 - earVelL * 11.5
        earVelL += eAccelL * dt
        earPosL = simd_clamp(earPosL + earVelL * dt, -0.35, 1.80)

        let eAccelR = -earPosR * 72.0 - earVelR * 11.5
        earVelR += eAccelR * dt
        earPosR = simd_clamp(earPosR + earVelR * dt, -0.35, 1.80)

        if earFlickAgeL >= 0.0 {
            if earFlickDelayL > 0.0 {
                earFlickDelayL = max(0.0, earFlickDelayL - dt)
            } else {
                earFlickAgeL += dt
                if earFlickAgeL > Self.elasticEarFlickDuration {
                    earFlickAgeL = -1.0
                }
            }
        }
        if earFlickAgeR >= 0.0 {
            if earFlickDelayR > 0.0 {
                earFlickDelayR = max(0.0, earFlickDelayR - dt)
            } else {
                earFlickAgeR += dt
                if earFlickAgeR > Self.elasticEarFlickDuration {
                    earFlickAgeR = -1.0
                }
            }
        }

        if flashEarPostureRemaining > 0.0 {
            flashEarPostureRemaining = max(0.0, flashEarPostureRemaining - dt)
            if flashEarPostureRemaining <= 0.0 {
                let shouldFlick = flickAfterPostureEnds
                flashEarPosture = .neutral
                flickAfterPostureEnds = false
                if shouldFlick {
                    receiveEarFlutter(.both)
                }
            }
        }

        // Compute smooth target blends for `listeningForward` (认真倾听) & `airplaneBack` (可爱飞机耳)
        let isAirplaneFace = (activeFace == .shyBlush || activeFace == .pout || activeFace == .sleepyYawn || activeFace == .drowsyFight)
        let isListenFace = (activeFace == .curiousFocus || activeFace == .curiousPonder || activeFace == .softSurprised || activeFace == .starryAwe)
        let wantAirplane: Float
        let wantListen: Float
        if flashEarPostureRemaining > 0.0 && flashEarPosture == .airplaneBack {
            wantAirplane = 1.0
            wantListen = 0.0
        } else if flashEarPostureRemaining > 0.0 && flashEarPosture == .listeningForward {
            wantAirplane = 0.0
            wantListen = 1.0
        } else if isAirplaneFace {
            wantAirplane = (activeFace == .shyBlush || activeFace == .pout) ? 0.90 : 0.72
            wantListen = 0.0
        } else if isDropHovering || aiMode == .pondering || aiMode == .scanning || isListenFace {
            wantAirplane = 0.0
            wantListen = isDropHovering ? 1.0 : 0.78
        } else {
            wantAirplane = 0.0
            // When mouse lingers warmly near Hakimi (and NOT specifically poking an ear tip), ears smoothly swivel forward to listen!
            let earTipGuard = 1.0 - max(smartHairHoverL, smartHairHoverR)
            wantListen = cursorProximityPos * 0.72 * earTipGuard
        }
        let postureRate = min(1.0, dt * 6.8)
        earListenBlend += (wantListen - earListenBlend) * postureRate
        earAirplaneBlend += (wantAirplane - earAirplaneBlend) * postureRate

        // Natural lively ambient ear habit: crisp `先下探 → 欻收回 → duang~duang~` flicks & occasional cozy airplane/listening ear moments!
        nextEarTwitchCountdown -= dt
        if nextEarTwitchCountdown <= 0 {
            nextEarTwitchCountdown = Float.random(in: 8.5...15.5)
            let roll = Float.random(in: 0...1)
            if roll < 0.56 {
                receiveEarFlutter(Bool.random() ? .left : .right)
            } else if roll < 0.80 {
                receiveEarFlutter(.both)
            } else if roll < 0.92 && flashEarPostureRemaining <= 0.0 && aiMode == .none {
                // Brief adorable airplane-ear relax -> springy `duang~duang~` pop back up!
                receiveFlashEarPosture(.airplaneBack, duration: Float.random(in: 2.0...2.8), flickAfter: true)
            } else if flashEarPostureRemaining <= 0.0 && aiMode == .none {
                // Brief attentive listening-forward ear perk!
                receiveFlashEarPosture(.listeningForward, duration: Float.random(in: 2.2...3.0), flickAfter: false)
            }
        }

        keyGlow *= exp(-dt * 7.5)
        if tailTickleBoost > 0.001 {
            tailTickleBoost *= exp(-dt * 2.6)
        } else {
            tailTickleBoost = 0
        }

        // 8. Tranquil, Low-Distraction Cat-Tail S-Wave (`0.82 rad/s`, gentle `0.115` idle amp -> expressive when active or tail-tickled!)
        let aiTailBoost: Float = (aiMode == .codingSprint) ? 0.048 : (aiMode != .none ? 0.026 : 0.0)
        let extraAmpBoost = max(max(musicGrooveBlend * 0.045, dropHoverBlend * 0.055), max(sigSample.tailAmpBoost, tailTickleBoost * 0.115))
        let calmScale: Float = (activeFace == .cozyPeace && tailTickleBoost < 0.05) ? 0.55 : 1.0
        let targetTailAmp: Float = min(0.25, (0.115 + max(max(typingGroove * 0.060, aiTailBoost), extraAmpBoost)) * calmScale)
        tailAmp += (targetTailAmp - tailAmp) * min(1.0, dt * (tailTickleBoost > 0.05 ? 9.0 : 2.2))

        let aiSpeedBoost: Float = ((aiMode == .codingSprint) ? 0.72 : (aiMode != .none ? 0.36 : 0.0)) * aiTailMoodSpeed
        let extraSpeedBoost = max(max(musicGrooveBlend * 0.48, dropHoverBlend * 0.80), tailTickleBoost * 4.4)
        let tailSpeed: Float = max(0.55, (0.82 + max(max(typingGroove * 0.82, aiSpeedBoost), extraSpeedBoost) + sigSample.tailSpeedBoost) * calmScale)
        tailPhase += dt * tailSpeed

        // 9. Relaxed Natural Blink (~0.25s soft eyelid closure, every 4.5-8.5s)
        if blinkProgress >= 0 {
            blinkProgress += dt / 0.25
            if blinkProgress >= 1.0 {
                blinkProgress = -1.0
                if pendingDoubleBlink {
                    pendingDoubleBlink = false
                    nextBlinkCountdown = 0.16
                } else {
                    nextBlinkCountdown = Float.random(in: 4.5...8.5)
                }
            }
        } else {
            nextBlinkCountdown -= dt
            if nextBlinkCountdown <= 0 {
                blinkProgress = 0.0
                pendingDoubleBlink = Float.random(in: 0...1) < 0.18
                ensureHighRefreshFPS(view)
            }
        }

        return shoulderBreathLift
    }

    @inline(__always)
    func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
        let t = simd_clamp((x - e0) / (e1 - e0), 0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)
    }

    @inline(__always)
    func mixFloat(_ a: Float, _ b: Float, _ t: Float) -> Float {
        a + (b - a) * t
    }

    func computeBlinkWeight() -> Float {
        if cozySquintRemaining > 0 {
            let norm = 1.0 - (cozySquintRemaining / max(0.35, cozySquintTotal))
            if norm < 0.26 {
                let t = norm / 0.26
                return t * t * (3.0 - 2.0 * t)
            }
            if norm > 0.72 {
                let t = (1.0 - norm) / 0.28
                return t * t * (3.0 - 2.0 * t)
            }
            return 1.0
        }
        guard blinkProgress >= 0 else { return 0 }
        let p = simd_clamp(blinkProgress, 0, 1)
        // Natural asymmetric feline blink: brisk 34% downward eyelid sweep, relaxed 66% upward open!
        if p < 0.34 {
            let t = p / 0.34
            return t * t * (3.0 - 2.0 * t)
        } else {
            let t = (1.0 - p) / 0.66
            return t * t * (3.0 - 2.0 * t)
        }
    }
}
