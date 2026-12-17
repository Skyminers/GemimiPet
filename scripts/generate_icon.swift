#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 3 else {
    fputs("Usage: swift generate_icon.swift <source_png> <output_icns>\n", stderr)
    exit(1)
}

let srcPath = CommandLine.arguments[1]
let outIcnsPath = CommandLine.arguments[2]

guard let artwork = NSImage(contentsOfFile: srcPath) else {
    fputs("Failed to load source icon artwork at \(srcPath)\n", stderr)
    exit(1)
}

func renderMasterIcon(size: CGFloat) -> Data? {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size),
        pixelsHigh: Int(size),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // Apple HIG macOS icon squircle inset (~9.5% margin inside 1024x1024 canvas -> ~830x830 body)
    let pad = size * 0.095
    let cardRect = NSRect(x: pad, y: pad, width: size - pad * 2, height: size - pad * 2)
    let radius = cardRect.width * 0.225
    let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: radius, yRadius: radius)

    // Soft macOS HIG drop shadow
    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(calibratedRed: 0.14, green: 0.10, blue: 0.28, alpha: 0.30)
    shadow.shadowOffset = NSSize(width: 0, height: -size * 0.016)
    shadow.shadowBlurRadius = size * 0.032
    shadow.set()
    NSColor.white.setFill()
    cardPath.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    // Clip full-bleed Gemimi close-up portrait cleanly inside the macOS squircle
    NSGraphicsContext.current?.saveGraphicsState()
    cardPath.addClip()
    NSGraphicsContext.current?.imageInterpolation = .high
    artwork.draw(in: cardRect)
    NSGraphicsContext.current?.restoreGraphicsState()

    // Crisp hairline lavender-plum rim so the icon edge reads cleanly on both Light & Dark macOS docks
    cardPath.lineWidth = max(1.0, size * 0.005)
    NSColor(calibratedRed: 0.34, green: 0.24, blue: 0.56, alpha: 0.18).setStroke()
    cardPath.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let tempIconset = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("GemimiPet_\(UUID().uuidString).iconset", isDirectory: true)
try FileManager.default.createDirectory(at: tempIconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tempIconset) }

let specs: [(String, CGFloat)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in specs {
    if let data = renderMasterIcon(size: px) {
        try data.write(to: tempIconset.appendingPathComponent(filename))
    }
}

let outURL = URL(fileURLWithPath: outIcnsPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", tempIconset.path, "-o", outIcnsPath]
try proc.run()
proc.waitUntilExit()

guard proc.terminationStatus == 0 else {
    fputs("iconutil failed with exit code \(proc.terminationStatus)\n", stderr)
    exit(proc.terminationStatus)
}
