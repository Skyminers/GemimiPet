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

public enum HoloScreenMode: Int, Equatable {
    case hidden = 0
    case fileInspector = 1   // Floating translucent file/code reader with scrolling token lines & reading highlight
    case deepAnalysis = 2    // Floating translucent reasoning HUD with Gemini star-prism reticle & wave bars
    case terminalMatrix = 3  // Live terminal pulse oscilloscope waveform & vertical build matrix bars (`run_command`)
    case emeraldSuccess = 4  // Triumphant emerald-mint harmonic sweep on task/command completion
    case amberGlitch = 5     // Amber-coral horizontal glitch-shear & warning ripple on tool/command error
}

public enum SubagentWispKind: Int, Equatable, CaseIterable {
    case researchCyan = 0
    case browserAmber = 1
    case creativePink = 2
    case generalViolet = 3
}

public struct SubagentWispSpec: Equatable, Identifiable {
    public let id: String
    public let kind: SubagentWispKind

    public init(id: String, kind: SubagentWispKind) {
        self.id = id
        self.kind = kind
    }
}

public enum EarFlutterSide: Equatable {
    case left
    case right
    case both
}

public enum SignatureMotionKind: String, CaseIterable, Equatable {
    case subagentSummon      // Glance at hairclip -> launch pop -> follow wisp swoop -> conductor nod
    case subagentRecall      // Eyes catch returning wisp at hairclip -> playful tilt -> wink
    case holoGlitchStartle   // Crisp feline startle recoil + brief quiver -> focused pout lean-in
    case holoVictoryCheer    // Two buoyant victory hops + proud sway + wide happy tail
    case drinkRefillSavor    // Lean toward mug -> eyes-closed aromatic sway -> refreshed lift smile
    case dropReceivedInspect // Cushioned catch dip -> curious left-right payload inspection tilts
    case dropMagicPurify     // Left-right magic tap flourish + upward sparkle lift
    case dropMagicLaunch     // Right-paw upward toss salute + skyward gaze track + wink
    case gitCommitCelebrate  // Enter strike -> two celebration hops gazing up at fireworks -> proud wink
    case backgroundTaskLaunch // Dual launch tap -> upward spring lift tracking orbital beacon -> ear perk -> reassuring wink

    public var duration: Float {
        switch self {
        case .subagentSummon: return 1.25
        case .subagentRecall: return 0.95
        case .holoGlitchStartle: return 1.35
        case .holoVictoryCheer: return 1.45
        case .drinkRefillSavor: return 1.65
        case .dropReceivedInspect: return 1.15
        case .dropMagicPurify: return 1.10
        case .dropMagicLaunch: return 1.05
        case .gitCommitCelebrate: return 1.85
        case .backgroundTaskLaunch: return 1.45
        }
    }
}

public struct SignatureMotionSample: Equatable {
    public var headTiltOffset: Float = 0
    public var verticalOffset: Float = 0  // Positive = dip down, negative = upward spring hop
    public var lookOverride: SIMD2<Float>? = nil
    public var tailAmpBoost: Float = 0
    public var tailSpeedBoost: Float = 0
}

/// Direct zero-latency bridge from `GardenerBrain` straight into the Metal `MTKView` coordinator.
@MainActor
public final class Live2DAnimationBridge {
    fileprivate weak var coordinator: Live2DPetMetalView.Coordinator?
    public private(set) var currentAIMode: AIChoreographyMode = .none
    public private(set) var currentHoloMode: HoloScreenMode = .hidden
    public private(set) var currentContextExpression: FacialExpression = .neutral
    public private(set) var currentDrinkFillLevel: Float = 1.0
    public private(set) var currentNightAmbient: Float = 0.0
    public private(set) var currentChamomileTeaBlend: Float = 0.0
    public private(set) var activeWisps: [SubagentWispSpec] = []
    public private(set) var lastSignatureMotion: SignatureMotionKind?
    public private(set) var isDropHoverAnticipating: Bool = false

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

    public func setHoloScreenMode(_ mode: HoloScreenMode) {
        currentHoloMode = mode
        coordinator?.setHoloScreenMode(mode)
    }

    public func setContextExpression(_ expression: FacialExpression) {
        currentContextExpression = expression
        coordinator?.setContextExpression(expression)
    }

    public func flashExpression(_ expression: FacialExpression, duration: Float = 2.0) {
        coordinator?.receiveFlashExpression(expression, duration: duration)
    }

    public func notifySpeechStarted(duration: Float = 1.8) {
        coordinator?.receiveSpeechStarted(duration: duration)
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
        if pose == .pout {
            flashExpression(.pout, duration: duration)
        } else {
            coordinator?.receiveMicroExpression(pose, duration: duration)
        }
    }

    public func releaseTapHand() {
        coordinator?.releaseTapHandImmediately()
    }

    public func setMusicGrooveActive(_ active: Bool) {
        coordinator?.setMusicGrooveActive(active)
    }

    public func triggerHoloSuccessSweep(duration: Float = 1.65) {
        coordinator?.triggerHoloSuccessSweep(duration: duration)
    }

    public func triggerHoloAlertGlitch(duration: Float = 2.2) {
        coordinator?.triggerHoloAlertGlitch(duration: duration)
    }

    public func setDrinkFillLevel(_ level: Float) {
        currentDrinkFillLevel = min(max(level, 0.25), 1.0)
        coordinator?.setDrinkFillLevel(currentDrinkFillLevel)
    }

    public func setCircadianAmbient(nightAmbient: Float, chamomileTeaBlend: Float) {
        currentNightAmbient = min(max(nightAmbient, 0.0), 1.0)
        currentChamomileTeaBlend = min(max(chamomileTeaBlend, 0.0), 1.0)
        coordinator?.setCircadianAmbient(
            nightAmbient: currentNightAmbient,
            chamomileTeaBlend: currentChamomileTeaBlend
        )
    }

    public func setSubagentWisps(_ wisps: [SubagentWispSpec]) {
        let capped = Array(wisps.prefix(3))
        activeWisps = capped
        coordinator?.setSubagentWisps(capped)
    }

    public func playSignatureMotion(_ kind: SignatureMotionKind) {
        lastSignatureMotion = kind
        coordinator?.startSignatureMotion(kind)
    }

    public func setDropHoverAnticipation(_ active: Bool) {
        isDropHoverAnticipating = active
        coordinator?.setDropHoverAnticipation(active)
    }

    public func notifyMusicBoxPitchSway(pitchHint: Float, isChordResolve: Bool) {
        coordinator?.receiveMusicBoxPitchSway(pitchHint: pitchHint, isChordResolve: isChordResolve)
    }
}

struct TailVertex {
    var position: SIMD2<Float> // Metal NDC [-1, 1] x [-1, 1]
    var uv: SIMD2<Float>       // Texture UV [0, 1] x [0, 1]
}

private struct CharacterUniforms {
    var time: Float
    var headTiltAngle: Float
    var bodyPressY: Float
    var shoulderBreathY: Float
    var ahogeWhipY: Float
    var lookX: Float
    var lookY: Float
    var pendulumX: Float
    var tapStrikeL: Float
    var tapStrikeR: Float
    var earTwitchL: Float
    var earTwitchR: Float
    var keyGlow: Float
    var holoOpen: Float
    var holoFileWeight: Float
    var holoAnalysisWeight: Float
    var holoTerminalWeight: Float
    var holoSuccessFlash: Float
    var holoGlitchAlert: Float
    var faceOverlayActive: Float
    var eyeScaleL: Float
    var eyeScaleR: Float
    var useSmilePlane: Float
    var mouthScaleY: Float
    var cheekWarmth: Float
    var isLeftClosedPlate: Float
    var isRightClosedPlate: Float
    var nightAmbient: Float
    var drinkFillLevel: Float
    var chamomileTeaBlend: Float
    var wisp0X: Float
    var wisp0Y: Float
    var wisp0Alpha: Float
    var wisp0Kind: Float
    var wisp1X: Float
    var wisp1Y: Float
    var wisp1Alpha: Float
    var wisp1Kind: Float
    var wisp2X: Float
    var wisp2Y: Float
    var wisp2Alpha: Float
    var wisp2Kind: Float
}

public final class PassthroughMTKView: MTKView {
    public override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Two-pass Metal Live2D-style renderer with continuous breathing, zero-discontinuity critically-damped springs,
/// 55ms GPU hand-pose cross-dissolve, autonomous idle daydreaming, and 0% CPU ambient mug steam.
public struct Live2DPetMetalView: NSViewRepresentable {
    public var idleOrMoodPose: SpriteName
    public var facialExpression: FacialExpression
    public var bridge: Live2DAnimationBridge

    public init(
        idleOrMoodPose: SpriteName = .idle,
        facialExpression: FacialExpression = .neutral,
        bridge: Live2DAnimationBridge
    ) {
        self.idleOrMoodPose = idleOrMoodPose
        self.facialExpression = facialExpression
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
        context.coordinator.setContextExpression(facialExpression)
        return mtkView
    }

    public func updateNSView(_ nsView: PassthroughMTKView, context: Context) {
        bridge.coordinator = context.coordinator
        context.coordinator.baseMoodPose = idleOrMoodPose
        context.coordinator.setContextExpression(facialExpression)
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
        private var holoMode: HoloScreenMode = .hidden
        private var holoOpenPos: Float = 0
        private var holoOpenVel: Float = 0
        private var holoFileBlend: Float = 1.0
        private var holoAnalysisBlend: Float = 0.0
        private var holoTerminalBlend: Float = 0.0
        private var holoSuccessRemaining: Float = 0.0
        private var holoGlitchRemaining: Float = 0.0

        private var targetNightAmbient: Float = 0.0
        private var nightAmbientPos: Float = 0.0
        private var targetDrinkFill: Float = 1.0
        private var drinkFillPos: Float = 1.0
        private var targetChamomileBlend: Float = 0.0
        private var chamomileBlendPos: Float = 0.0

        private struct LiveWispSlot {
            var id: String
            var kind: SubagentWispKind
            var phaseOffset: Float
            var spawnProgress: Float // 0 -> 1 flying out from star hairclip (0.699, 0.252)
            var recalling: Bool
            var recallProgress: Float // 0 -> 1 arcing swiftly back into hairclip
            var lastOrbitPos: SIMD2<Float>
            var currentPos: SIMD2<Float>
            var alpha: Float
        }
        private var wispSlots: [LiveWispSlot] = []
        private static let hairclipAnchor = SIMD2<Float>(0.699, 0.252)
        private var aiCustomLook: SIMD2<Float>?
        private var aiCustomHeadTilt: Float?
        private var aiTailMoodSpeed: Float = 1.0

        private var microExpressionPose: SpriteName?
        private var microExpressionRemaining: Float = 0
        private var cozySquintRemaining: Float = 0
        private var cozySquintTotal: Float = 0.75

        // Zero-Overlap Blink-Bridge Live2D Facial Rig (strictly ONE crisp 100%-opaque expression & pose on every frame!)
        private var contextExpression: FacialExpression = .neutral
        private var flashExpression: FacialExpression?
        private var flashExpressionRemaining: Float = 0
        private var idleMicroExpression: FacialExpression?
        private var idleMicroExpressionRemaining: Float = 0
        private var speechTalkRemaining: Float = 0
        private var speechTalkTotal: Float = 1.8

        private var committedFace: FacialExpression = .neutral
        private var transitionFromFace: FacialExpression = .neutral
        private var pendingFace: FacialExpression?
        private var faceSwitchProgress: Float = 1.0
        private let faceSwitchDuration: Float = 0.21
        private let faceSwitchApex: Float = 0.38

        private var cheekWarmthPos: Float = 0.10
        private var emotionHeadLiftPos: Float = 0.0

        // Crisp Single-Pose Body State (zero ghosted 4-arm crossfades!)
        private var typingOverridePose: SpriteName?
        private var typingHoldRemaining: Float = 0
        private var sameHandLiftRemaining: Float = 0
        private var displayedPose: SpriteName = .idle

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

        // Smooth Typing Groove [0, 1], External Media Rhythm Groove [0, 1], Drop Anticipation & Signature Motion Rig
        private var typingGroove: Float = 0
        private var isMusicGrooving: Bool = false
        private var musicGrooveBlend: Float = 0
        private var musicBeatEarCountdown: Float = 1.18
        private var musicBarCounter: Int = 0

        private var isDropHovering: Bool = false
        private var dropHoverBlend: Float = 0

        private var musicBoxSwayPos: Float = 0
        private var musicBoxSwayHold: Float = 0

        private var activeSignatureMotion: SignatureMotionKind?
        private var signatureElapsed: Float = 0
        private var signatureBeatStage: Int = 0
        private var signatureVerticalOffsetPos: Float = 0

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

        func setHoloScreenMode(_ mode: HoloScreenMode) {
            self.holoMode = mode
            if mode != .hidden, hostedView?.preferredFramesPerSecond != 60 {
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

        func setContextExpression(_ expression: FacialExpression) {
            if self.contextExpression != expression {
                self.contextExpression = expression
                if hostedView?.preferredFramesPerSecond != 60 {
                    hostedView?.preferredFramesPerSecond = 60
                }
            }
        }

        func receiveFlashExpression(_ expression: FacialExpression, duration: Float) {
            self.flashExpression = expression
            self.flashExpressionRemaining = max(0.45, duration)
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
        }

        func receiveSpeechStarted(duration: Float) {
            self.speechTalkTotal = min(max(0.85, duration * 0.62), 2.1)
            self.speechTalkRemaining = self.speechTalkTotal
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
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

        func setMusicGrooveActive(_ active: Bool) {
            isMusicGrooving = active
            if active && hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
        }

        func triggerHoloSuccessSweep(duration: Float) {
            holoSuccessRemaining = max(holoSuccessRemaining, max(0.8, duration))
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
        }

        func triggerHoloAlertGlitch(duration: Float) {
            holoGlitchRemaining = max(holoGlitchRemaining, max(1.0, duration))
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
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
            // Update existing or spawn new wisps (capped at 3 concurrent shader slots)
            for (order, spec) in specs.prefix(3).enumerated() {
                if let existingIdx = wispSlots.firstIndex(where: { $0.id == spec.id }) {
                    wispSlots[existingIdx].kind = spec.kind
                    wispSlots[existingIdx].recalling = false
                    wispSlots[existingIdx].recallProgress = 0.0
                } else if wispSlots.count < 3 {
                    let seedPhase = Float(order) * 2.094 + Float(abs(spec.id.hashValue % 100)) * 0.03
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
            if !wispSlots.isEmpty && hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
        }

        func startSignatureMotion(_ kind: SignatureMotionKind) {
            activeSignatureMotion = kind
            signatureElapsed = 0
            signatureBeatStage = 0
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
        }

        func setDropHoverAnticipation(_ active: Bool) {
            isDropHovering = active
            if active && hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
        }

        func receiveMusicBoxPitchSway(pitchHint: Float, isChordResolve: Bool) {
            let clamped = simd_clamp(pitchHint, 0.0, 1.0)
            // Pianist sway: lower left notes lean softly left, higher right notes lean softly right
            musicBoxSwayPos = (clamped - 0.5) * 0.056
            musicBoxSwayHold = isChordResolve ? 0.95 : 0.55
            if isChordResolve {
                receiveHeadNod(intensity: 0.65)
                receiveEarFlutter(.both)
            }
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
        }

        /// Pure kinematic evaluator for every v1.3 signature choreography (C1-smooth in/out envelopes, zero snapping).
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
                    s.headTiltOffset = -0.014 * env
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
                if u < 0.26 {
                    let k = u / 0.26
                    let tremor = sin(elapsed * 38.0) * 0.014 * exp(-elapsed * 5.2)
                    s.headTiltOffset = -0.058 * sin(k * Float.pi * 0.5) + tremor
                    s.verticalOffset = -0.0048 * sin(k * Float.pi)
                } else {
                    s.headTiltOffset = -0.036 * env
                    s.verticalOffset = 0.0028 * env
                }
                s.lookOverride = SIMD2<Float>(0.16, 0.32)
                s.tailAmpBoost = 0.070 * env
                s.tailSpeedBoost = 0.90 * env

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
                    s.headTiltOffset = 0.066 * sk
                    s.verticalOffset = 0.0045 * sk
                    s.lookOverride = SIMD2<Float>(0.80, 0.44)
                } else if u < 0.78 {
                    let k = (u - 0.34) / 0.44
                    s.headTiltOffset = 0.048 + sin(k * Float.pi * 2.0) * 0.026
                    s.verticalOffset = 0.0036 + sin(k * Float.pi * 2.0) * 0.0014
                    s.lookOverride = SIMD2<Float>(0.74, 0.38)
                } else {
                    let k = (u - 0.78) / 0.22
                    s.headTiltOffset = 0.048 * (1.0 - k)
                    s.verticalOffset = -0.0034 * sin(k * Float.pi)
                    s.lookOverride = SIMD2<Float>(0.74 * (1.0 - k), 0.38 * (1.0 - k))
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
                    s.verticalOffset = -0.0014 * env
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

            case .gitCommitCelebrate:
                if u < 0.16 {
                    let k = u / 0.16
                    s.headTiltOffset = -0.024 * sin(k * Float.pi)
                    s.verticalOffset = 0.0048 * sin(k * Float.pi)
                    s.lookOverride = SIMD2<Float>(-0.22, 0.44)
                } else if u < 0.74 {
                    let k = (u - 0.16) / 0.58
                    s.headTiltOffset = sin(k * Float.pi * 2.0) * 0.058 * env
                    s.verticalOffset = -0.0064 * abs(sin(k * Float.pi * 2.0))
                    s.lookOverride = SIMD2<Float>(sin(k * Float.pi * 2.0) * 0.32, -0.58)
                } else {
                    let k = (u - 0.74) / 0.26
                    s.headTiltOffset = 0.036 * (1.0 - k)
                    s.verticalOffset = -0.0020 * sin(k * Float.pi)
                    s.lookOverride = SIMD2<Float>(0.10 * (1.0 - k), -0.35 * (1.0 - k))
                }
                s.tailAmpBoost = 0.095 * env
                s.tailSpeedBoost = 1.25 * env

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
            }
            return s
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

        private func resolveTargetFacialExpression() -> FacialExpression {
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

        private func isFacialRigAnimating() -> Bool {
            faceSwitchProgress < 1.0 || speechTalkRemaining > 0 || blinkProgress >= 0 || cozySquintRemaining > 0
        }

        public func draw(in view: MTKView) {
            let now = CACurrentMediaTime()
            let dt = Float(min(max(now - lastFrameTimestamp, 1.0 / 240.0), 0.05))
            lastFrameTimestamp = now
            let desiredFace = resolveTargetFacialExpression()

            // Advance 3-Phase Blink-Articulation Bridge (`close -> swap while shut -> open & settle`)
            if desiredFace != committedFace {
                if pendingFace == nil {
                    transitionFromFace = committedFace
                    pendingFace = desiredFace
                    faceSwitchProgress = 0.0
                    if view.preferredFramesPerSecond != 60 {
                        view.preferredFramesPerSecond = 60
                    }
                } else if faceSwitchProgress < faceSwitchApex {
                    pendingFace = desiredFace
                }
            } else if let pending = pendingFace, pending == committedFace {
                pendingFace = nil
            }

            if faceSwitchProgress < 1.0 {
                let prevProg = faceSwitchProgress
                faceSwitchProgress = min(1.0, faceSwitchProgress + dt / faceSwitchDuration)
                if prevProg < faceSwitchApex && faceSwitchProgress >= faceSwitchApex, let target = pendingFace {
                    // Swap cleanly at the exact closed-eyelid apex — ZERO double-expression overlap!
                    committedFace = target
                }
                if faceSwitchProgress >= 1.0 {
                    pendingFace = nil
                }
            }

            let breathLift = stepLivingPhysics(dt: dt, activeFace: committedFace, view: view)

            // Resolve crisp single body pose (pout only switches once `committedFace` has swapped at blink apex!)
            if sameHandLiftRemaining > 0 {
                displayedPose = .idle
            } else if let typingPose = typingOverridePose {
                displayedPose = typingPose
            } else if committedFace == .pout {
                displayedPose = .pout
            } else if microExpressionRemaining > 0, let micro = microExpressionPose {
                displayedPose = micro
            } else {
                displayedPose = baseMoodPose
            }

            // Compute per-eye vertical openness (`1.0` = full open, `0.18` = closed at blink/wink/smile apex)
            var eyeScaleL: Float = 1.0
            var eyeScaleR: Float = 1.0
            var switchMouthScale: Float = 1.0
            var switchNodOffset: Float = 0.0
            let targetForPlane = pendingFace ?? committedFace
            let useSmilePlane: Float = (committedFace.usesSmileLashPlane || transitionFromFace.usesSmileLashPlane || targetForPlane.usesSmileLashPlane) ? 1.0 : 0.0

            if faceSwitchProgress < 1.0 {
                let p = faceSwitchProgress
                switchNodOffset = sin(Float.pi * p) * 0.0026
                // True one-eyed wink when ONLY left eye changes (`neutral <-> playfulWink`)!
                let isPureLeftWink = (!transitionFromFace.isRightEyeClosed && !targetForPlane.isRightEyeClosed)
                    && (transitionFromFace == .playfulWink || targetForPlane == .playfulWink)

                if p < faceSwitchApex {
                    let u = smoothstep(0.0, 1.0, p / faceSwitchApex)
                    eyeScaleL = committedFace.isLeftEyeClosed ? 1.0 : mixFloat(1.0, 0.18, u)
                    eyeScaleR = committedFace.isRightEyeClosed ? 1.0 : (isPureLeftWink ? mixFloat(1.0, 0.86, u) : mixFloat(1.0, 0.18, u))
                    switchMouthScale = mixFloat(1.0, 0.44, u)
                } else {
                    let u = smoothstep(0.0, 1.0, (p - faceSwitchApex) / (1.0 - faceSwitchApex))
                    let overshoot = 1.0 + sin(Float.pi * u) * 0.035
                    eyeScaleL = committedFace.isLeftEyeClosed ? 1.0 : min(1.04, mixFloat(0.18, 1.0, u) * overshoot)
                    eyeScaleR = committedFace.isRightEyeClosed ? 1.0 : (isPureLeftWink ? mixFloat(0.86, 1.0, u) : min(1.04, mixFloat(0.18, 1.0, u) * overshoot))
                    switchMouthScale = min(1.06, mixFloat(0.44, 1.0, u) * overshoot)
                }
            }

            // Combine with natural periodic blinks on any currently open eye
            let naturalBlinkClose = computeBlinkWeight()
            if naturalBlinkClose > 0.005 && displayedPose != .pout {
                let blinkScale = mixFloat(1.0, 0.18, naturalBlinkClose)
                if !committedFace.isLeftEyeClosed {
                    eyeScaleL = min(eyeScaleL, blinkScale)
                }
                if !committedFace.isRightEyeClosed {
                    eyeScaleR = min(eyeScaleR, blinkScale)
                }
            }

            // Living syllable lip articulation on the SINGLE active face when speaking a bubble!
            var finalMouthScale = switchMouthScale
            if speechTalkRemaining > 0 && displayedPose != .pout {
                let norm = 1.0 - (speechTalkRemaining / max(0.5, speechTalkTotal))
                let env = sin(Float.pi * min(1.0, norm / 0.18) * 0.5) * smoothstep(1.0, 0.78, norm)
                let wave = 0.65 + 0.48 * sin(elapsedTime * 13.0) * (0.65 + 0.35 * cos(elapsedTime * 5.5))
                finalMouthScale *= mixFloat(1.0, simd_clamp(wave, 0.46, 1.12), env)
            } else if committedFace == .happySmile || committedFace == .starryAwe {
                finalMouthScale *= (0.96 + 0.04 * sin(elapsedTime * 3.4))
            }

            let faceOverlayActive: Float = (displayedPose != .pout && committedFace != .neutral) ? 1.0 : 0.0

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
            let blinkTex = textures[.blink] ?? mainTex
            let faceTex = textures[committedFace.spriteName] ?? mainTex
            let happyTex = textures[.happy] ?? mainTex

            // PASS 1 (Back Layer): Constant-Length 18-Bone Skeletal Cat Tail Ribbon
            var tailVerts = buildSkeletalTailRibbon()
            encoder.setRenderPipelineState(tailPipeline)
            encoder.setVertexBytes(&tailVerts, length: MemoryLayout<TailVertex>.stride * tailVerts.count, index: 0)
            encoder.setFragmentTexture(tailTex, index: 0)
            encoder.setFragmentSamplerState(samplerState, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: tailVerts.count)

            // PASS 2 (Front Layer): Crisp Single-Pose + Blink-Bridge Single-Face Rig + 5-State 3D Hologram + Wisps + Circadian Mug
            let w0 = wispSlots.count > 0 ? wispSlots[0] : nil
            let w1 = wispSlots.count > 1 ? wispSlots[1] : nil
            let w2 = wispSlots.count > 2 ? wispSlots[2] : nil
            let successNorm: Float = holoSuccessRemaining > 0 ? smoothstep(0.0, 0.25, min(1.0, holoSuccessRemaining)) : (holoMode == .emeraldSuccess ? 1.0 : 0.0)
            let glitchNorm: Float = holoGlitchRemaining > 0 ? smoothstep(0.0, 0.20, min(1.0, holoGlitchRemaining)) : (holoMode == .amberGlitch ? 1.0 : 0.0)

            var uniforms = CharacterUniforms(
                time: elapsedTime,
                headTiltAngle: headAnglePos,
                bodyPressY: pressPosY + switchNodOffset + signatureVerticalOffsetPos - emotionHeadLiftPos,
                shoulderBreathY: breathLift,
                ahogeWhipY: ahogeWhipPosY,
                lookX: lookPos.x,
                lookY: lookPos.y,
                pendulumX: pendulumPos,
                tapStrikeL: strikeL,
                tapStrikeR: strikeR,
                earTwitchL: earPosL,
                earTwitchR: earPosR,
                keyGlow: keyGlow,
                holoOpen: holoOpenPos,
                holoFileWeight: holoFileBlend,
                holoAnalysisWeight: holoAnalysisBlend,
                holoTerminalWeight: holoTerminalBlend,
                holoSuccessFlash: successNorm,
                holoGlitchAlert: glitchNorm,
                faceOverlayActive: faceOverlayActive,
                eyeScaleL: eyeScaleL,
                eyeScaleR: eyeScaleR,
                useSmilePlane: useSmilePlane,
                mouthScaleY: finalMouthScale,
                cheekWarmth: cheekWarmthPos,
                isLeftClosedPlate: committedFace.isLeftEyeClosed ? 1.0 : 0.0,
                isRightClosedPlate: committedFace.isRightEyeClosed ? 1.0 : 0.0,
                nightAmbient: nightAmbientPos,
                drinkFillLevel: drinkFillPos,
                chamomileTeaBlend: chamomileBlendPos,
                wisp0X: w0?.currentPos.x ?? 0,
                wisp0Y: w0?.currentPos.y ?? 0,
                wisp0Alpha: w0?.alpha ?? 0,
                wisp0Kind: Float(w0?.kind.rawValue ?? 0),
                wisp1X: w1?.currentPos.x ?? 0,
                wisp1Y: w1?.currentPos.y ?? 0,
                wisp1Alpha: w1?.alpha ?? 0,
                wisp1Kind: Float(w1?.kind.rawValue ?? 0),
                wisp2X: w2?.currentPos.x ?? 0,
                wisp2Y: w2?.currentPos.y ?? 0,
                wisp2Alpha: w2?.alpha ?? 0,
                wisp2Kind: Float(w2?.kind.rawValue ?? 0)
            )

            encoder.setRenderPipelineState(charPipeline)
            encoder.setFragmentTexture(mainTex, index: 0)
            encoder.setFragmentTexture(blinkTex, index: 1)
            encoder.setFragmentTexture(faceTex, index: 2)
            encoder.setFragmentTexture(happyTex, index: 3)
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

        // MARK: - Living Breath, Multi-Spring Live2D Facial Rig & Critically-Damped Physics

        private func stepLivingPhysics(dt: Float, activeFace: FacialExpression, view: MTKView) -> Float {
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
                    typingOverridePose = nil
                    targetHandLean = 0
                }
            } else {
                typingGroove = max(0.0, typingGroove - dt * 1.1)
                if aiMode == .none && holoOpenPos < 0.005 && keyGlow < 0.02 && typingGroove < 0.01 && musicGrooveBlend < 0.01
                    && wispSlots.isEmpty && activeSignatureMotion == nil && dropHoverBlend < 0.01
                    && !isFacialRigAnimating() && view.preferredFramesPerSecond != 36 {
                    view.preferredFramesPerSecond = 36
                }
            }

            // Smooth drop-hover anticipation blend & music-box pianist sway decay
            let targetDropHover: Float = isDropHovering ? 1.0 : 0.0
            dropHoverBlend += (targetDropHover - dropHoverBlend) * min(1.0, dt * 6.0)
            if musicBoxSwayHold > 0 {
                musicBoxSwayHold = max(0, musicBoxSwayHold - dt)
            } else {
                musicBoxSwayPos *= exp(-dt * 4.5)
            }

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
                        receiveFlashExpression(.starryAwe, duration: 1.55)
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
                        receiveFlashExpression(.pout, duration: 1.65)
                    }
                case .holoVictoryCheer:
                    if signatureBeatStage == 0 {
                        signatureBeatStage = 1
                        receiveEarFlutter(.left)
                        receiveFlashExpression(.happySmile, duration: 1.1)
                    } else if signatureBeatStage == 1 && u >= 0.50 {
                        signatureBeatStage = 2
                        receiveEarFlutter(.right)
                        receiveFlashExpression(.starryAwe, duration: 1.5)
                    }
                case .drinkRefillSavor:
                    if signatureBeatStage == 0 && u >= 0.30 {
                        signatureBeatStage = 1
                        receiveFlashExpression(.cozyPeace, duration: 0.95)
                    } else if signatureBeatStage == 1 && u >= 0.78 {
                        signatureBeatStage = 2
                        receiveFlashExpression(.happySmile, duration: 1.5)
                        receiveEarFlutter(.both)
                    }
                case .dropReceivedInspect:
                    if signatureBeatStage == 0 && u >= 0.04 {
                        signatureBeatStage = 1
                        receiveEarFlutter(.both)
                        receiveFlashExpression(.curiousFocus, duration: 2.0)
                    }
                case .dropMagicPurify:
                    if signatureBeatStage == 0 && u >= 0.05 {
                        signatureBeatStage = 1
                        receiveDirectKeyTap(hand: .left, intensity: 0.90)
                    } else if signatureBeatStage == 1 && u >= 0.25 {
                        signatureBeatStage = 2
                        receiveDirectKeyTap(hand: .right, intensity: 1.05)
                        receiveEarFlutter(.both)
                        receiveFlashExpression(.starryAwe, duration: 1.8)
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
                case .gitCommitCelebrate:
                    if signatureBeatStage == 0 && u >= 0.02 {
                        signatureBeatStage = 1
                        receiveDirectKeyTap(hand: .left, intensity: 1.22)
                    } else if signatureBeatStage == 1 && u >= 0.18 {
                        signatureBeatStage = 2
                        receiveEarFlutter(.both)
                        receiveFlashExpression(.starryAwe, duration: 1.45)
                        ahogeWhipVelY = min(0.16, ahogeWhipVelY + 0.11)
                    } else if signatureBeatStage == 2 && u >= 0.48 {
                        signatureBeatStage = 3
                        receiveEarFlutter(.both)
                    } else if signatureBeatStage == 3 && u >= 0.72 {
                        signatureBeatStage = 4
                        receiveFlashExpression(.playfulWink, duration: 1.85)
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
                        receiveFlashExpression(.starryAwe, duration: 1.15)
                        ahogeWhipVelY = min(0.15, ahogeWhipVelY + 0.10)
                    } else if signatureBeatStage == 3 && u >= 0.68 {
                        signatureBeatStage = 4
                        receiveEarFlutter(.right)
                        receiveFlashExpression(.playfulWink, duration: 1.65)
                    }
                }

                if signatureElapsed >= dur {
                    activeSignatureMotion = nil
                    signatureElapsed = 0
                    signatureBeatStage = 0
                }
            }
            let targetSigVertical = sigSample.verticalOffset - dropHoverBlend * 0.0024
            signatureVerticalOffsetPos += (targetSigVertical - signatureVerticalOffsetPos) * min(1.0, dt * 16.0)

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
                        // Every 2 bars: blissful happy squint vibing to the music!
                        idleMicroExpression = Bool.random() ? .happySmile : .cozyPeace
                        idleMicroExpressionRemaining = 1.65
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
                let rate = min(1.0, dt * 6.5)
                holoFileBlend += (wantFile - holoFileBlend) * rate
                holoAnalysisBlend += (wantAna - holoAnalysisBlend) * rate
                holoTerminalBlend += (wantTerm - holoTerminalBlend) * rate
            }

            // Smooth circadian lighting & living drink level interpolation
            nightAmbientPos += (targetNightAmbient - nightAmbientPos) * min(1.0, dt * 1.8)
            drinkFillPos += (targetDrinkFill - drinkFillPos) * min(1.0, dt * 3.5)
            chamomileBlendPos += (targetChamomileBlend - chamomileBlendPos) * min(1.0, dt * 1.8)

            // Step Multi-Agent Cat-Star Wisps (3D Lissajous orbit around holo-screen & swift arc-back into hairclip!)
            if !wispSlots.isEmpty {
                let orbitCenter = SIMD2<Float>(0.562, holoOpenPos > 0.25 ? 0.612 : 0.565)
                var idx = 0
                while idx < wispSlots.count {
                    var slot = wispSlots[idx]
                    let theta = elapsedTime * 1.85 + slot.phaseOffset
                    let orbitPos = SIMD2<Float>(
                        orbitCenter.x + cos(theta) * 0.235,
                        orbitCenter.y + sin(theta * 1.5) * 0.088 - cos(theta) * 0.032
                    )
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
                        // Gentle depth shimmer (brighter in front half of orbit `sin(theta) > 0`)
                        let depthGlow: Float = 0.84 + 0.16 * sin(theta)
                        slot.alpha = u * depthGlow
                    }
                    wispSlots[idx] = slot
                    idx += 1
                }
            }

            // Track whether the user is actively moving the mouse
            let currentMouse = NSEvent.mouseLocation
            if hypot(currentMouse.x - prevMouseLocation.x, currentMouse.y - prevMouseLocation.y) > 2.5 {
                let prevQuiet = timeSinceMouseMoved
                prevMouseLocation = currentMouse
                timeSinceMouseMoved = 0
                if let win = hostedView?.window {
                    let dist = hypot(currentMouse.x - win.frame.midX, currentMouse.y - win.frame.midY)
                    if dist < 280 && idleSoulMood != .cursorFollow {
                        idleSoulMood = .cursorFollow
                        idleSoulCountdown = Float.random(in: 6.0...10.0)
                    }
                    // Spontaneous playful wink, warm smile, or bashful glance when cursor approaches after a quiet spell!
                    if dist < 175 && prevQuiet > 10.0 && aiMode == .none && flashExpressionRemaining <= 0 && Float.random(in: 0...1) < 0.48 {
                        let pick = Float.random(in: 0...1)
                        idleMicroExpression = (pick < 0.42) ? .playfulWink : ((pick < 0.76) ? .happySmile : .shyBlush)
                        idleMicroExpressionRemaining = Float.random(in: 1.9...2.7)
                        receiveEarFlutter(Bool.random() ? .left : .right)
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
                    if roll < 0.44 {
                        idleSoulMood = .cursorFollow
                        idleSoulCountdown = Float.random(in: 7.0...11.5)
                    } else if roll < 0.68 {
                        idleSoulMood = .gazeAtWarmMug
                        idleSoulCountdown = Float.random(in: 4.5...7.0)
                        // Serene closed-eye peace or warm smile savoring the latte aroma!
                        idleMicroExpression = (Float.random(in: 0...1) < 0.55) ? .happySmile : .cozyPeace
                        idleMicroExpressionRemaining = Float.random(in: 2.2...3.1)
                    } else if roll < 0.84 {
                        idleSoulMood = .softLeftDaydream
                        idleSoulCountdown = Float.random(in: 5.0...8.0)
                        if Float.random(in: 0...1) < 0.36 {
                            idleMicroExpression = Bool.random() ? .cozyPeace : .curiousFocus
                            idleMicroExpressionRemaining = Float.random(in: 2.0...2.8)
                        }
                    } else {
                        idleSoulMood = .softRightDaydream
                        idleSoulCountdown = Float.random(in: 5.0...8.0)
                        if Float.random(in: 0...1) < 0.34 {
                            idleMicroExpression = Bool.random() ? .playfulWink : .happySmile
                            idleMicroExpressionRemaining = Float.random(in: 1.8...2.5)
                        }
                    }
                }
            }

            // 1. Living Breathing Cycle (~4.6s period, gentle asymmetric inhale/exhale + optional 102 BPM music groove bob)
            let rawBreath = 0.5 - 0.5 * cos(elapsedTime * 1.36)
            let breathWave = pow(rawBreath, 1.15)
            let musicDownbeat = (0.5 - 0.5 * cos(elapsedTime * 5.34)) * 0.0018 * musicGrooveBlend
            let shoulderBreathLift: Float = breathWave * 0.0028 + musicDownbeat

            // Smooth thermal blush & emotional head lift
            let targetBlush = activeFace.targetCheekWarmth
            let blushRate: Float = (targetBlush > cheekWarmthPos) ? 3.6 : 1.5
            cheekWarmthPos += (targetBlush - cheekWarmthPos) * min(1.0, dt * blushRate)
            emotionHeadLiftPos += (activeFace.emotionHeadLift - emotionHeadLiftPos) * min(1.0, dt * 6.5)
            let emotionTiltBias = activeFace.emotionHeadTiltBias

            // 2. Smooth Over-Damped Gaze Target (`ω = 3.2`, critically damped -> silky slow eye motion!)
            var targetLook = SIMD2<Float>(0, 0)
            if let sigLook = sigSample.lookOverride {
                targetLook = SIMD2<Float>(
                    simd_clamp(sigLook.x, -1.0, 1.0),
                    simd_clamp(sigLook.y, -1.0, 1.0)
                )
            } else if dropHoverBlend > 0.25 {
                targetLook = SIMD2<Float>(0.18 + sin(elapsedTime * 3.0) * 0.12, 0.24)
            } else if let explicitLook = aiCustomLook, aiMode != .none {
                targetLook = SIMD2<Float>(
                    simd_clamp(explicitLook.x, -1.0, 1.0),
                    simd_clamp(explicitLook.y, -1.0, 1.0)
                )
            } else {
                switch aiMode {
                case .pondering:
                    targetLook = SIMD2<Float>(
                        0.16 + sin(elapsedTime * 0.55) * 0.36,
                        0.32 + cos(elapsedTime * 0.45) * 0.10
                    )
                case .codingSprint:
                    targetLook = SIMD2<Float>(
                        0.12 + sin(elapsedTime * 1.6) * 0.24,
                        0.50
                    )
                case .scanning:
                    // Unhurried 2.4-second horizontal reading sweep aligned with the 3D angled screen (`cx = 0.568`)!
                    let cycle = fmod(elapsedTime * 0.42, 1.0)
                    let sweepX: Float = (cycle < 0.80)
                        ? (-0.34 + (cycle / 0.80) * 1.00)
                        : (0.66 - ((cycle - 0.80) / 0.20) * 1.00)
                    let lineStepY: Float = 0.32 + Float(Int(elapsedTime * 0.42) % 2) * 0.10
                    targetLook = SIMD2<Float>(sweepX, lineStepY)
                case .none:
                    if activeFace == .shyBlush {
                        // Bashful averted sideways-downward glance when shy!
                        targetLook = SIMD2<Float>(-0.38 + sin(elapsedTime * 0.9) * 0.14, 0.24)
                    } else {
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
                            targetLook = SIMD2<Float>(0.72, 0.38)
                        case .softLeftDaydream:
                            targetLook = SIMD2<Float>(-0.52, -0.22)
                        case .softRightDaydream:
                            targetLook = SIMD2<Float>(0.48, -0.18)
                        }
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
                    let musicHeadSway = sin(elapsedTime * 2.67) * 0.028 * musicGrooveBlend
                    baseDesiredTilt = soulBias + sin(elapsedTime * 0.62) * 0.013 * (1.0 - musicGrooveBlend * 0.6) + musicHeadSway
                }
            }
            let breathTilt = (breathWave - 0.5) * 0.006
            let dropHoverTilt = (-0.032 + sin(elapsedTime * 3.8) * 0.012) * dropHoverBlend
            let desiredTotalTilt = baseDesiredTilt + emotionTiltBias + breathTilt + lookPos.x * 0.028 + pokeTiltPos + targetHandLean + musicBoxSwayPos + dropHoverTilt + sigSample.headTiltOffset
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

            // 8. Hypnotic, Unhurried Cat-Tail S-Wave (`1.18 rad/s` calm idle -> expressive celebration / music / anticipation!)
            let aiTailBoost: Float = (aiMode == .codingSprint) ? 0.055 : (aiMode != .none ? 0.035 : 0.0)
            let extraAmpBoost = max(max(musicGrooveBlend * 0.050, dropHoverBlend * 0.065), sigSample.tailAmpBoost)
            let targetTailAmp: Float = min(0.27, 0.155 + max(max(typingGroove * 0.065, aiTailBoost), extraAmpBoost))
            tailAmp += (targetTailAmp - tailAmp) * min(1.0, dt * 2.8)

            let aiSpeedBoost: Float = ((aiMode == .codingSprint) ? 0.82 : (aiMode != .none ? 0.45 : 0.0)) * aiTailMoodSpeed
            let extraSpeedBoost = max(musicGrooveBlend * 0.54, dropHoverBlend * 0.95)
            let tailSpeed: Float = max(0.75, 1.18 + max(max(typingGroove * 0.92, aiSpeedBoost), extraSpeedBoost) + sigSample.tailSpeedBoost)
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
                    if view.preferredFramesPerSecond != 60 {
                        view.preferredFramesPerSecond = 60
                    }
                }
            }

            return shoulderBreathLift
        }

        @inline(__always)
        private func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
            let t = simd_clamp((x - e0) / (e1 - e0), 0.0, 1.0)
            return t * t * (3.0 - 2.0 * t)
        }

        @inline(__always)
        private func mixFloat(_ a: Float, _ b: Float, _ t: Float) -> Float {
            a + (b - a) * t
        }

        private func computeBlinkWeight() -> Float {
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
            float earTwitchL;
            float earTwitchR;
            float keyGlow;
            float holoOpen;
            float holoFileWeight;
            float holoAnalysisWeight;
            float holoTerminalWeight;
            float holoSuccessFlash;
            float holoGlitchAlert;
            float faceOverlayActive;
            float eyeScaleL;
            float eyeScaleR;
            float useSmilePlane;
            float mouthScaleY;
            float cheekWarmth;
            float isLeftClosedPlate;
            float isRightClosedPlate;
            float nightAmbient;
            float drinkFillLevel;
            float chamomileTeaBlend;
            float wisp0X;
            float wisp0Y;
            float wisp0Alpha;
            float wisp0Kind;
            float wisp1X;
            float wisp1Y;
            float wisp1Alpha;
            float wisp1Kind;
            float wisp2X;
            float wisp2Y;
            float wisp2Alpha;
            float wisp2Kind;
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

        inline float sdRoundedBox(float2 p, float2 b, float r) {
            float2 q = abs(p) - b + r;
            return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
        }

        inline float fourPointStarMask(float2 p, float r) {
            float2 a = abs(p) / max(r, 0.0001);
            float star = 1.0 - saturate(pow(a.x, 0.58) + pow(a.y, 0.58));
            return smoothstep(0.0, 0.35, star);
        }

        inline float4 compositeCatStarWisp(float4 baseCol, float2 uv, float2 pos, float alpha, float kind, float time) {
            if (alpha <= 0.004) { return baseCol; }
            float2 d = uv - pos;
            if (abs(d.x) > 0.075 || abs(d.y) > 0.075) { return baseCol; }

            float3 tint;
            if (kind < 0.5) {
                tint = float3(0.38, 0.94, 1.00); // researchCyan
            } else if (kind < 1.5) {
                tint = float3(1.00, 0.80, 0.36); // browserAmber
            } else if (kind < 2.5) {
                tint = float3(0.98, 0.58, 0.92); // creativePink
            } else {
                tint = float3(0.78, 0.64, 1.00); // generalViolet
            }

            float pulse = 0.92 + 0.08 * sin(time * 5.2 + kind * 1.9);
            float dist = length(d);

            // 1. Soft spirit halo & trailing stardust wake
            float halo = exp(-dist * 58.0) * 0.52;
            float2 earL = d - float2(-0.011, -0.014);
            float2 earR = d - float2( 0.011, -0.014);
            // Twin tiny cat-ear triangles perched on top of the spirit orb!
            float inEarL = smoothstep(0.010, 0.002, length(earL * float2(1.35, 0.95)) + max(0.0, earL.y * 0.45));
            float inEarR = smoothstep(0.010, 0.002, length(earR * float2(1.35, 0.95)) + max(0.0, earR.y * 0.45));
            float bodyOrb = smoothstep(0.0175 * pulse, 0.007, dist);
            float coreStar = fourPointStarMask(d, 0.019 * pulse);

            float wAlpha = saturate((halo + max(inEarL, inEarR) * 0.72 + bodyOrb * 0.55 + coreStar * 0.85) * alpha);
            if (wAlpha <= 0.001) { return baseCol; }
            float3 wRGB = mix(tint, float3(1.0, 0.99, 1.0), saturate(coreStar * 0.82 + bodyOrb * 0.35)) * wAlpha;
            return float4(wRGB + baseCol.rgb * (1.0 - wAlpha), wAlpha + baseCol.a * (1.0 - wAlpha));
        }

        fragment float4 live2dFragment(
            VertexOut in [[stage_in]],
            texture2d<float> mainTex [[texture(0)]],
            texture2d<float> blinkTex [[texture(1)]],
            texture2d<float> faceTex [[texture(2)]],
            texture2d<float> happyTex [[texture(3)]],
            sampler samp [[sampler(0)]],
            constant CharacterUniforms& u [[buffer(0)]]
        ) {
            float2 uv = in.uv;

            // 1. Living Breathing Lift + Cushioned Key-Press & Blink-Bridge Nod Offset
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

            // 4. Per-Eye Iris Gaze Shift (only moves open eyes!)
            float openL = (1.0 - u.isLeftClosedPlate) * smoothstep(0.22, 0.75, u.eyeScaleL);
            float openR = (1.0 - u.isRightClosedPlate) * smoothstep(0.22, 0.75, u.eyeScaleR);
            float irisL = radialMask(sampleUV, float2(0.435, 0.456), float2(0.038, 0.036)) * openL;
            float irisR = radialMask(sampleUV, float2(0.612, 0.450), float2(0.036, 0.036)) * openR;
            float irisMask = max(irisL, irisR);
            float2 gazeUV = sampleUV - float2(u.lookX * 0.0030, u.lookY * 0.0024) * irisMask;

            // 5. Cushioned Wrist Micro-Press (`y >= 0.69`)
            float handLMask = radialMask(uv, float2(0.445, 0.775), float2(0.092, 0.055));
            float handRMask = radialMask(uv, float2(0.690, 0.745), float2(0.092, 0.055));
            gazeUV.y -= u.tapStrikeL * 0.010 * handLMask;
            gazeUV.y -= u.tapStrikeR * 0.010 * handRMask;

            // 6. Crisp Single-Pose Sample (ZERO `prevTex` ghosted arm/head double-exposure!)
            float4 baseCol = mainTex.sample(samp, gazeUV);

            // 7. Zero-Overlap Single-Face Expression + Physical Blink-Bridge & Speech Lip Articulation
            if (baseCol.a > 0.01) {
                float2 fEll = (sampleUV - float2(0.525, 0.448)) / float2(0.168, 0.115);
                float fDist = length(fEll);
                if (fDist < 1.02) {
                    float fMask = smoothstep(1.02, 0.72, fDist);
                    if (sampleUV.x > 0.615 && sampleUV.y < 0.400) {
                        float clipDist = length((sampleUV - float2(0.680, 0.315)) / float2(0.075, 0.085));
                        fMask *= smoothstep(0.84, 1.18, clipDist);
                    }

                    // Sample ONLY the single committed face expression (never mixing two expressions together!)
                    float4 activeFaceCol = (u.faceOverlayActive > 0.5) ? faceTex.sample(samp, gazeUV) : baseCol;

                    // 7a. Mouth Vertical Articulation on the SINGLE active face (lip cushion + dialogue syllables!)
                    float mZone = smoothstep(0.05, 0.50, radialMask(sampleUV, float2(0.537, 0.534), float2(0.048, 0.025)))
                                * smoothstep(0.515, 0.521, sampleUV.y);
                    if (mZone > 0.001 && abs(u.mouthScaleY - 1.0) > 0.015) {
                        float3 chinSkin = mainTex.sample(samp, float2(0.536, 0.552)).rgb;
                        float warpedMV = 0.521 + (sampleUV.y - 0.521) / max(0.28, u.mouthScaleY);
                        float3 mRGB = chinSkin;
                        if (warpedMV >= 0.515 && warpedMV <= 0.551) {
                            float3 sRGB = (u.faceOverlayActive > 0.5)
                                ? faceTex.sample(samp, float2(sampleUV.x, warpedMV)).rgb
                                : mainTex.sample(samp, float2(sampleUV.x, warpedMV)).rgb;
                            float botFeather = smoothstep(0.551, 0.546, warpedMV);
                            mRGB = mix(chinSkin, sRGB, botFeather);
                        }
                        activeFaceCol.rgb = mix(activeFaceCol.rgb, mRGB, mZone);
                    }

                    // 7b. Per-Eye Physical Eyelid Compression (drives blinks, winks & blink-bridge switches with ZERO ghosting!)
                    float eZoneL = radialMask(sampleUV, float2(0.431, 0.453), float2(0.074, 0.056));
                    float eZoneR = radialMask(sampleUV, float2(0.614, 0.446), float2(0.068, 0.054));
                    float maxE = max(eZoneL, eZoneR);
                    if (maxE > 0.01) {
                        bool isLeft = (eZoneL >= eZoneR);
                        float isClosedPlate = isLeft ? u.isLeftClosedPlate : u.isRightClosedPlate;
                        float eyeScale = isLeft ? u.eyeScaleL : u.eyeScaleR;

                        if (isClosedPlate < 0.5 && eyeScale < 0.995) {
                            float4 unwarpedFace = (u.faceOverlayActive > 0.5) ? faceTex.sample(samp, sampleUV) : mainTex.sample(samp, sampleUV);
                            float4 blinkSample = blinkTex.sample(samp, sampleUV);
                            float4 happySample = happyTex.sample(samp, sampleUV);
                            float bangsDiff = abs(unwarpedFace.r - blinkSample.r) + abs(unwarpedFace.g - blinkSample.g) + abs(unwarpedFace.b - blinkSample.b);
                            float isUnderBangs = smoothstep(0.012, 0.075, bangsDiff);

                            bool smilePlane = (u.useSmilePlane > 0.5);
                            float closeY = smilePlane ? (isLeft ? 0.4460 : 0.4390) : (isLeft ? 0.4760 : 0.4675);
                            float topOpenY = isLeft ? 0.4060 : 0.3990;
                            float botOpenY = isLeft ? 0.4930 : 0.4840;

                            float3 eyeRGB;
                            if (eyeScale <= 0.24) {
                                eyeRGB = smilePlane ? happySample.rgb : blinkSample.rgb;
                            } else {
                                float warpedV = closeY + (sampleUV.y - closeY) / eyeScale;
                                float3 cleanSkin = (sampleUV.y < closeY) ? blinkSample.rgb : (smilePlane ? happySample.rgb : activeFaceCol.rgb);
                                eyeRGB = cleanSkin;
                                if (warpedV >= topOpenY && warpedV <= botOpenY) {
                                    float2 wUV = float2(gazeUV.x, warpedV - u.lookY * 0.0024 * irisMask);
                                    float3 wrgb = (u.faceOverlayActive > 0.5) ? faceTex.sample(samp, wUV).rgb : mainTex.sample(samp, wUV).rgb;
                                    float fTop = smoothstep(topOpenY, topOpenY + 0.006, warpedV);
                                    float fBot = smilePlane ? smoothstep(botOpenY, botOpenY - 0.006, warpedV) : 1.0;
                                    eyeRGB = mix(cleanSkin, wrgb, fTop * fBot);
                                }
                            }
                            float eyeW = isUnderBangs * smoothstep(0.0, 0.20, maxE);
                            activeFaceCol.rgb = mix(activeFaceCol.rgb, eyeRGB, eyeW);
                        }
                    }

                    if (u.faceOverlayActive > 0.5) {
                        baseCol = mix(baseCol, activeFaceCol, fMask);
                    } else {
                        baseCol.rgb = activeFaceCol.rgb;
                    }
                }
            }
            sampleUV = gazeUV;

            // 8. Star Hairclip Shimmer, Soft Thermal Cheek Warmth, Wet Iris Twinkle & Holographic Cast-Light
            if (baseCol.a >= 0.003) {
                float sheenBand = sin((sampleUV.x * 5.5 - sampleUV.y * 3.5) - u.time * 0.95 - u.headTiltAngle * 10.0);
                float starClipSheen = pow(saturate(sheenBand), 8.0) * radialMask(sampleUV, float2(0.695, 0.295), float2(0.095, 0.095));
                float3 sheenTint = float3(0.95, 0.88, 1.0) * (starClipSheen * 0.28);

                if (u.cheekWarmth > 0.14) {
                    float exAmt = saturate((u.cheekWarmth - 0.10) / 0.85);
                    float cheekL = radialMask(sampleUV, float2(0.422, 0.498), float2(0.050, 0.030));
                    float cheekR = radialMask(sampleUV, float2(0.618, 0.490), float2(0.046, 0.028));
                    float bZone = max(cheekL, cheekR) * (0.93 + 0.07 * sin(u.time * 1.4));
                    baseCol.rgb = mix(baseCol.rgb, float3(0.99, 0.60, 0.67) * baseCol.a, bZone * exAmt * 0.18);
                }

                float glintL = radialMask(sampleUV, float2(0.424, 0.444), float2(0.011, 0.010)) * openL;
                float glintR = radialMask(sampleUV, float2(0.603, 0.439), float2(0.010, 0.010)) * openR;
                float twinkle = (0.5 + 0.5 * sin(u.time * 2.6)) * 0.14;
                float3 eyeGlint = float3(1.0, 0.98, 1.0) * (max(glintL, glintR) * twinkle);

                float bounceGlowZone = radialMask(sampleUV, float2(0.56, 0.69), float2(0.28, 0.20));
                float3 keyBounceLight = float3(0.80, 0.66, 1.0) * (u.keyGlow * bounceGlowZone * 0.16);

                float holoFaceMask = radialMask(sampleUV, float2(0.552, 0.505), float2(0.23, 0.16));
                float3 holoCastTint = mix(
                    mix(float3(0.56, 0.88, 1.0), float3(0.36, 0.98, 0.76), saturate(u.holoSuccessFlash)),
                    float3(1.0, 0.60, 0.30),
                    saturate(u.holoGlitchAlert)
                );
                float3 holoFaceLight = holoCastTint * (saturate(u.holoOpen) * holoFaceMask * 0.135);

                // Circadian Late-Night Desk-Lamp Rim + Cool Moonlit Contour & Living Mug Liquid Level / Chamomile Tea
                if (u.nightAmbient > 0.005) {
                    float moonShadow = radialMask(sampleUV, float2(0.32, 0.28), float2(0.42, 0.36));
                    baseCol.rgb = mix(baseCol.rgb, baseCol.rgb * float3(0.89, 0.91, 1.04), moonShadow * u.nightAmbient * 0.42);
                    float deskLampZone = radialMask(sampleUV, float2(0.72, 0.75), float2(0.45, 0.38));
                    sheenTint += float3(1.00, 0.78, 0.44) * (deskLampZone * u.nightAmbient * 0.145);
                }

                // Living Drink Prop inside Mug Top Oval `center = (0.8672, 0.7867), radii = (0.052, 0.021)`
                float mugOval = radialMask(sampleUV, float2(0.8672, 0.7867), float2(0.0525, 0.0215));
                if (mugOval > 0.01) {
                    // As drink is sipped (`drinkFillLevel: 1.0 -> 0.25`), reveal warm inner ceramic wall shadow along upper rim
                    float sippedAmount = saturate(1.0 - u.drinkFillLevel);
                    float rimDropY = 0.766 + sippedAmount * 0.019;
                    float exposedInnerWall = smoothstep(rimDropY + 0.005, rimDropY - 0.003, sampleUV.y) * smoothstep(0.0, 0.25, mugOval);
                    baseCol.rgb = mix(baseCol.rgb, float3(0.76, 0.70, 0.85) * baseCol.a, exposedInnerWall * sippedAmount * 0.62);

                    // After midnight (`chamomileTeaBlend > 0`), warm espresso latte morphs into golden chamomile starlight tea!
                    if (u.chamomileTeaBlend > 0.01) {
                        float teaSurface = (1.0 - exposedInnerWall * sippedAmount) * smoothstep(0.05, 0.55, mugOval);
                        float teaRipple = 0.92 + 0.08 * sin(u.time * 2.1 + sampleUV.x * 90.0);
                        float3 teaGold = float3(0.97, 0.78, 0.35) * teaRipple * baseCol.a;
                        baseCol.rgb = mix(baseCol.rgb, teaGold, teaSurface * u.chamomileTeaBlend * 0.56);
                    }
                }

                baseCol.rgb = min(baseCol.rgb + (sheenTint + eyeGlint + keyBounceLight + holoFaceLight) * baseCol.a, float3(baseCol.a));
            } else {
                baseCol = float4(0.0);
            }

            // 9. 3D Isometric-Perspective Translucent Holographic Screen Facing Hakimi's 3/4 Gaze (`(0.568, 0.652)`)
            //    - Vertical side edges stand plumb upright (`dx = 0`, matching the keyboard case & mug walls, never tipped/crooked);
            //    - Top & bottom horizontal edges + interior code lines run along `-9.76°` (`slope = -0.172`) strictly parallel
            //      to her mechanical keyboard rows, with subtle 3D perspective depth foreshortening (`1.0 - 0.355 * relS.x`)!
            if (u.holoOpen > 0.004) {
                float open = saturate(u.holoOpen);
                float hoverBob = sin(u.time * 1.35) * 0.0026;
                float2 screenCenter = float2(0.568, 0.652 + hoverBob);
                float2 relS = uv - screenCenter;

                float depthScaleY = max(0.75, 1.0 - 0.355 * relS.x);
                float glitchBand = floor((relS.y + 0.08) * 95.0 + u.time * 18.0);
                float glitchJitter = (u.holoGlitchAlert > 0.01)
                    ? (sin(glitchBand * 19.7) * step(0.72, fract(sin(glitchBand * 43.1 + u.time * 9.0) * 157.3)) * 0.011 * u.holoGlitchAlert)
                    : 0.0;
                float2 ortho = float2(relS.x + glitchJitter, (relS.y + 0.172 * relS.x) / depthScaleY);

                // Two-stage unfold: crisp isometric beam first (`0..0.36`), then smooth vertical glass expansion (`0.22..1.0`)
                float widthOpen = smoothstep(0.0, 0.36, open);
                float heightOpen = smoothstep(0.22, 1.0, open);
                float2 halfSize = float2(0.182 * max(0.08, widthOpen), 0.075 * max(0.035, heightOpen));
                float cornerR = min(0.018, halfSize.y * 0.62);

                // Soft isometric projection light fan rising from the keyboard top plane into the bottom of the 3D glass
                if (heightOpen > 0.15 && abs(ortho.x) < halfSize.x * 0.84 && ortho.y > halfSize.y && ortho.y < halfSize.y + 0.038) {
                    float beamV = 1.0 - saturate((ortho.y - halfSize.y) / 0.038);
                    float beamH = 1.0 - pow(abs(ortho.x) / (halfSize.x * 0.84), 2.0);
                    float beamA = beamV * beamV * beamH * 0.082 * open;
                    float3 beamRGB = float3(0.64, 0.90, 1.0) * beamA;
                    baseCol = float4(beamRGB + baseCol.rgb * (1.0 - beamA), beamA + baseCol.a * (1.0 - beamA));
                }

                float dBox = sdRoundedBox(ortho, halfSize, cornerR);
                if (dBox < 0.015) {
                    float outerGlow = exp(-max(dBox, 0.0) * 250.0) * (dBox > 0.0 ? 0.15 : 0.0) * open;
                    if (outerGlow > 0.001) {
                        float3 haloRGB = float3(0.60, 0.87, 1.0) * outerGlow;
                        baseCol = float4(haloRGB + baseCol.rgb * (1.0 - outerGlow), outerGlow + baseCol.a * (1.0 - outerGlow));
                    }
                }

                if (dBox <= 0.0015) {
                    float edgeAA = smoothstep(0.0015, -0.0018, dBox);

                    // Subtle glass IOR refraction on Hakimi's collar & hands behind the translucent screen
                    if (baseCol.a > 0.05) {
                        float2 refractOffset = float2(ortho.x * 0.005, -0.0022);
                        float4 refracted = mainTex.sample(samp, clamp(sampleUV + refractOffset, 0.0, 1.0));
                        baseCol = mix(baseCol, refracted, 0.50 * edgeAA);
                    }

                    // Normalized local 3D screen coordinates `p in [-1, 1] x [-1, 1]`
                    float2 p = ortho / max(halfSize, float2(0.001));

                    // 1. Clear Airy Pearl-Aqua & Lavender Glass Body (morphs to Emerald on success or Amber on glitch alert!)
                    float3 glassTop = mix(
                        mix(float3(0.62, 0.92, 1.00), float3(0.36, 0.98, 0.78), saturate(u.holoSuccessFlash)),
                        float3(1.00, 0.64, 0.32),
                        saturate(u.holoGlitchAlert)
                    );
                    float3 glassBot = mix(
                        mix(float3(0.75, 0.66, 1.00), float3(0.24, 0.82, 0.74), saturate(u.holoSuccessFlash)),
                        float3(0.95, 0.38, 0.36),
                        saturate(u.holoGlitchAlert)
                    );
                    float3 glassTint = mix(glassTop, glassBot, saturate(p.y * 0.5 + 0.5));
                    float diagSheen = pow(saturate(1.0 - abs((p.x * 0.60 + p.y * 0.55) - sin(u.time * 0.50) * 0.45)), 5.0);
                    float glassAlpha = (0.19 + diagSheen * 0.08) * open;
                    float3 accumRGB = glassTint * glassAlpha + float3(1.0) * (diagSheen * 0.06 * open);
                    float accumA = glassAlpha;

                    // 2. Crisp 3D Specular Rim + Nearer-Edge Glass Thickness Bevel + 4 Luminous Corner Brackets
                    float rimMask = smoothstep(-0.0055, -0.0010, dBox);
                    float topLit = saturate(0.70 - p.y * 0.35 - p.x * 0.15);
                    float rimAlpha = rimMask * (0.34 + 0.34 * topLit) * open;
                    accumRGB += mix(float3(0.74, 0.94, 1.0), float3(1.0), topLit) * rimAlpha;
                    accumA = saturate(accumA + rimAlpha * 0.65);

                    // Subtle double-bevel depth gleam on the nearer viewer-left edge (`p.x ~ -0.94`) selling 3D glass thickness
                    float nearThicknessBevel = smoothstep(0.025, 0.0, abs(p.x + 0.945)) * step(abs(p.y), 0.86) * 0.20 * open;
                    accumRGB += float3(0.88, 0.97, 1.0) * nearThicknessBevel;
                    accumA = saturate(accumA + nearThicknessBevel * 0.35);

                    float cornerZone = step(0.78, abs(p.x)) * step(0.68, abs(p.y));
                    float cornerBracket = rimMask * cornerZone * 0.42 * open;
                    accumRGB += float3(0.88, 0.98, 1.0) * cornerBracket;
                    accumA = saturate(accumA + cornerBracket * 0.5);

                    // 3. Interior Holographic Graphics in 3D Perspective Space coupled to Hakimi's live eye gaze (`u.lookX`)!
                    float contentFade = smoothstep(0.55, 0.92, heightOpen);
                    if (contentFade > 0.01) {
                        float headerLine = smoothstep(0.035, 0.0, abs(p.y + 0.66)) * step(abs(p.x), 0.88);
                        accumRGB += float3(0.84, 0.96, 1.0) * (headerLine * 0.20 * contentFade);

                        for (int d = 0; d < 3; d++) {
                            float2 dotPos = float2(0.78 - float(d) * 0.082, -0.78);
                            float dotMask = smoothstep(0.036, 0.015, length((p - dotPos) * float2(2.3, 1.0)));
                            float3 dotCol = (d == 0) ? float3(1.0, 0.88, 0.60) : float3(0.74, 0.94, 1.0);
                            accumRGB += dotCol * (dotMask * 0.46 * contentFade);
                            accumA = saturate(accumA + dotMask * 0.24 * contentFade);
                        }

                        // Live gaze focus cursor on the 3D screen matching where her pupils are sweeping!
                        float2 gazeFocus = float2(clamp((u.lookX - 0.16) * 1.35, -0.74, 0.74), sin(u.time * 0.95) * 0.36);

                        // --- Mode A (`fileInspector`): Scrolling Code Lines + Eye-Coupled Reading Spotlight ---
                        float fileWeight = u.holoFileWeight * contentFade;
                        if (fileWeight > 0.01 && p.y > -0.54 && p.y < 0.84 && abs(p.x) < 0.86) {
                            float scrollY = (p.y + 0.50) * 4.5 + u.time * 0.50;
                            float rowIdx = floor(scrollY);
                            float rowFrac = fract(scrollY);
                            float lineBand = smoothstep(0.18, 0.34, rowFrac) * smoothstep(0.76, 0.60, rowFrac);

                            float h1 = fract(sin(rowIdx * 12.9898 + 1.7) * 43758.5453);
                            float h2 = fract(sin(rowIdx * 78.2330 + 4.3) * 24634.6345);
                            float rightStart = 0.80 - floor(h1 * 3.0) * 0.11;
                            float lineLen = 0.45 + h2 * 0.92;
                            float leftEnd = rightStart - lineLen;

                            float gapCenter = rightStart - lineLen * (0.35 + 0.25 * h1);
                            float tokenGap = smoothstep(0.025, 0.055, abs(p.x - gapCenter));
                            float inToken = smoothstep(leftEnd - 0.03, leftEnd + 0.02, p.x)
                                          * smoothstep(rightStart + 0.03, rightStart - 0.02, p.x)
                                          * tokenGap;

                            float gazeDist = length((p - gazeFocus) * float2(0.85, 2.2));
                            float gazeGlow = exp(-gazeDist * gazeDist * 3.2);

                            float3 tokenTint = (h2 > 0.66)
                                ? float3(1.00, 0.90, 0.66)
                                : ((h1 > 0.5) ? float3(0.70, 0.95, 1.00) : float3(0.85, 0.77, 1.00));
                            float tokenAlpha = lineBand * inToken * (0.32 + gazeGlow * 0.42) * fileWeight;
                            accumRGB += tokenTint * tokenAlpha;
                            accumA = saturate(accumA + tokenAlpha * 0.52);

                            float scanBar = exp(-pow((p.y - gazeFocus.y) / 0.15, 2.0)) * 0.09 * fileWeight * step(abs(p.x), 0.84);
                            accumRGB += float3(0.96, 0.94, 1.0) * scanBar;
                        }

                        // --- Mode B (`deepAnalysis`): Centered Star-Prism Reticle + Symmetric Spectrum Bars ---
                        float anaWeight = u.holoAnalysisWeight * contentFade;
                        if (anaWeight > 0.01 && p.y > -0.54 && p.y < 0.84) {
                            float2 orbP = (p - float2(0.42, 0.16)) * float2(2.4, 1.0);
                            float orbDist = length(orbP);
                            float ring = smoothstep(0.045, 0.010, abs(orbDist - (0.44 + 0.04 * sin(u.time * 1.8))));
                            float star = fourPointStarMask(orbP, 0.34 + 0.05 * sin(u.time * 2.2));
                            float prismGlow = (ring * 0.40 + star * 0.60) * anaWeight;
                            accumRGB += mix(float3(0.70, 0.94, 1.0), float3(1.0, 0.90, 0.68), star) * prismGlow;
                            accumA = saturate(accumA + prismGlow * 0.42);

                            for (int b = 0; b < 4; b++) {
                                float by = -0.32 + float(b) * 0.30;
                                float bBand = smoothstep(0.09, 0.03, abs(p.y - by));
                                float bLen = 0.42 + 0.34 * (0.5 + 0.5 * sin(u.time * 1.9 + float(b) * 1.3));
                                float inBar = smoothstep(-0.78, -0.74, p.x) * smoothstep(-0.76 + bLen, -0.80 + bLen, p.x);
                                float barA = bBand * inBar * 0.42 * anaWeight;
                                accumRGB += ((b % 2 == 0) ? float3(0.70, 0.94, 1.0) : float3(0.85, 0.75, 1.0)) * barA;
                                accumA = saturate(accumA + barA * 0.42);
                            }
                        }

                        // --- Mode C (`terminalMatrix`): Live Oscilloscope Pulse Wave + Vertical Build Matrix Bars ---
                        float termWeight = u.holoTerminalWeight * contentFade;
                        if (termWeight > 0.01 && p.y > -0.54 && p.y < 0.84 && abs(p.x) < 0.86) {
                            float waveFreq = (u.holoGlitchAlert > 0.2) ? 14.0 : 8.5;
                            float waveY = 0.06 + sin(p.x * waveFreq - u.time * 5.6) * cos(p.x * 2.3 + u.time * 1.7) * (0.28 + 0.12 * u.holoGlitchAlert);
                            float oscGlow = exp(-abs(p.y - waveY) * 16.0) * 0.56 * termWeight;
                            float3 oscColor = mix(
                                mix(float3(0.44, 0.96, 0.92), float3(0.32, 1.00, 0.72), saturate(u.holoSuccessFlash)),
                                float3(1.00, 0.58, 0.26),
                                saturate(u.holoGlitchAlert)
                            );
                            accumRGB += oscColor * oscGlow;
                            accumA = saturate(accumA + oscGlow * 0.48);

                            // 6 subtle animated build-matrix columns along bottom half
                            float colCoord = (p.x + 0.78) / 1.56 * 6.0;
                            float colIdx = floor(colCoord);
                            float colFrac = fract(colCoord);
                            if (colIdx >= 0.0 && colIdx < 6.0) {
                                float colMask = smoothstep(0.12, 0.24, colFrac) * smoothstep(0.88, 0.76, colFrac);
                                float barTop = 0.74 - (0.25 + 0.48 * (0.5 + 0.5 * sin(u.time * 3.1 + colIdx * 1.45)));
                                float inCol = colMask * smoothstep(barTop - 0.04, barTop + 0.04, p.y) * smoothstep(0.82, 0.76, p.y);
                                float colA = inCol * 0.30 * termWeight;
                                accumRGB += oscColor * colA;
                                accumA = saturate(accumA + colA * 0.35);
                            }
                        }

                        // Triumphant Emerald Sweep Wave (`holoSuccessFlash`) & Amber Glitch Warning Ripple (`holoGlitchAlert`)
                        if (u.holoSuccessFlash > 0.01) {
                            float sweepPos = fract(u.time * 0.85) * 2.4 - 1.2;
                            float sweepBand = exp(-pow((p.x - p.y * 0.35 - sweepPos) / 0.24, 2.0)) * u.holoSuccessFlash * 0.40;
                            accumRGB += float3(0.45, 1.00, 0.80) * sweepBand;
                            accumA = saturate(accumA + sweepBand * 0.35);
                        }
                        if (u.holoGlitchAlert > 0.01) {
                            float ringR = fract(u.time * 1.35) * 1.15;
                            float ripple = smoothstep(0.09, 0.01, abs(length(p * float2(1.2, 0.85)) - ringR)) * (1.0 - ringR / 1.2) * u.holoGlitchAlert * 0.52;
                            accumRGB += float3(1.00, 0.54, 0.24) * ripple;
                            accumA = saturate(accumA + ripple * 0.42);
                        }
                    }

                    accumRGB *= edgeAA;
                    accumA *= edgeAA;
                    baseCol = float4(
                        accumRGB + baseCol.rgb * (1.0 - accumA),
                        accumA + baseCol.a * (1.0 - accumA)
                    );
                }
            }

            // 10. Ambient Cozy Latte Steam Wisps (slow, soothing procedural vapor rising from `(0.858, 0.742)`)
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

                float steamScale = 0.26 + 0.74 * saturate(u.drinkFillLevel);
                float steamAlpha = saturate((wisp1 * 0.24 + wisp2 * 0.19) * env * steamScale);
                float3 steamTint = mix(float3(1.0, 0.985, 0.995), float3(1.0, 0.92, 0.70), saturate(u.chamomileTeaBlend * 0.75));
                float3 steamRGB = steamTint * steamAlpha;
                baseCol = float4(
                    steamRGB + baseCol.rgb * (1.0 - steamAlpha),
                    steamAlpha + baseCol.a * (1.0 - steamAlpha)
                );
            }

            // 11. Multi-Agent Cat-Star Wisps Orbiting Around Hakimi's 3D Holographic Workspace
            baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp0X, u.wisp0Y), u.wisp0Alpha, u.wisp0Kind, u.time);
            baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp1X, u.wisp1Y), u.wisp1Alpha, u.wisp1Kind, u.time);
            baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp2X, u.wisp2Y), u.wisp2Alpha, u.wisp2Kind, u.time);

            if (baseCol.a < 0.002) {
                return float4(0.0);
            }
            return baseCol;
        }
        """#
    }
}
