import Foundation
import simd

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
