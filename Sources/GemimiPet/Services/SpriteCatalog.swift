import AppKit
import Foundation

public enum SpriteName: String, CaseIterable {
    case idle = "hakimi_idle"
    case blink = "hakimi_blink"
    case tapLeft = "hakimi_tap_left"
    case tapRight = "hakimi_tap_right"
    case pout = "hakimi_pout"
    case tail = "hakimi_tail"
}

@MainActor
public enum SpriteCatalog {
    private static var cache: [SpriteName: NSImage] = [:]

    public static func image(for sprite: SpriteName) -> NSImage? {
        if let cached = cache[sprite] {
            return cached
        }
        let candidates: [URL?] = [
            Bundle.main.url(forResource: sprite.rawValue, withExtension: "png"),
            Bundle.module.url(forResource: sprite.rawValue, withExtension: "png")
        ]
        for case let url? in candidates {
            if let img = NSImage(contentsOf: url) {
                cache[sprite] = img
                return img
            }
        }
        return nil
    }
}
