#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 3 else {
    fputs("Usage: swift generate_icon.swift <source_png> <output_icns>\n", stderr)
    exit(1)
}

let srcPath = CommandLine.arguments[1]
let outIcnsPath = CommandLine.arguments[2]

guard let sprite = NSImage(contentsOfFile: srcPath) else {
    fputs("Failed to load source sprite at \(srcPath)\n", stderr)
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

    // Apple HIG macOS icon squircle inset (~100px padding inside 1024x1024 canvas -> 824x824 body)
    let pad = size * 0.095
    let cardRect = NSRect(x: pad, y: pad, width: size - pad * 2, height: size - pad * 2)
    let radius = cardRect.width * 0.225
    let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: radius, yRadius: radius)

    // Subtle outer shadow
    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(calibratedRed: 0.12, green: 0.08, blue: 0.26, alpha: 0.36)
    shadow.shadowOffset = NSSize(width: 0, height: -size * 0.018)
    shadow.shadowBlurRadius = size * 0.035
    shadow.set()
    NSColor(calibratedRed: 0.20, green: 0.16, blue: 0.38, alpha: 1.0).setFill()
    cardPath.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    // Clip interior to squircle
    NSGraphicsContext.current?.saveGraphicsState()
    cardPath.addClip()

    let grad = NSGradient(colors: [
        NSColor(calibratedRed: 0.22, green: 0.18, blue: 0.42, alpha: 1.0),
        NSColor(calibratedRed: 0.38, green: 0.30, blue: 0.68, alpha: 1.0),
        NSColor(calibratedRed: 0.62, green: 0.48, blue: 0.88, alpha: 1.0)
    ])!
    grad.draw(in: cardRect, angle: -55)

    // Soft starlight radial aura behind Hakimi
    let glowGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.96, green: 0.88, blue: 1.0, alpha: 0.40),
        NSColor(calibratedRed: 0.72, green: 0.58, blue: 1.0, alpha: 0.0)
    ])!
    glowGrad.draw(in: cardRect.insetBy(dx: size * 0.06, dy: size * 0.06), relativeCenterPosition: NSPoint(x: 0, y: 0.15))

    // Draw Hakimi portrait framed nicely inside the squircle
    let spriteDrawSize = cardRect.width * 0.94
    let spriteRect = NSRect(
        x: cardRect.midX - spriteDrawSize * 0.5,
        y: cardRect.minY + cardRect.height * 0.02,
        width: spriteDrawSize,
        height: spriteDrawSize
    )
    NSGraphicsContext.current?.imageInterpolation = .high
    sprite.draw(in: spriteRect)

    NSGraphicsContext.current?.restoreGraphicsState()

    // Subtle glass inner border
    cardPath.lineWidth = max(1.5, size * 0.006)
    NSColor.white.withAlphaComponent(0.28).setStroke()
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
