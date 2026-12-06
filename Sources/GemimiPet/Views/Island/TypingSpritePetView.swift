import AppKit
import SwiftUI

public struct TypingSpritePetView: View {
    @ObservedObject public var state: GameState
    public let brain: GardenerBrain
    public let typingMonitor: GlobalTypingMonitor
    public let onOpenPopover: () -> Void
    public let onQuitApp: () -> Void
    public let onBeginDragWindow: () -> Void
    public let onUpdateDragWindow: () -> Void
    public let onEndDragWindow: () -> Void

    @State private var isHovering = false

    public static let widgetWidth: CGFloat = 248
    public static let widgetHeight: CGFloat = 272
    private static let spriteDisplaySize: CGFloat = 222

    private let inkColor = Color(red: 0.24, green: 0.18, blue: 0.36)
    private let accent = Color(red: 0.49, green: 0.41, blue: 0.88)

    public init(
        state: GameState,
        brain: GardenerBrain,
        typingMonitor: GlobalTypingMonitor,
        onOpenPopover: @escaping () -> Void,
        onQuitApp: @escaping () -> Void,
        onBeginDragWindow: @escaping () -> Void,
        onUpdateDragWindow: @escaping () -> Void,
        onEndDragWindow: @escaping () -> Void
    ) {
        self.state = state
        self.brain = brain
        self.typingMonitor = typingMonitor
        self.onOpenPopover = onOpenPopover
        self.onQuitApp = onQuitApp
        self.onBeginDragWindow = onBeginDragWindow
        self.onUpdateDragWindow = onUpdateDragWindow
        self.onEndDragWindow = onEndDragWindow
    }

    private var baseMoodPose: SpriteName {
        if state.currentMood == .hiss || state.currentMood == .hungry || state.currentMood == .cpuOverheat {
            return .pout
        }
        return .idle
    }

    private var hasActiveParticles: Bool {
        !state.starlightParticles.isEmpty || !state.popups.isEmpty
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            ZStack(alignment: .topLeading) {
                // 1. Direct-bridged Metal Live2D Renderer
                Live2DPetMetalView(
                    idleOrMoodPose: baseMoodPose,
                    bridge: state.live2dBridge
                )
                .frame(width: Self.spriteDisplaySize, height: Self.spriteDisplaySize)
                .shadow(color: Color(red: 0.16, green: 0.10, blue: 0.30).opacity(0.24), radius: 9, y: 5)
                .allowsHitTesting(false)

                // 2. Pot Progress Ring + Active Starlight Particle Layer (60fps TimelineView ONLY while particles fly!)
                overlayLayer
                    .frame(width: Self.spriteDisplaySize, height: Self.spriteDisplaySize)
                    .allowsHitTesting(false)

                // 3. Interactive Hit Surface
                Color.clear
                    .frame(width: Self.spriteDisplaySize, height: Self.spriteDisplaySize)
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture()
                            .onEnded { event in
                                let nx = event.location.x / Self.spriteDisplaySize
                                let ny = event.location.y / Self.spriteDisplaySize
                                if nx > 0.79 && ny > 0.68 {
                                    if state.activePlot.isMature {
                                        state.harvestActivePot()
                                    } else {
                                        onOpenPopover()
                                    }
                                } else if ny > 0.72 && nx >= 0.25 && nx <= 0.79 {
                                    let clickedHand: TapHand = nx < 0.55 ? .left : .right
                                    brain.handleKeyImpact(KeyZoneImpact(hand: clickedHand, keySpot: CGPoint(x: nx, y: ny)))
                                } else {
                                    state.handlePetClickOrPoke()
                                }
                            }
                    )
                    .gesture(
                        DragGesture(minimumDistance: 4)
                            .onChanged { _ in
                                onBeginDragWindow()
                                onUpdateDragWindow()
                            }
                            .onEnded { _ in
                                onEndDragWindow()
                            }
                    )
            }
            .frame(width: Self.spriteDisplaySize, height: Self.spriteDisplaySize)
            .padding(.bottom, state.hasInputPermission ? 4 : 28)
            .contextMenu {
                if state.activePlot.isMature, let crop = state.activePlot.crop {
                    Button("收果入仓：\(crop.displayName)") {
                        state.harvestActivePot()
                    }
                    Divider()
                }
                Button("打开小面板...") {
                    onOpenPopover()
                }
                if !state.hasInputPermission {
                    Button("打开系统设置 -> 输入监控") {
                        typingMonitor.requestSystemPermissionPrompt()
                        typingMonitor.openSystemInputMonitoringSettings()
                    }
                    Button("已开权限？点此重启生效") {
                        typingMonitor.relaunchSelf()
                    }
                }
                Button(state.save.clickThroughLocked ? "恢复鼠标互动" : "开启鼠标穿透（从顶部菜单栏恢复）") {
                    state.save.clickThroughLocked.toggle()
                    state.persistSave()
                }
                Divider()
                Button("退出哈基米") {
                    onQuitApp()
                }
            }

            // 4. Honest Hardware-HID Status Pill (Handles macOS ad-hoc rebuild toggle refresh!)
            if !state.hasInputPermission && !state.save.clickThroughLocked {
                HStack(spacing: 4) {
                    Button {
                        typingMonitor.requestSystemPermissionPrompt()
                        typingMonitor.openSystemInputMonitoringSettings()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "keyboard")
                                .font(.system(size: 9.5, weight: .bold))
                            Text("开键盘权限(若已勾请关开一次)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(accent))
                    }
                    .buttonStyle(.plain)
                    .help("点击打开「隐私与安全性 -> 输入监控」：勾选星芒哈基米（若原本已勾上，请关一下再重新打开），然后点右侧『生效』")

                    Button {
                        typingMonitor.relaunchSelf()
                    } label: {
                        Text("↻生效")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.white.opacity(0.95)))
                    }
                    .buttonStyle(.plain)
                    .help("开关勾选完成后点此一键重启连接键盘驱动")
                }
                .shadow(color: .black.opacity(0.15), radius: 4, y: 1)
                .padding(.bottom, 2)
            }

            // 5. Manga Speech Bubble
            if let bubble = state.speechBubble {
                Text(bubble)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(inkColor)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .frame(maxWidth: 224)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.white.opacity(0.96))
                            .shadow(color: Color.purple.opacity(0.16), radius: 6, y: 2)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color(red: 0.56, green: 0.45, blue: 0.78), lineWidth: 1.6)
                    )
                    .offset(y: -Self.spriteDisplaySize - (state.hasInputPermission ? 0 : 18))
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                    .allowsHitTesting(false)
            }

            // 6. Hover Micro-Bar
            if isHovering && !state.save.clickThroughLocked {
                HStack(spacing: 5) {
                    if state.readyOrderCount > 0 {
                        Button(action: onOpenPopover) {
                            Text("📦\(state.readyOrderCount)单可交")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color(red: 0.92, green: 0.52, blue: 0.18)))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    } else if state.typingCombo >= 2 {
                        Text("✦\(state.typingCombo)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.92)))
                    }

                    hoverIconButton(symbol: "slider.horizontal.3", tint: inkColor, help: "打开面板") {
                        onOpenPopover()
                    }
                    hoverIconButton(symbol: "eye.slash", tint: inkColor, help: "鼠标穿透（从菜单栏恢复）") {
                        state.save.clickThroughLocked = true
                        state.persistSave()
                    }
                    hoverIconButton(symbol: "xmark", tint: Color(red: 0.88, green: 0.26, blue: 0.34), help: "退出哈基米") {
                        onQuitApp()
                    }
                }
                .padding(4)
                .background(
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, 6)
                .padding(.trailing, 6)
                .transition(.opacity)
            }
        }
        .frame(width: Self.widgetWidth, height: Self.widgetHeight, alignment: .bottom)
        .opacity(state.save.clickThroughLocked ? 0.58 : 1.0)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
    }

    private func hoverIconButton(symbol: String, tint: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 21, height: 21)
                .background(Circle().fill(Color.white.opacity(0.88)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Overlay (Sleeps at 0% CPU when idle; animates at 60fps when particles fly!)

    @ViewBuilder
    private var overlayLayer: some View {
        if hasActiveParticles {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                drawOverlayContent(now: timeline.date)
            }
        } else {
            drawOverlayContent(now: Date())
        }
    }

    private func drawOverlayContent(now: Date) -> some View {
        let s = Self.spriteDisplaySize
        return ZStack {
            Canvas { ctx, size in
                if let glowPt = state.lastKeyGlowPoint,
                   let glowAt = state.lastKeyGlowAt {
                    let age = now.timeIntervalSince(glowAt)
                    let maxAge: Double = (state.lastKeyGlowKind == .enterKey) ? 0.34 : 0.24
                    if age < maxAge {
                        let alpha = (1.0 - age / maxAge) * 0.94
                        let center = CGPoint(x: glowPt.x * size.width, y: glowPt.y * size.height)

                        if state.lastKeyGlowKind == .spacebar {
                            // Exact fit over the illustrated golden Spacebar closest to Hakimi (`(0.588, 0.764)`, `-10.2°`)!
                            ctx.drawLayer { l in
                                l.translateBy(x: center.x, y: center.y)
                                l.rotate(by: .degrees(-10.2))
                                let barRect = CGRect(x: -19, y: -3.5, width: 38, height: 7)
                                l.fill(
                                    Path(roundedRect: barRect, cornerRadius: 3.5),
                                    with: .linearGradient(
                                        Gradient(colors: [
                                            Color(red: 1.0, green: 0.94, blue: 0.62).opacity(alpha),
                                            Color(red: 0.82, green: 0.64, blue: 1.0).opacity(alpha)
                                        ]),
                                        startPoint: CGPoint(x: -19, y: 0),
                                        endPoint: CGPoint(x: 19, y: 0)
                                    )
                                )
                            }
                        } else {
                            let baseR: CGFloat = (state.lastKeyGlowKind == .enterKey) ? 22 : 14
                            let r: CGFloat = max(4, baseR - CGFloat(age * 28))
                            let glowRect = CGRect(x: center.x - r, y: center.y - r * 0.62, width: r * 2, height: r * 1.24)
                            ctx.fill(
                                Path(ellipseIn: glowRect),
                                with: .radialGradient(
                                    Gradient(colors: [
                                        Color(red: 1.0, green: 0.95, blue: 0.68).opacity(alpha),
                                        Color(red: 0.74, green: 0.56, blue: 1.0).opacity(alpha * 0.6),
                                        .clear
                                    ]),
                                    center: center,
                                    startRadius: 1,
                                    endRadius: r
                                )
                            )
                        }
                    }
                }

                if let crop = state.activePlot.crop {
                    let potCenter = CGPoint(x: size.width * 0.882, y: size.height * 0.825)
                    let prog = CGFloat(state.activePlot.progress)
                    if prog > 0.01 {
                        var arc = Path()
                        arc.addArc(
                            center: potCenter,
                            radius: 20,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + Double(prog) * 360.0),
                            clockwise: false
                        )
                        ctx.stroke(arc, with: .color(crop.primaryColor.opacity(0.76)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    }

                    let bloomCenter = CGPoint(x: size.width * 0.882, y: size.height * 0.718)
                    if state.activePlot.isMature {
                        let bloomStar = fourPointStar(center: bloomCenter, radius: 9.8)
                        ctx.fill(
                            bloomStar,
                            with: .linearGradient(
                                Gradient(colors: [crop.accentColor, crop.primaryColor]),
                                startPoint: CGPoint(x: bloomCenter.x - 10, y: bloomCenter.y - 10),
                                endPoint: CGPoint(x: bloomCenter.x + 10, y: bloomCenter.y + 10)
                            )
                        )
                        ctx.stroke(bloomStar, with: .color(.white), style: StrokeStyle(lineWidth: 1.3))
                    } else if prog >= 0.32 {
                        let budR = 4.0 + prog * 3.5
                        ctx.fill(fourPointStar(center: bloomCenter, radius: budR), with: .color(crop.accentColor.opacity(0.92)))
                    }
                }

                for p in state.starlightParticles {
                    let u = min(max(now.timeIntervalSince(p.createdAt) / p.duration, 0), 1)
                    let cu = CGFloat(u)
                    let oneMinus = 1.0 - cu
                    let px = (oneMinus * oneMinus * p.startX + 2 * oneMinus * cu * p.controlX + cu * cu * p.endX) * size.width
                    let py = (oneMinus * oneMinus * p.startY + 2 * oneMinus * cu * p.controlY + cu * cu * p.endY) * size.height

                    let fade = sin(.pi * u)
                    let radius = (7.6 * p.scale) * CGFloat(0.45 + 0.65 * fade)
                    let center = CGPoint(x: px, y: py)

                    let glowR = radius * 2.0
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: px - glowR, y: py - glowR, width: glowR * 2, height: glowR * 2)),
                        with: .radialGradient(
                            Gradient(colors: [starColor(p.colorIndex).opacity(0.58 * fade), .clear]),
                            center: center,
                            startRadius: 0,
                            endRadius: glowR
                        )
                    )
                    ctx.fill(fourPointStar(center: center, radius: radius), with: .color(starColor(p.colorIndex).opacity(min(1.0, fade * 1.3))))
                    ctx.fill(fourPointStar(center: center, radius: radius * 0.45), with: .color(.white.opacity(fade)))
                }
            }

            if state.activePlot.isMature {
                Text("✦ 可收果")
                    .font(.system(size: 9.5, weight: .black, design: .rounded))
                    .foregroundStyle(Color(red: 0.40, green: 0.28, blue: 0.72))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color(red: 1.0, green: 0.96, blue: 0.80)))
                    .overlay(Capsule().stroke(Color(red: 0.86, green: 0.68, blue: 0.28), lineWidth: 1))
                    .position(x: s * 0.88, y: s * 0.63)
            }

            ForEach(state.popups) { pop in
                let age = min(max(now.timeIntervalSince(pop.createdAt), 0), 1.25)
                let prog = CGFloat(age / 1.25)
                popupItem(pop: pop, progress: prog, size: s)
            }
        }
    }

    @ViewBuilder
    private func popupItem(pop: FloatingPopup, progress: CGFloat, size s: CGFloat) -> some View {
        let curY = pop.y * s - progress * 28
        switch pop.style {
        case let .coin(amt, isCrit):
            Text(isCrit ? "✦ +\(amt)!" : "+\(amt) ✦")
                .font(.system(size: isCrit ? 12 : 10.5, weight: .black, design: .rounded))
                .foregroundStyle(Color(red: 0.44, green: 0.30, blue: 0.82))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.white.opacity(0.94)))
                .opacity(Double(1.0 - progress))
                .position(x: pop.x * s, y: curY)

        case let .harvest(symbol, stored, coins, isCrit):
            HStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 9.5, weight: .bold))
                Text(stored > 0 ? "+\(stored) · +\(coins)✦" : "+\(coins)✦")
                    .font(.system(size: isCrit ? 11 : 10, weight: .black, design: .rounded))
            }
            .foregroundStyle(Color(red: 0.38, green: 0.28, blue: 0.76))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.white.opacity(0.95)))
            .opacity(Double(1.0 - progress))
            .position(x: pop.x * s, y: curY)

        case .heart:
            Image(systemName: "heart.fill")
                .font(.system(size: 13))
                .foregroundStyle(Color(red: 0.96, green: 0.44, blue: 0.66))
                .scaleEffect(1.0 + progress * 0.25)
                .opacity(Double(1.0 - progress))
                .position(x: pop.x * s, y: curY)
        }
    }

    private func starColor(_ index: Int) -> Color {
        switch index % 3 {
        case 0: return Color(red: 0.46, green: 0.68, blue: 1.00)
        case 1: return Color(red: 0.78, green: 0.56, blue: 1.00)
        default: return Color(red: 1.00, green: 0.82, blue: 0.48)
        }
    }

    private func fourPointStar(center: CGPoint, radius r: CGFloat) -> Path {
        var p = Path()
        let w = r * 0.23
        p.move(to: CGPoint(x: center.x, y: center.y - r))
        p.addQuadCurve(to: CGPoint(x: center.x + r, y: center.y), control: CGPoint(x: center.x + w, y: center.y - w))
        p.addQuadCurve(to: CGPoint(x: center.x, y: center.y + r), control: CGPoint(x: center.x + w, y: center.y + w))
        p.addQuadCurve(to: CGPoint(x: center.x - r, y: center.y), control: CGPoint(x: center.x - w, y: center.y + w))
        p.addQuadCurve(to: CGPoint(x: center.x, y: center.y - r), control: CGPoint(x: center.x - w, y: center.y - w))
        p.closeSubpath()
        return p
    }
}
