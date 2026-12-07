import AppKit
import SwiftUI

/// Smooth rounded speech cloud with a delicate bottom-center pointer tail.
private struct SpeechCloudShape: Shape {
    func path(in rect: CGRect) -> Path {
        let tailWidth: CGFloat = 10
        let tailHeight: CGFloat = 5
        let bodyRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(10, rect.height - tailHeight))
        let r = min(14, bodyRect.height * 0.48)

        var p = Path()
        p.move(to: CGPoint(x: bodyRect.minX + r, y: bodyRect.minY))
        p.addLine(to: CGPoint(x: bodyRect.maxX - r, y: bodyRect.minY))
        p.addArc(center: CGPoint(x: bodyRect.maxX - r, y: bodyRect.minY + r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: bodyRect.maxX, y: bodyRect.maxY - r))
        p.addArc(center: CGPoint(x: bodyRect.maxX - r, y: bodyRect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)

        // Smooth curved pointer tail at bottom center
        let midX = bodyRect.midX
        p.addLine(to: CGPoint(x: midX + tailWidth * 0.5, y: bodyRect.maxY))
        p.addQuadCurve(
            to: CGPoint(x: midX, y: rect.maxY),
            control: CGPoint(x: midX + tailWidth * 0.18, y: rect.maxY)
        )
        p.addQuadCurve(
            to: CGPoint(x: midX - tailWidth * 0.5, y: bodyRect.maxY),
            control: CGPoint(x: midX - tailWidth * 0.18, y: rect.maxY)
        )

        p.addLine(to: CGPoint(x: bodyRect.minX + r, y: bodyRect.maxY))
        p.addArc(center: CGPoint(x: bodyRect.minX + r, y: bodyRect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: bodyRect.minX, y: bodyRect.minY + r))
        p.addArc(center: CGPoint(x: bodyRect.minX + r, y: bodyRect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

/// Alcove-inspired 3-bar fluid light waveform for active Antigravity sessions.
private struct FluidPulseBarsView: View {
    let isHighTempo: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate * (isHighTempo ? 6.2 : 3.2)
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { idx in
                    let wave = 0.5 + 0.5 * sin(t + Double(idx) * 1.15)
                    let barH = 3.5 + CGFloat(wave) * 6.5
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.99, green: 0.90, blue: 0.68),
                                    Color(red: 0.78, green: 0.68, blue: 1.00)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 2.2, height: barH)
                }
            }
            .frame(width: 11, height: 11)
        }
    }
}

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
    public static let widgetHeight: CGFloat = 296
    private static let spriteDisplaySize: CGFloat = 222

    private let inkColor = Color(red: 0.22, green: 0.18, blue: 0.31)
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
        if state.currentMood == .hiss || state.currentMood == .cpuOverheat {
            return .pout
        }
        return .idle
    }

    private var shouldShowKeyboardPermPill: Bool {
        state.save.inputMode.allowsUserKeyboard && !state.hasInputPermission && !state.save.clickThroughLocked
    }

    private var hasActiveParticles: Bool {
        !state.starlightParticles.isEmpty || !state.keyGlowPulses.isEmpty || !state.popups.isEmpty
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            ZStack(alignment: .topLeading) {
                // 1. Direct-bridged Metal Live2D Renderer (decoupled 7-expression facial rig + 3D hologram + latte steam!)
                Live2DPetMetalView(
                    idleOrMoodPose: baseMoodPose,
                    facialExpression: state.activeExpression,
                    bridge: state.live2dBridge
                )
                .frame(width: Self.spriteDisplaySize, height: Self.spriteDisplaySize)
                .shadow(color: Color(red: 0.16, green: 0.10, blue: 0.30).opacity(0.22), radius: 10, y: 5)
                .allowsHitTesting(false)

                // 2. Keycap Glow + Gentle Upward Stardust Layer
                overlayLayer
                    .frame(width: Self.spriteDisplaySize, height: Self.spriteDisplaySize)
                    .allowsHitTesting(false)

                // 3. Interactive Hit Surface (Mug Sip + Keyboard Tap + Head Pet + Drag)
                Color.clear
                    .frame(width: Self.spriteDisplaySize, height: Self.spriteDisplaySize)
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture()
                            .onEnded { event in
                                let nx = event.location.x / Self.spriteDisplaySize
                                let ny = event.location.y / Self.spriteDisplaySize
                                if nx >= 0.76 && ny >= 0.71 {
                                    state.handleCozyMugClick()
                                } else if ny > 0.72 && nx >= 0.25 && nx < 0.76 {
                                    let clickedHand: TapHand = nx < 0.54 ? .left : .right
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
            .padding(.bottom, shouldShowKeyboardPermPill ? 28 : 4)
            .contextMenu {
                Menu("监听模式（当前：\(state.save.inputMode.shortTitle)）") {
                    ForEach(CompanionInputMode.allCases) { mode in
                        Button {
                            state.setInputMode(mode)
                        } label: {
                            Text(state.save.inputMode == mode ? "✓ \(mode.shortTitle)" : mode.shortTitle)
                        }
                    }
                }
                Button(state.isFocusTimerRunning() ? "结束当前专注计时" : "开启 25 分钟专注") {
                    state.toggleFocusTimer()
                }
                Button("打开控制面板...") {
                    onOpenPopover()
                }
                if state.save.inputMode.allowsUserKeyboard && !state.hasInputPermission {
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

            // 4. Refined Permission Pill (Hidden in `antigravityOnly` mode)
            if shouldShowKeyboardPermPill {
                HStack(spacing: 5) {
                    Button {
                        typingMonitor.requestSystemPermissionPrompt()
                        typingMonitor.openSystemInputMonitoringSettings()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "keyboard")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text("开启键盘感应")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(.white.opacity(0.95))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(Color(red: 0.22, green: 0.18, blue: 0.34).opacity(0.84))
                                .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 0.6))
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        typingMonitor.relaunchSelf()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(inkColor)
                            .frame(width: 22, height: 22)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.90))
                                    .overlay(Circle().stroke(Color.white, lineWidth: 0.6))
                            )
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("授权完成后点击重启生效")
                }
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                .padding(.bottom, 2)
            }

            // 5. Frosted Porcelain Speech Cloud (Soft optical rim + pointer tail)
            if let bubble = state.speechBubble {
                porcelainSpeechCloud(text: bubble)
                    .offset(y: -Self.spriteDisplaySize + 6 - (shouldShowKeyboardPermPill ? 18 : 0))
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.92, anchor: .bottom).combined(with: .opacity),
                        removal: .opacity
                    ))
                    .allowsHitTesting(false)
            } else if state.agyActivity != .idle, let info = antigravityDescriptor {
                // 6. Optical Velvet-Glass Antigravity Live Capsule (Shown cleanly above her when no speech cloud overlaps!)
                opticalAntigravityCapsule(workspace: info.workspace, status: info.status, isHighTempo: info.isHighTempo)
                    .offset(y: -Self.spriteDisplaySize + 10 - (shouldShowKeyboardPermPill ? 18 : 0))
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.90, anchor: .bottom).combined(with: .opacity),
                        removal: .scale(scale: 0.94, anchor: .bottom).combined(with: .opacity)
                    ))
                    .allowsHitTesting(false)
            }

            // 7. Sleek Optical Hover Micro-Bar
            if isHovering && !state.save.clickThroughLocked {
                HStack(spacing: 5) {
                    if let rem = state.remainingFocusSeconds() {
                        HStack(spacing: 3) {
                            Image(systemName: "timer")
                                .font(.system(size: 9, weight: .semibold))
                            Text(String(format: "%02d:%02d", rem / 60, rem % 60))
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        }
                        .foregroundStyle(accent)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.90)))
                    } else if state.typingCombo >= 3 {
                        Text("×\(state.typingCombo)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.90)))
                    }

                    hoverIconButton(symbol: "slider.horizontal.3", tint: inkColor, help: "打开面板") {
                        onOpenPopover()
                    }
                    hoverIconButton(symbol: "eye.slash", tint: inkColor, help: "鼠标穿透（从菜单栏恢复）") {
                        state.save.clickThroughLocked = true
                        state.persistSave()
                    }
                    hoverIconButton(symbol: "xmark", tint: Color(red: 0.82, green: 0.28, blue: 0.36), help: "退出") {
                        onQuitApp()
                    }
                }
                .padding(4)
                .background(
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(
                            Capsule().stroke(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.65), Color.white.opacity(0.15)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.6
                            )
                        )
                        .shadow(color: .black.opacity(0.10), radius: 6, y: 2)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, 6)
                .padding(.trailing, 6)
                .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.80), value: state.speechBubble)
        .animation(.spring(response: 0.36, dampingFraction: 0.80), value: state.agyActivity)
        .frame(width: Self.widgetWidth, height: Self.widgetHeight, alignment: .bottom)
        .opacity(state.save.clickThroughLocked ? 0.58 : 1.0)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.16)) {
                isHovering = hovering
            }
        }
    }

    // MARK: - Optical Glass & Porcelain Components

    private func opticalAntigravityCapsule(workspace: String?, status: String, isHighTempo: Bool) -> some View {
        HStack(spacing: 6.5) {
            FluidPulseBarsView(isHighTempo: isHighTempo)

            HStack(spacing: 4) {
                if let workspace, !workspace.isEmpty {
                    Text(workspace)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.56))
                        .lineLimit(1)
                    Text("·")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.35))
                }
                Text(status)
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.94))
                    .lineLimit(1)
            }

            if state.activeSessionCount > 1 {
                Text("×\(state.activeSessionCount)")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.85))
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 5.5)
        .background(
            ZStack {
                Capsule(style: .continuous)
                    .fill(.ultraThinMaterial)
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.17, green: 0.14, blue: 0.26).opacity(0.82),
                                Color(red: 0.12, green: 0.10, blue: 0.19).opacity(0.88)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                // Top-lit overhead specular sheen
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.11), .clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
            }
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.42),
                            Color(red: 0.80, green: 0.72, blue: 1.00).opacity(0.18),
                            Color.white.opacity(0.06)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.65
                )
        )
        .shadow(color: Color(red: 0.28, green: 0.20, blue: 0.50).opacity(0.22), radius: 10, y: 4)
        .shadow(color: .black.opacity(0.14), radius: 2, y: 1)
    }

    private func porcelainSpeechCloud(text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(inkColor)
            .multilineTextAlignment(.center)
            .lineSpacing(1.5)
            .lineLimit(2)
            .padding(.horizontal, 12)
            .padding(.top, 7)
            .padding(.bottom, 11.5)
            .frame(maxWidth: 218)
            .background(
                ZStack {
                    SpeechCloudShape()
                        .fill(.ultraThinMaterial)
                    SpeechCloudShape()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 1.00, green: 0.995, blue: 1.00).opacity(0.92),
                                    Color(red: 0.965, green: 0.952, blue: 0.995).opacity(0.89)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                }
            )
            .overlay(
                SpeechCloudShape()
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.95),
                                Color(red: 0.66, green: 0.58, blue: 0.88).opacity(0.32)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
            )
            .shadow(color: Color(red: 0.24, green: 0.16, blue: 0.44).opacity(0.13), radius: 11, y: 4)
            .shadow(color: .black.opacity(0.05), radius: 2, y: 1)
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

    // MARK: - Overlay (Keycap Glow + Upward Stardust Motes)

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
                // 1. Simultaneous per-keycap isometric highlights (every pressed key glows flush on its exact keycap top face!)
                let uScale = size.width / 222.0
                for pulse in state.keyGlowPulses {
                    let age = now.timeIntervalSince(pulse.createdAt)
                    if age >= 0 && age < pulse.maxAge {
                        let alpha = pow(1.0 - age / pulse.maxAge, 1.35) * 0.94
                        let center = CGPoint(x: pulse.spot.x * size.width, y: pulse.spot.y * size.height)

                        ctx.drawLayer { l in
                            l.translateBy(x: center.x, y: center.y)

                            if pulse.kind == .spacebar {
                                // Pixel-fitted isometric sheared parallelogram matching the foreshortened golden Spacebar top face!
                                let rad = -8.6 * CGFloat.pi / 180.0
                                let shear: CGFloat = 0.62
                                l.concatenate(CGAffineTransform(
                                    a: cos(rad),
                                    b: sin(rad),
                                    c: cos(rad) * shear - sin(rad) * 0.92,
                                    d: sin(rad) * shear + cos(rad) * 0.92,
                                    tx: 0,
                                    ty: 0
                                ))

                                let kw: CGFloat = 33.4 * uScale
                                let kh: CGFloat = 2.9 * uScale
                                let bevelGlowRect = CGRect(x: -kw * 0.53, y: -kh * 0.62, width: kw * 1.06, height: kh * 1.50)
                                l.fill(
                                    Path(roundedRect: bevelGlowRect, cornerRadius: 1.6 * uScale),
                                    with: .color(Color(red: 1.0, green: 0.91, blue: 0.62).opacity(alpha * 0.30))
                                )

                                let barRect = CGRect(x: -kw * 0.5, y: -kh * 0.5, width: kw, height: kh)
                                l.fill(
                                    Path(roundedRect: barRect, cornerRadius: 1.25 * uScale),
                                    with: .linearGradient(
                                        Gradient(colors: [
                                            Color(red: 1.0, green: 0.97, blue: 0.80).opacity(alpha * 0.82),
                                            Color(red: 0.92, green: 0.80, blue: 1.0).opacity(alpha * 0.78)
                                        ]),
                                        startPoint: CGPoint(x: -kw * 0.5, y: 0),
                                        endPoint: CGPoint(x: kw * 0.5, y: 0)
                                    )
                                )
                            } else {
                                l.rotate(by: .degrees(-10.2))
                                let kw: CGFloat = ((pulse.kind == .enterKey) ? 14.6 : 10.5) * uScale
                                let kh: CGFloat = ((pulse.kind == .enterKey) ? 5.8 : 6.4) * uScale
                                let haloR = kw * 0.92
                                l.fill(
                                    Path(ellipseIn: CGRect(x: -haloR, y: -haloR * 0.62, width: haloR * 2, height: haloR * 1.24)),
                                    with: .radialGradient(
                                        Gradient(colors: [
                                            Color(red: 1.0, green: 0.92, blue: 0.68).opacity(alpha * 0.50),
                                            .clear
                                        ]),
                                        center: .zero,
                                        startRadius: 0,
                                        endRadius: haloR
                                    )
                                )
                                let capRect = CGRect(x: -kw * 0.5, y: -kh * 0.5, width: kw, height: kh)
                                l.fill(
                                    Path(roundedRect: capRect, cornerRadius: 2.1 * uScale),
                                    with: .linearGradient(
                                        Gradient(colors: [
                                            Color(red: 1.0, green: 0.97, blue: 0.82).opacity(alpha * 0.90),
                                            Color(red: 0.85, green: 0.72, blue: 1.0).opacity(alpha * 0.86)
                                        ]),
                                        startPoint: CGPoint(x: 0, y: -kh * 0.5),
                                        endPoint: CGPoint(x: 0, y: kh * 0.5)
                                    )
                                )
                            }
                        }
                    }
                }

                for p in state.starlightParticles {
                    let u = min(max(now.timeIntervalSince(p.createdAt) / p.duration, 0), 1)
                    let cu = CGFloat(u)
                    let px = (p.startX + p.driftX * cu) * size.width
                    let py = (p.startY - p.riseY * sin(.pi * 0.5 * cu)) * size.height

                    let fade = sin(.pi * u)
                    let radius = (6.8 * p.scale) * CGFloat(0.45 + 0.58 * fade)
                    let center = CGPoint(x: px, y: py)

                    let glowR = radius * 1.9
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: px - glowR, y: py - glowR, width: glowR * 2, height: glowR * 2)),
                        with: .radialGradient(
                            Gradient(colors: [starColor(p.colorIndex).opacity(0.48 * fade), .clear]),
                            center: center,
                            startRadius: 0,
                            endRadius: glowR
                        )
                    )
                    ctx.fill(fourPointStar(center: center, radius: radius), with: .color(starColor(p.colorIndex).opacity(min(1.0, fade * 1.2))))
                    ctx.fill(fourPointStar(center: center, radius: radius * 0.44), with: .color(.white.opacity(fade)))
                }
            }

            ForEach(state.popups) { pop in
                let age = min(max(now.timeIntervalSince(pop.createdAt), 0), 1.25)
                let prog = CGFloat(age / 1.25)
                let curY = pop.y * s - prog * 24
                Image(systemName: "heart.fill")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color(red: 0.94, green: 0.48, blue: 0.68))
                    .scaleEffect(1.0 + prog * 0.22)
                    .opacity(Double(1.0 - prog))
                    .position(x: pop.x * s, y: curY)
            }
        }
    }

    private var antigravityDescriptor: (workspace: String?, status: String, isHighTempo: Bool)? {
        let fallbackWS = state.activeSessions.values.max(by: { $0.updatedAt < $1.updatedAt })?.workspace
        switch state.agyActivity {
        case .idle:
            return nil
        case let .thinking(ws):
            return (ws ?? fallbackWS, "思考构思中", false)
        case let .editingCode(fileName):
            if let fileName, !fileName.isEmpty {
                return (fallbackWS, "编写 \(fileName)", true)
            }
            return (fallbackWS, "编写代码中", true)
        case .runningCommand:
            return (fallbackWS, "运行终端命令", false)
        case let .researching(toolName):
            return (fallbackWS, toolName, false)
        }
    }

    private func starColor(_ index: Int) -> Color {
        if index == 3 {
            return Color(red: 0.66, green: 0.88, blue: 1.00)
        }
        switch index % 3 {
        case 0: return Color(red: 0.56, green: 0.74, blue: 1.00)
        case 1: return Color(red: 0.80, green: 0.62, blue: 1.00)
        default: return Color(red: 1.00, green: 0.86, blue: 0.58)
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
