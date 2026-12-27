import AppKit
import Foundation

public enum SpriteName: String, CaseIterable {
    case idle = "hakimi_idle"
    case blink = "hakimi_blink"
    case tapLeft = "hakimi_tap_left"
    case tapRight = "hakimi_tap_right"
    case pout = "hakimi_pout"
    case tail = "hakimi_tail"
    case happy = "hakimi_happy"
    case starry = "hakimi_starry"
    case focus = "hakimi_focus"
    case wink = "hakimi_wink"
    case shy = "hakimi_shy"
    case gentle = "hakimi_gentle"
    case ponder = "hakimi_ponder"
    case yawn = "hakimi_yawn"
    case lick = "hakimi_lick"
    case surprised = "hakimi_surprised"
}

/// True multi-layer Live2D facial & ear decomposition parts extracted from the master sprite for 60-120 FPS detached kinematics.
public enum Live2DLayerAsset: String, CaseIterable {
    case bodyNoEars = "hakimi_layer_body_no_ears"
    case earLeft = "hakimi_layer_ear_left"
    case earRight = "hakimi_layer_ear_right"
    case ahoge = "hakimi_layer_ahoge"
    case irises = "hakimi_layer_irises"
    case scleraPlate = "hakimi_layer_sclera_plate"
    case rigMasks = "hakimi_layer_rig_masks"
    case eyelidSkin = "hakimi_layer_eyelid_skin"
    case upperLash = "hakimi_layer_upper_lash"
    case accSwarm = "hakimi_layer_acc_swarm"
    case accBoost = "hakimi_layer_acc_boost"
}

/// Continuous Live2D facial-rig target parameters enabling smooth micro-expression morphing (brows, lids, pupils, smirk, ears).
public struct ExpressionRigParameters: Equatable {
    public var upperLidDropL: Float = 0.0   // 0 = full open, 0.45 = half-lidded smug/lazy, 0.85 = drowsy
    public var upperLidDropR: Float = 0.0
    public var lowerLidLiftL: Float = 0.0   // 0 = neutral, 0.35 = soft smug/smiling cheek squint
    public var lowerLidLiftR: Float = 0.0
    public var lidSlantL: Float = 0.0       // -1 = soft sleepy/shy droop, +1 = sharp smug/focused inward slant
    public var lidSlantR: Float = 0.0
    public var browLiftL: Float = 0.0       // -1 = furrowed down, +1 = raised high
    public var browLiftR: Float = 0.0
    public var browTiltL: Float = 0.0       // -1 = soft worried/shy outer droop, +1 = teasing/determined inward tilt
    public var browTiltR: Float = 0.0
    public var pupilScale: Float = 1.0      // 0.90 = crisp focused, 1.12 = dilated starry awe/affection
    public var mouthSmirk: Float = 0.0      // -1 = slight frown, +1 = sly asymmetric corner smirk (`嘴角微勾`)
    public var earAngleBiasL: Float = 0.0   // signed earLift radians: + = perked upright/forward, - = flattened airplane ear
    public var earAngleBiasR: Float = 0.0   // signed earLift radians: + = perked upright/forward, - = flattened airplane ear

    public init(
        upperLidDropL: Float = 0.0,
        upperLidDropR: Float = 0.0,
        lowerLidLiftL: Float = 0.0,
        lowerLidLiftR: Float = 0.0,
        lidSlantL: Float = 0.0,
        lidSlantR: Float = 0.0,
        browLiftL: Float = 0.0,
        browLiftR: Float = 0.0,
        browTiltL: Float = 0.0,
        browTiltR: Float = 0.0,
        pupilScale: Float = 1.0,
        mouthSmirk: Float = 0.0,
        earAngleBiasL: Float = 0.0,
        earAngleBiasR: Float = 0.0
    ) {
        self.upperLidDropL = upperLidDropL
        self.upperLidDropR = upperLidDropR
        self.lowerLidLiftL = lowerLidLiftL
        self.lowerLidLiftR = lowerLidLiftR
        self.lidSlantL = lidSlantL
        self.lidSlantR = lidSlantR
        self.browLiftL = browLiftL
        self.browLiftR = browLiftR
        self.browTiltL = browTiltL
        self.browTiltR = browTiltR
        self.pupilScale = pupilScale
        self.mouthSmirk = mouthSmirk
        self.earAngleBiasL = earAngleBiasL
        self.earAngleBiasR = earAngleBiasR
    }
}

public enum FacialExpression: String, CaseIterable, Equatable, Identifiable {
    case neutral      // Bright heterochromia eyes + `:3` smile (`hakimi_idle`)
    case cozyPeace    // Serene peaceful closed-eye cat smile `◡ ω ◡` (`hakimi_blink`)
    case happySmile   // Joyful crescent `^ ◡ ^` cat-fang laugh (`hakimi_happy`)
    case playfulWink  // Cheerful wink + tiny pink tongue blep `> ڡ ◕` (`hakimi_wink`)
    case starryAwe    // Bright gleaming heterochromia eyes + joyful cat-fang grin (`hakimi_starry`)
    case curiousFocus // Keenly focused code-reading gaze + tiny `'o'` mouth (`hakimi_focus`)
    case shyBlush     // Bashful rosy cheeks + wavy `~` mouth (`hakimi_shy`)
    case pout         // Tsundere puffed-cheek chin-rest pout (`hakimi_pout`)
    case halfLidded   // Soft cozy half-lidded kitten look (`呆萌眯眼`)
    case smugTease    // Playful upbeat proud smile (`开心小得意`)
    case drowsyFight  // Heavy drooping eyelids fighting sleep (`犯困眼皮打架`)
    case gentleSmile  // Warm everyday open-eye smiling lower-lid look (`温柔浅笑`)
    case curiousPonder // Cute inquisitive upward-right pondering glance (`呆萌思考`)
    case sleepyYawn   // Adorable scrunched sleepy yawn with tiny yawn teardrops (`软萌打哈欠`)
    case tastyLick    // Sparkling eager eyes gazing at latte + cute pink tongue lick (`嘴馋舔嘴`)
    case softSurprised // Wide-eyed innocent wonder & dainty `'o'` surprise (`呆萌惊叹`)

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .neutral: return "日常元气"
        case .cozyPeace: return "宁静眯眼"
        case .happySmile: return "开心弯眼笑"
        case .playfulWink: return "俏皮眨眼"
        case .starryAwe: return "亮晶晶自豪"
        case .curiousFocus: return "好奇盯屏"
        case .shyBlush: return "害羞脸红"
        case .pout: return "软糯鼓脸"
        case .halfLidded: return "呆萌眯眼"
        case .smugTease: return "开心小得意"
        case .drowsyFight: return "犯困眼皮打架"
        case .gentleSmile: return "温柔浅笑"
        case .curiousPonder: return "呆萌思考"
        case .sleepyYawn: return "软萌打哈欠"
        case .tastyLick: return "嘴馋舔嘴"
        case .softSurprised: return "呆萌惊叹"
        }
    }

    public var spriteName: SpriteName {
        switch self {
        case .neutral, .halfLidded, .smugTease, .drowsyFight: return .idle
        case .cozyPeace: return .blink
        case .happySmile: return .happy
        case .playfulWink: return .wink
        case .starryAwe: return .starry
        case .curiousFocus: return .focus
        case .shyBlush: return .shy
        case .pout: return .pout
        case .gentleSmile: return .gentle
        case .curiousPonder: return .ponder
        case .sleepyYawn: return .yawn
        case .tastyLick: return .lick
        case .softSurprised: return .surprised
        }
    }

    /// True when this expression shares `hakimi_idle` eyes so our clipped-iris & continuous eyelid/brow rig morphs directly with zero blink-pop!
    public var usesParametricOpenEyeRig: Bool {
        switch self {
        case .neutral, .halfLidded, .smugTease, .drowsyFight:
            return true
        case .cozyPeace, .happySmile, .playfulWink, .starryAwe, .curiousFocus, .shyBlush, .pout,
             .gentleSmile, .curiousPonder, .sleepyYawn, .tastyLick, .softSurprised:
            return false
        }
    }

    /// True when two expressions share the exact same base illustration plate (`hakimi_idle`), allowing seamless real-time parametric morphing without a blink-bridge!
    public func morphsDirectly(to other: FacialExpression) -> Bool {
        usesParametricOpenEyeRig && other.usesParametricOpenEyeRig
    }

    public var isLeftEyeClosed: Bool {
        switch self {
        case .cozyPeace, .happySmile, .playfulWink, .sleepyYawn:
            return true
        case .neutral, .starryAwe, .curiousFocus, .shyBlush, .pout, .halfLidded, .smugTease, .drowsyFight,
             .gentleSmile, .curiousPonder, .tastyLick, .softSurprised:
            return false
        }
    }

    public var isRightEyeClosed: Bool {
        switch self {
        case .cozyPeace, .happySmile, .sleepyYawn:
            return true
        case .neutral, .playfulWink, .starryAwe, .curiousFocus, .shyBlush, .pout, .halfLidded, .smugTease, .drowsyFight,
             .gentleSmile, .curiousPonder, .tastyLick, .softSurprised:
            return false
        }
    }

    public var usesSmileLashPlane: Bool {
        self == .happySmile || self == .playfulWink || self == .gentleSmile || self == .tastyLick
    }

    public var rigParameters: ExpressionRigParameters {
        switch self {
        case .neutral:
            return ExpressionRigParameters()
        case .cozyPeace:
            return ExpressionRigParameters(
                browLiftL: -0.20, browLiftR: -0.20, browTiltL: -0.22, browTiltR: -0.22,
                earAngleBiasL: -0.11, earAngleBiasR: -0.11
            )
        case .happySmile:
            return ExpressionRigParameters(
                browLiftL: 0.35, browLiftR: 0.35,
                mouthSmirk: 0.35,
                earAngleBiasL: 0.07, earAngleBiasR: 0.07
            )
        case .playfulWink:
            return ExpressionRigParameters(
                browLiftL: -0.15, browLiftR: 0.45, browTiltR: 0.30,
                pupilScale: 1.06, mouthSmirk: 0.45,
                earAngleBiasL: -0.06, earAngleBiasR: 0.10
            )
        case .starryAwe:
            return ExpressionRigParameters(
                browLiftL: 0.55, browLiftR: 0.55,
                pupilScale: 1.13, mouthSmirk: 0.30,
                earAngleBiasL: 0.12, earAngleBiasR: 0.12
            )
        case .curiousFocus:
            return ExpressionRigParameters(
                browLiftL: -0.22, browLiftR: -0.14, browTiltL: 0.32, browTiltR: 0.25,
                pupilScale: 0.93,
                earAngleBiasL: 0.12, earAngleBiasR: 0.12
            )
        case .shyBlush:
            return ExpressionRigParameters(
                browLiftL: 0.22, browLiftR: 0.22, browTiltL: -0.65, browTiltR: -0.65,
                pupilScale: 1.07,
                earAngleBiasL: -0.19, earAngleBiasR: -0.19
            )
        case .pout:
            return ExpressionRigParameters(
                browLiftL: -0.40, browLiftR: -0.40, browTiltL: 0.55, browTiltR: 0.55,
                earAngleBiasL: -0.21, earAngleBiasR: -0.21
            )
        case .halfLidded:
            // Soft cozy drowsy-cute half-lid (`呆萌眯眼`) — gentle relaxed eyelids without sharp contempt glare!
            return ExpressionRigParameters(
                upperLidDropL: 0.38, upperLidDropR: 0.38,
                lowerLidLiftL: 0.16, lowerLidLiftR: 0.16,
                lidSlantL: -0.05, lidSlantR: -0.05,
                browLiftL: -0.15, browLiftR: -0.15, browTiltL: -0.12, browTiltR: -0.12,
                pupilScale: 1.00, mouthSmirk: 0.05,
                earAngleBiasL: -0.12, earAngleBiasR: -0.08
            )
        case .smugTease:
            // Playful cheerful proud smile (`开心小得意`) — upbeat brow lift + bright warm smile without scheming slant!
            return ExpressionRigParameters(
                upperLidDropL: 0.16, upperLidDropR: 0.04,
                lowerLidLiftL: 0.24, lowerLidLiftR: 0.20,
                lidSlantL: 0.0, lidSlantR: 0.0,
                browLiftL: -0.08, browLiftR: 0.56, browTiltL: 0.05, browTiltR: 0.15,
                pupilScale: 1.05, mouthSmirk: 0.52,
                earAngleBiasL: 0.06, earAngleBiasR: 0.11
            )
        case .drowsyFight:
            // Soft cute sleepy eyelids (`犯困眼皮打架`) — capped below creepy slit & paired with downward iris follow!
            return ExpressionRigParameters(
                upperLidDropL: 0.46, upperLidDropR: 0.48,
                lowerLidLiftL: 0.06, lowerLidLiftR: 0.06,
                lidSlantL: -0.20, lidSlantR: -0.20,
                browLiftL: -0.16, browLiftR: -0.16, browTiltL: -0.40, browTiltR: -0.40,
                pupilScale: 1.04, mouthSmirk: 0.0,
                earAngleBiasL: -0.32, earAngleBiasR: -0.32
            )
        case .gentleSmile:
            return ExpressionRigParameters(
                browLiftL: 0.18, browLiftR: 0.18,
                pupilScale: 1.04,
                earAngleBiasL: 0.05, earAngleBiasR: 0.05
            )
        case .curiousPonder:
            return ExpressionRigParameters(
                browLiftL: -0.05, browLiftR: 0.30,
                earAngleBiasL: 0.11, earAngleBiasR: 0.03
            )
        case .sleepyYawn:
            return ExpressionRigParameters(
                browLiftL: -0.22, browLiftR: -0.22, browTiltL: -0.40, browTiltR: -0.40,
                earAngleBiasL: -0.21, earAngleBiasR: -0.21
            )
        case .tastyLick:
            return ExpressionRigParameters(
                browLiftL: 0.28, browLiftR: 0.28,
                pupilScale: 1.08,
                earAngleBiasL: 0.10, earAngleBiasR: 0.10
            )
        case .softSurprised:
            return ExpressionRigParameters(
                browLiftL: 0.50, browLiftR: 0.50,
                pupilScale: 0.96,
                earAngleBiasL: 0.15, earAngleBiasR: 0.15
            )
        }
    }

    /// How long the change into this face takes: startled is a snap, sleepy is a slow droop.
    public var switchDuration: Float {
        switch self {
        case .softSurprised: return 0.17
        case .pout: return 0.24
        case .happySmile, .playfulWink: return 0.32
        case .cozyPeace, .sleepyYawn, .drowsyFight: return 0.55
        default: return 0.28
        }
    }

    /// Head movement during the change (negative = up).
    public var switchNod: Float {
        switch self {
        case .softSurprised: return -0.0030
        case .happySmile, .playfulWink: return -0.0020
        case .cozyPeace, .sleepyYawn, .drowsyFight: return 0.0016
        default: return 0.0005
        }
    }

    /// How far the mouth springs past its final size.
    public var switchMouthOvershoot: Float {
        switch self {
        case .happySmile, .playfulWink, .softSurprised: return 0.14
        default: return 0.02
        }
    }

    public var emotionHeadTiltBias: Float {
        switch self {
        case .happySmile: return 0.028
        case .gentleSmile: return 0.022
        case .playfulWink: return 0.036
        case .tastyLick: return 0.032
        case .curiousPonder: return 0.044
        case .cozyPeace: return 0.024
        case .sleepyYawn: return 0.032
        case .shyBlush: return -0.042
        case .halfLidded: return -0.024
        case .smugTease: return 0.036
        case .drowsyFight: return 0.035
        case .softSurprised: return -0.016
        case .neutral, .starryAwe, .curiousFocus, .pout: return 0.0
        }
    }

    public var emotionHeadLift: Float {
        switch self {
        case .happySmile: return 0.0018
        case .gentleSmile: return 0.0014
        case .playfulWink: return 0.0020
        case .tastyLick: return 0.0018
        case .starryAwe: return 0.0022
        case .softSurprised: return 0.0028
        case .smugTease: return 0.0024
        case .curiousPonder: return 0.0005
        case .curiousFocus: return -0.0012
        case .cozyPeace: return -0.0014
        case .shyBlush: return -0.0016
        case .halfLidded: return -0.0010
        case .sleepyYawn: return -0.0020
        case .drowsyFight: return -0.0024
        case .pout: return -0.0018
        case .neutral: return 0.0
        }
    }

    public var targetCheekWarmth: Float {
        switch self {
        case .shyBlush: return 0.88
        case .happySmile, .playfulWink: return 0.58
        case .tastyLick: return 0.50
        case .starryAwe, .cozyPeace, .gentleSmile: return 0.45
        case .sleepyYawn: return 0.42
        case .pout: return 0.50
        case .smugTease: return 0.34
        case .softSurprised: return 0.30
        case .drowsyFight: return 0.28
        case .curiousFocus, .curiousPonder: return 0.26
        case .halfLidded: return 0.22
        case .neutral: return 0.24
        }
    }
}

@MainActor
public enum SpriteCatalog {
    private static var cache: [String: NSImage] = [:]

    public static func image(for sprite: SpriteName) -> NSImage? {
        loadNamed(sprite.rawValue)
    }

    public static func image(for layer: Live2DLayerAsset) -> NSImage? {
        loadNamed(layer.rawValue)
    }

    private static func loadNamed(_ resourceName: String) -> NSImage? {
        if let cached = cache[resourceName] {
            return cached
        }
        // Short-circuit Bundle.main first so packaged `.app` bundles never evaluate `Bundle.module` on end-user Macs.
        if let mainURL = Bundle.main.url(forResource: resourceName, withExtension: "png"),
           let img = NSImage(contentsOf: mainURL) {
            cache[resourceName] = img
            return img
        }
        if let moduleURL = Bundle.module.url(forResource: resourceName, withExtension: "png"),
           let img = NSImage(contentsOf: moduleURL) {
            cache[resourceName] = img
            return img
        }
        return nil
    }
}
