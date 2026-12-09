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

public enum FacialExpression: String, CaseIterable, Equatable {
    case neutral      // Bright heterochromia eyes + `:3` smile (`hakimi_idle`)
    case cozyPeace    // Serene peaceful closed-eye cat smile `◡ ω ◡` (`hakimi_blink`)
    case happySmile   // Joyful crescent `^ ◡ ^` cat-fang laugh (`hakimi_happy`)
    case playfulWink  // Cheerful wink + tiny pink tongue blep `> ڡ ◕` (`hakimi_wink`)
    case starryAwe    // Bright gleaming heterochromia eyes + joyful cat-fang grin (`hakimi_starry`)
    case curiousFocus // Keenly focused code-reading gaze + tiny `'o'` mouth (`hakimi_focus`)
    case shyBlush     // Bashful rosy cheeks + wavy `~` mouth (`hakimi_shy`)
    case pout         // Tsundere puffed-cheek chin-rest pout (`hakimi_pout`)

    public var spriteName: SpriteName {
        switch self {
        case .neutral: return .idle
        case .cozyPeace: return .blink
        case .happySmile: return .happy
        case .playfulWink: return .wink
        case .starryAwe: return .starry
        case .curiousFocus: return .focus
        case .shyBlush: return .shy
        case .pout: return .pout
        }
    }

    public var isLeftEyeClosed: Bool {
        switch self {
        case .cozyPeace, .happySmile, .playfulWink:
            return true
        case .neutral, .starryAwe, .curiousFocus, .shyBlush, .pout:
            return false
        }
    }

    public var isRightEyeClosed: Bool {
        switch self {
        case .cozyPeace, .happySmile:
            return true
        case .neutral, .playfulWink, .starryAwe, .curiousFocus, .shyBlush, .pout:
            return false
        }
    }

    public var usesSmileLashPlane: Bool {
        self == .happySmile || self == .playfulWink
    }

    public var emotionHeadTiltBias: Float {
        switch self {
        case .happySmile: return 0.028
        case .playfulWink: return 0.036
        case .cozyPeace: return 0.024
        case .shyBlush: return -0.040
        case .neutral, .starryAwe, .curiousFocus, .pout: return 0.0
        }
    }

    public var emotionHeadLift: Float {
        switch self {
        case .happySmile: return 0.0018
        case .playfulWink: return 0.0020
        case .starryAwe: return 0.0022
        case .curiousFocus: return -0.0012
        case .cozyPeace: return -0.0014
        case .shyBlush: return -0.0016
        case .pout: return -0.0018
        case .neutral: return 0.0
        }
    }

    public var targetCheekWarmth: Float {
        switch self {
        case .shyBlush: return 0.85
        case .happySmile, .playfulWink: return 0.58
        case .starryAwe, .cozyPeace: return 0.45
        case .pout: return 0.50
        case .curiousFocus: return 0.16
        case .neutral: return 0.10
        }
    }
}

@MainActor
public enum SpriteCatalog {
    private static var cache: [SpriteName: NSImage] = [:]

    public static func image(for sprite: SpriteName) -> NSImage? {
        if let cached = cache[sprite] {
            return cached
        }
        // Short-circuit Bundle.main first so packaged `.app` bundles never evaluate `Bundle.module` on end-user Macs.
        if let mainURL = Bundle.main.url(forResource: sprite.rawValue, withExtension: "png"),
           let img = NSImage(contentsOf: mainURL) {
            cache[sprite] = img
            return img
        }
        if let moduleURL = Bundle.module.url(forResource: sprite.rawValue, withExtension: "png"),
           let img = NSImage(contentsOf: moduleURL) {
            cache[sprite] = img
            return img
        }
        return nil
    }
}
