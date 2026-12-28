import AppKit
import Metal
import MetalKit
import simd
import SwiftUI

struct TailVertex {
    var position: SIMD2<Float> // Metal NDC [-1, 1] x [-1, 1]
    var uv: SIMD2<Float>       // Texture UV [0, 1] x [0, 1]
}

struct DetachedPartUniforms {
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

struct CharacterUniforms {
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
        enum IdleSoulMood {
            case cursorFollow
            case gazeAtWarmMug
            case softLeftDaydream
            case softRightDaydream
        }

        let device: MTLDevice?
        let commandQueue: MTLCommandQueue?
        var tailPipeline: MTLRenderPipelineState?
        var detachedPartPipeline: MTLRenderPipelineState?
        var charPipeline: MTLRenderPipelineState?
        var samplerState: MTLSamplerState?
        var textures: [SpriteName: MTLTexture] = [:]
        var earStrippedTextures: [SpriteName: MTLTexture] = [:]
        var layerTextures: [Live2DLayerAsset: MTLTexture] = [:]
        weak var hostedView: MTKView?

        var baseMoodPose: SpriteName = .idle
        var aiMode: AIChoreographyMode = .none
        var holoMode: HoloScreenMode = .hidden
        var holoOpenPos: Float = 0
        var holoOpenVel: Float = 0
        var holoFileBlend: Float = 1.0
        var holoAnalysisBlend: Float = 0.0
        var holoTerminalBlend: Float = 0.0
        var holoSwarmBlend: Float = 0.0
        var holoBoostBlend: Float = 0.0
        var holoPlanBlend: Float = 0.0
        var holoSuccessRemaining: Float = 0.0
        var holoGlitchRemaining: Float = 0.0

        var targetWorkMode: AntigravityWorkMode = .normal
        var targetSwarmNodeCount: Int = 0
        var targetConcurrentSessions: Int = 0
        var targetIsAwaitingUser: Bool = false
        var modeSwarmPos: Float = 0.0
        var modeBoostPos: Float = 0.0
        var modeGoalPos: Float = 0.0
        var modeAwaitingPos: Float = 0.0
        // Zero-crossfade elastic drop-in spring kinematics for bespoke skull-locked Mode Accessories (Swarm Commander Cap & Boost Goggles)
        var accSwarmPos: Float = 0.0
        var accSwarmVel: Float = 0.0
        var accBoostPos: Float = 0.0
        var accBoostVel: Float = 0.0

        var targetNightAmbient: Float = 0.0
        var nightAmbientPos: Float = 0.0
        var targetDrinkFill: Float = 1.0
        var drinkFillPos: Float = 1.0
        var targetChamomileBlend: Float = 0.0
        var chamomileBlendPos: Float = 0.0

        struct LiveWispSlot {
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
        var wispSlots: [LiveWispSlot] = []
        static let hairclipAnchor = SIMD2<Float>(0.699, 0.252)
        var aiCustomLook: SIMD2<Float>?
        var aiCustomHeadTilt: Float?
        var aiTailMoodSpeed: Float = 1.0

        var microExpressionPose: SpriteName?
        var microExpressionRemaining: Float = 0
        var cozySquintRemaining: Float = 0
        var cozySquintTotal: Float = 0.75

        // Zero-Overlap Blink-Bridge Live2D Facial Rig (strictly ONE crisp 100%-opaque expression & pose on every frame!)
        var contextExpression: FacialExpression = .neutral
        var flashExpression: FacialExpression?
        var flashExpressionRemaining: Float = 0
        var idleMicroExpression: FacialExpression?
        var idleMicroExpressionRemaining: Float = 0
        var speechTalkRemaining: Float = 0
        var speechTalkTotal: Float = 1.8

        var committedFace: FacialExpression = .neutral
        var transitionFromFace: FacialExpression = .neutral
        var pendingFace: FacialExpression?
        var faceSwitchProgress: Float = 1.0
        var faceSwitchDuration: Float = 0.34
        /// A failure startles her first; the pout (and its cheek-rest pose) follows once this runs out.
        static let startleDuration: Float = 0.65
        var startleRemaining: Float = 0
        let faceSwitchApex: Float = 0.40

        var cheekWarmthPos: Float = 0.10
        var emotionHeadLiftPos: Float = 0.0

        // Independent Per-Hand Artist Typing & Anti-Twitch High-Frequency Cadence Timers
        var handPressHoldL: Float = 0
        var handPressHoldR: Float = 0
        var handLiftGapL: Float = 0
        var handLiftGapR: Float = 0
        var lastLiftCycleStartL: Float = -10.0
        var lastLiftCycleStartR: Float = -10.0
        var typingHoldRemaining: Float = 0
        var displayedPose: SpriteName = .idle
        var lastTapTimeL: Float = -10.0
        var lastTapTimeR: Float = -10.0
        var petStrokeBiasX: Float = 0
        var petStrokeHold: Float = 0

        var hasDetachedEarAssets: Bool {
            layerTextures[.bodyNoEars] != nil
                && layerTextures[.earLeft] != nil
                && layerTextures[.earRight] != nil
                && layerTextures[.ahoge] != nil
                && detachedPartPipeline != nil
        }

        // Smooth 2.5D Head Yaw / Pitch & Continuous Live2D Parametric Micro-Expression Rig State
        var headYawPos: Float = 0
        var headPitchPos: Float = 0
        var rigUpperLidL: Float = 0
        var rigUpperLidR: Float = 0
        var rigLowerLidL: Float = 0
        var rigLowerLidR: Float = 0
        var rigLidSlantL: Float = 0
        var rigLidSlantR: Float = 0
        var rigBrowLiftL: Float = 0
        var rigBrowLiftR: Float = 0
        var rigBrowTiltL: Float = 0
        var rigBrowTiltR: Float = 0
        var rigPupilScale: Float = 1.0
        var rigMouthSmirk: Float = 0
        var earBaseAngleL: Float = 0
        var earBaseAngleR: Float = 0
        var ahogeAnglePos: Float = 0
        var ahogeAngleVel: Float = 0
        var cursorProximityPos: Float = 0

        var lastFrameTimestamp: CFTimeInterval = CACurrentMediaTime()
        var elapsedTime: Float = 0

        // Autonomous Idle Soul (serene, low-distraction desk companion presence + rich natural daily expressions!)
        var idleSoulMood: IdleSoulMood = .cursorFollow
        var idleSoulCountdown: Float = 18.0
        var nextDailyExprCountdown: Float = 14.0
        var prevMouseLocation: NSPoint = NSEvent.mouseLocation
        var timeSinceMouseMoved: Float = 0

        // Over-damped Gaze Spring (soft feline eye tracking, never jittery)
        var lookPos = SIMD2<Float>(0, 0)
        var lookVel = SIMD2<Float>(0, 0)

        // Smooth Typing Groove [0, 1], External Media Rhythm Groove [0, 1], Drop Anticipation & Signature Motion Rig
        var typingGroove: Float = 0
        var isMusicGrooving: Bool = false
        var musicGrooveBlend: Float = 0
        var musicBeatEarCountdown: Float = 1.18
        var musicBarCounter: Int = 0

        var isDropHovering: Bool = false
        var dropHoverBlend: Float = 0
        var fpsSyncCountdown: Float = 1.0

        var activeSignatureMotion: SignatureMotionKind?
        var signatureNeckBlend: Float = 0
        /// On-screen sprite width in points.
        var spriteWidth: Float = 222
        var signatureElapsed: Float = 0
        var signatureBeatStage: Int = 0
        var signatureVerticalOffsetPos: Float = 0

        // Critically-Damped Head Tilt Spring (single unified smooth angle — ZERO instantaneous jumps!)
        var headAnglePos: Float = 0
        var headAngleVel: Float = 0
        var targetHandLean: Float = 0

        // Soft Poke Impulse Spring
        var pokeTiltPos: Float = 0
        var pokeTiltVel: Float = 0

        // Continuous Cushioned Key-Press Dip Spring (ZERO `pressPosY *= ...` teleports!)
        var pressPosY: Float = 0
        var pressVelY: Float = 0
        var ahogeWhipPosY: Float = 0
        var ahogeWhipVelY: Float = 0

        // Secondary Silk Pendulum for Hair & Ahoge
        var pendulumPos: Float = 0
        var pendulumVel: Float = 0

        // Smooth Spring-Driven Wrist Cushions & 2.5D Elastic Lively Cat Ears (`先下探 → 欻收回 → duang~duang~` + 倾听立耳 + 飞机耳)
        var strikeL: Float = 0
        var strikeVelL: Float = 0
        var strikeR: Float = 0
        var strikeVelR: Float = 0
        var earPosL: Float = 0
        var earVelL: Float = 0
        var earPosR: Float = 0
        var earVelR: Float = 0
        var earFlickAgeL: Float = -1.0       // < 0 = inactive; >= 0 advances through 0.84s dip -> snap -> duang~duang~ curve!
        var earFlickAgeR: Float = -1.0
        var earFlickDelayL: Float = 0.0      // Slight natural stagger (~55ms) on dual-ear flutter!
        var earFlickDelayR: Float = 0.0
        var earFlickGainL: Float = 1.0
        var earFlickGainR: Float = 1.0
        var flashEarPosture: EarPosture = .neutral
        var flashEarPostureRemaining: Float = 0.0
        var flickAfterPostureEnds: Bool = false
        var earListenBlend: Float = 0.0      // Smooth [0, 1] blend for `listeningForward` (耳朵立起来向前倾听)
        var earAirplaneBlend: Float = 0.0    // Smooth [0, 1] blend for `airplaneBack` (耳朵往后压可爱飞机耳)
        var smartHairHoverL: Float = 0.0     // Real-kitten "聪明毛" unilateral left ear-tip proximity 3D dodge [0, 1]
        var smartHairHoverR: Float = 0.0     // Real-kitten "聪明毛" unilateral right ear-tip proximity 3D dodge [0, 1]
        var smartHairTwitchL: Float = 0.0    // Subtle nervous reflex micro-duck when teasing left "聪明毛"
        var smartHairTwitchR: Float = 0.0    // Subtle nervous reflex micro-duck when teasing right "聪明毛"
        var wasGrazingEarTipL: Bool = false
        var wasGrazingEarTipR: Bool = false
        var earTipTriggerCooldownL: Float = 0.0
        var earTipTriggerCooldownR: Float = 0.0
        var nextEarTwitchCountdown: Float = 10.0

        var keyGlow: Float = 0

        // Hypnotic, Tranquil Feline S-Curve Tail State + Pre-Allocated Zero-Heap Vertex Buffer
        var tailPhase: Float = 0
        var tailAmp: Float = 0.115
        var tailTickleBoost: Float = 0
        var tailVertsBuffer: [TailVertex] = []

        // Adaptive ProMotion 60/120 FPS Governor & 30Hz WindowServer Cursor Sampler (huge idle CPU savings while keeping >=60 FPS!)
        var activeBoostRemaining: Float = 1.6
        var userInteractionRemaining: Float = 0
        var mousePollAccum: Float = 0.04
        var cachedMouseDist: Float = 9999.0
        var cachedTargetProximity: Float = 0.0
        var cachedTargetSmartHoverL: Float = 0.0
        var cachedTargetSmartHoverR: Float = 0.0
        var cachedCursorDelta = SIMD2<Float>(0, 0)

        // Natural Relaxed Eyelid Blink State Machine
        var nextBlinkCountdown: Float = 5.2
        var blinkProgress: Float = -1.0
        var pendingDoubleBlink: Bool = false

        static let tailSegments = 18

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

        func noteUserInteraction() {
            userInteractionRemaining = 1.5
            ensureHighRefreshFPS()
        }

        func syncOptimalDisplayFPS(_ view: MTKView? = nil) {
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

        func ensureHighRefreshFPS(_ view: MTKView? = nil) {
            activeBoostRemaining = max(activeBoostRemaining, 1.5)
            syncOptimalDisplayFPS(view)
        }

        func attach(to view: MTKView) {
            self.hostedView = view
            ensureHighRefreshFPS(view)
        }

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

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
    }
}
