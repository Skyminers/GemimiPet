import AppKit
import Metal
import MetalKit
import simd
import SwiftUI

public enum AIChoreographyMode: Equatable {
    case none
    case pondering     // Calm contemplative head-tilt + slow breathing
    case codingSprint  // Relaxed rhythmic typing focus
    case scanning      // Unhurried line-by-line reading gaze
}

public enum EarFlutterSide: Equatable {
    case left
    case right
    case both
}

/// Direct zero-latency bridge from `GardenerBrain` straight into the Metal `MTKView` coordinator.
@MainActor
public final class Live2DAnimationBridge {
    fileprivate weak var coordinator: Live2DPetMetalView.Coordinator?
    public private(set) var currentAIMode: AIChoreographyMode = .none

    public init() {}

    public func notifyKeyTap(hand: TapHand, intensity: Float = 1.0) {
        coordinator?.receiveDirectKeyTap(hand: hand, intensity: intensity)
    }

    public func notifyPokeOrPet() {
        coordinator?.receiveDirectPokeBounce()
    }

    public func setAIChoreographyMode(_ mode: AIChoreographyMode) {
        currentAIMode = mode
        coordinator?.setAIChoreographyMode(mode)
    }

    public func setAIExpressiveTargets(
        look: SIMD2<Float>?,
        headTilt: Float?,
        tailMoodSpeed: Float = 1.0
    ) {
        coordinator?.setAIExpressiveTargets(look: look, headTilt: headTilt, tailMoodSpeed: tailMoodSpeed)
    }

    public func triggerHeadNod(intensity: Float = 0.75) {
        coordinator?.receiveHeadNod(intensity: intensity)
    }

    public func triggerCozySquintBlink(duration: Float = 0.75) {
        coordinator?.receiveCozySquintBlink(duration: duration)
    }

    public func triggerEarFlutter(_ side: EarFlutterSide) {
        coordinator?.receiveEarFlutter(side)
    }

    public func flashMicroExpression(_ pose: SpriteName?, duration: Float = 0.90) {
        coordinator?.receiveMicroExpression(pose, duration: duration)
    }

    public func releaseTapHand() {
        coordinator?.releaseTapHandImmediately()
    }
}

struct TailVertex {
    var position: SIMD2<Float> // Metal NDC [-1, 1] x [-1, 1]
    var uv: SIMD2<Float>       // Texture UV [0, 1] x [0, 1]
}

private struct CharacterUniforms {
    var time: Float
    var headTiltAngle: Float   // Smooth critically-damped rigid rotation around neck pivot
    var bodyPressY: Float      // Smooth cushioned key-press & breathing vertical offset (uniform across head!)
    var shoulderBreathY: Float // Gentle 4.6s living chest/shoulder inhalation lift
    var ahogeWhipY: Float      // Soft secondary follow-through on ahoge & cat ear tips
    var lookX: Float
    var lookY: Float
    var pendulumX: Float
    var tapStrikeL: Float
    var tapStrikeR: Float
    var poseBlend: Float       // 0...1 smooth cross-dissolve from previous pose texture to current pose texture
    var blinkAmount: Float
    var earTwitchL: Float
    var earTwitchR: Float
    var keyGlow: Float
    var pad: Float = 0
}

public final class PassthroughMTKView: MTKView {
    public override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Two-pass Metal Live2D-style renderer with continuous breathing, zero-discontinuity critically-damped springs,
/// 55ms GPU hand-pose cross-dissolve, autonomous idle daydreaming, and 0% CPU ambient mug steam.
public struct Live2DPetMetalView: NSViewRepresentable {
    public var idleOrMoodPose: SpriteName
    public var bridge: Live2DAnimationBridge

    public init(idleOrMoodPose: SpriteName, bridge: Live2DAnimationBridge) {
        self.idleOrMoodPose = idleOrMoodPose
        self.bridge = bridge
    }

    public func makeCoordinator() -> Coordinator {
        let coord = Coordinator()
        bridge.coordinator = coord
        return coord
    }

    public func makeNSView(context: Context) -> PassthroughMTKView {
        let mtkView = PassthroughMTKView()
        mtkView.device = context.coordinator.device
        mtkView.delegate = context.coordinator
        mtkView.framebufferOnly = false
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.clearColor = MTLClearColorMake(0, 0, 0, 0)
        mtkView.preferredFramesPerSecond = 36
        mtkView.isPaused = false
        mtkView.enableSetNeedsDisplay = false

        mtkView.wantsLayer = true
        mtkView.layer?.isOpaque = false
        mtkView.layer?.backgroundColor = NSColor.clear.cgColor
        if let metalLayer = mtkView.layer as? CAMetalLayer {
            metalLayer.isOpaque = false
            metalLayer.pixelFormat = .bgra8Unorm
        }

        bridge.coordinator = context.coordinator
        context.coordinator.attach(to: mtkView)
        context.coordinator.baseMoodPose = idleOrMoodPose
        return mtkView
    }

    public func updateNSView(_ nsView: PassthroughMTKView, context: Context) {
        bridge.coordinator = context.coordinator
        context.coordinator.baseMoodPose = idleOrMoodPose
    }

    // MARK: - Metal Coordinator & Living Character Rig Solver

    @MainActor
    public final class Coordinator: NSObject, MTKViewDelegate {
        private enum IdleSoulMood {
            case cursorFollow
            case gazeAtWarmMug
            case softLeftDaydream
            case softRightDaydream
        }

        let device: MTLDevice?
        private let commandQueue: MTLCommandQueue?
        private var tailPipeline: MTLRenderPipelineState?
        private var charPipeline: MTLRenderPipelineState?
        private var samplerState: MTLSamplerState?
        private var textures: [SpriteName: MTLTexture] = [:]
        private weak var hostedView: MTKView?

        var baseMoodPose: SpriteName = .idle
        private var aiMode: AIChoreographyMode = .none
        private var aiCustomLook: SIMD2<Float>?
        private var aiCustomHeadTilt: Float?
        private var aiTailMoodSpeed: Float = 1.0

        private var microExpressionPose: SpriteName?
        private var microExpressionRemaining: Float = 0
        private var cozySquintRemaining: Float = 0
        private var cozySquintTotal: Float = 0.75

        // Pose & Smooth GPU Cross-Dissolve State (eliminates binary frame-swap twitching!)
        private var typingOverridePose: SpriteName?
        private var typingHoldRemaining: Float = 0
        private var sameHandLiftRemaining: Float = 0
        private var displayedPose: SpriteName = .idle
        private var previousPose: SpriteName = .idle
        private var poseTransitionProgress: Float = 1.0
        private let poseCrossfadeDuration: Float = 0.058

        private var lastFrameTimestamp: CFTimeInterval = CACurrentMediaTime()
        private var elapsedTime: Float = 0

        // Autonomous Idle Soul (gives her calm living presence even when nobody is typing!)
        private var idleSoulMood: IdleSoulMood = .cursorFollow
        private var idleSoulCountdown: Float = 6.5
        private var prevMouseLocation: NSPoint = NSEvent.mouseLocation
        private var timeSinceMouseMoved: Float = 0

        // Over-damped Gaze Spring (soft feline eye tracking, never jittery)
        private var lookPos = SIMD2<Float>(0, 0)
        private var lookVel = SIMD2<Float>(0, 0)

        // Smooth Typing Groove [0, 1]
        private var typingGroove: Float = 0

        // Critically-Damped Head Tilt Spring (single unified smooth angle — ZERO instantaneous jumps!)
        private var headAnglePos: Float = 0
        private var headAngleVel: Float = 0
        private var targetHandLean: Float = 0

        // Soft Poke Impulse Spring
        private var pokeTiltPos: Float = 0
        private var pokeTiltVel: Float = 0

        // Continuous Cushioned Key-Press Dip Spring (ZERO `pressPosY *= ...` teleports!)
        private var pressPosY: Float = 0
        private var pressVelY: Float = 0
        private var ahogeWhipPosY: Float = 0
        private var ahogeWhipVelY: Float = 0

        // Secondary Silk Pendulum for Hair & Ahoge
        private var pendulumPos: Float = 0
        private var pendulumVel: Float = 0

        // Smooth Spring-Driven Wrist Cushions & Ear Perks (smooth attack & settle, zero 0ms snaps!)
        private var strikeL: Float = 0
        private var strikeVelL: Float = 0
        private var strikeR: Float = 0
        private var strikeVelR: Float = 0
        private var earPosL: Float = 0
        private var earVelL: Float = 0
        private var earPosR: Float = 0
        private var earVelR: Float = 0
        private var nextEarTwitchCountdown: Float = 6.5

        private var keyGlow: Float = 0

        // Hypnotic, Slow Feline S-Curve Tail State
        private var tailPhase: Float = 0
        private var tailAmp: Float = 0.165

        // Natural Eyelid Blink State Machine
        private var nextBlinkCountdown: Float = 3.2
        private var blinkProgress: Float = -1.0
        private var pendingDoubleBlink: Bool = false

        private static let tailSegments = 18

        override init() {
            let dev = MTLCreateSystemDefaultDevice()
            self.device = dev
            self.commandQueue = dev?.makeCommandQueue()
            super.init()
            if let dev {
                buildPipelines(device: dev)
                loadAllSpriteTextures(device: dev)
            }
        }

        func attach(to view: MTKView) {
            self.hostedView = view
        }

        func setAIChoreographyMode(_ mode: AIChoreographyMode) {
            self.aiMode = mode
            if mode == .none {
                self.aiCustomLook = nil
                self.aiCustomHeadTilt = nil
                self.aiTailMoodSpeed = 1.0
                self.microExpressionPose = nil
                self.microExpressionRemaining = 0
                self.targetHandLean = 0
            } else if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
        }

        func setAIExpressiveTargets(look: SIMD2<Float>?, headTilt: Float?, tailMoodSpeed: Float) {
            self.aiCustomLook = look
            self.aiCustomHeadTilt = headTilt
            self.aiTailMoodSpeed = tailMoodSpeed
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
        }

        func receiveHeadNod(intensity: Float) {
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
            // Gentle, soft nod velocity (never abrupt!)
            pressVelY = min(0.11, pressVelY + 0.085 * intensity)
        }

        func receiveCozySquintBlink(duration: Float) {
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
            cozySquintTotal = max(0.35, duration)
            cozySquintRemaining = cozySquintTotal
        }

        func receiveEarFlutter(_ side: EarFlutterSide) {
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
            // Smooth spring velocity impulse instead of 0ms position snap!
            switch side {
            case .left:
                earVelL = min(8.5, earVelL + 6.8)
            case .right:
                earVelR = min(8.5, earVelR + 6.8)
            case .both:
                earVelL = min(8.5, earVelL + 6.2)
                earVelR = min(8.5, earVelR + 6.2)
            }
        }

        func receiveMicroExpression(_ pose: SpriteName?, duration: Float) {
            microExpressionPose = pose
            microExpressionRemaining = (pose == nil) ? 0 : max(0.35, duration)
        }

        func releaseTapHandImmediately() {
            typingHoldRemaining = 0
            sameHandLiftRemaining = 0
            typingOverridePose = nil
            targetHandLean = 0
        }

        func receiveDirectKeyTap(hand: TapHand, intensity: Float = 1.0) {
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }

            let clampedIntensity = simd_clamp(intensity, 0.65, 1.25)
            let targetPose: SpriteName = (hand == .left) ? .tapLeft : .tapRight

            // Graceful 85ms soft paw lift only if re-tapping the same hand after it has settled
            if typingOverridePose == targetPose && typingHoldRemaining > 0.04 && typingHoldRemaining < 0.21 {
                sameHandLiftRemaining = 0.082
            } else {
                sameHandLiftRemaining = 0
            }
            typingOverridePose = targetPose

            // Smooth cushioned downward impulse — NO discontinuous position reset (`pressPosY *= ...`)!
            let headroom = max(0.15, 1.0 - pressPosY / 0.0085)
            pressVelY = min(0.14, pressVelY + 0.105 * clampedIntensity * headroom)

            if hand == .left {
                strikeVelL = min(9.0, strikeVelL + 7.2 * clampedIntensity)
                targetHandLean = -0.0075 * clampedIntensity
            } else {
                strikeVelR = min(9.0, strikeVelR + 7.2 * clampedIntensity)
                targetHandLean = 0.0075 * clampedIntensity
            }
            typingHoldRemaining = 0.28
            keyGlow = min(1.15, max(keyGlow, 0.85 * clampedIntensity))
        }

        func receiveDirectPokeBounce() {
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
            pokeTiltVel = simd_clamp(pokeTiltVel + (Bool.random() ? 0.42 : -0.42), -0.55, 0.55)
            receiveEarFlutter(.both)
        }

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        public func draw(in view: MTKView) {
            let now = CACurrentMediaTime()
            let dt = Float(min(max(now - lastFrameTimestamp, 1.0 / 240.0), 0.05))
            lastFrameTimestamp = now
            let breathLift = stepLivingPhysics(dt: dt, view: view)

            let desiredPose: SpriteName
            if sameHandLiftRemaining > 0 {
                desiredPose = .idle
            } else if let typingPose = typingOverridePose {
                desiredPose = typingPose
            } else if microExpressionRemaining > 0, let micro = microExpressionPose {
                desiredPose = micro
            } else {
                desiredPose = baseMoodPose
            }

            if desiredPose != displayedPose {
                previousPose = displayedPose
                displayedPose = desiredPose
                poseTransitionProgress = 0.0
            } else if poseTransitionProgress < 1.0 {
                poseTransitionProgress = min(1.0, poseTransitionProgress + dt / poseCrossfadeDuration)
            }
            // Smoothstep curve on GPU pose blend
            let tBlend = poseTransitionProgress
            let smoothBlend = tBlend * tBlend * (3.0 - 2.0 * tBlend)

            guard let commandQueue,
                  let tailPipeline,
                  let charPipeline,
                  let samplerState,
                  let drawable = view.currentDrawable,
                  let passDesc = view.currentRenderPassDescriptor,
                  let mainTex = textures[displayedPose] ?? textures[.idle],
                  let tailTex = textures[.tail],
                  let cmdBuf = commandQueue.makeCommandBuffer(),
                  let encoder = cmdBuf.makeRenderCommandEncoder(descriptor: passDesc) else {
                return
            }
            let prevTex = textures[previousPose] ?? mainTex
            let blinkTex = textures[.blink] ?? mainTex

            // PASS 1 (Back Layer): Constant-Length 18-Bone Skeletal Cat Tail Ribbon
            var tailVerts = buildSkeletalTailRibbon()
            encoder.setRenderPipelineState(tailPipeline)
            encoder.setVertexBytes(&tailVerts, length: MemoryLayout<TailVertex>.stride * tailVerts.count, index: 0)
            encoder.setFragmentTexture(tailTex, index: 0)
            encoder.setFragmentSamplerState(samplerState, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: tailVerts.count)

            // PASS 2 (Front Layer): Breathing Character + Smooth Pose Crossfade + Latte Steam
            var uniforms = CharacterUniforms(
                time: elapsedTime,
                headTiltAngle: headAnglePos,
                bodyPressY: pressPosY,
                shoulderBreathY: breathLift,
                ahogeWhipY: ahogeWhipPosY,
                lookX: lookPos.x,
                lookY: lookPos.y,
                pendulumX: pendulumPos,
                tapStrikeL: strikeL,
                tapStrikeR: strikeR,
                poseBlend: smoothBlend,
                blinkAmount: displayedPose == .pout ? 0.0 : computeBlinkWeight(),
                earTwitchL: earPosL,
                earTwitchR: earPosR,
                keyGlow: keyGlow
            )

            encoder.setRenderPipelineState(charPipeline)
            encoder.setFragmentTexture(mainTex, index: 0)
            encoder.setFragmentTexture(blinkTex, index: 1)
            encoder.setFragmentTexture(prevTex, index: 2)
            encoder.setFragmentSamplerState(samplerState, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<CharacterUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

            encoder.endEncoding()
            cmdBuf.present(drawable)
            cmdBuf.commit()
        }

        // MARK: - 18-Bone Constant-Length Skeletal Tail Ribbon Builder

        func buildSkeletalTailRibbon(overridePhase: Float? = nil, overrideAmp: Float? = nil) -> [TailVertex] {
            let n = Self.tailSegments
            var verts = [TailVertex]()
            verts.reserveCapacity((n + 1) * 2)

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
            return verts
        }

        // MARK: - Living Breath, Autonomous Idle Soul & Critically-Damped Springs

        private func stepLivingPhysics(dt: Float, view: MTKView) -> Float {
            elapsedTime += dt

            if sameHandLiftRemaining > 0 {
                sameHandLiftRemaining = max(0, sameHandLiftRemaining - dt)
            }
            if microExpressionRemaining > 0 {
                microExpressionRemaining = max(0, microExpressionRemaining - dt)
                if microExpressionRemaining <= 0 {
                    microExpressionPose = nil
                }
            }
            if cozySquintRemaining > 0 {
                cozySquintRemaining = max(0, cozySquintRemaining - dt)
            }

            if typingHoldRemaining > 0 {
                typingHoldRemaining -= dt
                typingGroove = min(1.0, typingGroove + dt * 2.2)
                if typingHoldRemaining <= 0 {
                    typingHoldRemaining = 0
                    typingOverridePose = nil
                    targetHandLean = 0
                }
            } else {
                typingGroove = max(0.0, typingGroove - dt * 1.1)
                if aiMode == .none && keyGlow < 0.02 && typingGroove < 0.01 && poseTransitionProgress >= 1.0 && view.preferredFramesPerSecond != 36 {
                    view.preferredFramesPerSecond = 36
                }
            }

            // Track whether the user is actively moving the mouse
            let currentMouse = NSEvent.mouseLocation
            if hypot(currentMouse.x - prevMouseLocation.x, currentMouse.y - prevMouseLocation.y) > 2.5 {
                prevMouseLocation = currentMouse
                timeSinceMouseMoved = 0
                if idleSoulMood != .cursorFollow && timeSinceMouseMoved == 0 {
                    // Gently notice cursor movement when user sweeps mouse nearby
                    if let win = hostedView?.window {
                        let dist = hypot(currentMouse.x - win.frame.midX, currentMouse.y - win.frame.midY)
                        if dist < 280 {
                            idleSoulMood = .cursorFollow
                            idleSoulCountdown = Float.random(in: 6.0...10.0)
                        }
                    }
                }
            } else {
                timeSinceMouseMoved += dt
            }

            // Step Autonomous Idle Soul when neither typing nor accompanying AI
            if aiMode == .none && typingGroove < 0.05 {
                idleSoulCountdown -= dt
                if idleSoulCountdown <= 0 {
                    let roll = Float.random(in: 0...1)
                    if roll < 0.42 {
                        idleSoulMood = .cursorFollow
                        idleSoulCountdown = Float.random(in: 6.5...11.0)
                    } else if roll < 0.64 {
                        idleSoulMood = .gazeAtWarmMug
                        idleSoulCountdown = Float.random(in: 4.2...6.8)
                    } else if roll < 0.82 {
                        idleSoulMood = .softLeftDaydream
                        idleSoulCountdown = Float.random(in: 4.5...7.5)
                        if Float.random(in: 0...1) < 0.45 {
                            receiveCozySquintBlink(duration: Float.random(in: 0.70...1.05))
                        }
                    } else {
                        idleSoulMood = .softRightDaydream
                        idleSoulCountdown = Float.random(in: 4.5...7.5)
                    }
                }
            }

            // 1. Living Breathing Cycle (~4.6s period, gentle asymmetric inhale/exhale)
            let rawBreath = 0.5 - 0.5 * cos(elapsedTime * 1.36)
            let breathWave = pow(rawBreath, 1.15) // Soft lingering exhale
            let shoulderBreathLift: Float = breathWave * 0.0028

            // 2. Smooth Over-Damped Gaze Target (`ω = 3.2`, critically damped -> silky slow eye motion!)
            var targetLook = SIMD2<Float>(0, 0)
            if let explicitLook = aiCustomLook, aiMode != .none {
                targetLook = SIMD2<Float>(
                    simd_clamp(explicitLook.x, -1.0, 1.0),
                    simd_clamp(explicitLook.y, -1.0, 1.0)
                )
            } else {
                switch aiMode {
                case .pondering:
                    targetLook = SIMD2<Float>(
                        sin(elapsedTime * 0.55) * 0.58,
                        -0.32 + cos(elapsedTime * 0.42) * 0.18
                    )
                case .codingSprint:
                    targetLook = SIMD2<Float>(
                        sin(elapsedTime * 1.6) * 0.24,
                        0.50
                    )
                case .scanning:
                    // Unhurried 2.4-second line reading sweep with soft return
                    let cycle = fmod(elapsedTime * 0.42, 1.0)
                    let sweepX: Float = (cycle < 0.80)
                        ? (-0.68 + (cycle / 0.80) * 1.36)
                        : (0.68 - ((cycle - 0.80) / 0.20) * 1.36)
                    let lineStepY: Float = 0.14 + Float(Int(elapsedTime * 0.42) % 2) * 0.14
                    targetLook = SIMD2<Float>(sweepX, lineStepY)
                case .none:
                    switch idleSoulMood {
                    case .cursorFollow:
                        if let win = hostedView?.window {
                            let center = NSPoint(x: win.frame.midX, y: win.frame.midY + 18)
                            let dx = Float(currentMouse.x - center.x) / 480.0
                            let dy = Float(center.y - currentMouse.y) / 380.0
                            let atten: Float = timeSinceMouseMoved > 8.0 ? 0.35 : 0.85
                            targetLook = SIMD2<Float>(simd_clamp(dx, -1.0, 1.0), simd_clamp(dy, -1.0, 1.0)) * atten
                        }
                    case .gazeAtWarmMug:
                        // Fondly watching the rising steam from her latte mug (`(0.75, 0.42)`)
                        targetLook = SIMD2<Float>(0.72, 0.38)
                    case .softLeftDaydream:
                        targetLook = SIMD2<Float>(-0.52, -0.22)
                    case .softRightDaydream:
                        targetLook = SIMD2<Float>(0.48, -0.18)
                    }
                }
            }
            let lookAccel = (targetLook - lookPos) * 10.5 - lookVel * 6.6
            lookVel += lookAccel * dt
            lookPos += lookVel * dt

            // 3. Soft Poke Head-Tilt Spring (gentle slow perk)
            let pokeAccel = -pokeTiltPos * 24.0 - pokeTiltVel * 9.2
            pokeTiltVel += pokeAccel * dt
            pokeTiltPos = simd_clamp(pokeTiltPos + pokeTiltVel * dt, -0.055, 0.055)

            // 4. Unified Critically-Damped Head Tilt Spring (`ω = 4.2, ζ ≈ 0.98` -> zero overshoot, zero twitch!)
            let baseDesiredTilt: Float
            if let explicitTilt = aiCustomHeadTilt, aiMode != .none {
                baseDesiredTilt = simd_clamp(explicitTilt, -0.075, 0.075) + sin(elapsedTime * 0.65) * 0.006
            } else {
                switch aiMode {
                case .pondering:
                    baseDesiredTilt = sin(elapsedTime * 0.68) * 0.036
                case .codingSprint:
                    baseDesiredTilt = sin(elapsedTime * 1.45) * 0.014
                case .scanning:
                    baseDesiredTilt = sin(elapsedTime * 0.85) * 0.020
                case .none:
                    let soulBias: Float
                    switch idleSoulMood {
                    case .cursorFollow: soulBias = 0.0
                    case .gazeAtWarmMug: soulBias = 0.032
                    case .softLeftDaydream: soulBias = -0.036
                    case .softRightDaydream: soulBias = 0.034
                    }
                    baseDesiredTilt = soulBias + sin(elapsedTime * 0.62) * 0.013
                }
            }
            let breathTilt = (breathWave - 0.5) * 0.006
            let desiredTotalTilt = baseDesiredTilt + breathTilt + lookPos.x * 0.028 + pokeTiltPos + targetHandLean
            let tiltAccel = (desiredTotalTilt - headAnglePos) * 18.0 - headAngleVel * 8.4
            headAngleVel += tiltAccel * dt
            headAnglePos += headAngleVel * dt

            // 5. Cushioned Key-Press Vertical Dip Spring (`ω = 11.0, ζ ≈ 0.95` -> soft tactile weight, zero jitter!)
            let pressAccel = -pressPosY * 120.0 - pressVelY * 21.0
            pressVelY += pressAccel * dt
            pressPosY = simd_clamp(pressPosY + pressVelY * dt, -0.003, 0.010)

            // Gentle secondary follow-through on ahoge & ear tips driven by smooth `pressVelY` (no finite-diff spikes!)
            let whipAccel = -ahogeWhipPosY * 72.0 - ahogeWhipVelY * 14.5 - pressVelY * 0.65
            ahogeWhipVelY += whipAccel * dt
            ahogeWhipPosY = simd_clamp(ahogeWhipPosY + ahogeWhipVelY * dt, -0.010, 0.010)

            // 6. Silk Hair & Ahoge Horizontal Pendulum driven by smooth `headAngleVel`
            let breeze = sin(elapsedTime * 1.05) * 0.18
            let pendAccel = -pendulumPos * 18.0 - pendulumVel * 7.2 - headAngleVel * 8.5 + breeze * 3.0
            pendulumVel += pendAccel * dt
            pendulumPos = simd_clamp(pendulumPos + pendulumVel * dt, -0.85, 0.85)

            // 7. Smooth Spring-Driven Wrist Cushion & Cat-Ear Perks (smooth attack & decay!)
            let sAccelL = -strikeL * 95.0 - strikeVelL * 19.0
            strikeVelL += sAccelL * dt
            strikeL = simd_clamp(strikeL + strikeVelL * dt, 0.0, 1.1)

            let sAccelR = -strikeR * 95.0 - strikeVelR * 19.0
            strikeVelR += sAccelR * dt
            strikeR = simd_clamp(strikeR + strikeVelR * dt, 0.0, 1.1)

            let eAccelL = -earPosL * 68.0 - earVelL * 14.0
            earVelL += eAccelL * dt
            earPosL = simd_clamp(earPosL + earVelL * dt, -0.15, 1.0)

            let eAccelR = -earPosR * 68.0 - earVelR * 14.0
            earVelR += eAccelR * dt
            earPosR = simd_clamp(earPosR + earVelR * dt, -0.15, 1.0)

            nextEarTwitchCountdown -= dt
            if nextEarTwitchCountdown <= 0 {
                nextEarTwitchCountdown = Float.random(in: 6.5...13.0)
                receiveEarFlutter(Bool.random() ? .left : .right)
            }

            keyGlow *= exp(-dt * 7.5)

            // 8. Hypnotic, Unhurried Cat-Tail S-Wave (`1.18 rad/s` calm idle -> `2.05 rad/s` happy groove!)
            let aiTailBoost: Float = (aiMode == .codingSprint) ? 0.055 : (aiMode != .none ? 0.035 : 0.0)
            let targetTailAmp: Float = min(0.24, 0.155 + max(typingGroove * 0.065, aiTailBoost))
            tailAmp += (targetTailAmp - tailAmp) * min(1.0, dt * 2.5)

            let aiSpeedBoost: Float = ((aiMode == .codingSprint) ? 0.82 : (aiMode != .none ? 0.45 : 0.0)) * aiTailMoodSpeed
            let tailSpeed: Float = 1.18 + max(typingGroove * 0.92, aiSpeedBoost)
            tailPhase += dt * tailSpeed

            // 9. Relaxed Natural Blink (~0.24s soft eyelid closure)
            if blinkProgress >= 0 {
                blinkProgress += dt / 0.24
                if blinkProgress >= 1.0 {
                    blinkProgress = -1.0
                    if pendingDoubleBlink {
                        pendingDoubleBlink = false
                        nextBlinkCountdown = 0.15
                    } else {
                        nextBlinkCountdown = Float.random(in: 3.4...6.8)
                    }
                }
            } else {
                nextBlinkCountdown -= dt
                if nextBlinkCountdown <= 0 {
                    blinkProgress = 0.0
                    pendingDoubleBlink = Float.random(in: 0...1) < 0.22
                }
            }

            return shoulderBreathLift
        }

        private func computeBlinkWeight() -> Float {
            if cozySquintRemaining > 0 {
                let norm = 1.0 - (cozySquintRemaining / max(0.35, cozySquintTotal))
                if norm < 0.24 {
                    let t = norm / 0.24
                    return t * t * (3.0 - 2.0 * t)
                }
                if norm > 0.76 {
                    let t = (1.0 - norm) / 0.24
                    return t * t * (3.0 - 2.0 * t)
                }
                return 1.0
            }
            guard blinkProgress >= 0 else { return 0 }
            return sin(.pi * simd_clamp(blinkProgress, 0, 1))
        }

        // MARK: - Textures & Pipelines

        private func loadAllSpriteTextures(device: MTLDevice) {
            for name in SpriteName.allCases {
                if let img = SpriteCatalog.image(for: name),
                   let tex = makePremultipliedTexture(from: img, device: device) {
                    textures[name] = tex
                }
            }
        }

        private func makePremultipliedTexture(from nsImage: NSImage, device: MTLDevice) -> MTLTexture? {
            guard let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
            let w = cg.width
            let h = cg.height
            var raw = [UInt8](repeating: 0, count: w * h * 4)
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: &raw,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm,
                width: w,
                height: h,
                mipmapped: false
            )
            desc.usage = [.shaderRead]
            guard let tex = device.makeTexture(descriptor: desc) else { return nil }
            tex.replace(
                region: MTLRegionMake2D(0, 0, w, h),
                mipmapLevel: 0,
                withBytes: raw,
                bytesPerRow: w * 4
            )
            return tex
        }

        var isPipelineValid: Bool { tailPipeline != nil && charPipeline != nil }

        private func buildPipelines(device: MTLDevice) {
            let sampDesc = MTLSamplerDescriptor()
            sampDesc.minFilter = .linear
            sampDesc.magFilter = .linear
            sampDesc.sAddressMode = .clampToZero
            sampDesc.tAddressMode = .clampToZero
            self.samplerState = device.makeSamplerState(descriptor: sampDesc)

            guard let library = try? device.makeLibrary(source: Self.metalShaderSource, options: nil),
                  let tailV = library.makeFunction(name: "tailRibbonVertex"),
                  let tailF = library.makeFunction(name: "tailRibbonFragment"),
                  let charV = library.makeFunction(name: "live2dVertex"),
                  let charF = library.makeFunction(name: "live2dFragment") else {
                return
            }

            func makeBlendedPipeline(vfn: MTLFunction, ffn: MTLFunction) -> MTLRenderPipelineState? {
                let desc = MTLRenderPipelineDescriptor()
                desc.vertexFunction = vfn
                desc.fragmentFunction = ffn
                desc.colorAttachments[0].pixelFormat = .bgra8Unorm
                desc.colorAttachments[0].isBlendingEnabled = true
                desc.colorAttachments[0].sourceRGBBlendFactor = .one
                desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
                desc.colorAttachments[0].sourceAlphaBlendFactor = .one
                desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return try? device.makeRenderPipelineState(descriptor: desc)
            }

            self.tailPipeline = makeBlendedPipeline(vfn: tailV, ffn: tailF)
            self.charPipeline = makeBlendedPipeline(vfn: charV, ffn: charF)
        }

        private static let metalShaderSource = #"""
        #include <metal_stdlib>
        using namespace metal;

        struct VertexOut {
            float4 position [[position]];
            float2 uv;
        };

        struct TailVertex {
            float2 position;
            float2 uv;
        };

        struct CharacterUniforms {
            float time;
            float headTiltAngle;
            float bodyPressY;
            float shoulderBreathY;
            float ahogeWhipY;
            float lookX;
            float lookY;
            float pendulumX;
            float tapStrikeL;
            float tapStrikeR;
            float poseBlend;
            float blinkAmount;
            float earTwitchL;
            float earTwitchR;
            float keyGlow;
            float pad;
        };

        // --- PASS 1: 18-Bone Constant-Length Skeletal Cat Tail ---
        vertex VertexOut tailRibbonVertex(
            uint vid [[vertex_id]],
            constant TailVertex* verts [[buffer(0)]]
        ) {
            VertexOut out;
            out.position = float4(verts[vid].position, 0.0, 1.0);
            out.uv = verts[vid].uv;
            return out;
        }

        fragment float4 tailRibbonFragment(
            VertexOut in [[stage_in]],
            texture2d<float> tailTex [[texture(0)]],
            sampler samp [[sampler(0)]]
        ) {
            return tailTex.sample(samp, in.uv);
        }

        // --- PASS 2: Breathing Character + Smooth Pose Crossfade + Cozy Steam ---
        vertex VertexOut live2dVertex(uint vid [[vertex_id]]) {
            const float2 positions[4] = {
                float2(-1.0, -1.0),
                float2( 1.0, -1.0),
                float2(-1.0,  1.0),
                float2( 1.0,  1.0)
            };
            const float2 uvs[4] = {
                float2(0.0, 1.0),
                float2(1.0, 1.0),
                float2(0.0, 0.0),
                float2(1.0, 0.0)
            };
            VertexOut out;
            out.position = float4(positions[vid], 0.0, 1.0);
            out.uv = uvs[vid];
            return out;
        }

        inline float radialMask(float2 uv, float2 center, float2 radii) {
            float2 d = (uv - center) / radii;
            return saturate(1.0 - dot(d, d));
        }

        fragment float4 live2dFragment(
            VertexOut in [[stage_in]],
            texture2d<float> mainTex [[texture(0)]],
            texture2d<float> blinkTex [[texture(1)]],
            texture2d<float> prevTex [[texture(2)]],
            sampler samp [[sampler(0)]],
            constant CharacterUniforms& u [[buffer(0)]]
        ) {
            float2 uv = in.uv;

            // 1. Living Breathing Lift + Cushioned Key-Press Downward Dip:
            // Uniform `1.0` across 100% of her head & collar (`uv.y <= 0.585`) so her face NEVER squishes,
            // absorbed smoothly down through her upper torso (`0.585 ... 0.745`) while keyboard & mug stay grounded!
            float upperBodyMask = smoothstep(0.745, 0.585, uv.y);
            float netVerticalOffset = (u.bodyPressY - u.shoulderBreathY) * upperBodyMask;
            float2 pressedUV = float2(uv.x, uv.y - netVerticalOffset);

            // 2. Pure Euclidean Rigid Rotation around Neck Joint `(0.505, 0.575)`
            float rotWeight = smoothstep(0.725, 0.535, pressedUV.y);
            float theta = u.headTiltAngle * rotWeight;
            float c = cos(theta);
            float s = sin(theta);
            float2 neckPivot = float2(0.505, 0.575);
            float2 rel = pressedUV - neckPivot;
            float2 sampleUV = neckPivot + float2(rel.x * c + rel.y * s, -rel.x * s + rel.y * c);

            // 3. Soft Secondary Follow-Through on Ahoge & Cat Ear Tips
            float ahogeTip = radialMask(sampleUV, float2(0.505, 0.090), float2(0.10, 0.085)) * smoothstep(0.18, 0.04, sampleUV.y);
            sampleUV.x -= u.pendulumX * 0.011 * ahogeTip;
            sampleUV.y -= u.ahogeWhipY * 0.85 * ahogeTip;

            float earTipL = radialMask(sampleUV, float2(0.285, 0.145), float2(0.085, 0.085)) * smoothstep(0.22, 0.08, sampleUV.y);
            float earTipR = radialMask(sampleUV, float2(0.685, 0.135), float2(0.085, 0.085)) * smoothstep(0.22, 0.08, sampleUV.y);
            sampleUV.x += u.earTwitchL * 0.008 * earTipL;
            sampleUV.y -= (u.earTwitchL * 0.006 + u.ahogeWhipY * 0.40) * earTipL;
            sampleUV.x -= u.earTwitchR * 0.008 * earTipR;
            sampleUV.y -= (u.earTwitchR * 0.006 + u.ahogeWhipY * 0.40) * earTipR;

            // Slow silk breeze on lower loose hair curls (`y in 0.54 ... 0.75`)
            float lowerHairBand = smoothstep(0.54, 0.62, sampleUV.y) * smoothstep(0.76, 0.69, sampleUV.y);
            float outerHairSides = smoothstep(0.35, 0.24, sampleUV.x) + smoothstep(0.66, 0.76, sampleUV.x);
            sampleUV.x -= (sin(u.time * 1.15 + sampleUV.y * 8.0) * 0.0026 + u.pendulumX * 0.0038) * lowerHairBand * outerHairSides;

            // 4. Soft Feline Iris Gaze
            float openEye = 1.0 - u.blinkAmount;
            float irisL = radialMask(sampleUV, float2(0.435, 0.456), float2(0.038, 0.036));
            float irisR = radialMask(sampleUV, float2(0.612, 0.450), float2(0.036, 0.036));
            float irisMask = max(irisL, irisR) * openEye;
            sampleUV.x -= u.lookX * 0.0030 * irisMask;
            sampleUV.y -= u.lookY * 0.0024 * irisMask;

            // 5. Cushioned Wrist Micro-Press (`y >= 0.69`)
            float handLMask = radialMask(uv, float2(0.445, 0.775), float2(0.092, 0.055));
            float handRMask = radialMask(uv, float2(0.690, 0.745), float2(0.092, 0.055));
            sampleUV.y -= u.tapStrikeL * 0.010 * handLMask;
            sampleUV.y -= u.tapStrikeR * 0.010 * handRMask;

            // 6. Smooth 58ms GPU Pose Cross-Dissolve (eliminates harsh 1-frame hand snapping!)
            float4 baseCol = mainTex.sample(samp, sampleUV);
            if (u.poseBlend < 0.999) {
                float4 prevCol = prevTex.sample(samp, sampleUV);
                baseCol = mix(prevCol, baseCol, u.poseBlend);
            }

            // 7. Natural Eyelid Blink Composite
            if (u.blinkAmount > 0.01) {
                float eyePatch = radialMask(sampleUV, float2(0.525, 0.452), float2(0.195, 0.072));
                float blendW = smoothstep(0.08, 0.55, eyePatch) * smoothstep(0.0, 0.85, u.blinkAmount);
                if (blendW > 0.001) {
                    float4 blinkCol = blinkTex.sample(samp, sampleUV);
                    baseCol = mix(baseCol, blinkCol, blendW);
                }
            }

            // 8. Subtle Star Hairclip Shimmer & Keyboard Upward Starlight Bounce
            if (baseCol.a >= 0.003) {
                float sheenBand = sin((sampleUV.x * 5.5 - sampleUV.y * 3.5) - u.time * 0.95 - u.headTiltAngle * 10.0);
                float starClipSheen = pow(saturate(sheenBand), 8.0) * radialMask(sampleUV, float2(0.695, 0.295), float2(0.095, 0.095));
                float3 sheenTint = float3(0.95, 0.88, 1.0) * (starClipSheen * 0.28);

                float bounceGlowZone = radialMask(sampleUV, float2(0.56, 0.69), float2(0.28, 0.20));
                float3 keyBounceLight = float3(0.80, 0.66, 1.0) * (u.keyGlow * bounceGlowZone * 0.16);

                baseCol.rgb = min(baseCol.rgb + (sheenTint + keyBounceLight) * baseCol.a, float3(baseCol.a));
            } else {
                baseCol = float4(0.0);
            }

            // 9. Ambient Cozy Latte Steam Wisps (slow, soothing procedural vapor rising from `(0.858, 0.742)`)
            if (uv.x > 0.79 && uv.x < 0.94 && uv.y > 0.51 && uv.y < 0.746) {
                float hNorm = saturate((0.744 - uv.y) / 0.225);
                float env = smoothstep(0.0, 0.16, hNorm) * pow(1.0 - hNorm, 1.55);

                float scroll1 = hNorm * 4.2 - u.time * 0.78;
                float center1 = 0.852 + sin(scroll1) * (0.006 + hNorm * 0.014);
                float width1  = 0.010 + hNorm * 0.016;
                float wisp1   = exp(-pow((uv.x - center1) / width1, 2.0)) * (0.68 + 0.32 * sin(scroll1 * 0.7 + 1.1));

                float scroll2 = hNorm * 4.8 - u.time * 0.62 + 2.3;
                float center2 = 0.866 + cos(scroll2) * (0.005 + hNorm * 0.013);
                float width2  = 0.009 + hNorm * 0.015;
                float wisp2   = exp(-pow((uv.x - center2) / width2, 2.0)) * (0.62 + 0.38 * cos(scroll2 * 0.6));

                float steamAlpha = saturate((wisp1 * 0.24 + wisp2 * 0.19) * env);
                float3 steamRGB = float3(1.0, 0.985, 0.995) * steamAlpha;
                baseCol = float4(
                    steamRGB + baseCol.rgb * (1.0 - steamAlpha),
                    steamAlpha + baseCol.a * (1.0 - steamAlpha)
                );
            }

            if (baseCol.a < 0.002) {
                return float4(0.0);
            }
            return baseCol;
        }
        """#
    }
}
