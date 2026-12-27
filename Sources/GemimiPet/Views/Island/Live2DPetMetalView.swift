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
    case swarmNetwork = 6    // Honey-gold & lavender hexagonal swarm node constellation network (`/swarm`)
    case boostOverdrive = 7  // Prismatic cyan-gold double-prism turbo overdrive wave (`/boost`)
    case planBlueprint = 8   // Calm sapphire-indigo structured step blueprint HUD (`/plan`)
}

public enum SubagentWispKind: Int, Equatable, CaseIterable {
    case researchCyan = 0
    case browserAmber = 1
    case creativePink = 2
    case generalViolet = 3
    case swarmGold = 4
    case urgentCoral = 5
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

public enum EarPosture: Equatable {
    case neutral
    case listeningForward // 耳朵立起来向前：认真倾听用户的心声
    case airplaneBack     // 耳朵往后压：可爱飞机耳
}

/// 2.5D elastic cat-ear kinematic sample (signed `lift`: + = perk upright/forward, - = droop/airplane flat).
public struct EarMotionSample: Equatable {
    public var lift: Float = 0.0
    public var tipBend: Float = 0.0
    public var scaleAlong: Float = 1.0
    public var scaleAcross: Float = 1.0

    public init(lift: Float = 0.0, tipBend: Float = 0.0, scaleAlong: Float = 1.0, scaleAcross: Float = 1.0) {
        self.lift = lift
        self.tipBend = tipBend
        self.scaleAlong = scaleAlong
        self.scaleAcross = scaleAcross
    }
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
    case backgroundTaskLaunch // Dual launch tap -> upward spring lift tracking orbital beacon -> ear perk -> reassuring wink
    case swarmFormationCommand // Commander perk -> left/right glance surveying orbiting swarm workers -> encouraging nod
    case boostOverdriveEngage  // Crisp twin-ear perk -> buoyant overdrive lean -> sparkling starry-eyed lock-in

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
        case .backgroundTaskLaunch: return 1.45
        case .swarmFormationCommand: return 1.30
        case .boostOverdriveEngage: return 1.20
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
    internal weak var coordinator: Live2DPetMetalView.Coordinator?
    public private(set) var currentAIMode: AIChoreographyMode = .none
    public private(set) var currentHoloMode: HoloScreenMode = .hidden
    public private(set) var currentContextExpression: FacialExpression = .neutral
    public private(set) var currentDrinkFillLevel: Float = 1.0
    public private(set) var currentNightAmbient: Float = 0.0
    public private(set) var currentChamomileTeaBlend: Float = 0.0
    public private(set) var activeWisps: [SubagentWispSpec] = []
    public private(set) var lastSignatureMotion: SignatureMotionKind?
    public private(set) var isDropHoverAnticipating: Bool = false
    public private(set) var currentWorkMode: AntigravityWorkMode = .normal
    public private(set) var currentSwarmNodeCount: Int = 0
    public private(set) var currentConcurrentSessions: Int = 0
    public private(set) var currentIsAwaitingUser: Bool = false

    public init() {}

    public func notifyKeyTap(hand: TapHand, intensity: Float = 1.0, keySpotX: Float? = nil) {
        coordinator?.receiveDirectKeyTap(hand: hand, intensity: intensity, keySpotX: keySpotX)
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

    public func flashEarPosture(_ posture: EarPosture, duration: Float = 2.4, flickAfter: Bool = false) {
        coordinator?.receiveFlashEarPosture(posture, duration: duration, flickAfter: flickAfter)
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
        let capped = Array(wisps.prefix(6))
        activeWisps = capped
        coordinator?.setSubagentWisps(capped)
    }

    public func setAntigravityWorkMode(
        _ mode: AntigravityWorkMode,
        swarmNodeCount: Int,
        concurrentSessions: Int,
        isAwaitingUser: Bool
    ) {
        currentWorkMode = mode
        currentSwarmNodeCount = max(0, min(6, swarmNodeCount))
        currentConcurrentSessions = max(0, concurrentSessions)
        currentIsAwaitingUser = isAwaitingUser
        coordinator?.setAntigravityWorkMode(
            mode,
            swarmNodeCount: currentSwarmNodeCount,
            concurrentSessions: currentConcurrentSessions,
            isAwaitingUser: isAwaitingUser
        )
    }

    public func playSignatureMotion(_ kind: SignatureMotionKind) {
        lastSignatureMotion = kind
        coordinator?.startSignatureMotion(kind)
    }

    public func setDropHoverAnticipation(_ active: Bool) {
        isDropHoverAnticipating = active
        coordinator?.setDropHoverAnticipation(active)
    }

    public func notifyPetStroke(normalizedX: Float) {
        coordinator?.receivePetStroke(normalizedX: normalizedX)
    }

    public func triggerTailTickleWhip() {
        coordinator?.receiveTailTickleWhip()
    }

    public func triggerDirectionalTilt(_ angleImpulse: Float) {
        coordinator?.receiveDirectionalTilt(angleImpulse)
    }
}

struct TailVertex {
    var position: SIMD2<Float> // Metal NDC [-1, 1] x [-1, 1]
    var uv: SIMD2<Float>       // Texture UV [0, 1] x [0, 1]
}

private struct DetachedPartUniforms {
    var neckPivotX: Float
    var neckPivotY: Float
    var headTiltAngle: Float
    var bodyVertOffset: Float
    var partPivotX: Float
    var partPivotY: Float
    var partAngle: Float
    var parallaxX: Float
    var parallaxY: Float
    var nightAmbient: Float
    var partAlpha: Float
    // 2.5D Plush Elastic Ear Deformation (root-locked at `along <= 0`, smooth tip whip-bend & perspective foreshortening!)
    var spineX: Float
    var spineY: Float
    var perpX: Float
    var perpY: Float
    var tipBend: Float
    var scaleAlong: Float
    var scaleAcross: Float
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
    // v1.4 Multi-Layer 2.5D Live2D Face/Ear Rig & Independent Left/Right Artist Typing Uniforms
    var headYaw: Float
    var headPitch: Float
    var leftTapActive: Float
    var rightTapActive: Float
    var useParametricEyeRig: Float
    var upperLidDropL: Float
    var upperLidDropR: Float
    var lowerLidLiftL: Float
    var lowerLidLiftR: Float
    var lidSlantL: Float
    var lidSlantR: Float
    var browLiftL: Float
    var browLiftR: Float
    var browTiltL: Float
    var browTiltR: Float
    var pupilScale: Float
    var mouthSmirk: Float
    var useDetachedEars: Float
    // v1.6 Antigravity Mode Visuals (`/swarm`, `/boost`, `/plan`, `/goal`, awaiting-user) & 6-Wisp Constellation
    var wisp3X: Float
    var wisp3Y: Float
    var wisp3Alpha: Float
    var wisp3Kind: Float
    var wisp4X: Float
    var wisp4Y: Float
    var wisp4Alpha: Float
    var wisp4Kind: Float
    var wisp5X: Float
    var wisp5Y: Float
    var wisp5Alpha: Float
    var wisp5Kind: Float
    var holoSwarmWeight: Float
    var holoBoostWeight: Float
    var holoPlanWeight: Float
    var modeSwarmAura: Float
    var modeBoostAura: Float
    var modeGoalAura: Float
    var modeAwaitingAura: Float
    var swarmNodeCount: Float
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
        mtkView.framebufferOnly = true
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.clearColor = MTLClearColorMake(0, 0, 0, 0)
        mtkView.preferredFramesPerSecond = 60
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
        private var detachedPartPipeline: MTLRenderPipelineState?
        private var charPipeline: MTLRenderPipelineState?
        private var samplerState: MTLSamplerState?
        private var textures: [SpriteName: MTLTexture] = [:]
        private var earStrippedTextures: [SpriteName: MTLTexture] = [:]
        private var layerTextures: [Live2DLayerAsset: MTLTexture] = [:]
        private weak var hostedView: MTKView?

        var baseMoodPose: SpriteName = .idle
        private var aiMode: AIChoreographyMode = .none
        private var holoMode: HoloScreenMode = .hidden
        private var holoOpenPos: Float = 0
        private var holoOpenVel: Float = 0
        private var holoFileBlend: Float = 1.0
        private var holoAnalysisBlend: Float = 0.0
        private var holoTerminalBlend: Float = 0.0
        private var holoSwarmBlend: Float = 0.0
        private var holoBoostBlend: Float = 0.0
        private var holoPlanBlend: Float = 0.0
        private var holoSuccessRemaining: Float = 0.0
        private var holoGlitchRemaining: Float = 0.0

        private var targetWorkMode: AntigravityWorkMode = .normal
        private var targetSwarmNodeCount: Int = 0
        private var targetConcurrentSessions: Int = 0
        private var targetIsAwaitingUser: Bool = false
        private var modeSwarmPos: Float = 0.0
        private var modeBoostPos: Float = 0.0
        private var modeGoalPos: Float = 0.0
        private var modeAwaitingPos: Float = 0.0
        // Zero-crossfade elastic drop-in spring kinematics for bespoke skull-locked Mode Accessories (Swarm Commander Cap & Boost Goggles)
        private var accSwarmPos: Float = 0.0
        private var accSwarmVel: Float = 0.0
        private var accBoostPos: Float = 0.0
        private var accBoostVel: Float = 0.0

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
        private var faceSwitchDuration: Float = 0.34
        /// A failure startles her first; the pout (and its cheek-rest pose) follows once this runs out.
        private static let startleDuration: Float = 0.65
        private var startleRemaining: Float = 0
        private let faceSwitchApex: Float = 0.40

        private var cheekWarmthPos: Float = 0.10
        private var emotionHeadLiftPos: Float = 0.0

        // Independent Per-Hand Artist Typing & Anti-Twitch High-Frequency Cadence Timers
        private var handPressHoldL: Float = 0
        private var handPressHoldR: Float = 0
        private var handLiftGapL: Float = 0
        private var handLiftGapR: Float = 0
        private var lastLiftCycleStartL: Float = -10.0
        private var lastLiftCycleStartR: Float = -10.0
        private var typingHoldRemaining: Float = 0
        private var displayedPose: SpriteName = .idle
        private var lastTapTimeL: Float = -10.0
        private var lastTapTimeR: Float = -10.0
        private var petStrokeBiasX: Float = 0
        private var petStrokeHold: Float = 0

        private var hasDetachedEarAssets: Bool {
            layerTextures[.bodyNoEars] != nil
                && layerTextures[.earLeft] != nil
                && layerTextures[.earRight] != nil
                && layerTextures[.ahoge] != nil
                && detachedPartPipeline != nil
        }

        // Smooth 2.5D Head Yaw / Pitch & Continuous Live2D Parametric Micro-Expression Rig State
        private var headYawPos: Float = 0
        private var headPitchPos: Float = 0
        private var rigUpperLidL: Float = 0
        private var rigUpperLidR: Float = 0
        private var rigLowerLidL: Float = 0
        private var rigLowerLidR: Float = 0
        private var rigLidSlantL: Float = 0
        private var rigLidSlantR: Float = 0
        private var rigBrowLiftL: Float = 0
        private var rigBrowLiftR: Float = 0
        private var rigBrowTiltL: Float = 0
        private var rigBrowTiltR: Float = 0
        private var rigPupilScale: Float = 1.0
        private var rigMouthSmirk: Float = 0
        private var earBaseAngleL: Float = 0
        private var earBaseAngleR: Float = 0
        private var ahogeAnglePos: Float = 0
        private var ahogeAngleVel: Float = 0
        private var cursorProximityPos: Float = 0

        private var lastFrameTimestamp: CFTimeInterval = CACurrentMediaTime()
        private var elapsedTime: Float = 0

        // Autonomous Idle Soul (serene, low-distraction desk companion presence + rich natural daily expressions!)
        private var idleSoulMood: IdleSoulMood = .cursorFollow
        private var idleSoulCountdown: Float = 18.0
        private var nextDailyExprCountdown: Float = 14.0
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
        private var fpsSyncCountdown: Float = 1.0

        private var activeSignatureMotion: SignatureMotionKind?
        private var signatureNeckBlend: Float = 0
        /// On-screen sprite width in points.
        var spriteWidth: Float = 222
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

        // Smooth Spring-Driven Wrist Cushions & 2.5D Elastic Lively Cat Ears (`先下探 → 欻收回 → duang~duang~` + 倾听立耳 + 飞机耳)
        private var strikeL: Float = 0
        private var strikeVelL: Float = 0
        private var strikeR: Float = 0
        private var strikeVelR: Float = 0
        private var earPosL: Float = 0
        private var earVelL: Float = 0
        private var earPosR: Float = 0
        private var earVelR: Float = 0
        private var earFlickAgeL: Float = -1.0       // < 0 = inactive; >= 0 advances through 0.84s dip -> snap -> duang~duang~ curve!
        private var earFlickAgeR: Float = -1.0
        private var earFlickDelayL: Float = 0.0      // Slight natural stagger (~55ms) on dual-ear flutter!
        private var earFlickDelayR: Float = 0.0
        private var earFlickGainL: Float = 1.0
        private var earFlickGainR: Float = 1.0
        private var flashEarPosture: EarPosture = .neutral
        private var flashEarPostureRemaining: Float = 0.0
        private var flickAfterPostureEnds: Bool = false
        private var earListenBlend: Float = 0.0      // Smooth [0, 1] blend for `listeningForward` (耳朵立起来向前倾听)
        private var earAirplaneBlend: Float = 0.0    // Smooth [0, 1] blend for `airplaneBack` (耳朵往后压可爱飞机耳)
        private var smartHairHoverL: Float = 0.0     // Real-kitten "聪明毛" unilateral left ear-tip proximity 3D dodge [0, 1]
        private var smartHairHoverR: Float = 0.0     // Real-kitten "聪明毛" unilateral right ear-tip proximity 3D dodge [0, 1]
        private var smartHairTwitchL: Float = 0.0    // Subtle nervous reflex micro-duck when teasing left "聪明毛"
        private var smartHairTwitchR: Float = 0.0    // Subtle nervous reflex micro-duck when teasing right "聪明毛"
        private var wasGrazingEarTipL: Bool = false
        private var wasGrazingEarTipR: Bool = false
        private var earTipTriggerCooldownL: Float = 0.0
        private var earTipTriggerCooldownR: Float = 0.0
        private var nextEarTwitchCountdown: Float = 10.0

        private var keyGlow: Float = 0

        // Hypnotic, Tranquil Feline S-Curve Tail State + Pre-Allocated Zero-Heap Vertex Buffer
        private var tailPhase: Float = 0
        private var tailAmp: Float = 0.115
        private var tailTickleBoost: Float = 0
        private var tailVertsBuffer: [TailVertex] = []

        // Adaptive ProMotion 60/120 FPS Governor & 30Hz WindowServer Cursor Sampler (huge idle CPU savings while keeping >=60 FPS!)
        private var activeBoostRemaining: Float = 1.6
        private var userInteractionRemaining: Float = 0
        private var mousePollAccum: Float = 0.04
        private var cachedMouseDist: Float = 9999.0
        private var cachedTargetProximity: Float = 0.0
        private var cachedTargetSmartHoverL: Float = 0.0
        private var cachedTargetSmartHoverR: Float = 0.0
        private var cachedCursorDelta = SIMD2<Float>(0, 0)

        // Natural Relaxed Eyelid Blink State Machine
        private var nextBlinkCountdown: Float = 5.2
        private var blinkProgress: Float = -1.0
        private var pendingDoubleBlink: Bool = false

        private static let tailSegments = 18

        override init() {
            let dev = MTLCreateSystemDefaultDevice()
            self.device = dev
            self.commandQueue = dev?.makeCommandQueue()
            self.tailVertsBuffer.reserveCapacity((Self.tailSegments + 1) * 2)
            super.init()
            if let dev {
                buildPipelines(device: dev)
                loadAllSpriteTextures(device: dev)
            }
        }

        static func resolvedDisplayFPS(for view: MTKView? = nil) -> Int {
            let screenFPS = view?.window?.screen?.maximumFramesPerSecond
                ?? NSScreen.main?.maximumFramesPerSecond
                ?? 60
            return max(60, min(screenFPS, 120))
        }

        /// - Occluded: 8 FPS.
        /// - The user is typing/petting, or a short idle motion plays: native refresh (up to 120).
        /// - Antigravity working in the background can last for hours, so its own motion stays at 60.
        static func targetFPS(isVisible: Bool, inMotion: Bool, aiWorking: Bool, userInteracting: Bool, displayMax: Int) -> Int {
            guard isVisible else { return 8 }
            if userInteracting || (inMotion && !aiWorking) { return displayMax }
            return 60
        }

        private func noteUserInteraction() {
            userInteractionRemaining = 1.5
            ensureHighRefreshFPS()
        }

        private func syncOptimalDisplayFPS(_ view: MTKView? = nil) {
            guard let targetView = view ?? hostedView else { return }
            let inMotion = activeBoostRemaining > 0
                || earFlickAgeL >= 0
                || earFlickAgeR >= 0
                || isFacialRigAnimating()
                || typingHoldRemaining > 0
                || activeSignatureMotion != nil
                || holoOpenPos > 0.02
                || !wispSlots.isEmpty
            let targetFPS = Self.targetFPS(
                isVisible: targetView.window?.occlusionState.contains(.visible) ?? true,
                inMotion: inMotion,
                aiWorking: aiMode != .none,
                userInteracting: userInteractionRemaining > 0,
                displayMax: Self.resolvedDisplayFPS(for: targetView)
            )
            if targetView.preferredFramesPerSecond != targetFPS {
                targetView.preferredFramesPerSecond = targetFPS
            }
        }

        private func ensureHighRefreshFPS(_ view: MTKView? = nil) {
            activeBoostRemaining = max(activeBoostRemaining, 1.5)
            syncOptimalDisplayFPS(view)
        }

        func attach(to view: MTKView) {
            self.hostedView = view
            ensureHighRefreshFPS(view)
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

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        private func resolveTargetFacialExpression() -> FacialExpression {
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

        private func isFacialRigAnimating() -> Bool {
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

        public func draw(in view: MTKView) {
            let now = CACurrentMediaTime()
            let dt = Float(min(max(now - lastFrameTimestamp, 1.0 / 240.0), 0.05))
            lastFrameTimestamp = now
            spriteWidth = Float(view.bounds.width)
            let frame = advanceRigStateMachine(dt: dt, view: view)
            let breathLift = frame.breathLift
            let useDetachedLayerRig = frame.useDetachedLayerRig
            let eyeScaleL = frame.eyeScaleL
            let eyeScaleR = frame.eyeScaleR
            let useSmilePlane = frame.useSmilePlane
            let finalMouthScale = frame.finalMouthScale
            let switchNodOffset = frame.switchNodOffset
            let faceOverlayActive = frame.faceOverlayActive

            guard let commandQueue,
                  let tailPipeline,
                  let charPipeline,
                  let samplerState,
                  let fallbackMainTex = textures[displayedPose] ?? textures[.idle],
                  let tailTex = textures[.tail],
                  let drawable = view.currentDrawable,
                  let passDesc = view.currentRenderPassDescriptor,
                  let cmdBuf = commandQueue.makeCommandBuffer(),
                  let encoder = cmdBuf.makeRenderCommandEncoder(descriptor: passDesc) else {
                return
            }

            let blinkTex = textures[.blink] ?? fallbackMainTex
            let faceTex = textures[committedFace.spriteName] ?? fallbackMainTex
            let happyTex = textures[.happy] ?? fallbackMainTex
            let irisesTex = layerTextures[.irises] ?? fallbackMainTex
            let scleraTex = layerTextures[.scleraPlate] ?? fallbackMainTex
            let rigMasksTex = layerTextures[.rigMasks] ?? fallbackMainTex
            let eyelidSkinTex = layerTextures[.eyelidSkin] ?? blinkTex
            let upperLashTex = layerTextures[.upperLash] ?? fallbackMainTex
            let tapLeftTex = (useDetachedLayerRig ? earStrippedTextures[.tapLeft] : nil) ?? textures[.tapLeft] ?? fallbackMainTex
            let tapRightTex = (useDetachedLayerRig ? earStrippedTextures[.tapRight] : nil) ?? textures[.tapRight] ?? fallbackMainTex

            // Authentic Original Artist Base Sprite (`idle` with ears stripped when typing, `pout` when pouting):
            // Left/right halves independently sample `tapLeftTex` / `tapRightTex` ONLY when that hand is pressing — opposite hand stays calmly resting on keys!
            let isPoutBody = (displayedPose == .pout)
            let mainTex: MTLTexture
            if isPoutBody {
                mainTex = (useDetachedLayerRig ? earStrippedTextures[.pout] : nil) ?? textures[.pout] ?? fallbackMainTex
            } else if useDetachedLayerRig, let bodyNoEarsTex = layerTextures[.bodyNoEars] {
                mainTex = bodyNoEarsTex
            } else {
                mainTex = textures[.idle] ?? fallbackMainTex
            }

            // PASS 1 (Back Layer): Constant-Length 18-Bone Skeletal Cat Tail Ribbon (zero per-frame heap allocation!)
            fillSkeletalTailRibbon(into: &tailVertsBuffer)
            encoder.setRenderPipelineState(tailPipeline)
            tailVertsBuffer.withUnsafeBytes { rawBuf in
                if let baseAddr = rawBuf.baseAddress {
                    encoder.setVertexBytes(baseAddr, length: rawBuf.count, index: 0)
                }
            }
            encoder.setFragmentTexture(tailTex, index: 0)
            encoder.setFragmentSamplerState(samplerState, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: tailVertsBuffer.count)

            let totalBodyPressY = pressPosY + switchNodOffset + signatureVerticalOffsetPos - emotionHeadLiftPos
            let netHeadVertOffset = simd_clamp(totalBodyPressY - breathLift, -0.040, 0.040)

            // PASS 2 (Skull-Locked Detached Cat Ears & Top Ahoge BEHIND Head Crown — ALWAYS LIVE at 60-120 FPS, ZERO snaps!)
            if useDetachedLayerRig,
               let partPipeline = detachedPartPipeline,
               let earLTex = layerTextures[.earLeft],
               let earRTex = layerTextures[.earRight],
               let ahogeTex = layerTextures[.ahoge] {
                encoder.setRenderPipelineState(partPipeline)
                encoder.setFragmentSamplerState(samplerState, index: 0)

                let earYawTilt = headYawPos * 0.030
                let flickL = (earFlickAgeL >= 0.0 && earFlickDelayL <= 0.0)
                    ? Self.evaluateElasticEarFlick(elapsed: earFlickAgeL)
                    : EarMotionSample()
                let flickR = (earFlickAgeR >= 0.0 && earFlickDelayR <= 0.0)
                    ? Self.evaluateElasticEarFlick(elapsed: earFlickAgeR)
                    : EarMotionSample()
                let listenL = Self.evaluateEarPosture(.listeningForward, time: elapsedTime, isLeft: true)
                let listenR = Self.evaluateEarPosture(.listeningForward, time: elapsedTime, isLeft: false)
                let planeL = Self.evaluateEarPosture(.airplaneBack, time: elapsedTime, isLeft: true)
                let planeR = Self.evaluateEarPosture(.airplaneBack, time: elapsedTime, isLeft: false)

                let postLiftL = listenL.lift * earListenBlend + planeL.lift * earAirplaneBlend
                let postLiftR = listenR.lift * earListenBlend + planeR.lift * earAirplaneBlend
                let postTipL  = listenL.tipBend * earListenBlend + planeL.tipBend * earAirplaneBlend
                let postTipR  = listenR.tipBend * earListenBlend + planeR.tipBend * earAirplaneBlend
                let postScAL  = 1.0 + (listenL.scaleAlong - 1.0) * earListenBlend + (planeL.scaleAlong - 1.0) * earAirplaneBlend
                let postScAR  = 1.0 + (listenR.scaleAlong - 1.0) * earListenBlend + (planeR.scaleAlong - 1.0) * earAirplaneBlend
                let postScXL  = 1.0 + (listenL.scaleAcross - 1.0) * earListenBlend + (planeL.scaleAcross - 1.0) * earAirplaneBlend
                let postScXR  = 1.0 + (listenR.scaleAcross - 1.0) * earListenBlend + (planeR.scaleAcross - 1.0) * earAirplaneBlend

                // Authentic 3D Real-Kitten Ear Rig:
                // Hovering near ear tip ("聪明毛") NEVER pins the ear stuck down — it fires full autonomous
                // unilateral `3D fold down -> 65ms 欻! snap back up -> duang~duang~` flicks that cleanly rebound every time!
                let smartSenseLiftL = -smartHairHoverL * 0.025
                let smartSenseLiftR = -smartHairHoverR * 0.025

                let totalLiftL = simd_clamp(earBaseAngleL + postLiftL + smartSenseLiftL + flickL.lift * earFlickGainL + earYawTilt, -0.40, 0.25)
                let totalLiftR = simd_clamp(earBaseAngleR + postLiftR + smartSenseLiftR + flickR.lift * earFlickGainR - earYawTilt, -0.40, 0.25)
                let totalTipL  = simd_clamp(postTipL + flickL.tipBend * earFlickGainL, -0.22, 0.20)
                let totalTipR  = simd_clamp(postTipR + flickR.tipBend * earFlickGainR, -0.22, 0.20)
                let totalScAL  = simd_clamp(postScAL * flickL.scaleAlong, 0.65, 1.12)
                let totalScAR  = simd_clamp(postScAR * flickR.scaleAlong, 0.65, 1.12)
                let totalScXL  = simd_clamp(postScXL * flickL.scaleAcross, 0.92, 1.10)
                let totalScXR  = simd_clamp(postScXR * flickR.scaleAcross, 0.92, 1.10)

                var earLU = DetachedPartUniforms(
                    neckPivotX: 0.505, neckPivotY: 0.575,
                    headTiltAngle: headAnglePos,
                    bodyVertOffset: netHeadVertOffset,
                    partPivotX: 0.362, partPivotY: 0.206,
                    partAngle: totalLiftL,
                    parallaxX: headYawPos * 0.0045,
                    parallaxY: headPitchPos * 0.0035 - ahogeWhipPosY * 0.28,
                    nightAmbient: nightAmbientPos,
                    partAlpha: 1.0,
                    spineX: -0.672, spineY: -0.741,
                    perpX:   0.741, perpY:  -0.672,
                    tipBend: totalTipL,
                    scaleAlong: totalScAL,
                    scaleAcross: totalScXL
                )
                encoder.setFragmentTexture(earLTex, index: 0)
                encoder.setFragmentBytes(&earLU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

                var earRU = DetachedPartUniforms(
                    neckPivotX: 0.505, neckPivotY: 0.575,
                    headTiltAngle: headAnglePos,
                    bodyVertOffset: netHeadVertOffset,
                    partPivotX: 0.644, partPivotY: 0.191,
                    partAngle: -totalLiftR,
                    parallaxX: headYawPos * 0.0045,
                    parallaxY: headPitchPos * 0.0035 - ahogeWhipPosY * 0.28,
                    nightAmbient: nightAmbientPos,
                    partAlpha: 1.0,
                    spineX:  0.618, spineY: -0.786,
                    perpX:  -0.786, perpY:  -0.618,
                    tipBend: totalTipR,
                    scaleAlong: totalScAR,
                    scaleAcross: totalScXR
                )
                encoder.setFragmentTexture(earRTex, index: 0)
                encoder.setFragmentBytes(&earRU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

                let ahogeDrift = sin(elapsedTime * 0.95) * 0.032
                var ahogeU = DetachedPartUniforms(
                    neckPivotX: 0.505, neckPivotY: 0.575,
                    headTiltAngle: headAnglePos,
                    bodyVertOffset: netHeadVertOffset,
                    partPivotX: 0.495, partPivotY: 0.145,
                    partAngle: simd_clamp(ahogeAnglePos + ahogeDrift - pendulumPos * 0.14, -0.30, 0.30),
                    parallaxX: headYawPos * 0.0050,
                    parallaxY: headPitchPos * 0.0040 - ahogeWhipPosY * 0.55,
                    nightAmbient: nightAmbientPos,
                    partAlpha: 1.0,
                    spineX: 0.0, spineY: 0.0, // `spine == (0,0)` -> clean rigid ahoge pivot rotation
                    perpX:  1.0, perpY:  0.0,
                    tipBend: 0.0,
                    scaleAlong: 1.0,
                    scaleAcross: 1.0
                )
                encoder.setFragmentTexture(ahogeTex, index: 0)
                encoder.setFragmentBytes(&ahogeU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }

            // PASS 3 (Front Layer): Authentic Artist Body/Hands + 60-120 FPS Parametric Face Rig + 3D Holo + 6-Wisp Constellation
            let w0 = wispSlots.count > 0 ? wispSlots[0] : nil
            let w1 = wispSlots.count > 1 ? wispSlots[1] : nil
            let w2 = wispSlots.count > 2 ? wispSlots[2] : nil
            let w3 = wispSlots.count > 3 ? wispSlots[3] : nil
            let w4 = wispSlots.count > 4 ? wispSlots[4] : nil
            let w5 = wispSlots.count > 5 ? wispSlots[5] : nil
            let successNorm: Float = holoSuccessRemaining > 0 ? smoothstep(0.0, 0.25, min(1.0, holoSuccessRemaining)) : (holoMode == .emeraldSuccess ? 1.0 : 0.0)
            let glitchNorm: Float = holoGlitchRemaining > 0 ? smoothstep(0.0, 0.20, min(1.0, holoGlitchRemaining)) : (holoMode == .amberGlitch ? 1.0 : 0.0)

            let isLiveBaseBody = (displayedPose != .pout)
            let canUseParametricEyes: Float = (isLiveBaseBody && committedFace.usesParametricOpenEyeRig && layerTextures[.irises] != nil && layerTextures[.rigMasks] != nil) ? 1.0 : 0.0

            var uniforms = CharacterUniforms(
                time: elapsedTime,
                headTiltAngle: headAnglePos,
                bodyPressY: totalBodyPressY,
                shoulderBreathY: breathLift,
                ahogeWhipY: ahogeWhipPosY,
                lookX: lookPos.x,
                lookY: lookPos.y,
                pendulumX: pendulumPos,
                tapStrikeL: strikeL,
                tapStrikeR: strikeR,
                earTwitchL: earPosL,
                earTwitchR: earPosR,
                keyGlow: (displayedPose == .pout) ? 0.0 : keyGlow,
                holoOpen: holoOpenPos,
                holoFileWeight: holoFileBlend,
                holoAnalysisWeight: holoAnalysisBlend,
                holoTerminalWeight: holoTerminalBlend,
                holoSuccessFlash: successNorm,
                holoGlitchAlert: glitchNorm,
                faceOverlayActive: isLiveBaseBody ? faceOverlayActive : 0.0,
                eyeScaleL: !isLiveBaseBody ? 1.0 : eyeScaleL,
                eyeScaleR: !isLiveBaseBody ? 1.0 : eyeScaleR,
                useSmilePlane: useSmilePlane,
                mouthScaleY: !isLiveBaseBody ? 1.0 : finalMouthScale,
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
                wisp2Kind: Float(w2?.kind.rawValue ?? 0),
                headYaw: headYawPos,
                headPitch: headPitchPos,
                leftTapActive: frame.crispPawL,
                rightTapActive: frame.crispPawR,
                useParametricEyeRig: canUseParametricEyes,
                upperLidDropL: rigUpperLidL,
                upperLidDropR: rigUpperLidR,
                lowerLidLiftL: rigLowerLidL,
                lowerLidLiftR: rigLowerLidR,
                lidSlantL: rigLidSlantL,
                lidSlantR: rigLidSlantR,
                browLiftL: rigBrowLiftL,
                browLiftR: rigBrowLiftR,
                browTiltL: rigBrowTiltL,
                browTiltR: rigBrowTiltR,
                pupilScale: rigPupilScale,
                mouthSmirk: rigMouthSmirk,
                useDetachedEars: useDetachedLayerRig ? 1.0 : 0.0,
                wisp3X: w3?.currentPos.x ?? 0,
                wisp3Y: w3?.currentPos.y ?? 0,
                wisp3Alpha: w3?.alpha ?? 0,
                wisp3Kind: Float(w3?.kind.rawValue ?? 0),
                wisp4X: w4?.currentPos.x ?? 0,
                wisp4Y: w4?.currentPos.y ?? 0,
                wisp4Alpha: w4?.alpha ?? 0,
                wisp4Kind: Float(w4?.kind.rawValue ?? 0),
                wisp5X: w5?.currentPos.x ?? 0,
                wisp5Y: w5?.currentPos.y ?? 0,
                wisp5Alpha: w5?.alpha ?? 0,
                wisp5Kind: Float(w5?.kind.rawValue ?? 0),
                holoSwarmWeight: holoSwarmBlend,
                holoBoostWeight: holoBoostBlend,
                holoPlanWeight: holoPlanBlend,
                modeSwarmAura: modeSwarmPos,
                modeBoostAura: modeBoostPos,
                modeGoalAura: modeGoalPos,
                modeAwaitingAura: modeAwaitingPos,
                swarmNodeCount: Float(max(targetSwarmNodeCount, wispSlots.count))
            )

            encoder.setRenderPipelineState(charPipeline)
            encoder.setFragmentTexture(mainTex, index: 0)
            encoder.setFragmentTexture(blinkTex, index: 1)
            encoder.setFragmentTexture(faceTex, index: 2)
            encoder.setFragmentTexture(happyTex, index: 3)
            encoder.setFragmentTexture(irisesTex, index: 4)
            encoder.setFragmentTexture(scleraTex, index: 5)
            encoder.setFragmentTexture(rigMasksTex, index: 6)
            encoder.setFragmentTexture(eyelidSkinTex, index: 7)
            encoder.setFragmentTexture(upperLashTex, index: 8)
            encoder.setFragmentTexture(tapLeftTex, index: 9)
            encoder.setFragmentTexture(tapRightTex, index: 10)
            encoder.setFragmentSamplerState(samplerState, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<CharacterUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

            // PASS 4 (Front Head-Locked Mode Accessories): Starlight Commander Cap (`/swarm`) & Overdrive Forehead Goggles (`/boost`)
            // Strictly 100% opaque elastic drop-in & bounce kinematics — ZERO alpha crossfade!
            if let partPipeline = detachedPartPipeline, !isPoutBody {
                let wantCap = (accSwarmPos > 0.025)
                let wantGoggles = (accBoostPos > 0.025)
                if wantCap || wantGoggles {
                    encoder.setRenderPipelineState(partPipeline)
                    encoder.setFragmentSamplerState(samplerState, index: 0)

                    if wantCap, let capTex = layerTextures[.accSwarm] {
                        let p = simd_clamp(accSwarmPos, 0.0, 1.14)
                        let dropY = -(1.0 - min(p, 1.05)) * 0.088
                        let landingOvershoot = max(0.0, p - 1.0)
                        let sx = max(0.03, min(1.10, p + landingOvershoot * 0.45))
                        let sy = max(0.03, min(1.10, p - landingOvershoot * 0.35))
                        let settleTilt = (1.0 - min(p, 1.0)) * -0.18 + sin(elapsedTime * 1.45) * 0.008
                        var capU = DetachedPartUniforms(
                            neckPivotX: 0.505, neckPivotY: 0.575,
                            headTiltAngle: headAnglePos,
                            bodyVertOffset: netHeadVertOffset,
                            partPivotX: 0.464, partPivotY: 0.172,
                            partAngle: settleTilt,
                            parallaxX: headYawPos * 0.0055,
                            parallaxY: headPitchPos * 0.0040 + dropY - ahogeWhipPosY * 0.22,
                            nightAmbient: nightAmbientPos,
                            partAlpha: 1.0,
                            spineX: 0.0, spineY: 1.0,
                            perpX: 1.0, perpY: 0.0,
                            tipBend: 0.0,
                            scaleAlong: sy,
                            scaleAcross: sx
                        )
                        encoder.setFragmentTexture(capTex, index: 0)
                        encoder.setFragmentBytes(&capU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                    }

                    if wantGoggles, let gogglesTex = layerTextures[.accBoost] {
                        let p = simd_clamp(accBoostPos, 0.0, 1.14)
                        let dropY = -(1.0 - min(p, 1.05)) * 0.072
                        let landingOvershoot = max(0.0, p - 1.0)
                        let sx = max(0.03, min(1.10, p + landingOvershoot * 0.40))
                        let sy = max(0.03, min(1.10, p - landingOvershoot * 0.30))
                        let settleTilt = (1.0 - min(p, 1.0)) * 0.12
                        var gogU = DetachedPartUniforms(
                            neckPivotX: 0.505, neckPivotY: 0.575,
                            headTiltAngle: headAnglePos,
                            bodyVertOffset: netHeadVertOffset,
                            partPivotX: 0.486, partPivotY: 0.278,
                            partAngle: settleTilt,
                            parallaxX: headYawPos * 0.0062,
                            parallaxY: headPitchPos * 0.0045 + dropY,
                            nightAmbient: nightAmbientPos,
                            partAlpha: 1.0,
                            spineX: 0.0, spineY: 1.0,
                            perpX: 1.0, perpY: 0.0,
                            tipBend: 0.0,
                            scaleAlong: sy,
                            scaleAcross: sx
                        )
                        encoder.setFragmentTexture(gogglesTex, index: 0)
                        encoder.setFragmentBytes(&gogU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                    }
                }
            }

            encoder.endEncoding()
            cmdBuf.present(drawable)
            cmdBuf.commit()
        }

        // MARK: - 18-Bone Constant-Length Skeletal Tail Ribbon Builder

        func buildSkeletalTailRibbon(overridePhase: Float? = nil, overrideAmp: Float? = nil) -> [TailVertex] {
            var verts = [TailVertex]()
            verts.reserveCapacity((Self.tailSegments + 1) * 2)
            fillSkeletalTailRibbon(into: &verts, overridePhase: overridePhase, overrideAmp: overrideAmp)
            return verts
        }

        private func fillSkeletalTailRibbon(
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

        private func stepLivingPhysics(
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
            for layer in Live2DLayerAsset.allCases {
                if let img = SpriteCatalog.image(for: layer) {
                    let tex = (layer == .rigMasks)
                        ? makeRawMaskTexture(from: img, device: device)
                        : makePremultipliedTexture(from: img, device: device)
                    if let tex {
                        layerTextures[layer] = tex
                    }
                }
            }
            // Strip baked top ears & ahoge (`y < 200`) from `tapLeft`, `tapRight`, and `pout` in memory using `bodyNoEars`'s exact alpha silhouette
            // so Pass 2's 60-120 FPS detached live ears & ahoge stay 100% seamless across typing AND pout!
            if let bodyNoEarsImg = SpriteCatalog.image(for: .bodyNoEars),
               let earMaskBytes = extractPremultipliedRGBA(from: bodyNoEarsImg) {
                for name in [SpriteName.tapLeft, .tapRight, .pout] {
                    if let img = SpriteCatalog.image(for: name),
                       let strippedTex = makeEarStrippedTexture(from: img, earMaskBytes: earMaskBytes, device: device) {
                        earStrippedTextures[name] = strippedTex
                    }
                }
            }
        }

        private func extractPremultipliedRGBA(from nsImage: NSImage) -> (width: Int, height: Int, bytes: [UInt8])? {
            guard let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
            let w = cg.width, h = cg.height
            var raw = [UInt8](repeating: 0, count: w * h * 4)
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: &raw, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return (w, h, raw)
        }

        private func makeEarStrippedTexture(
            from nsImage: NSImage,
            earMaskBytes: (width: Int, height: Int, bytes: [UInt8]),
            device: MTLDevice
        ) -> MTLTexture? {
            guard var extracted = extractPremultipliedRGBA(from: nsImage),
                  extracted.width == earMaskBytes.width,
                  extracted.height == earMaskBytes.height else {
                return makePremultipliedTexture(from: nsImage, device: device)
            }
            let w = extracted.width
            let h = extracted.height
            let stripLimitY = min(h, (200 * h) / 640)
            for y in 0..<stripLimitY {
                for x in 0..<w {
                    let i = (y * w + x) * 4
                    let maskA = Int(earMaskBytes.bytes[i + 3])
                    if maskA < 255 {
                        extracted.bytes[i]     = UInt8((Int(extracted.bytes[i])     * maskA) / 255)
                        extracted.bytes[i + 1] = UInt8((Int(extracted.bytes[i + 1]) * maskA) / 255)
                        extracted.bytes[i + 2] = UInt8((Int(extracted.bytes[i + 2]) * maskA) / 255)
                        extracted.bytes[i + 3] = UInt8((Int(extracted.bytes[i + 3]) * maskA) / 255)
                    }
                }
            }
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
            desc.usage = [.shaderRead]
            guard let tex = device.makeTexture(descriptor: desc) else { return nil }
            tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: extracted.bytes, bytesPerRow: w * 4)
            return tex
        }

        private func makeRawMaskTexture(from nsImage: NSImage, device: MTLDevice) -> MTLTexture? {
            guard let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
            let w = cg.width
            let h = cg.height
            var raw = [UInt8](repeating: 255, count: w * h * 4)
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: &raw,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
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

        /// Offscreen GPU proof renderer executing the exact production 3-pass Metal pipeline for visual & automated verification.
        internal func renderOffscreenProofCGImage(
            size: Int = 360,
            expression: FacialExpression = .neutral,
            bodyPose: SpriteName = .idle,
            chordActive: Bool = false,
            look: SIMD2<Float> = .zero,
            headYaw: Float = 0.0,
            headPitch: Float = 0.0,
            headTilt: Float = 0.0,
            time: Float = 1.2,
            earTiltL: Float? = nil,
            earTiltR: Float? = nil,
            earSampleL: EarMotionSample? = nil,
            earSampleR: EarMotionSample? = nil,
            overrideEyeScaleL: Float? = nil,
            overrideEyeScaleR: Float? = nil,
            overridePendulumX: Float? = nil,
            overrideHoloMode: HoloScreenMode? = nil,
            overrideWorkMode: AntigravityWorkMode = .normal,
            overrideWisps: [SubagentWispKind] = [],
            overrideIsAwaitingUser: Bool = false,
            bgColor: MTLClearColor = MTLClearColorMake(0.08, 0.09, 0.14, 1.0)
        ) -> CGImage? {
            guard let device,
                  let commandQueue,
                  let tailPipeline,
                  let charPipeline,
                  let samplerState,
                  let fallbackMainTex = textures[.idle],
                  let tailTex = textures[.tail] else {
                return nil
            }

            let texDesc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm,
                width: size,
                height: size,
                mipmapped: false
            )
            texDesc.usage = [.renderTarget, .shaderRead]
            texDesc.storageMode = .managed
            guard let targetTex = device.makeTexture(descriptor: texDesc) else { return nil }

            let passDesc = MTLRenderPassDescriptor()
            passDesc.colorAttachments[0].texture = targetTex
            passDesc.colorAttachments[0].loadAction = .clear
            passDesc.colorAttachments[0].storeAction = .store
            passDesc.colorAttachments[0].clearColor = bgColor

            guard let cmdBuf = commandQueue.makeCommandBuffer(),
                  let encoder = cmdBuf.makeRenderCommandEncoder(descriptor: passDesc) else {
                return nil
            }

            let effPose: SpriteName = (expression == .pout) ? .pout : bodyPose
            let useDetached = hasDetachedEarAssets

            let blinkTex = textures[.blink] ?? fallbackMainTex
            let faceTex = textures[expression.spriteName] ?? fallbackMainTex
            let happyTex = textures[.happy] ?? fallbackMainTex
            let irisesTex = layerTextures[.irises] ?? fallbackMainTex
            let scleraTex = layerTextures[.scleraPlate] ?? fallbackMainTex
            let rigMasksTex = layerTextures[.rigMasks] ?? fallbackMainTex
            let eyelidSkinTex = layerTextures[.eyelidSkin] ?? blinkTex
            let upperLashTex = layerTextures[.upperLash] ?? fallbackMainTex
            let tapLeftTex = (useDetached ? earStrippedTextures[.tapLeft] : nil) ?? textures[.tapLeft] ?? fallbackMainTex
            let tapRightTex = (useDetached ? earStrippedTextures[.tapRight] : nil) ?? textures[.tapRight] ?? fallbackMainTex

            let isPoutBody = (effPose == .pout)
            let mainTex: MTLTexture
            if isPoutBody {
                mainTex = (useDetached ? earStrippedTextures[.pout] : nil) ?? textures[.pout] ?? fallbackMainTex
            } else if useDetached, let bodyTex = layerTextures[.bodyNoEars] {
                mainTex = bodyTex
            } else {
                mainTex = textures[.idle] ?? fallbackMainTex
            }

            // Pass 1: Tail
            var tailVerts = buildSkeletalTailRibbon(overridePhase: time * 1.1, overrideAmp: 0.14)
            encoder.setRenderPipelineState(tailPipeline)
            encoder.setVertexBytes(&tailVerts, length: MemoryLayout<TailVertex>.stride * tailVerts.count, index: 0)
            encoder.setFragmentTexture(tailTex, index: 0)
            encoder.setFragmentSamplerState(samplerState, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: tailVerts.count)

            let rig = expression.rigParameters
            let proofBreath: Float = (time == 0.0) ? 0.0 : 0.0010
            // Pass 2: Detached Ears & Ahoge
            if useDetached,
               let partPipeline = detachedPartPipeline,
               let earLTex = layerTextures[.earLeft],
               let earRTex = layerTextures[.earRight],
               let ahogeTex = layerTextures[.ahoge] {
                encoder.setRenderPipelineState(partPipeline)
                encoder.setFragmentSamplerState(samplerState, index: 0)

                let eSL = earSampleL ?? EarMotionSample(lift: rig.earAngleBiasL + headYaw * 0.030)
                let eSR = earSampleR ?? EarMotionSample(lift: rig.earAngleBiasR - headYaw * 0.030)
                let effAngleL = earTiltL ?? eSL.lift
                let effAngleR = earTiltR ?? (-eSR.lift)

                var earLU = DetachedPartUniforms(
                    neckPivotX: 0.505, neckPivotY: 0.575,
                    headTiltAngle: headTilt,
                    bodyVertOffset: -proofBreath,
                    partPivotX: 0.362, partPivotY: 0.206,
                    partAngle: effAngleL,
                    parallaxX: headYaw * 0.0045,
                    parallaxY: headPitch * 0.0035,
                    nightAmbient: 0.0,
                    partAlpha: 1.0,
                    spineX: -0.672, spineY: -0.741,
                    perpX:   0.741, perpY:  -0.672,
                    tipBend: eSL.tipBend,
                    scaleAlong: eSL.scaleAlong,
                    scaleAcross: eSL.scaleAcross
                )
                encoder.setFragmentTexture(earLTex, index: 0)
                encoder.setFragmentBytes(&earLU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

                var earRU = DetachedPartUniforms(
                    neckPivotX: 0.505, neckPivotY: 0.575,
                    headTiltAngle: headTilt,
                    bodyVertOffset: -proofBreath,
                    partPivotX: 0.644, partPivotY: 0.191,
                    partAngle: effAngleR,
                    parallaxX: headYaw * 0.0045,
                    parallaxY: headPitch * 0.0035,
                    nightAmbient: 0.0,
                    partAlpha: 1.0,
                    spineX:  0.618, spineY: -0.786,
                    perpX:  -0.786, perpY:  -0.618,
                    tipBend: eSR.tipBend,
                    scaleAlong: eSR.scaleAlong,
                    scaleAcross: eSR.scaleAcross
                )
                encoder.setFragmentTexture(earRTex, index: 0)
                encoder.setFragmentBytes(&earRU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

                var ahogeU = DetachedPartUniforms(
                    neckPivotX: 0.505, neckPivotY: 0.575,
                    headTiltAngle: headTilt,
                    bodyVertOffset: -proofBreath,
                    partPivotX: 0.495, partPivotY: 0.145,
                    partAngle: -headYaw * 0.08,
                    parallaxX: headYaw * 0.0050,
                    parallaxY: headPitch * 0.0040,
                    nightAmbient: 0.0,
                    partAlpha: 1.0,
                    spineX: 0.0, spineY: 0.0,
                    perpX:  1.0, perpY:  0.0,
                    tipBend: 0.0,
                    scaleAlong: 1.0,
                    scaleAcross: 1.0
                )
                encoder.setFragmentTexture(ahogeTex, index: 0)
                encoder.setFragmentBytes(&ahogeU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }

            // Pass 3: Character Rig
            let isLiveBaseBody = (effPose != .pout)
            let faceOverlayActive: Float = (isLiveBaseBody && expression != .neutral && expression.spriteName != .idle) ? 1.0 : 0.0
            let canParametric: Float = (isLiveBaseBody && expression.usesParametricOpenEyeRig) ? 1.0 : 0.0
            let proofHolo = overrideHoloMode ?? .hidden
            let proofHoloOpen: Float = (proofHolo != .hidden) ? 1.0 : 0.0
            let proofSuccess: Float = (proofHolo == .emeraldSuccess) ? 1.0 : 0.0
            let proofGlitch: Float = (proofHolo == .amberGlitch) ? 1.0 : 0.0
            func proofWisp(_ idx: Int) -> (Float, Float, Float, Float) {
                guard idx < overrideWisps.count else { return (0, 0, 0, 0) }
                let count = max(1, overrideWisps.count)
                let angle = time * 1.45 + Float(idx) * (Float.pi * 2.0 / Float(count))
                let cx: Float = 0.562
                let cy: Float = (proofHoloOpen > 0.5) ? 0.612 : 0.565
                let rx: Float = (overrideWorkMode == .swarm) ? 0.228 : 0.245
                let ry: Float = (overrideWorkMode == .swarm) ? 0.104 : 0.092
                return (cx + cos(angle) * rx, cy + sin(angle) * ry - cos(angle) * 0.028, 0.96, Float(overrideWisps[idx].rawValue))
            }
            let pw0 = proofWisp(0), pw1 = proofWisp(1), pw2 = proofWisp(2)
            let pw3 = proofWisp(3), pw4 = proofWisp(4), pw5 = proofWisp(5)
            var uniforms = CharacterUniforms(
                time: time,
                headTiltAngle: headTilt,
                bodyPressY: 0.0,
                shoulderBreathY: proofBreath,
                ahogeWhipY: 0.0,
                lookX: look.x,
                lookY: look.y,
                pendulumX: overridePendulumX ?? (-headYaw * 0.25),
                tapStrikeL: (effPose == .tapLeft || chordActive) ? 0.8 : 0.0,
                tapStrikeR: (effPose == .tapRight || chordActive) ? 0.8 : 0.0,
                earTwitchL: 0.0,
                earTwitchR: 0.0,
                keyGlow: (overrideWorkMode == .boost) ? 0.55 : 0.0,
                holoOpen: proofHoloOpen,
                holoFileWeight: (proofHolo == .fileInspector) ? 1.0 : 0.0,
                holoAnalysisWeight: (proofHolo == .deepAnalysis) ? 1.0 : 0.0,
                holoTerminalWeight: (proofHolo == .terminalMatrix || proofHolo == .emeraldSuccess || proofHolo == .amberGlitch) ? 1.0 : 0.0,
                holoSuccessFlash: proofSuccess,
                holoGlitchAlert: proofGlitch,
                faceOverlayActive: faceOverlayActive,
                eyeScaleL: !isLiveBaseBody ? 1.0 : (overrideEyeScaleL ?? 1.0),
                eyeScaleR: !isLiveBaseBody ? 1.0 : (overrideEyeScaleR ?? 1.0),
                useSmilePlane: expression.usesSmileLashPlane ? 1.0 : 0.0,
                mouthScaleY: 1.0,
                cheekWarmth: expression.targetCheekWarmth,
                isLeftClosedPlate: expression.isLeftEyeClosed ? 1.0 : 0.0,
                isRightClosedPlate: expression.isRightEyeClosed ? 1.0 : 0.0,
                nightAmbient: 0.0,
                drinkFillLevel: 1.0,
                chamomileTeaBlend: 0.0,
                wisp0X: pw0.0, wisp0Y: pw0.1, wisp0Alpha: pw0.2, wisp0Kind: pw0.3,
                wisp1X: pw1.0, wisp1Y: pw1.1, wisp1Alpha: pw1.2, wisp1Kind: pw1.3,
                wisp2X: pw2.0, wisp2Y: pw2.1, wisp2Alpha: pw2.2, wisp2Kind: pw2.3,
                headYaw: headYaw,
                headPitch: headPitch,
                leftTapActive: (isLiveBaseBody && (effPose == .tapLeft || chordActive)) ? 1.0 : 0.0,
                rightTapActive: (isLiveBaseBody && (effPose == .tapRight || chordActive)) ? 1.0 : 0.0,
                useParametricEyeRig: canParametric,
                upperLidDropL: rig.upperLidDropL,
                upperLidDropR: rig.upperLidDropR,
                lowerLidLiftL: rig.lowerLidLiftL,
                lowerLidLiftR: rig.lowerLidLiftR,
                lidSlantL: rig.lidSlantL,
                lidSlantR: rig.lidSlantR,
                browLiftL: rig.browLiftL,
                browLiftR: rig.browLiftR,
                browTiltL: rig.browTiltL,
                browTiltR: rig.browTiltR,
                pupilScale: rig.pupilScale,
                mouthSmirk: rig.mouthSmirk,
                useDetachedEars: useDetached ? 1.0 : 0.0,
                wisp3X: pw3.0, wisp3Y: pw3.1, wisp3Alpha: pw3.2, wisp3Kind: pw3.3,
                wisp4X: pw4.0, wisp4Y: pw4.1, wisp4Alpha: pw4.2, wisp4Kind: pw4.3,
                wisp5X: pw5.0, wisp5Y: pw5.1, wisp5Alpha: pw5.2, wisp5Kind: pw5.3,
                holoSwarmWeight: (proofHolo == .swarmNetwork) ? 1.0 : 0.0,
                holoBoostWeight: (proofHolo == .boostOverdrive) ? 1.0 : 0.0,
                holoPlanWeight: (proofHolo == .planBlueprint) ? 1.0 : 0.0,
                modeSwarmAura: (overrideWorkMode == .swarm) ? 1.0 : 0.0,
                modeBoostAura: (overrideWorkMode == .boost) ? 1.0 : 0.0,
                modeGoalAura: (overrideWorkMode == .goal) ? 1.0 : 0.0,
                modeAwaitingAura: overrideIsAwaitingUser ? 1.0 : 0.0,
                swarmNodeCount: Float(max(overrideWisps.count, overrideWorkMode == .swarm ? 4 : 0))
            )
            encoder.setRenderPipelineState(charPipeline)
            encoder.setFragmentTexture(mainTex, index: 0)
            encoder.setFragmentTexture(blinkTex, index: 1)
            encoder.setFragmentTexture(faceTex, index: 2)
            encoder.setFragmentTexture(happyTex, index: 3)
            encoder.setFragmentTexture(irisesTex, index: 4)
            encoder.setFragmentTexture(scleraTex, index: 5)
            encoder.setFragmentTexture(rigMasksTex, index: 6)
            encoder.setFragmentTexture(eyelidSkinTex, index: 7)
            encoder.setFragmentTexture(upperLashTex, index: 8)
            encoder.setFragmentTexture(tapLeftTex, index: 9)
            encoder.setFragmentTexture(tapRightTex, index: 10)
            encoder.setFragmentSamplerState(samplerState, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<CharacterUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

            // Pass 4 (Proof): Mode Accessories (`/swarm` Commander Cap & `/boost` Forehead Goggles)
            if let partPipeline = detachedPartPipeline, !isPoutBody {
                if overrideWorkMode == .swarm, let capTex = layerTextures[.accSwarm] {
                    encoder.setRenderPipelineState(partPipeline)
                    encoder.setFragmentSamplerState(samplerState, index: 0)
                    var capU = DetachedPartUniforms(
                        neckPivotX: 0.505, neckPivotY: 0.575,
                        headTiltAngle: headTilt,
                        bodyVertOffset: -proofBreath,
                        partPivotX: 0.464, partPivotY: 0.172,
                        partAngle: 0.0,
                        parallaxX: headYaw * 0.0055,
                        parallaxY: headPitch * 0.0040,
                        nightAmbient: 0.0,
                        partAlpha: 1.0,
                        spineX: 0.0, spineY: 1.0,
                        perpX: 1.0, perpY: 0.0,
                        tipBend: 0.0,
                        scaleAlong: 1.0,
                        scaleAcross: 1.0
                    )
                    encoder.setFragmentTexture(capTex, index: 0)
                    encoder.setFragmentBytes(&capU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                    encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                } else if overrideWorkMode == .boost, let gogglesTex = layerTextures[.accBoost] {
                    encoder.setRenderPipelineState(partPipeline)
                    encoder.setFragmentSamplerState(samplerState, index: 0)
                    var gogU = DetachedPartUniforms(
                        neckPivotX: 0.505, neckPivotY: 0.575,
                        headTiltAngle: headTilt,
                        bodyVertOffset: -proofBreath,
                        partPivotX: 0.486, partPivotY: 0.278,
                        partAngle: 0.0,
                        parallaxX: headYaw * 0.0062,
                        parallaxY: headPitch * 0.0045,
                        nightAmbient: 0.0,
                        partAlpha: 1.0,
                        spineX: 0.0, spineY: 1.0,
                        perpX: 1.0, perpY: 0.0,
                        tipBend: 0.0,
                        scaleAlong: 1.0,
                        scaleAcross: 1.0
                    )
                    encoder.setFragmentTexture(gogglesTex, index: 0)
                    encoder.setFragmentBytes(&gogU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                    encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
                }
            }

            encoder.endEncoding()
            if let blit = cmdBuf.makeBlitCommandEncoder() {
                blit.synchronize(resource: targetTex)
                blit.endEncoding()
            }
            cmdBuf.commit()
            cmdBuf.waitUntilCompleted()

            var bgra = [UInt8](repeating: 0, count: size * size * 4)
            targetTex.getBytes(&bgra, bytesPerRow: size * 4, from: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0)
            // Swizzle BGRA -> RGBA for CGImage
            var rgba = [UInt8](repeating: 0, count: size * size * 4)
            for i in stride(from: 0, to: size * size * 4, by: 4) {
                rgba[i]     = bgra[i + 2]
                rgba[i + 1] = bgra[i + 1]
                rgba[i + 2] = bgra[i]
                rgba[i + 3] = bgra[i + 3]
            }
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: &rgba,
                width: size,
                height: size,
                bitsPerComponent: 8,
                bytesPerRow: size * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            return ctx.makeImage()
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

        var isPipelineValid: Bool { tailPipeline != nil && detachedPartPipeline != nil && charPipeline != nil }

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
                  let partF = library.makeFunction(name: "detachedPartFragment"),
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
            self.detachedPartPipeline = makeBlendedPipeline(vfn: charV, ffn: partF)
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

        struct DetachedPartUniforms {
            float neckPivotX;
            float neckPivotY;
            float headTiltAngle;
            float bodyVertOffset;
            float partPivotX;
            float partPivotY;
            float partAngle;
            float parallaxX;
            float parallaxY;
            float nightAmbient;
            float partAlpha;
            float spineX;
            float spineY;
            float perpX;
            float perpY;
            float tipBend;
            float scaleAlong;
            float scaleAcross;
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
            float headYaw;
            float headPitch;
            float leftTapActive;
            float rightTapActive;
            float useParametricEyeRig;
            float upperLidDropL;
            float upperLidDropR;
            float lowerLidLiftL;
            float lowerLidLiftR;
            float lidSlantL;
            float lidSlantR;
            float browLiftL;
            float browLiftR;
            float browTiltL;
            float browTiltR;
            float pupilScale;
            float mouthSmirk;
            float useDetachedEars;
            float wisp3X;
            float wisp3Y;
            float wisp3Alpha;
            float wisp3Kind;
            float wisp4X;
            float wisp4Y;
            float wisp4Alpha;
            float wisp4Kind;
            float wisp5X;
            float wisp5Y;
            float wisp5Alpha;
            float wisp5Kind;
            float holoSwarmWeight;
            float holoBoostWeight;
            float holoPlanWeight;
            float modeSwarmAura;
            float modeBoostAura;
            float modeGoalAura;
            float modeAwaitingAura;
            float swarmNodeCount;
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

        // --- PASS 2: Crown-Locked Non-Linear Live2D Cat-Ear Hinge Deformer & Top Ahoge BEHIND Head Crown ---
        fragment float4 detachedPartFragment(
            VertexOut in [[stage_in]],
            texture2d<float> partTex [[texture(0)]],
            sampler samp [[sampler(0)]],
            constant DetachedPartUniforms& p [[buffer(0)]]
        ) {
            if (p.partAlpha <= 0.004) { return float4(0.0); }
            bool isAccessoryLayer = (p.spineY > 0.5);
            // Fast UV bounding-box cull (skips ~80%+ of full-canvas fragments outside the head crown!)
            if (isAccessoryLayer) {
                if (p.scaleAlong <= 0.02 || p.scaleAcross <= 0.02) { return float4(0.0); }
                if (in.uv.y > 0.52 || in.uv.x < 0.14 || in.uv.x > 0.86) { return float4(0.0); }
            } else {
                if (in.uv.y > 0.45) { return float4(0.0); }
                if (p.spineX < -0.1 && in.uv.x > 0.55) { return float4(0.0); }
                if (p.spineX >  0.1 && in.uv.x < 0.45) { return float4(0.0); }
                if (abs(p.spineX) <= 0.1 && (in.uv.y > 0.27 || in.uv.x < 0.32 || in.uv.x > 0.68)) { return float4(0.0); }
            }
            float2 uv = float2(in.uv.x, in.uv.y - p.bodyVertOffset);
            // 1. Inverse neck-pivot head rotation (matches head crown 1:1!)
            float2 neck = float2(p.neckPivotX, p.neckPivotY);
            float cn = cos(p.headTiltAngle);
            float sn = sin(p.headTiltAngle);
            float2 relN = uv - neck;
            float2 headUV = neck + float2(relN.x * cn + relN.y * sn, -relN.x * sn + relN.y * cn);

            // 2. Subtle skull-locked parallax
            headUV -= float2(p.parallaxX, p.parallaxY);
            float2 pivot = float2(p.partPivotX, p.partPivotY);
            float2 relP = headUV - pivot;

            float2 sampleUV;
            float cupShade = 0.0;
            float2 spine = float2(p.spineX, p.spineY);
            if (isAccessoryLayer) {
                // Crisp 100%-opaque mode accessory transform (elastic drop-in & squash/stretch scale, ZERO alpha fade!)
                float cp = cos(p.partAngle);
                float sp = sin(p.partAngle);
                float2 rotRel = float2(relP.x * cp + relP.y * sp, -relP.x * sp + relP.y * cp);
                float2 scaledRel = float2(rotRel.x / max(0.02, p.scaleAcross), rotRel.y / max(0.02, p.scaleAlong));
                sampleUV = pivot + scaledRel;
                if (sampleUV.x < 0.0 || sampleUV.x > 1.0 || sampleUV.y < 0.0 || sampleUV.y > 1.0) { return float4(0.0); }
            } else if (dot(spine, spine) < 0.1) {
                // Clean rigid pivot rotation (used for top ahoge curl)
                float cp = cos(p.partAngle);
                float sp = sin(p.partAngle);
                sampleUV = pivot + float2(relP.x * cp + relP.y * sp, -relP.x * sp + relP.y * cp);
            } else {
                // TRUE 3D PERSPECTIVE CAT-EAR FOLD & EAR-CUP SWIVEL RIG:
                // Unlike flat 2D windshield-wiper rotation, real kitten ears simultaneously:
                //   1) Pitch & roll outward/downward along the curved skull (`partAngle` + `arcGlide`),
                //   2) Foreshorten ~30% in 3D depth along the ear spine (`scaleAlong -> 0.68`) so the top ridge flattens horizontal,
                //   3) Swivel their 3D ear cone around the spine axis (`sWarped = pow(s, 1 - fold*0.56 + open*0.28)`):
                //      - Folding down/back (`fold -> 1`): sleek purple ear-back ridge rolls FORWARD over the narrowing pink ear cup + soft 3D shadow!
                //      - Listening forward (`open -> 1`): pink inner ear cup & white fluff open WIDE toward the viewer!
                float2 perp = float2(p.perpX, p.perpY);
                float signedLift = (p.spineX < 0.0) ? p.partAngle : -p.partAngle;
                float droop = max(0.0, -signedLift);
                float perk  = max(0.0,  signedLift);
                float fold  = saturate(droop / 0.34);
                float open  = saturate(perk  / 0.21);

                // Subtle anatomical skull-arc glide seating the deeply overpainted ear root flush behind the head crown
                float2 arcGlide = spine * (droop * 0.022 - perk * 0.008) + perp * (droop * 0.014 - perk * 0.006);
                float2 seatedRel = relP + arcGlide;

                // Stage 1: Whole-ear base rotation around skull socket pivot (100% cohesive lower + upper ear!)
                float cp = cos(p.partAngle);
                float sp = sin(p.partAngle);
                float2 rotRel = float2(seatedRel.x * cp + seatedRel.y * sp, -seatedRel.x * sp + seatedRel.y * cp);

                // Stage 2: 3D Depth Pitch Foreshortening + Conical Ear-Cup Swivel + Subtle Plush Tip Follow-Through
                float rotAlong  = dot(rotRel, spine);
                float rotAcross = dot(rotRel, perp);
                float2 sampleRel = rotRel;
                if (fold > 0.005 || open > 0.005 || abs(p.tipBend) > 0.001 || abs(p.scaleAlong - 1.0) > 0.001 || abs(p.scaleAcross - 1.0) > 0.001) {
                    float scA = max(0.62, p.scaleAlong);
                    float scX = max(0.84, p.scaleAcross);
                    float bodyW = smoothstep(-0.028, 0.018, rotAlong);
                    float effAlong  = mix(1.0, scA, bodyW);
                    float effAcross = mix(1.0, scX, bodyW);

                    // 3D depth foreshortening along ear spine (`rotAlong / effAlong`)
                    float mappedAlong = rotAlong / effAlong;
                    float baseAcross  = rotAcross / effAcross;

                    // Boundary-preserving 3D conical ear-cup swivel strictly inside the opaque ear interior:
                    // Left & right exact measured interior bounds (keeping dark ink outlines 100% razor-sharp & gap-free!)
                    bool isLeftEar = (p.spineX < 0.0);
                    float hNorm = clamp(mappedAlong / 0.150, 0.0, 1.0);
                    float aLo = isLeftEar ? mix(-0.135, -0.052, hNorm) : mix(-0.110, -0.018, hNorm);
                    float aHi = isLeftEar ? mix( 0.066, -0.008, hNorm) : mix( 0.075,  0.000, hNorm);
                    float span = max(0.022, aHi - aLo);
                    float s = clamp((baseAcross - aLo) / span, 0.0, 1.0);
                    float swivelPow = max(0.36, 1.0 - fold * 0.58 + open * 0.30);
                    float sWarped = pow(s, swivelPow);
                    float rolledAcross = aLo + sWarped * span;
                    float insideCone = smoothstep(0.0, 0.012, baseAcross - aLo) * smoothstep(0.0, 0.012, aHi - baseAcross);
                    float finalAcross = mix(baseAcross, rolledAcross, bodyW * insideCone);

                    // Subtle crisp plush tip follow-through strictly toward the upper half of the ear
                    float tipW = pow(smoothstep(0.040, 0.165, mappedAlong), 1.45);
                    finalAcross -= p.tipBend * 0.016 * tipW;

                    // Soft warm 3D interior fold occlusion inside the closing pink ear cup
                    cupShade = fold * (1.0 - smoothstep(0.18, 0.76, s)) * bodyW * insideCone * 0.15;

                    sampleRel = spine * mappedAlong + perp * finalAcross;
                }
                sampleUV = pivot + sampleRel;
            }

            float4 col = partTex.sample(samp, sampleUV) * p.partAlpha;
            if (col.a < 0.003) { return float4(0.0); }
            if (cupShade > 0.002) {
                col.rgb *= float3(1.0 - cupShade * 0.65, 1.0 - cupShade * 1.05, 1.0 - cupShade * 0.35);
            }
            if (p.nightAmbient > 0.005) {
                col.rgb = mix(col.rgb, col.rgb * float3(0.90, 0.92, 1.04), p.nightAmbient * 0.34);
            }
            return col;
        }

        // --- PASS 3: 2.5D Multi-Depth Live2D Character + Independent Paws + Parametric Face Rig + 3D Holo ---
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
            float pulseSpeed = 5.2;
            if (kind < 0.5) {
                tint = float3(0.38, 0.94, 1.00); // researchCyan
            } else if (kind < 1.5) {
                tint = float3(1.00, 0.80, 0.36); // browserAmber
            } else if (kind < 2.5) {
                tint = float3(0.98, 0.58, 0.92); // creativePink
            } else if (kind < 3.5) {
                tint = float3(0.78, 0.64, 1.00); // generalViolet
            } else if (kind < 4.5) {
                tint = float3(1.00, 0.86, 0.34); // swarmGold (warm honey-gold swarm starlight!)
                pulseSpeed = 6.4;
            } else {
                tint = float3(1.00, 0.42, 0.38); // urgentCoral (background session alert!)
                pulseSpeed = 9.5;
            }

            float pulse = 0.92 + 0.08 * sin(time * pulseSpeed + kind * 1.9);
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
            texture2d<float> irisesTex [[texture(4)]],
            texture2d<float> scleraTex [[texture(5)]],
            texture2d<float> rigMasksTex [[texture(6)]],
            texture2d<float> eyelidSkinTex [[texture(7)]],
            texture2d<float> upperLashTex [[texture(8)]],
            texture2d<float> tapLeftTex [[texture(9)]],
            texture2d<float> tapRightTex [[texture(10)]],
            sampler samp [[sampler(0)]],
            constant CharacterUniforms& u [[buffer(0)]]
        ) {
            float2 uv = in.uv;

            // Rock-solid slanted keyboard anchor: keeps the mechanical keyboard, desk mat & mug 100.0% motionless at ALL times!
            float kbLineV = (516.0 - (uv.x * 640.0 - 200.0) * 0.178) / 640.0;
            float aboveKB = smoothstep(kbLineV - 0.002, kbLineV - 0.028, uv.y);

            // 1. Living Breathing Lift + Cushioned Key-Press Offset (strictly above keyboard line!)
            float upperBodyMask = smoothstep(0.730, 0.580, uv.y) * aboveKB;
            float netVerticalOffset = (u.bodyPressY - u.shoulderBreathY) * upperBodyMask;
            float2 pressedUV = float2(uv.x, uv.y - netVerticalOffset);

            // 2. Pure Euclidean Rigid Rotation around Neck Joint `(0.505, 0.575)` (strictly above keyboard line!)
            float rotWeight = smoothstep(0.715, 0.535, pressedUV.y) * aboveKB;
            float theta = u.headTiltAngle * rotWeight;
            float c = cos(theta);
            float s = sin(theta);
            float2 neckPivot = float2(0.505, 0.575);
            float2 rel = pressedUV - neckPivot;
            float2 sampleUV = neckPivot + float2(rel.x * c + rel.y * s, -rel.x * s + rel.y * c);

            // 3. Cohesive, Anatomically Solid Subtle 2.5D Depth (ZERO rubber-face stretching or deformed hairclip!)
            float4 maskSample = rigMasksTex.sample(samp, sampleUV);
            float backHairMask = maskSample.b;
            float bangsCrown = smoothstep(0.455, 0.340, sampleUV.y) * smoothstep(0.08, 0.18, sampleUV.y)
                             * smoothstep(0.24, 0.36, sampleUV.x) * smoothstep(0.76, 0.64, sampleUV.x);
            float frontBangsMask = bangsCrown * (1.0 - backHairMask);

            // 3a. Back Hair Curtain: gentle natural follow-through + tranquil subtle silk drift
            if (backHairMask > 0.01) {
                float silkWave = sin(u.time * 1.05 + sampleUV.y * 7.0) * 0.0020 + cos(u.time * 0.65 + sampleUV.y * 4.0) * 0.0010;
                sampleUV.x += (u.headYaw * 0.0095 - u.pendulumX * 0.0055 - silkWave) * backHairMask;
                sampleUV.y += u.headPitch * 0.003 * backHairMask;
            }

            // 3b. Gentle Torso Ribcage Breathing (`y in 0.56..0.72`, strictly above keyboard!)
            float torsoBreathMask = smoothstep(0.56, 0.62, sampleUV.y) * smoothstep(0.72, 0.67, sampleUV.y) * (1.0 - backHairMask) * aboveKB;
            if (torsoBreathMask > 0.01) {
                float expandX = 1.0 + u.shoulderBreathY * 2.4 * torsoBreathMask;
                sampleUV.x = 0.512 + (sampleUV.x - 0.512) / expandX - u.headYaw * 0.0025 * torsoBreathMask;
            }

            // 3c. Restrained Cohesive 2.5D Head Perspective Turn (preserves exact anime cheek & hairclip proportions!)
            float headSphere = smoothstep(0.585, 0.485, sampleUV.y) * (1.0 - backHairMask * 0.85);
            if (headSphere > 0.01) {
                float centerBell = saturate(1.0 - pow((sampleUV.x - 0.515) / 0.275, 2.0));
                float depthPush = 0.58 + 0.42 * centerBell;
                sampleUV.x -= u.headYaw * (0.0072 * depthPush + 0.0038 * frontBangsMask) * headSphere;
                sampleUV.y -= u.headPitch * (0.0048 * depthPush + 0.0022 * frontBangsMask) * headSphere;
            }

            // 3d. Fallback Soft Ear & Ahoge Tip Follow-Through (only when NOT using detached Pass 2 ears, e.g. daily poses/pout!)
            if (u.useDetachedEars < 0.5) {
                float ahogeTip = radialMask(sampleUV, float2(0.505, 0.090), float2(0.10, 0.085)) * smoothstep(0.18, 0.04, sampleUV.y);
                sampleUV.x -= u.pendulumX * 0.011 * ahogeTip;
                sampleUV.y -= u.ahogeWhipY * 0.85 * ahogeTip;

                float earTipL = radialMask(sampleUV, float2(0.285, 0.145), float2(0.085, 0.085)) * smoothstep(0.22, 0.08, sampleUV.y);
                float earTipR = radialMask(sampleUV, float2(0.685, 0.135), float2(0.085, 0.085)) * smoothstep(0.22, 0.08, sampleUV.y);
                sampleUV.x += u.earTwitchL * 0.008 * earTipL;
                sampleUV.y -= (u.earTwitchL * 0.006 + u.ahogeWhipY * 0.40) * earTipL;
                sampleUV.x -= u.earTwitchR * 0.008 * earTipR;
                sampleUV.y -= (u.earTwitchR * 0.006 + u.ahogeWhipY * 0.40) * earTipR;
            }

            // 3e. Star Hairclip Twin-Pendant Secondary Micro-Sway (0.000 cost at rest; gentle jewelry charm swing on head tilt / typing!)
            if (abs(u.pendulumX) > 0.0012 && sampleUV.x > 0.650 && sampleUV.x < 0.762 && sampleUV.y > 0.330 && sampleUV.y < 0.456) {
                float charmSwing1 = clamp(u.pendulumX * 1.45, -0.095, 0.095);
                float cMask1 = smoothstep(0.10, 0.65, radialMask(sampleUV, float2(0.683, 0.360), float2(0.025, 0.030)))
                             * smoothstep(0.332, 0.344, sampleUV.y);
                if (cMask1 > 0.005) {
                    float a1 = charmSwing1 * cMask1;
                    float2 rel1 = sampleUV - float2(0.683, 0.334);
                    sampleUV = float2(0.683, 0.334) + float2(rel1.x * cos(a1) + rel1.y * sin(a1), -rel1.x * sin(a1) + rel1.y * cos(a1));
                }
                float charmSwing2 = clamp(u.pendulumX * 1.70, -0.105, 0.105);
                float cMask2 = smoothstep(0.10, 0.65, radialMask(sampleUV, float2(0.728, 0.418), float2(0.025, 0.034)))
                             * smoothstep(0.387, 0.400, sampleUV.y);
                if (cMask2 > 0.005) {
                    float a2 = charmSwing2 * cMask2;
                    float2 rel2 = sampleUV - float2(0.728, 0.389);
                    sampleUV = float2(0.728, 0.389) + float2(rel2.x * cos(a2) + rel2.y * sin(a2), -rel2.x * sin(a2) + rel2.y * cos(a2));
                }
            }

            // 4. Fallback Micro-Iris Gaze Shift (used on non-parametric expressions like `chinRest` / `pout`)
            float openL = (1.0 - u.isLeftClosedPlate) * smoothstep(0.22, 0.75, u.eyeScaleL);
            float openR = (1.0 - u.isRightClosedPlate) * smoothstep(0.22, 0.75, u.eyeScaleR);
            float irisL = radialMask(sampleUV, float2(0.435, 0.456), float2(0.038, 0.036)) * openL;
            float irisR = radialMask(sampleUV, float2(0.612, 0.450), float2(0.036, 0.036)) * openR;
            float irisMask = max(irisL, irisR);
            float2 gazeUV = (u.useParametricEyeRig > 0.5)
                ? sampleUV
                : (sampleUV - float2(u.lookX * 0.0038, u.lookY * 0.0028) * irisMask);

            // 5. Independent Left/Right Authentic Artist Hands (100% solid opaque, ZERO crossfade, ZERO opposite-hand fly-up!)
            //    Split `0.553` (`x=354px`) sits dead-center inside a 28-64px zero-diff gap between the two hands!
            float4 baseCol;
            if (gazeUV.x < 0.553) {
                baseCol = (u.leftTapActive > 0.5) ? tapLeftTex.sample(samp, gazeUV) : mainTex.sample(samp, gazeUV);
            } else {
                baseCol = (u.rightTapActive > 0.5) ? tapRightTex.sample(samp, gazeUV) : mainTex.sample(samp, gazeUV);
            }

            // Fast transparent outer-margin early exit when neither holo screen, wisps, nor mug steam occupy this pixel!
            if (baseCol.a < 0.002 && u.holoOpen <= 0.005
                && (u.wisp0Alpha + u.wisp1Alpha + u.wisp2Alpha) <= 0.005
                && !(abs(uv.x - 0.858) < 0.076 && uv.y > 0.512 && uv.y < 0.748)) {
                return float4(0.0);
            }

            // 7. True Parametric Live2D Face Rig: Hair-Free Eyebrows, Clipped Wide-Range Irises, Studio Tapered Eyelids & Smirk Mouth!
            if (baseCol.a > 0.01 && (u.faceOverlayActive > 0.5 || u.useParametricEyeRig > 0.5 || u.eyeScaleL < 0.995 || u.eyeScaleR < 0.995 || abs(u.mouthScaleY - 1.0) > 0.015)) {
                float2 fEll = (sampleUV - float2(0.525, 0.448)) / float2(0.175, 0.125);
                float fDist = length(fEll);
                if (fDist < 1.05) {
                    float fMask = smoothstep(1.05, 0.72, fDist);
                    if (sampleUV.x > 0.615 && sampleUV.y < 0.400) {
                        float clipDist = length((sampleUV - float2(0.680, 0.315)) / float2(0.075, 0.085));
                        fMask *= smoothstep(0.84, 1.18, clipDist);
                    }

                    // Sample ONLY the single committed face expression (ZERO double-expression ghosting!)
                    float4 activeFaceCol = (u.faceOverlayActive > 0.5) ? faceTex.sample(samp, gazeUV) : baseCol;
                    float4 faceRigMask = rigMasksTex.sample(samp, sampleUV);
                    // The whole eye socket belongs to the active face; otherwise the idle lash tips ghost through the feathered edge.
                    fMask = max(fMask, smoothstep(0.05, 0.45, faceRigMask.g));

                    // 7a. Hair-Free Real-Artist Eyebrow Smooth UV Warp (`R` channel strictly at `y <= 0.403`, ZERO fake lines or double brows!)
                    if (u.useParametricEyeRig > 0.5 && sampleUV.y <= 0.403) {
                        float browMask = faceRigMask.r;
                        if (browMask > 0.05) {
                            bool isLeftBrow = (sampleUV.x < 0.52);
                            float bLift = isLeftBrow ? u.browLiftL : u.browLiftR;
                            float bTilt = isLeftBrow ? u.browTiltL : u.browTiltR;
                            if (abs(bLift) > 0.04 || abs(bTilt) > 0.04) {
                                float bCX = isLeftBrow ? 0.436 : 0.610;
                                float tiltSign = isLeftBrow ? 1.0 : -1.0;
                                float shiftV = clamp(bLift * 0.0044 - bTilt * tiltSign * (sampleUV.x - bCX) * 0.068, -0.0052, 0.0052);
                                float2 warpedBrowUV = float2(sampleUV.x, sampleUV.y + shiftV);
                                float warpedMask = (warpedBrowUV.y <= 0.401) ? rigMasksTex.sample(samp, warpedBrowUV).r : 0.0;
                                if (warpedMask > 0.35) {
                                    float bFill = smoothstep(0.08, 0.55, browMask) * smoothstep(0.35, 0.72, warpedMask);
                                    float3 shiftedBrow = mainTex.sample(samp, warpedBrowUV).rgb;
                                    activeFaceCol.rgb = mix(activeFaceCol.rgb, shiftedBrow, bFill);
                                }
                            }
                        }
                    }

                    // 7b. Exact-Original-Color Clipped Irises (`R` channel at `y > 0.406`) — with Natural Lid-Coupled Pupil Descent (ZERO "鬼迷日眼/翻白眼"!)
                    if (u.useParametricEyeRig > 0.5 && sampleUV.y > 0.406) {
                        float eyeAp = faceRigMask.r;
                        if (eyeAp > 0.02) {
                            bool isL = (sampleUV.x < 0.52);
                            float2 irisCenter = isL ? float2(0.439, 0.461) : float2(0.613, 0.453);
                            float3 scleraRGB = scleraTex.sample(samp, sampleUV).rgb;

                            // Couple iris smoothly DOWNWARD with lowering upper eyelid (`drowsyFight` / `halfLidded` / blink)
                            // so the dark pupil & sparkling catchlight stay centered in the narrowed eye opening instead of getting swallowed!
                            float eyeSc = isL ? u.eyeScaleL : u.eyeScaleR;
                            float blinkAmt = saturate((1.0 - eyeSc) / 0.84);
                            float rawDrop = isL ? u.upperLidDropL : u.upperLidDropR;
                            float lidDrop = mix(rawDrop, 0.96, blinkAmt);
                            float lidFollowY = lidDrop * 0.0135;

                            // Natural anatomically bounded gaze shift (`±0.0105 X / ±0.0068 Y`) + coupled lid descent + gentle pupil scale!
                            float2 gazeShift = float2(u.lookX * 0.0105, u.lookY * 0.0068 + lidFollowY);
                            float2 shifted = sampleUV - gazeShift;
                            float pScale = clamp(u.pupilScale, 0.92, 1.12);
                            float lidSquishY = 1.0 - lidDrop * 0.14;
                            float2 irisRel = (shifted - irisCenter);
                            float2 irisUV = irisCenter + float2(irisRel.x / pScale, irisRel.y / max(0.75, pScale * lidSquishY));
                            float4 irisSample = irisesTex.sample(samp, irisUV);

                            // Pure artist-exact composite: 100% original vivid ruby-magenta & honey-amber colors preserved verbatim!
                            float3 eyeComposite = scleraRGB * (1.0 - irisSample.a) + irisSample.rgb;
                            activeFaceCol.rgb = mix(activeFaceCol.rgb, eyeComposite, eyeAp);
                        }
                    }

                    // 7c. Mouth Vertical Articulation + Sly Corner Smirk (`嘴角微勾`)
                    float mZone = smoothstep(0.05, 0.50, radialMask(sampleUV, float2(0.537, 0.534), float2(0.052, 0.028)))
                                * smoothstep(0.512, 0.520, sampleUV.y);
                    if (mZone > 0.001 && (abs(u.mouthScaleY - 1.0) > 0.015 || abs(u.mouthSmirk) > 0.04)) {
                        float3 chinSkin = mainTex.sample(samp, float2(0.536, 0.552)).rgb;
                        float cornerCurl = u.mouthSmirk * 0.0095 * smoothstep(0.520, 0.564, sampleUV.x);
                        float warpedMV = 0.521 + (sampleUV.y + cornerCurl - 0.521) / max(0.28, u.mouthScaleY);
                        float3 mRGB = chinSkin;
                        if (warpedMV >= 0.512 && warpedMV <= 0.553) {
                            float3 sRGB = (u.faceOverlayActive > 0.5)
                                ? faceTex.sample(samp, float2(sampleUV.x, warpedMV)).rgb
                                : mainTex.sample(samp, float2(sampleUV.x, warpedMV)).rgb;
                            float botFeather = smoothstep(0.553, 0.546, warpedMV);
                            mRGB = mix(chinSkin, sRGB, botFeather);
                        }
                        activeFaceCol.rgb = mix(activeFaceCol.rgb, mRGB, mZone);
                    }

                    // 7d. Studio Hair-Occluded Parametric Upper/Lower Eyelids + Tapered Cat-Eye Eyelashes + Blink-Bridge (ZERO stray lashes!)
                    float eyeSocket = faceRigMask.g;
                    float eZoneL = radialMask(sampleUV, float2(0.431, 0.453), float2(0.082, 0.060));
                    float eZoneR = radialMask(sampleUV, float2(0.614, 0.446), float2(0.076, 0.058));
                    float maxE = max(eZoneL, eZoneR);
                    if (maxE > 0.01 || eyeSocket > 0.01) {
                        bool isLeft = (sampleUV.x < 0.52);
                        float isClosedPlate = isLeft ? u.isLeftClosedPlate : u.isRightClosedPlate;
                        float eyeScale = isLeft ? u.eyeScaleL : u.eyeScaleR;
                        float uDrop = (u.useParametricEyeRig > 0.5) ? (isLeft ? u.upperLidDropL : u.upperLidDropR) : 0.0;
                        float lLift = (u.useParametricEyeRig > 0.5) ? (isLeft ? u.lowerLidLiftL : u.lowerLidLiftR) : 0.0;
                        float slant = (u.useParametricEyeRig > 0.5) ? (isLeft ? u.lidSlantL : u.lidSlantR) : 0.0;

                        if (isClosedPlate < 0.5 && (eyeScale < 0.995 || uDrop > 0.015 || lLift > 0.015)) {
                            float4 blinkSample = blinkTex.sample(samp, sampleUV);
                            float4 happySample = happyTex.sample(samp, sampleUV);

                            bool smilePlane = (u.useSmilePlane > 0.5);
                            float eyeCX = isLeft ? 0.436 : 0.608;
                            float eyeRX = isLeft ? 0.056 : 0.053;
                            float closeY = smilePlane ? (isLeft ? 0.4460 : 0.4390) : (isLeft ? 0.4740 : 0.4660);
                            float topOpenY = isLeft ? 0.4210 : 0.4165;
                            float botOpenY = isLeft ? 0.4885 : 0.4815;

                            // UNIFIED LIVE2D REAL-ARTIST WINGED EYELASH DEFORMER:
                            // Uses Hakimi's REAL hand-drawn winged upper eyelash (`upperLashTex`) + spotless healed artist eyelid skin (`eyelidSkinTex`)
                            // across ALL parametric expressions (`neutral`, `halfLidded`, `smugTease`, `drowsyFight`) AND EVERY blink / cross-plate bridge!
                            // `mix(uDrop, 0.96, blinkCloseAmt)` is C∞ smooth & strictly monotonic -> ZERO floating outer lash tips, ZERO straight shader bars, ZERO pop!
                            float blinkCloseAmt = saturate((1.0 - eyeScale) / 0.84);
                            bool useUnifiedParametricBlink = (u.useParametricEyeRig > 0.5);
                            float effUDrop = useUnifiedParametricBlink ? mix(uDrop, 0.96, blinkCloseAmt) : uDrop;

                            // 1) Studio Live2D Real-Eyelash Half-Lid / Drowsy / Smug / Unified Blink (`eyeSocket` covers 100% of outer wings & excludes front bangs!)
                            if (useUnifiedParametricBlink && (effUDrop > 0.010 || lLift > 0.015) && eyeSocket > 0.01) {
                                // UNIFIED LIVE2D REAL-ARTIST WINGED EYELASH DEFORMER (100% PURE GEOMETRIC MOTION — ZERO CROSSFADE!):
                                float eyeCX = isLeft ? 0.436 : 0.612;
                                float eyeRX = isLeft ? 0.056 : 0.054;
                                float nx = (sampleUV.x - eyeCX) / eyeRX;
                                float outerCoord = isLeft ? -nx : nx;
                                float slantDir = isLeft ? 1.0 : -1.0;

                                float openTopY = (isLeft ? 0.434 : 0.422) + 0.0085 * min(1.3, nx * nx);
                                float eyeH = isLeft ? 0.060 : 0.064;
                                // Smile closing curves the lash gently UP into a joyful `^` arch; neutral/nap closing relaxes smoothly into `◡`!
                                float archShape = smilePlane
                                    ? (-effUDrop * 0.0085 * (1.0 - min(1.0, nx * nx)))
                                    : (effUDrop * 0.0068 * (1.0 - min(1.0, nx * nx)));
                                float wingRelax = effUDrop * (smilePlane ? -0.0018 : 0.0042) * smoothstep(0.40, 1.15, outerCoord);
                                float slantDelta = slant * slantDir * (sampleUV.x - eyeCX) * 0.12 * (1.0 - blinkCloseAmt * 0.75);
                                float dropV = effUDrop * eyeH * (smilePlane ? 0.72 : 0.84) + archShape + wingRelax + slantDelta;
                                float lidCutV = openTopY + dropV;
                                float effLowerLift = max(lLift, smilePlane ? (effUDrop * 0.44) : (effUDrop * 0.14));
                                float lowerEdge = (isLeft ? 0.497 : 0.489) - effLowerLift * eyeH * 0.42;

                                // Layer 0: Clean healed artist eyelid skin & exact side-hair behind outer lash wings
                                float3 composed = eyelidSkinTex.sample(samp, sampleUV).rgb;

                                // Layer 1: Clipped vivid ruby/amber iris + sclera cleanly covered by sweeping eyelid (0% iris at effUDrop -> 1.0!)
                                float belowCut = smoothstep(lidCutV - 0.0022, lidCutV + 0.0018, sampleUV.y);
                                float aboveLower = (effLowerLift > 0.015) ? smoothstep(lowerEdge + 0.0025, lowerEdge - 0.0020, sampleUV.y) : 1.0;
                                float eyeReveal = belowCut * aboveLower * (1.0 - smoothstep(0.88, 0.96, effUDrop));
                                if (eyeReveal > 0.005) {
                                    float3 eyeCol = activeFaceCol.rgb;
                                    if (faceRigMask.r > 0.05 && sampleUV.y > 0.406) {
                                        float castS = smoothstep(lidCutV + 0.015, lidCutV + 0.001, sampleUV.y)
                                                    * smoothstep(1.05, 0.72, abs(nx)) * min(1.0, effUDrop * 2.0);
                                        eyeCol *= float3(1.0 - castS * 0.22, 1.0 - castS * 0.24, 1.0 - castS * 0.20);
                                    }
                                    composed = mix(composed, eyeCol, eyeReveal);
                                }

                                // Soft cheek-lift lower rim for gentle teasing/smug warmth
                                if (lLift > 0.015 && sampleUV.y > lowerEdge - 0.004) {
                                    float rimLine = exp(-pow((sampleUV.y - lowerEdge) / 0.0015, 2.0)) * smoothstep(0.92, 0.42, abs(nx));
                                    composed = mix(composed, float3(0.56, 0.36, 0.46), rimLine * 0.24);
                                }

                                // Delicate soft anime eyelid crease gliding above the lowered upper lash
                                float creaseY = lidCutV - 0.022;
                                float creaseMask = exp(-pow((sampleUV.y - creaseY) / 0.0015, 2.0))
                                                 * smoothstep(0.82, 0.35, abs(nx))
                                                 * smoothstep(0.20, 0.42, effUDrop)
                                                 * (1.0 - smoothstep(0.74, 0.90, effUDrop)) * 0.24;
                                composed = mix(composed, float3(0.72, 0.54, 0.62), creaseMask);

                                // Layer 2: REAL artist-drawn winged upper eyelash deformed smoothly down by `dropV` (ZERO alpha crossfade!)
                                float4 lashSample = upperLashTex.sample(samp, float2(sampleUV.x, sampleUV.y - dropV));
                                composed = lashSample.rgb + composed * (1.0 - lashSample.a);

                                // Layer 3: Hair-free `eyeSocket` composite -> front purple bangs stay 100% crisp in front!
                                float sockFill = smoothstep(0.05, 0.45, eyeSocket);
                                activeFaceCol.rgb = mix(activeFaceCol.rgb, composed, sockFill);
                            }

                            // 2) Crisp physical blink-bridge compression for neutral / smile-plane / illustrated cross-plate transitions
                            if (!useUnifiedParametricBlink && eyeScale < 0.995) {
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
                                float eyeW = max(eyeSocket, smoothstep(0.0, 0.22, maxE) * smoothstep(0.012, 0.075, abs(activeFaceCol.r - blinkSample.r) + abs(activeFaceCol.g - blinkSample.g) + abs(activeFaceCol.b - blinkSample.b)));
                                activeFaceCol.rgb = mix(activeFaceCol.rgb, eyeRGB, eyeW);
                            }
                        } else if (isClosedPlate >= 0.5 && eyeScale < 0.995) {
                            // Smooth gentle vertical squeeze for closed-to-closed transitions (`happySmile ^ ^ <-> cozyPeace ◡ ◡`)!
                            float eyeCX = isLeft ? 0.436 : 0.608;
                            float closeY = isLeft ? 0.456 : 0.450;
                            float4 blinkSample = blinkTex.sample(samp, sampleUV);
                            float warpedV = closeY + (sampleUV.y - closeY) / max(0.32, eyeScale);
                            float3 safeSkin = float3(0.996, 0.915, 0.890);
                            float3 squeezedRGB = safeSkin;
                            if (warpedV >= 0.415 && warpedV <= 0.488) {
                                squeezedRGB = (u.faceOverlayActive > 0.5)
                                    ? faceTex.sample(samp, float2(sampleUV.x, warpedV)).rgb
                                    : blinkSample.rgb;
                            }
                            float sockFill = smoothstep(0.06, 0.44, eyeSocket);
                            activeFaceCol.rgb = mix(activeFaceCol.rgb, squeezedRGB, sockFill * smoothstep(0.070, 0.030, abs(sampleUV.x - eyeCX)));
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

            // 8. Star Hairclip Mode Aura, Soft Thermal Cheek Warmth, Wet Iris Twinkle & Holographic Cast-Light
            if (baseCol.a >= 0.003) {
                float clipZone = radialMask(sampleUV, float2(0.695, 0.295), float2(0.100, 0.100));
                float sheenSpeed = 0.95 + u.modeBoostAura * 2.2 + u.modeSwarmAura * 0.7;
                float sheenBand = sin((sampleUV.x * 5.5 - sampleUV.y * 3.5) - u.time * sheenSpeed - u.headTiltAngle * 10.0);
                float starClipSheen = pow(saturate(sheenBand), 8.0) * clipZone;
                float3 sheenTint = float3(0.95, 0.88, 1.0) * (starClipSheen * 0.28);

                // Mode-specific living star-hairclip aura (rim-focused so the crystal facets stay razor-sharp!)
                float clipDist = length((sampleUV - float2(0.695, 0.295)) / float2(0.095, 0.095));
                float clipRim = smoothstep(0.32, 0.78, clipDist) * smoothstep(1.22, 0.80, clipDist);
                if (clipRim > 0.01) {
                    if (u.modeBoostAura > 0.01) {
                        float turboWave = 0.5 + 0.5 * sin(u.time * 4.2 + sampleUV.x * 16.0 - sampleUV.y * 12.0);
                        float3 turboTint = mix(float3(0.38, 0.96, 1.0), float3(1.0, 0.86, 0.36), turboWave);
                        sheenTint += turboTint * (clipRim * u.modeBoostAura * (0.24 + 0.14 * turboWave));
                    }
                    if (u.modeSwarmAura > 0.01) {
                        float swarmPulse = 0.65 + 0.35 * sin(u.time * 2.8);
                        sheenTint += float3(1.0, 0.82, 0.34) * (clipRim * u.modeSwarmAura * 0.28 * swarmPulse);
                    }
                    if (u.modeGoalAura > 0.01) {
                        float goalPulse = 0.60 + 0.40 * sin(u.time * 1.7);
                        sheenTint += float3(0.62, 0.96, 0.72) * (clipRim * u.modeGoalAura * 0.22 * goalPulse);
                    }
                    if (u.modeAwaitingAura > 0.01) {
                        float waitPulse = 0.55 + 0.45 * sin(u.time * 2.6);
                        sheenTint += float3(1.0, 0.68, 0.86) * (clipRim * u.modeAwaitingAura * 0.26 * waitPulse);
                    }
                }

                if (u.cheekWarmth > 0.14) {
                    float exAmt = saturate((u.cheekWarmth - 0.10) / 0.85);
                    float cheekL = radialMask(sampleUV, float2(0.422, 0.498), float2(0.050, 0.030));
                    float cheekR = radialMask(sampleUV, float2(0.618, 0.490), float2(0.046, 0.028));
                    float bZone = max(cheekL, cheekR) * (0.93 + 0.07 * sin(u.time * 1.4));
                    baseCol.rgb = mix(baseCol.rgb, float3(0.99, 0.60, 0.67) * baseCol.a, bZone * exAmt * 0.18);
                }

                float glintL = radialMask(sampleUV, float2(0.424, 0.444), float2(0.010, 0.009)) * openL;
                float glintR = radialMask(sampleUV, float2(0.603, 0.439), float2(0.009, 0.009)) * openR;
                float twinkle = (0.5 + 0.5 * sin(u.time * (2.2 + u.modeBoostAura * 2.0))) * (0.035 + u.modeBoostAura * 0.035);
                float3 eyeGlint = float3(1.0, 0.99, 1.0) * (max(glintL, glintR) * twinkle);

                float bounceGlowZone = radialMask(sampleUV, float2(0.56, 0.69), float2(0.28, 0.20));
                float3 keyBounceCol = mix(
                    mix(float3(0.80, 0.66, 1.0), float3(0.48, 0.96, 1.0), u.modeBoostAura),
                    float3(1.0, 0.84, 0.46),
                    u.modeSwarmAura
                );
                float3 keyBounceLight = keyBounceCol * ((u.keyGlow + u.modeBoostAura * 0.22) * bounceGlowZone * 0.16);

                float holoFaceMask = radialMask(sampleUV, float2(0.552, 0.505), float2(0.23, 0.16));
                float3 baseHoloCast = float3(0.56, 0.88, 1.0);
                baseHoloCast = mix(baseHoloCast, float3(1.00, 0.84, 0.44), saturate(u.modeSwarmAura));
                baseHoloCast = mix(baseHoloCast, float3(0.42, 0.96, 1.00), saturate(u.modeBoostAura));
                baseHoloCast = mix(baseHoloCast, float3(1.00, 0.72, 0.88), saturate(u.modeAwaitingAura));
                float3 holoCastTint = mix(
                    mix(baseHoloCast, float3(0.36, 0.98, 0.76), saturate(u.holoSuccessFlash)),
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

                // Living drink level & midnight golden chamomile tea inside the stationary lavender latte mug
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

                    // 1. Clear Airy Glass Body (morphs smoothly per Antigravity Mode: Swarm Gold, Boost Prismatic, Plan Sapphire, Goal Mint, Awaiting Rose, Success Emerald, Error Amber!)
                    float3 modeTop = float3(0.62, 0.92, 1.00);
                    float3 modeBot = float3(0.75, 0.66, 1.00);
                    modeTop = mix(modeTop, float3(1.00, 0.86, 0.44), saturate(u.modeSwarmAura));
                    modeBot = mix(modeBot, float3(0.78, 0.62, 1.00), saturate(u.modeSwarmAura));
                    modeTop = mix(modeTop, float3(0.42, 0.96, 1.00), saturate(u.modeBoostAura));
                    modeBot = mix(modeBot, float3(1.00, 0.86, 0.46), saturate(u.modeBoostAura));
                    modeTop = mix(modeTop, float3(0.52, 0.78, 1.00), saturate(u.holoPlanWeight));
                    modeBot = mix(modeBot, float3(0.48, 0.56, 0.98), saturate(u.holoPlanWeight));
                    modeTop = mix(modeTop, float3(0.98, 0.88, 0.54), saturate(u.modeGoalAura * 0.75));
                    modeBot = mix(modeBot, float3(0.46, 0.88, 0.76), saturate(u.modeGoalAura * 0.75));
                    modeTop = mix(modeTop, float3(1.00, 0.76, 0.90), saturate(u.modeAwaitingAura));
                    modeBot = mix(modeBot, float3(0.80, 0.68, 1.00), saturate(u.modeAwaitingAura));

                    float3 glassTop = mix(
                        mix(modeTop, float3(0.36, 0.98, 0.78), saturate(u.holoSuccessFlash)),
                        float3(1.00, 0.64, 0.32),
                        saturate(u.holoGlitchAlert)
                    );
                    float3 glassBot = mix(
                        mix(modeBot, float3(0.24, 0.82, 0.74), saturate(u.holoSuccessFlash)),
                        float3(0.95, 0.38, 0.36),
                        saturate(u.holoGlitchAlert)
                    );
                    float3 glassTint = mix(glassTop, glassBot, saturate(p.y * 0.5 + 0.5));
                    float sheenFreq = 0.50 + u.modeBoostAura * 0.95;
                    float diagSheen = pow(saturate(1.0 - abs((p.x * 0.60 + p.y * 0.55) - sin(u.time * sheenFreq) * 0.45)), 5.0);
                    float glassAlpha = (0.19 + diagSheen * 0.08 + u.modeBoostAura * 0.03) * open;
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

                        // --- Mode D (`swarmNetwork`): Hexagonal Swarm Constellation Network (`/swarm`) ---
                        float swarmW = u.holoSwarmWeight * contentFade;
                        if (swarmW > 0.01 && p.y > -0.54 && p.y < 0.86 && abs(p.x) < 0.90) {
                            float2 netCenter = float2(0.0, 0.14);
                            float2 q = (p - netCenter) * float2(1.0, 1.0);
                            // Central honey-gold coordinator star
                            float hubStar = fourPointStarMask(q * float2(2.3, 1.0), 0.24 + 0.03 * sin(u.time * 3.0));
                            accumRGB += float3(1.00, 0.88, 0.42) * (hubStar * 0.72 * swarmW);
                            accumA = saturate(accumA + hubStar * 0.46 * swarmW);

                            float activeNodes = clamp(u.swarmNodeCount, 2.0, 6.0);
                            for (int n = 0; n < 6; n++) {
                                float ang = float(n) * 1.0471975 + u.time * 0.28;
                                float2 nodeP = netCenter + float2(cos(ang) * 0.56, sin(ang) * 0.42);
                                // Constellation link line from hub to node with traveling data-packet pulse
                                float2 seg = nodeP - netCenter;
                                float segLen2 = max(0.0001, dot(seg, seg));
                                float proj = clamp(dot(p - netCenter, seg) / segLen2, 0.0, 1.0);
                                float2 closest = netCenter + seg * proj;
                                float lineD = length((p - closest) * float2(1.0, 2.1));
                                float isLit = (float(n) < activeNodes) ? 1.0 : 0.28;
                                float packet = exp(-pow((proj - fract(u.time * 0.65 + float(n) * 0.17)) / 0.14, 2.0));
                                float lineGlow = smoothstep(0.032, 0.006, lineD) * (0.24 + 0.46 * packet) * isLit * swarmW;
                                float3 nodeCol = (n % 3 == 0)
                                    ? float3(1.00, 0.86, 0.40)
                                    : ((n % 3 == 1) ? float3(0.46, 0.95, 1.00) : float3(0.98, 0.66, 0.94));
                                accumRGB += nodeCol * lineGlow;
                                accumA = saturate(accumA + lineGlow * 0.34);

                                float nd = length((p - nodeP) * float2(1.0, 2.15));
                                float nodeCore = smoothstep(0.115, 0.038, nd) * isLit * swarmW;
                                float nodeRing = smoothstep(0.035, 0.008, abs(nd - 0.135)) * isLit * swarmW * 0.55;
                                accumRGB += mix(nodeCol, float3(1.0), nodeCore * 0.45) * (nodeCore * 0.65 + nodeRing);
                                accumA = saturate(accumA + (nodeCore * 0.45 + nodeRing * 0.35));
                            }
                        }

                        // --- Mode E (`boostOverdrive`): Prismatic Twin-Prism & High-Tempo Harmonic Wave (`/boost`) ---
                        float boostW = u.holoBoostWeight * contentFade;
                        if (boostW > 0.01 && p.y > -0.54 && p.y < 0.86 && abs(p.x) < 0.90) {
                            // Counter-rotating twin star-prism reticle on the right half
                            float2 bp = (p - float2(0.42, 0.15)) * float2(2.35, 1.0);
                            float ca = cos(u.time * 1.45), sa = sin(u.time * 1.45);
                            float2 rotP = float2(bp.x * ca - bp.y * sa, bp.x * sa + bp.y * ca);
                            float outerR = smoothstep(0.042, 0.010, abs(length(bp) - (0.50 + 0.04 * sin(u.time * 3.8))));
                            float innerR = smoothstep(0.036, 0.008, abs(length(bp) - 0.30));
                            float starA = fourPointStarMask(bp, 0.38 + 0.04 * sin(u.time * 4.2));
                            float starB = fourPointStarMask(rotP, 0.28);
                            float3 prismCol = mix(float3(0.42, 0.96, 1.00), float3(1.00, 0.88, 0.40), saturate(starA * 0.65 + starB * 0.5));
                            float prismA = (outerR * 0.45 + innerR * 0.38 + max(starA, starB * 0.85) * 0.72) * boostW;
                            accumRGB += prismCol * prismA;
                            accumA = saturate(accumA + prismA * 0.48);

                            // Dual high-tempo turbo harmonic waves sweeping across left side
                            if (p.x < 0.08 && p.x > -0.84) {
                                float w1Y = 0.14 + sin(p.x * 11.5 - u.time * 7.2) * 0.26;
                                float w2Y = 0.14 + cos(p.x * 9.0 - u.time * 5.6 + 1.2) * 0.20;
                                float g1 = exp(-abs(p.y - w1Y) * 15.0) * 0.62 * boostW;
                                float g2 = exp(-abs(p.y - w2Y) * 15.0) * 0.50 * boostW;
                                accumRGB += float3(0.44, 0.96, 1.00) * g1 + float3(1.00, 0.86, 0.42) * g2;
                                accumA = saturate(accumA + (g1 + g2) * 0.44);
                            }
                        }

                        // --- Mode F (`planBlueprint`): Structured Sapphire Blueprint Checklist HUD (`/plan`) ---
                        float planW = u.holoPlanWeight * contentFade;
                        if (planW > 0.01 && p.y > -0.54 && p.y < 0.86 && abs(p.x) < 0.88) {
                            for (int row = 0; row < 4; row++) {
                                float ry = -0.34 + float(row) * 0.32;
                                // Left circular step node
                                float nd = length((p - float2(-0.68, ry)) * float2(1.0, 2.2));
                                float isDone = (row < 2) ? 1.0 : 0.0;
                                float isCur = (row == 2) ? 1.0 : 0.0;
                                float pulse = isCur * (0.72 + 0.28 * sin(u.time * 3.4));
                                float dotA = smoothstep(0.085, 0.032, nd) * (0.45 + 0.55 * max(isDone, pulse)) * planW;
                                float3 rowCol = isDone > 0.5
                                    ? float3(0.44, 0.96, 0.82)
                                    : (isCur > 0.5 ? float3(1.00, 0.88, 0.52) : float3(0.68, 0.84, 1.00));
                                accumRGB += rowCol * dotA;
                                accumA = saturate(accumA + dotA * 0.46);

                                // Horizontal step bar
                                float bBand = smoothstep(0.075, 0.024, abs(p.y - ry));
                                float bLen = (row == 0) ? 1.10 : ((row == 1) ? 0.92 : ((row == 2) ? 1.22 : 0.78));
                                float inBar = smoothstep(-0.54, -0.50, p.x) * smoothstep(-0.52 + bLen, -0.56 + bLen, p.x);
                                float barA = bBand * inBar * (0.30 + 0.26 * max(isDone, pulse)) * planW;
                                accumRGB += rowCol * barA;
                                accumA = saturate(accumA + barA * 0.38);
                            }
                            // Gentle sapphire blueprint scanner bar
                            float scanY = -0.36 + fract(u.time * 0.28) * 1.12;
                            float scanGlow = exp(-pow((p.y - scanY) / 0.09, 2.0)) * 0.14 * planW;
                            accumRGB += float3(0.64, 0.88, 1.00) * scanGlow;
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

            // 10. Ambient Cozy Latte Steam Wisps
            float steamOriginX = 0.858;
            float steamOriginY = 0.744;
            if (abs(uv.x - steamOriginX) < 0.075 && uv.y > (steamOriginY - 0.23) && uv.y < steamOriginY + 0.004) {
                float hNorm = saturate((steamOriginY - uv.y) / 0.225);
                float env = smoothstep(0.0, 0.16, hNorm) * pow(1.0 - hNorm, 1.55);

                float scroll1 = hNorm * 4.2 - u.time * 0.78;
                float center1 = (steamOriginX - 0.006) + sin(scroll1) * (0.006 + hNorm * 0.014);
                float width1  = 0.010 + hNorm * 0.016;
                float wisp1   = exp(-pow((uv.x - center1) / width1, 2.0)) * (0.68 + 0.32 * sin(scroll1 * 0.7 + 1.1));

                float scroll2 = hNorm * 4.8 - u.time * 0.62 + 2.3;
                float center2 = (steamOriginX + 0.008) + cos(scroll2) * (0.005 + hNorm * 0.013);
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

            // 11. Multi-Agent & Multi-Session Constellation Cat-Star Wisps (up to 6 zero-cost early-out slots!)
            baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp0X, u.wisp0Y), u.wisp0Alpha, u.wisp0Kind, u.time);
            baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp1X, u.wisp1Y), u.wisp1Alpha, u.wisp1Kind, u.time);
            baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp2X, u.wisp2Y), u.wisp2Alpha, u.wisp2Kind, u.time);
            baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp3X, u.wisp3Y), u.wisp3Alpha, u.wisp3Kind, u.time);
            baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp4X, u.wisp4Y), u.wisp4Alpha, u.wisp4Kind, u.time);
            baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp5X, u.wisp5Y), u.wisp5Alpha, u.wisp5Kind, u.time);

            if (baseCol.a < 0.002) {
                return float4(0.0);
            }
            return baseCol;
        }
        """#
    }
}
