import AppKit
import SwiftUI

/// Swarm status strip: one Gemini-style spark per live worker/subagent in a small capsule under the keyboard,
/// plus the boost-mode speed sparks. Names and goals live in the hover card, so the strip stays wordless.
///
/// - working: gradient, breathing with a quarter turn every few seconds
/// - background: gradient, breathing only
/// - waiting: grey, still
/// - alert / stalled: coral, shaking
/// - just spoke: a few hops
public struct SwarmFamiliarsView: View {
    public static let maxSparks = 6

    public let familiars: [SubagentActivityDetail]
    public let overflowCount: Int
    public let workMode: AntigravityWorkMode
    public let spriteSize: CGFloat
    public let stageWidth: CGFloat
    /// Fixed clock for offscreen rendering, which can't show Core Animation layers.
    public let overrideTime: Double?

    public init(
        familiars: [SubagentActivityDetail],
        workMode: AntigravityWorkMode,
        spriteSize: CGFloat,
        stageWidth: CGFloat,
        overrideTime: Double? = nil
    ) {
        self.familiars = Array(familiars.prefix(Self.maxSparks))
        self.overflowCount = max(0, familiars.count - Self.maxSparks)
        self.workMode = workMode
        self.spriteSize = spriteSize
        self.stageWidth = stageWidth
        self.overrideTime = overrideTime
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            if workMode == .boost {
                boostAura
            }
            if !familiars.isEmpty {
                strip.transition(.scale(scale: 0.8, anchor: .bottom).combined(with: .opacity))
            }
        }
        .frame(width: stageWidth, height: spriteSize, alignment: .bottom)
        .animation(.easeOut(duration: 0.26), value: familiars.map(\.id))
        .allowsHitTesting(false)
    }

    private var strip: some View {
        let side = max(12.0, spriteSize * 0.076).rounded()
        return HStack(spacing: side * 0.42) {
            ForEach(Array(familiars.enumerated()), id: \.element.id) { idx, worker in
                Group {
                    if overrideTime != nil {
                        SparkShape().fill(LinearGradient(
                            colors: SparkPalette.colors(for: worker.status),
                            startPoint: SparkPalette.start,
                            endPoint: SparkPalette.end
                        ))
                    } else {
                        SparkLayerView(status: worker.status, justSpokeUntil: worker.justSpokeUntil, phase: Double(idx) * 0.37)
                    }
                }
                .frame(width: side, height: side)
            }
            if overflowCount > 0 {
                Text("+\(overflowCount)")
                    .font(.system(size: side * 0.68, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.42, green: 0.36, blue: 0.68))
            }
        }
        .padding(.horizontal, side * 0.6)
        .padding(.vertical, 2)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(0.96))
                .shadow(color: Color(red: 0.24, green: 0.16, blue: 0.44).opacity(0.18), radius: 2.5, y: 1)
        )
    }

    @ViewBuilder
    private var boostAura: some View {
        if let fixedT = overrideTime {
            Canvas { ctx, size in drawBoostSpeedAura(in: &ctx, size: size, time: fixedT) }
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                Canvas { ctx, size in
                    drawBoostSpeedAura(in: &ctx, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        }
    }

    private func drawBoostSpeedAura(in ctx: inout GraphicsContext, size: CGSize, time: Double) {
        let cx = size.width * 0.5
        let cy = size.height * 0.48
        let halfSpan = min(size.width * 0.42, spriteSize * 0.48)

        // Crisp electric-cyan & warm-gold speed chevrons + 4-point star sparkles flanking Gemimi
        for side in [-1.0, 1.0] {
            let s = CGFloat(side)
            for idx in 0..<3 {
                let cycle = (time * 1.9 + Double(idx) * 0.33 + (side > 0 ? 0.17 : 0.0)).truncatingRemainder(dividingBy: 1.0)
                let rise = CGFloat(cycle) * spriteSize * 0.38
                let alpha = Foundation.sin(cycle * Double.pi) * 0.86
                let x = cx + s * (halfSpan - CGFloat(idx) * 5.0 + CGFloat(Foundation.sin(time * 4.5 + Double(idx))) * 2.5)
                let y = cy + spriteSize * 0.22 - rise
                let streakLen: CGFloat = 10.0 + CGFloat(idx) * 3.0

                var streak = Path()
                streak.move(to: CGPoint(x: x, y: y + streakLen * 0.5))
                streak.addLine(to: CGPoint(x: x + s * 2.5, y: y - streakLen * 0.5))
                let col = (idx % 2 == 0)
                    ? Color(red: 0.16, green: 0.84, blue: 0.98)
                    : Color(red: 1.00, green: 0.78, blue: 0.22)
                ctx.stroke(
                    streak,
                    with: .color(col.opacity(alpha)),
                    style: StrokeStyle(lineWidth: 2.0, lineCap: .round)
                )

                // Tiny crisp 4-point star at top of alternating streak
                if idx == 0 {
                    let starR: CGFloat = 4.6
                    let starPath = fourPointStarPath(center: CGPoint(x: x + s * 4.0, y: y - 4.0), radius: starR)
                    ctx.fill(starPath, with: .color(Color(red: 1.00, green: 0.93, blue: 0.58).opacity(alpha)))
                    ctx.stroke(starPath, with: .color(Color(red: 0.23, green: 0.15, blue: 0.29).opacity(alpha * 0.85)), lineWidth: 0.9)
                }
            }
        }
    }

    private func fourPointStarPath(center: CGPoint, radius r: CGFloat) -> Path {
        let inner = r * 0.34
        var p = Path()
        p.move(to: CGPoint(x: center.x, y: center.y - r))
        p.addLine(to: CGPoint(x: center.x + inner, y: center.y - inner))
        p.addLine(to: CGPoint(x: center.x + r, y: center.y))
        p.addLine(to: CGPoint(x: center.x + inner, y: center.y + inner))
        p.addLine(to: CGPoint(x: center.x, y: center.y + r))
        p.addLine(to: CGPoint(x: center.x - inner, y: center.y + inner))
        p.addLine(to: CGPoint(x: center.x - r, y: center.y))
        p.addLine(to: CGPoint(x: center.x - inner, y: center.y - inner))
        p.closeSubpath()
        return p
    }
}

enum SparkPalette {
    static let start = UnitPoint(x: 0.2, y: 0.2)
    static let end = UnitPoint(x: 0.8, y: 0.8)

    static func colors(for status: SwarmWorkerStatus) -> [Color] {
        switch status {
        case .working, .background:
            return [
                Color(red: 0.26, green: 0.52, blue: 0.96),
                Color(red: 0.61, green: 0.45, blue: 0.90),
                Color(red: 0.95, green: 0.50, blue: 0.62)
            ]
        case .waiting:
            return [Color(red: 0.72, green: 0.72, blue: 0.84), Color(red: 0.62, green: 0.60, blue: 0.76)]
        case .alert, .stalled:
            return [Color(red: 1.00, green: 0.55, blue: 0.45), Color(red: 0.93, green: 0.24, blue: 0.30)]
        }
    }
}

/// Four-point spark with concave sides.
struct SparkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let pinch = r * 0.12
        let tips = [(0.0, -1.0), (1.0, 0.0), (0.0, 1.0), (-1.0, 0.0)].map { CGPoint(x: $0.0, y: $0.1) }
        var p = Path()
        p.move(to: CGPoint(x: c.x + tips[0].x * r, y: c.y + tips[0].y * r))
        for i in 0..<4 {
            let from = tips[i], to = tips[(i + 1) % 4]
            p.addQuadCurve(
                to: CGPoint(x: c.x + to.x * r, y: c.y + to.y * r),
                control: CGPoint(x: c.x + (from.x + to.x) * pinch, y: c.y + (from.y + to.y) * pinch)
            )
        }
        p.closeSubpath()
        return p
    }
}

/// Core Animation runs the motion, so an active swarm costs no per-frame SwiftUI work.
private struct SparkLayerView: NSViewRepresentable {
    let status: SwarmWorkerStatus
    let justSpokeUntil: Date?
    let phase: Double

    func makeNSView(context: Context) -> SparkNSView { SparkNSView() }

    func updateNSView(_ view: SparkNSView, context: Context) {
        view.configure(status: status, justSpokeUntil: justSpokeUntil, phase: phase)
    }
}

private final class SparkNSView: NSView {
    private let gradient = CAGradientLayer()
    private let star = CAShapeLayer()
    private var status: SwarmWorkerStatus?
    private var justSpokeUntil: Date?
    private var phase = 0.0

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        // Layer coordinates start at the bottom here, so y is mirrored.
        gradient.startPoint = CGPoint(x: SparkPalette.start.x, y: 1 - SparkPalette.start.y)
        gradient.endPoint = CGPoint(x: SparkPalette.end.x, y: 1 - SparkPalette.end.y)
        gradient.mask = star
        layer?.addSublayer(gradient)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let box = CGRect(origin: .zero, size: bounds.size)
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        for item in [gradient, star] {
            item.bounds = box
            item.position = center
            item.contentsScale = window?.backingScaleFactor ?? 2
        }
        star.path = SparkShape().path(in: box).cgPath
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { restartMotion() }
    }

    func configure(status: SwarmWorkerStatus, justSpokeUntil: Date?, phase: Double) {
        self.phase = phase
        if status != self.status {
            self.status = status
            gradient.colors = SparkPalette.colors(for: status).map { NSColor($0).cgColor }
            restartMotion()
        }
        if justSpokeUntil != self.justSpokeUntil {
            self.justSpokeUntil = justSpokeUntil
            if let justSpokeUntil, justSpokeUntil > Date() { hop() }
        }
    }

    private func restartMotion() {
        gradient.removeAnimation(forKey: "breathe")
        gradient.removeAnimation(forKey: "shake")
        star.removeAnimation(forKey: "turn")
        switch status {
        case .working:
            loop(gradient, "breathe", "transform.scale", from: 0.86, to: 1.06, duration: 0.75)
            star.add(quarterTurn(), forKey: "turn")
        case .background:
            loop(gradient, "breathe", "transform.scale", from: 0.80, to: 0.98, duration: 1.5)
        case .alert, .stalled:
            loop(gradient, "shake", "transform.translation.x", from: -0.9, to: 0.9, duration: 0.14)
        case .waiting, nil:
            break
        }
    }

    /// Rests upright so the spark stays recognisable, then flicks a quarter turn (which lands on the same shape).
    private func quarterTurn() -> CAAnimation {
        let anim = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        anim.values = [0, 0, -Double.pi / 2]
        anim.keyTimes = [0, 0.8, 1]
        anim.timingFunctions = [CAMediaTimingFunction(name: .linear), CAMediaTimingFunction(name: .easeInEaseOut)]
        anim.duration = 3.5
        anim.repeatCount = .infinity
        anim.timeOffset = phase
        anim.isRemovedOnCompletion = false
        anim.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        return anim
    }

    private func loop(
        _ target: CALayer, _ key: String, _ keyPath: String,
        from: Double, to: Double, duration: Double
    ) {
        let anim = CABasicAnimation(keyPath: keyPath)
        anim.fromValue = from
        anim.toValue = to
        anim.duration = duration
        anim.autoreverses = true
        anim.repeatCount = .infinity
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        anim.timeOffset = phase
        anim.isRemovedOnCompletion = false
        anim.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        target.add(anim, forKey: key)
    }

    private func hop() {
        let anim = CABasicAnimation(keyPath: "transform.translation.y")
        anim.fromValue = 0
        anim.toValue = 3.0
        anim.duration = 0.22
        anim.autoreverses = true
        anim.repeatCount = 4
        anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        gradient.add(anim, forKey: "hop")
    }
}
