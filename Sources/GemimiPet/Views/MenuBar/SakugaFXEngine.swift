import AppKit
import SwiftUI

// MARK: - Soft Native macOS × Hakimi Starlight Palette (Low-Contrast, Adaptive Light/Dark)

public enum SakugaPalette {
    /// Adaptive panel surface tint (works seamlessly over native macOS popover glass)
    public static func panelTint(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.13, green: 0.12, blue: 0.18).opacity(0.72)
            : Color(red: 0.972, green: 0.969, blue: 0.992).opacity(0.86)
    }

    /// Soft card surface fill
    public static func cardFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.18, green: 0.17, blue: 0.25).opacity(0.78)
            : Color.white.opacity(0.92)
    }

    /// Ultra-fine low-contrast hairline card stroke
    public static func cardStroke(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.10)
            : Color(red: 0.49, green: 0.42, blue: 0.82).opacity(0.13)
    }

    /// Gentle ambient shadow
    public static func cardShadow(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.black.opacity(0.28)
            : Color(red: 0.22, green: 0.17, blue: 0.40).opacity(0.055)
    }

    /// Subtle control trough background (segmented track, slider track, inactive pill)
    public static func trackBg(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.08)
            : Color(red: 0.20, green: 0.17, blue: 0.35).opacity(0.055)
    }

    /// Hairline divider
    public static func divider(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.08)
            : Color(red: 0.36, green: 0.30, blue: 0.62).opacity(0.09)
    }

    /// Primary text (soft deep plum-charcoal in Light, clean soft white in Dark)
    public static func textPrimary(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(white: 0.94)
            : Color(red: 0.18, green: 0.16, blue: 0.27)
    }

    /// Secondary muted text
    public static func textSecondary(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.68, green: 0.66, blue: 0.78)
            : Color(red: 0.48, green: 0.46, blue: 0.59)
    }

    /// Hakimi signature soft starlight violet `#7D6BE0` (brightens gently for Dark Mode text/icon legibility)
    public static let violet = Color(red: 0.49, green: 0.42, blue: 0.88)
    public static func accent(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.68, green: 0.63, blue: 1.00)
            : violet
    }
    /// Soft pastel lavender `#B8B0F5`
    public static let lavender = Color(red: 0.72, green: 0.69, blue: 0.96)
    /// Pale starlight mist `#E2DDFC`
    public static let mist = Color(red: 0.89, green: 0.87, blue: 0.99)
    /// Calm AI companion sky cyan `#2B9DC4`
    public static let sky = Color(red: 0.17, green: 0.62, blue: 0.77)
    /// Soft muted sakura highlight `#DE73A8` (replaces harsh neon pink)
    public static let rose = Color(red: 0.87, green: 0.45, blue: 0.66)
    /// Soft destructive tint for quit icon
    public static let danger = Color(red: 0.84, green: 0.32, blue: 0.38)
}

// MARK: - Unified 4pt Design Grid Tokens (Single Source of Truth for All Margins, Gaps & Radii)

public enum PanelGrid {
    /// Rigid popover frame — NEVER jumps when switching modes or receiving sessions
    public static let panelWidth: CGFloat = 316
    public static let panelHeight: CGFloat = 316

    /// Outer panel padding (all 4 sides + header/footer rail alignment)
    public static let outerPad: CGFloat = 14
    /// Uniform vertical spacing between all top-level blocks
    public static let sectionGap: CGFloat = 10

    /// Uniform internal padding for every elevated card
    public static let cardPadH: CGFloat = 12
    public static let cardPadV: CGFloat = 10

    /// Concentric corner radii: outer card 12pt, inset pills/boxes 8pt
    public static let cardRadius: CGFloat = 12
    public static let innerRadius: CGFloat = 8
}

// MARK: - Spring Physics & Smooth Easings

public enum SakugaMath {
    @inline(__always)
    public static func clamp(_ v: CGFloat, _ lo: CGFloat = 0, _ hi: CGFloat = 1) -> CGFloat {
        min(hi, max(lo, v))
    }

    @inline(__always)
    public static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        a + (b - a) * t
    }

    @inline(__always)
    public static func easeOut(_ t: CGFloat) -> CGFloat {
        let u = 1 - clamp(t)
        return 1 - u * u * u
    }

    @inline(__always)
    public static func easeIn(_ t: CGFloat) -> CGFloat {
        let u = clamp(t)
        return u * u * u
    }

    @inline(__always)
    public static func easeBack(_ t: CGFloat) -> CGFloat {
        let u = clamp(t) - 1
        return 1 + 2.2 * u * u * u + 1.2 * u * u
    }

    @inline(__always)
    public static func rnd(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        CGFloat.random(in: lo...hi)
    }
}

public struct SakugaSpring {
    public var x: CGFloat
    public var v: CGFloat = 0
    public var to: CGFloat
    public var k: CGFloat
    public var d: CGFloat

    public init(_ x: CGFloat = 0, k: CGFloat = 340, d: CGFloat = 24) {
        self.x = x
        self.to = x
        self.k = k
        self.d = d
    }

    @discardableResult
    public mutating func step(_ dt: CGFloat) -> CGFloat {
        guard dt > 0 else { return x }
        let steps = max(1, Int(ceil(dt / 0.008)))
        let h = dt / CGFloat(steps)
        for _ in 0..<steps {
            v += (-k * (x - to) - d * v) * h
            x += v * h
        }
        return x
    }

    public var isSettled: Bool {
        abs(x - to) < 0.0012 && abs(v) < 0.012
    }
}

// MARK: - Zero-Idle-CPU Starlight Micro-VFX Engine

public enum SakugaFXLayer {
    case back
    case front
}

private final class SakugaEffectItem {
    var elapsed: CGFloat = 0
    let life: CGFloat
    let draw: (inout GraphicsContext, CGFloat, CGFloat) -> Void

    init(life: CGFloat, draw: @escaping (inout GraphicsContext, CGFloat, CGFloat) -> Void) {
        self.life = max(0.01, life)
        self.draw = draw
    }
}

private final class SakugaScheduledAction {
    let fireAt: CGFloat
    let action: () -> Void

    init(fireAt: CGFloat, action: @escaping () -> Void) {
        self.fireAt = fireAt
        self.action = action
    }
}

@MainActor
public final class SakugaFXEngine: ObservableObject {
    @Published public private(set) var frameTick: UInt64 = 0

    private var backEffects: [SakugaEffectItem] = []
    private var frontEffects: [SakugaEffectItem] = []
    private var scheduled: [SakugaScheduledAction] = []
    private var tickers: [UUID: (CGFloat) -> Bool] = [:]

    private var timer: Timer?
    private var lastTimestamp: TimeInterval = 0
    private var clock: CGFloat = 0

    public var reduceMotionOverride: Bool?

    public init() {}

    deinit {
        timer?.invalidate()
    }

    public var isReducedMotion: Bool {
        reduceMotionOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    public var isTicking: Bool {
        timer != nil
    }

    public var activeEffectCount: Int {
        backEffects.count + frontEffects.count
    }

    @discardableResult
    public func registerTicker(id: UUID = UUID(), _ tick: @escaping (CGFloat) -> Bool) -> UUID {
        tickers[id] = tick
        ensureRunning()
        return id
    }

    public func removeTicker(id: UUID) {
        tickers.removeValue(forKey: id)
        stopIfIdle()
    }

    public func later(_ milliseconds: CGFloat, _ action: @escaping () -> Void) {
        scheduled.append(SakugaScheduledAction(fireAt: clock + milliseconds / 1000, action: action))
        ensureRunning()
    }

    private func add(life: CGFloat, layer: SakugaFXLayer = .front, draw: @escaping (inout GraphicsContext, CGFloat, CGFloat) -> Void) {
        guard !isReducedMotion else { return }
        let item = SakugaEffectItem(life: life, draw: draw)
        switch layer {
        case .back: backEffects.append(item)
        case .front: frontEffects.append(item)
        }
        ensureRunning()
    }

    public func clearAll() {
        backEffects.removeAll()
        frontEffects.removeAll()
        scheduled.removeAll()
        tickers.removeAll()
        stopIfIdle()
        frameTick &+= 1
    }

    private func ensureRunning() {
        guard timer == nil else { return }
        lastTimestamp = ProcessInfo.processInfo.systemUptime
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stepFromWallClock()
            }
        }
        t.tolerance = 0.002
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopIfIdle() {
        if backEffects.isEmpty && frontEffects.isEmpty && scheduled.isEmpty && tickers.isEmpty {
            timer?.invalidate()
            timer = nil
        }
    }

    private func stepFromWallClock() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = CGFloat(min(0.034, max(0.001, now - lastTimestamp)))
        lastTimestamp = now
        advance(by: dt)
    }

    public func advance(by dt: CGFloat) {
        guard dt > 0 else { return }
        clock += dt

        if !scheduled.isEmpty {
            let due = scheduled.filter { $0.fireAt <= clock }.sorted { $0.fireAt < $1.fireAt }
            if !due.isEmpty {
                scheduled.removeAll { $0.fireAt <= clock }
                for item in due { item.action() }
            }
        }

        if !tickers.isEmpty {
            var expired: [UUID] = []
            for (id, fn) in tickers {
                if !fn(dt) { expired.append(id) }
            }
            for id in expired { tickers.removeValue(forKey: id) }
        }

        backEffects.removeAll { item in
            item.elapsed += dt
            return item.elapsed >= item.life
        }
        frontEffects.removeAll { item in
            item.elapsed += dt
            return item.elapsed >= item.life
        }

        frameTick &+= 1
        stopIfIdle()
    }

    public func render(layer: SakugaFXLayer, into context: inout GraphicsContext) {
        let list = (layer == .back) ? backEffects : frontEffects
        guard !list.isEmpty else { return }
        for item in list {
            let k = SakugaMath.clamp(item.elapsed / item.life)
            var sub = context
            item.draw(&sub, k, item.elapsed)
        }
    }

    // MARK: - Delicate Pastel Starlight Micro-VFX (Zero Harsh Black Outlines, Non-Distracting!)

    /// Soft 4-point pastel starlight glint (shrinks cleanly away)
    public func spawnStarlightGlint(
        at origin: CGPoint,
        radius: CGFloat = 6.5,
        life: CGFloat = 0.44,
        color: Color = SakugaPalette.violet,
        layer: SakugaFXLayer = .front
    ) {
        add(life: life, layer: layer) { ctx, k, t in
            let s = radius * pow(sin(k * .pi), 0.65)
            guard s > 0.45 else { return }
            let q = s * 0.20
            var sub = ctx
            sub.translateBy(x: origin.x, y: origin.y)
            let phase: Double = Double(t) * 3.0
            let wobble: Double = sin(phase) * 0.14
            sub.rotate(by: .radians(wobble))

            var star = Path()
            star.move(to: CGPoint(x: 0, y: -s))
            star.addQuadCurve(to: CGPoint(x: s * 0.78, y: 0), control: CGPoint(x: q, y: -q))
            star.addQuadCurve(to: CGPoint(x: 0, y: s), control: CGPoint(x: q, y: q))
            star.addQuadCurve(to: CGPoint(x: -s * 0.78, y: 0), control: CGPoint(x: -q, y: q))
            star.addQuadCurve(to: CGPoint(x: 0, y: -s), control: CGPoint(x: -q, y: -q))
            star.closeSubpath()

            sub.fill(star, with: .color(color.opacity(0.82)))

            let coreR = s * 0.44
            var core = Path()
            core.move(to: CGPoint(x: 0, y: -coreR))
            core.addLine(to: CGPoint(x: coreR * 0.6, y: 0))
            core.addLine(to: CGPoint(x: 0, y: coreR))
            core.addLine(to: CGPoint(x: -coreR * 0.6, y: 0))
            core.closeSubpath()
            sub.fill(core, with: .color(Color.white.opacity(0.90)))
        }
    }

    /// Tiny floating pastel stardust motes & soft mist beads (for slider drag, checkbox & AI state shifts)
    public func spawnStardustBurst(
        at origin: CGPoint,
        count: Int = 5,
        speed: CGFloat = 46,
        dir: CGFloat = -.pi / 2,
        arc: CGFloat = .pi * 2,
        radius: CGFloat = 3.2,
        life: CGFloat = 0.44,
        color: Color = SakugaPalette.lavender,
        accentColor: Color = SakugaPalette.rose,
        layer: SakugaFXLayer = .front
    ) {
        for i in 0..<count {
            let a = dir + SakugaMath.rnd(-arc * 0.5, arc * 0.5)
            let v = speed * SakugaMath.rnd(0.55, 1.15)
            let r0 = radius * SakugaMath.rnd(0.7, 1.25)
            let isStar = (i % 2 == 0)
            let fillCol = (i % 3 == 2) ? accentColor : color
            let itemLife = life * SakugaMath.rnd(0.78, 1.08)

            add(life: itemLife, layer: layer) { ctx, k, _ in
                let travel = SakugaMath.easeOut(k) * itemLife * 0.85
                let s = r0 * SakugaMath.easeBack(SakugaMath.clamp(k / 0.22)) * (1 - SakugaMath.easeIn(SakugaMath.clamp((k - 0.48) / 0.52)))
                guard s > 0.35 else { return }
                let px = origin.x + cos(a) * v * travel
                let py = origin.y + sin(a) * v * travel
                if isStar {
                    let q = s * 0.24
                    var p = Path()
                    p.move(to: CGPoint(x: px, y: py - s * 1.25))
                    p.addQuadCurve(to: CGPoint(x: px + s, y: py), control: CGPoint(x: px + q, y: py - q))
                    p.addQuadCurve(to: CGPoint(x: px, y: py + s * 1.25), control: CGPoint(x: px + q, y: py + q))
                    p.addQuadCurve(to: CGPoint(x: px - s, y: py), control: CGPoint(x: px - q, y: py + q))
                    p.addQuadCurve(to: CGPoint(x: px, y: py - s * 1.25), control: CGPoint(x: px - q, y: py - q))
                    p.closeSubpath()
                    ctx.fill(p, with: .color(fillCol.opacity(0.80)))
                } else {
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: px - s, y: py - s, width: s * 2, height: s * 2)),
                        with: .color(fillCol.opacity(0.68))
                    )
                }
            }
        }
    }

    /// Whisper-soft pastel breeze mist puff (lightweight cel cloud without harsh dark borders)
    public func spawnSoftMist(
        at origin: CGPoint,
        count: Int = 3,
        size: CGFloat = 5.2,
        vx: CGFloat = 0,
        vy: CGFloat = -12,
        life: CGFloat = 0.42,
        color: Color = SakugaPalette.lavender,
        layer: SakugaFXLayer = .front
    ) {
        struct Lobe { let ox: CGFloat; let oy: CGFloat; let r: CGFloat }
        var lobes: [Lobe] = [Lobe(ox: 0, oy: 0, r: size)]
        for i in 0..<count {
            let a = (CGFloat(i) / CGFloat(max(1, count))) * .pi * 2 + SakugaMath.rnd(0, 0.5)
            let d = size * SakugaMath.rnd(0.35, 0.72)
            lobes.append(Lobe(ox: cos(a) * d, oy: sin(a) * d, r: size * SakugaMath.rnd(0.55, 0.85)))
        }
        add(life: life, layer: layer) { ctx, k, _ in
            let grow = SakugaMath.easeOut(SakugaMath.clamp(k / 0.25))
            let shrink = 1 - SakugaMath.easeIn(SakugaMath.clamp((k - 0.45) / 0.55))
            let s = grow * shrink
            guard s > 0.06 else { return }
            let px = origin.x + vx * SakugaMath.easeOut(k) * life
            let py = origin.y + vy * SakugaMath.easeOut(k) * life

            var u = Path()
            for lb in lobes {
                let rr = lb.r * s
                u.addEllipse(in: CGRect(x: px + lb.ox * (0.6 + 0.5 * k) - rr, y: py + lb.oy * (0.6 + 0.5 * k) - rr, width: rr * 2, height: rr * 2))
            }
            ctx.fill(u, with: .color(color.opacity(0.34)))
            ctx.stroke(u, with: .color(SakugaPalette.violet.opacity(0.28)), style: StrokeStyle(lineWidth: 0.9, lineJoin: .round))
        }
    }

    /// Subtle expanding translucent halo ring (for button press, toggle flip & reset confirmation)
    public func spawnHaloRipple(
        at origin: CGPoint,
        startRadius: CGFloat = 8,
        endRadius: CGFloat = 26,
        lineWidth: CGFloat = 2.2,
        life: CGFloat = 0.36,
        color: Color = SakugaPalette.violet,
        layer: SakugaFXLayer = .back
    ) {
        add(life: life, layer: layer) { ctx, k, _ in
            let r = SakugaMath.lerp(startRadius, endRadius, SakugaMath.easeOut(k))
            let lw = lineWidth * (1 - SakugaMath.easeIn(k))
            guard lw > 0.2 else { return }
            let ring = Path(ellipseIn: CGRect(x: origin.x - r, y: origin.y - r, width: r * 2, height: r * 2))
            let ringAlpha: Double = 0.42 * (1.0 - Double(k) * 0.4)
            ctx.stroke(ring, with: .color(color.opacity(ringAlpha)), style: StrokeStyle(lineWidth: lw))
        }
    }

    /// Silky tapered pastel crescent breeze (slider fast release & workspace switch)
    public func spawnBreezeArc(
        at origin: CGPoint,
        length: CGFloat = 34,
        angle: CGFloat = 0,
        thick: CGFloat = 4.2,
        life: CGFloat = 0.30,
        color: Color = SakugaPalette.violet,
        flip: CGFloat = 1,
        layer: SakugaFXLayer = .front
    ) {
        let R = length * 0.92
        let cx = origin.x - cos(angle - .pi / 2 * flip) * R * 0.86
        let cy = origin.y - sin(angle - .pi / 2 * flip) * R * 0.86
        let a0 = angle - .pi / 2 * flip - 0.56 * flip
        let sweep = 1.12 * flip

        add(life: life, layer: layer) { ctx, k, _ in
            let head = SakugaMath.easeOut(SakugaMath.clamp(k / 0.44))
            let tail = SakugaMath.easeIn(SakugaMath.clamp((k - 0.22) / 0.78))
            guard head - tail > 0.02 else { return }

            var p = Path()
            let N = 18
            for i in 0...N {
                let u = SakugaMath.lerp(tail, head, CGFloat(i) / CGFloat(N))
                let a = a0 + sweep * u
                let pt = CGPoint(x: cx + cos(a) * R, y: cy + sin(a) * R)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            for i in stride(from: N, through: 0, by: -1) {
                let q = CGFloat(i) / CGFloat(N)
                let u = SakugaMath.lerp(tail, head, q)
                let a = a0 + sweep * u
                let rr = R - thick * pow(sin(q * .pi), 0.75)
                p.addLine(to: CGPoint(x: cx + cos(a) * rr, y: cy + sin(a) * rr))
            }
            p.closeSubpath()
            ctx.fill(p, with: .color(color.opacity(0.42)))
        }
    }

    /// Subtle accent fan ticks (delicate pastel rays, zero harsh edges)
    public func spawnAccentTicks(
        at origin: CGPoint,
        count: Int = 3,
        radius: CGFloat = 7,
        length: CGFloat = 6.5,
        dir: CGFloat = -.pi / 2,
        fan: CGFloat = 0.44,
        life: CGFloat = 0.30,
        color: Color = SakugaPalette.rose,
        layer: SakugaFXLayer = .front
    ) {
        add(life: life, layer: layer) { ctx, k, _ in
            let a = SakugaMath.easeOut(SakugaMath.clamp(k / 0.50))
            let b = SakugaMath.easeIn(SakugaMath.clamp((k - 0.40) / 0.60))
            var p = Path()
            for i in 0..<count {
                let an = dir + (CGFloat(i) - CGFloat(count - 1) * 0.5) * fan
                let r0 = radius + length * b * 1.15
                let r1 = radius + length * a * 1.15
                guard r1 - r0 > 0.5 else { continue }
                p.move(to: CGPoint(x: origin.x + cos(an) * r0, y: origin.y + sin(an) * r0))
                p.addLine(to: CGPoint(x: origin.x + cos(an) * r1, y: origin.y + sin(an) * r1))
            }
            ctx.stroke(p, with: .color(color.opacity(0.75)), style: StrokeStyle(lineWidth: 1.6 * (1 - b * 0.7), lineCap: .round))
        }
    }
}

// MARK: - Canvas Overlay View (Zero-Idle-CPU Subscriber)

public struct SakugaFXCanvasView: View {
    @ObservedObject public var engine: SakugaFXEngine
    public let layer: SakugaFXLayer

    public init(engine: SakugaFXEngine, layer: SakugaFXLayer) {
        self.engine = engine
        self.layer = layer
    }

    public var body: some View {
        let _ = engine.frameTick
        Canvas { context, _ in
            engine.render(layer: layer, into: &context)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Soft Native macOS Card Surface (Low-Contrast Frosted Elevation)

public struct SakugaCardSurface: View {
    @Environment(\.colorScheme) private var colorScheme
    public var cornerRadius: CGFloat = 12

    public init(cornerRadius: CGFloat = 12) {
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(SakugaPalette.cardFill(for: colorScheme))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(SakugaPalette.cardStroke(for: colorScheme), lineWidth: 0.75)
            )
            .shadow(color: SakugaPalette.cardShadow(for: colorScheme), radius: 5, y: 2)
    }
}
