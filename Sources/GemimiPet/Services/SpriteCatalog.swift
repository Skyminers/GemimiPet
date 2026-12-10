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
    public var earAngleBiasL: Float = 0.0   // radians: + = flattened airplane ear, - = alert perked up
    public var earAngleBiasR: Float = 0.0   // radians: - = flattened airplane ear, + = alert perked up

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
    case halfLidded   // Cool half-lidded deadpan / lazy side-eye (`半眯嫌弃`)
    case smugTease    // Asymmetric sly raised eyebrow + corner smirk (`得意挑眉·嘴角微勾`)
    case drowsyFight  // Heavy drooping eyelids fighting sleep (`犯困眼皮打架`)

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
        case .pout: return "傲娇鼓脸"
        case .halfLidded: return "半眯嫌弃"
        case .smugTease: return "得意挑眉"
        case .drowsyFight: return "犯困眼皮打架"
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
        }
    }

    /// True when this expression shares `hakimi_idle` eyes so our clipped-iris & continuous eyelid/brow rig morphs directly with zero blink-pop!
    public var usesParametricOpenEyeRig: Bool {
        switch self {
        case .neutral, .halfLidded, .smugTease, .drowsyFight:
            return true
        case .cozyPeace, .happySmile, .playfulWink, .starryAwe, .curiousFocus, .shyBlush, .pout:
            return false
        }
    }

    /// True when two expressions share the exact same base illustration plate (`hakimi_idle`), allowing seamless real-time parametric morphing without a blink-bridge!
    public func morphsDirectly(to other: FacialExpression) -> Bool {
        usesParametricOpenEyeRig && other.usesParametricOpenEyeRig
    }

    public var isLeftEyeClosed: Bool {
        switch self {
        case .cozyPeace, .happySmile, .playfulWink:
            return true
        case .neutral, .starryAwe, .curiousFocus, .shyBlush, .pout, .halfLidded, .smugTease, .drowsyFight:
            return false
        }
    }

    public var isRightEyeClosed: Bool {
        switch self {
        case .cozyPeace, .happySmile:
            return true
        case .neutral, .playfulWink, .starryAwe, .curiousFocus, .shyBlush, .pout, .halfLidded, .smugTease, .drowsyFight:
            return false
        }
    }

    public var usesSmileLashPlane: Bool {
        self == .happySmile || self == .playfulWink
    }

    public var rigParameters: ExpressionRigParameters {
        switch self {
        case .neutral:
            return ExpressionRigParameters()
        case .cozyPeace:
            return ExpressionRigParameters(
                browLiftL: -0.20, browLiftR: -0.20, browTiltL: -0.22, browTiltR: -0.22,
                earAngleBiasL: 0.12, earAngleBiasR: -0.12
            )
        case .happySmile:
            return ExpressionRigParameters(
                browLiftL: 0.35, browLiftR: 0.35,
                mouthSmirk: 0.35,
                earAngleBiasL: -0.06, earAngleBiasR: 0.06
            )
        case .playfulWink:
            return ExpressionRigParameters(
                browLiftL: -0.15, browLiftR: 0.45, browTiltR: 0.30,
                pupilScale: 1.06, mouthSmirk: 0.45,
                earAngleBiasL: 0.08, earAngleBiasR: 0.08
            )
        case .starryAwe:
            return ExpressionRigParameters(
                browLiftL: 0.55, browLiftR: 0.55,
                pupilScale: 1.13, mouthSmirk: 0.30,
                earAngleBiasL: -0.11, earAngleBiasR: 0.11
            )
        case .curiousFocus:
            return ExpressionRigParameters(
                browLiftL: -0.22, browLiftR: -0.14, browTiltL: 0.32, browTiltR: 0.25,
                pupilScale: 0.93,
                earAngleBiasL: -0.09, earAngleBiasR: 0.09
            )
        case .shyBlush:
            return ExpressionRigParameters(
                browLiftL: 0.22, browLiftR: 0.22, browTiltL: -0.65, browTiltR: -0.65,
                pupilScale: 1.07,
                earAngleBiasL: 0.17, earAngleBiasR: -0.17
            )
        case .pout:
            return ExpressionRigParameters(
                browLiftL: -0.40, browLiftR: -0.40, browTiltL: 0.55, browTiltR: 0.55,
                earAngleBiasL: 0.15, earAngleBiasR: -0.15
            )
        case .halfLidded:
            // Classic cute anime half-lidded deadpan / lazy side-eye (`半眯嫌弃`) using real artist winged eyelashes!
            return ExpressionRigParameters(
                upperLidDropL: 0.42, upperLidDropR: 0.40,
                lowerLidLiftL: 0.14, lowerLidLiftR: 0.14,
                lidSlantL: 0.10, lidSlantR: 0.08,
                browLiftL: -0.35, browLiftR: -0.25, browTiltL: 0.20, browTiltR: -0.05,
                pupilScale: 0.94, mouthSmirk: -0.20,
                earAngleBiasL: 0.16, earAngleBiasR: -0.08
            )
        case .smugTease:
            // Confident asymmetric eyebrow cock + sly narrowed left eye + wide cheeky right eye + upturned cat smirk (`得意挑眉·嘴角微勾`)
            return ExpressionRigParameters(
                upperLidDropL: 0.34, upperLidDropR: 0.06,
                lowerLidLiftL: 0.18, lowerLidLiftR: 0.12,
                lidSlantL: 0.16, lidSlantR: 0.0,
                browLiftL: -0.28, browLiftR: 0.65, browTiltL: 0.28, browTiltR: 0.32,
                pupilScale: 0.98, mouthSmirk: 0.55,
                earAngleBiasL: 0.08, earAngleBiasR: 0.16
            )
        case .drowsyFight:
            // Heavy asymmetric drooping eyelids slowly fighting sleep (`犯困眼皮打架`)
            return ExpressionRigParameters(
                upperLidDropL: 0.52, upperLidDropR: 0.56,
                lowerLidLiftL: 0.08, lowerLidLiftR: 0.08,
                lidSlantL: -0.22, lidSlantR: -0.22,
                browLiftL: -0.20, browLiftR: -0.20, browTiltL: -0.45, browTiltR: -0.45,
                pupilScale: 1.03, mouthSmirk: -0.10,
                earAngleBiasL: 0.24, earAngleBiasR: -0.24
            )
        }
    }

    public var emotionHeadTiltBias: Float {
        switch self {
        case .happySmile: return 0.028
        case .playfulWink: return 0.036
        case .cozyPeace: return 0.024
        case .shyBlush: return -0.042
        case .halfLidded: return -0.032
        case .smugTease: return 0.040
        case .drowsyFight: return 0.035
        case .neutral, .starryAwe, .curiousFocus, .pout: return 0.0
        }
    }

    public var emotionHeadLift: Float {
        switch self {
        case .happySmile: return 0.0018
        case .playfulWink: return 0.0020
        case .starryAwe: return 0.0022
        case .smugTease: return 0.0024
        case .curiousFocus: return -0.0012
        case .cozyPeace: return -0.0014
        case .shyBlush: return -0.0016
        case .halfLidded: return -0.0010
        case .drowsyFight: return -0.0024
        case .pout: return -0.0018
        case .neutral: return 0.0
        }
    }

    public var targetCheekWarmth: Float {
        switch self {
        case .shyBlush: return 0.88
        case .happySmile, .playfulWink: return 0.58
        case .starryAwe, .cozyPeace: return 0.45
        case .pout: return 0.50
        case .smugTease: return 0.34
        case .drowsyFight: return 0.28
        case .curiousFocus: return 0.16
        case .halfLidded: return 0.08
        case .neutral: return 0.10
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
