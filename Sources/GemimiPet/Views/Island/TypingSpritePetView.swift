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

/// Subtle fixed-point vertical float transition anchored strictly at Hakimi's head (no long screen-spanning travel).
private struct MicroVerticalFloatModifier: ViewModifier {
    let yOffset: CGFloat
    let opacity: Double
    let scale: CGFloat

    func body(content: Content) -> some View {
        content
            .offset(y: yOffset)
            .scaleEffect(scale, anchor: .bottom)
            .opacity(opacity)
    }
}

private extension AnyTransition {
    static func microHeadFloat(
        enterY: CGFloat = 9,
        exitY: CGFloat = -5,
        enterScale: CGFloat = 0.97
    ) -> AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: MicroVerticalFloatModifier(yOffset: enterY, opacity: 0.0, scale: enterScale),
                identity: MicroVerticalFloatModifier(yOffset: 0, opacity: 1.0, scale: 1.0)
            ),
            removal: .modifier(
                active: MicroVerticalFloatModifier(yOffset: exitY, opacity: 0.0, scale: 0.99),
                identity: MicroVerticalFloatModifier(yOffset: 0, opacity: 1.0, scale: 1.0)
            )
        )
    }
}

/// Alcove-inspired 3-bar fluid light waveform for active Antigravity sessions (throttled 20Hz Canvas — zero SwiftUI layout churn!).
private struct FluidPulseBarsView: View {
    let isHighTempo: Bool
    let tintPair: [Color]

    init(
        isHighTempo: Bool,
        tintPair: [Color] = [
            Color(red: 0.99, green: 0.90, blue: 0.68),
            Color(red: 0.78, green: 0.68, blue: 1.00)
        ]
    ) {
        self.isHighTempo = isHighTempo
        self.tintPair = tintPair
    }

    var body: some View {
        PulseBarsLayerView(isHighTempo: isHighTempo, tintPair: tintPair)
            .frame(width: 11, height: 11)
            .allowsHitTesting(false)
    }
}

/// The bars run as Core Animation loops: a SwiftUI timeline here re-laid out the whole widget 20 times a second.
private struct PulseBarsLayerView: NSViewRepresentable {
    let isHighTempo: Bool
    let tintPair: [Color]

    func makeNSView(context: Context) -> PulseBarsNSView { PulseBarsNSView() }

    func updateNSView(_ view: PulseBarsNSView, context: Context) {
        view.configure(isHighTempo: isHighTempo, colors: tintPair.map { NSColor($0).cgColor })
    }
}

private final class PulseBarsNSView: NSView {
    private let bars = (0..<3).map { _ in CAGradientLayer() }
    private var isHighTempo: Bool?
    private var colors: [CGColor] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for (idx, bar) in bars.enumerated() {
            bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            bar.bounds = CGRect(x: 0, y: 0, width: 2.2, height: 6.75)
            bar.position = CGPoint(x: CGFloat(idx) * 4.2 + 1.4, y: 5.5)
            bar.cornerRadius = 1.1
            bar.startPoint = CGPoint(x: 0.5, y: 1)
            bar.endPoint = CGPoint(x: 0.5, y: 0)
            layer?.addSublayer(bar)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { startAnimating() }
    }

    func configure(isHighTempo: Bool, colors: [CGColor]) {
        if colors != self.colors {
            self.colors = colors
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            bars.forEach { $0.colors = colors }
            CATransaction.commit()
        }
        if isHighTempo != self.isHighTempo {
            self.isHighTempo = isHighTempo
            startAnimating()
        }
    }

    private func startAnimating() {
        let speed = (isHighTempo ?? false) ? 6.2 : 3.2
        for (idx, bar) in bars.enumerated() {
            let pulse = CABasicAnimation(keyPath: "bounds.size.height")
            pulse.fromValue = 3.5
            pulse.toValue = 10.0
            pulse.duration = .pi / speed
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            pulse.timeOffset = Double(idx) * 1.15 / speed
            pulse.isRemovedOnCompletion = false
            pulse.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            bar.add(pulse, forKey: "pulse")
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
    @State private var lastHoverStrokeX: CGFloat?
    @State private var hoverStrokeCount: Int = 0
    @State private var lastHoverStrokeAt: Date = .distantPast

    public static let widgetWidth: CGFloat = 304
    public static let widgetHeight: CGFloat = 418
    private static let spriteDisplaySize: CGFloat = 222

    public static func spriteSize(forScalePercent percent: Int) -> CGFloat {
        let clamped = CGFloat(min(max(percent, 70), 135)) / 100.0
        return (spriteDisplaySize * clamped).rounded()
    }

    public static func widgetSize(forScalePercent percent: Int) -> CGSize {
        let clamped = CGFloat(min(max(percent, 70), 135)) / 100.0
        let s = spriteSize(forScalePercent: percent)
        return CGSize(
            width: max(268, (widgetWidth * clamped).rounded()),
            height: s + 196
        )
    }

    private var currentSpriteSize: CGFloat {
        Self.spriteSize(forScalePercent: state.save.widgetScalePercent)
    }

    private var currentWidgetSize: CGSize {
        Self.widgetSize(forScalePercent: state.save.widgetScalePercent)
    }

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
        state.save.inputMode.allowsUserKeyboard && !state.hasInputPermission && (!state.save.clickThroughLocked || state.isOptionPeekActive)
    }

    private var hasActiveParticles: Bool {
        !state.starlightParticles.isEmpty || !state.keyGlowPulses.isEmpty || !state.popups.isEmpty
    }

    public var body: some View {
        let sSize = currentSpriteSize
        let wSize = currentWidgetSize
        let activeFamiliars: [SubagentActivityDetail] = (state.agyActivity != .idle)
            ? (state.displayedSession?.subagents ?? [])
            : []
        let showRadarExpanded = isHovering && (!state.save.clickThroughLocked || state.isOptionPeekActive)

        ZStack(alignment: .bottom) {
            // 0. Swarm status strip under the keyboard + boost speed sparks
            SwarmFamiliarsView(
                familiars: activeFamiliars,
                workMode: (state.agyActivity != .idle) ? state.activeWorkMode : .normal,
                spriteSize: sSize,
                stageWidth: wSize.width
            )
            .padding(.bottom, shouldShowKeyboardPermPill ? 28 : 3)
            .zIndex(12)

            ZStack(alignment: .topLeading) {
                // 1. Direct-bridged Metal Live2D Renderer
                Live2DPetMetalView(
                    idleOrMoodPose: baseMoodPose,
                    facialExpression: state.activeExpression,
                    bridge: state.live2dBridge
                )
                .frame(width: sSize, height: sSize)
                .shadow(
                    color: Color(red: 0.16, green: 0.10, blue: 0.30).opacity(0.22),
                    radius: 10,
                    y: 5
                )
                .allowsHitTesting(false)

                // 2. Keycap Glow + Gentle Upward Stardust Layer
                overlayLayer
                    .frame(width: sSize, height: sSize)
                    .allowsHitTesting(false)

                // 3. Interactive Hit Surface (Mug Sip + Keyboard Tap + Zone-Aware Touch + Drag)
                Color.clear
                    .frame(width: sSize, height: sSize)
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture()
                            .onEnded { event in
                                let nx = event.location.x / max(1, sSize)
                                let ny = event.location.y / max(1, sSize)
                                if nx >= 0.76 && ny >= 0.71 {
                                    state.handleCozyMugClick()
                                } else if ny > 0.72 && nx >= 0.25 && nx < 0.76 {
                                    let clickedHand: TapHand = nx < 0.54 ? .left : .right
                                    brain.handleKeyImpact(KeyZoneImpact(hand: clickedHand, keySpot: CGPoint(x: nx, y: ny)))
                                } else {
                                    state.handleSpatialPetTouch(nx: nx, ny: ny)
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
                    .onContinuousHover { phase in
                        switch phase {
                        case let .active(loc):
                            let nx = loc.x / max(1, sSize)
                            let ny = loc.y / max(1, sSize)
                            // Deliberate affectionate head-stroke petting across Hakimi's crown (3 gentle back-and-forth sweeps) triggers `petNuzzle`!
                            if ny >= 0.12 && ny <= 0.38 && nx >= 0.24 && nx <= 0.76 {
                                state.live2dBridge.notifyPetStroke(normalizedX: Float(nx))
                                let now = Date()
                                if let prevX = lastHoverStrokeX, abs(nx - prevX) >= 0.085 {
                                    if now.timeIntervalSince(lastHoverStrokeAt) <= 1.3 {
                                        hoverStrokeCount += 1
                                    } else {
                                        hoverStrokeCount = 1
                                    }
                                    lastHoverStrokeX = nx
                                    lastHoverStrokeAt = now
                                    if hoverStrokeCount >= 3 && state.typingCombo == 0 && !state.isHandsOffKeyboard {
                                        hoverStrokeCount = 0
                                        state.handleCrownPetStroke(now: now)
                                    }
                                } else if lastHoverStrokeX == nil {
                                    lastHoverStrokeX = nx
                                }
                            } else {
                                lastHoverStrokeX = nil
                            }
                        case .ended:
                            lastHoverStrokeX = nil
                            hoverStrokeCount = 0
                        }
                    }
            }
            .frame(width: sSize, height: sSize)
            .padding(.bottom, shouldShowKeyboardPermPill ? 28 : 4)
            .contextMenu {
                Menu("神态与微表情（16 态）") {
                    ForEach(FacialExpression.allCases) { expr in
                        Button {
                            state.previewMicroExpression(expr, duration: 5.0)
                        } label: {
                            Text(state.activeExpression == expr ? "✓ \(expr.displayTitle)" : expr.displayTitle)
                        }
                    }
                }
                Menu("挂件尺寸（\(state.save.widgetScalePercent)%）") {
                    ForEach([(75, "小巧 75%"), (90, "紧凑 90%"), (100, "标准 100%"), (115, "舒展 115%"), (130, "大屏 130%")], id: \.0) { pct, label in
                        Button {
                            state.setWidgetScalePercent(pct)
                        } label: {
                            Text(state.save.widgetScalePercent == pct ? "✓ \(label)" : label)
                        }
                    }
                }
                Divider()
                Menu("监听模式（当前：\(state.save.inputMode.shortTitle)）") {
                    ForEach(CompanionInputMode.allCases) { mode in
                        Button {
                            state.setInputMode(mode)
                        } label: {
                            Text(state.save.inputMode == mode ? "✓ \(mode.shortTitle)" : mode.shortTitle)
                        }
                    }
                }
                Menu("常规透明度（\(state.save.widgetOpacityPercent)%）") {
                    ForEach([100, 85, 70, 50, 35, 25], id: \.self) { pct in
                        Button {
                            state.setWidgetOpacityPercent(pct)
                        } label: {
                            Text(state.save.widgetOpacityPercent == pct ? "✓ \(pct)%" : "\(pct)%")
                        }
                    }
                }
                Menu("穿透透明度（\(state.save.clickThroughOpacityPercent)%）") {
                    ForEach([100, 85, 78, 60, 45, 30], id: \.self) { pct in
                        Button {
                            state.setClickThroughOpacityPercent(pct)
                        } label: {
                            Text(state.save.clickThroughOpacityPercent == pct ? "✓ \(pct)%" : "\(pct)%")
                        }
                    }
                }
                if LaunchAtLoginManager.isSupportedAppBundle {
                    Button(LaunchAtLoginManager.isEnabled ? "✓ 开机自动启动" : "开机自动启动") {
                        _ = LaunchAtLoginManager.setEnabled(!LaunchAtLoginManager.isEnabled)
                    }
                }
                Button(state.save.attentionNotificationsEnabled ? "✓ 待确认 / 中断时发系统通知" : "待确认 / 中断时发系统通知") {
                    state.toggleAttentionNotifications()
                }
                Button(state.save.quietInFullScreen ? "✓ 全屏时保持安静，结束后汇总" : "全屏时保持安静，结束后汇总") {
                    state.toggleQuietInFullScreen()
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
                Button(state.save.clickThroughLocked ? "恢复鼠标互动" : "开启鼠标穿透（按住 ⌥ 可临时摸猫）") {
                    state.save.clickThroughLocked.toggle()
                    state.persistSave()
                }
                Divider()
                Button("退出 Gemimi") {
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

            // 5. Head-Anchored Floating Slot (Stardust Drop / Drop Halo / Speech Cloud / AI Telemetry Card)
            //    Outer `.padding(.bottom, ...)` anchors the slot right above Hakimi's head so every transition travels
            //    only a crisp ~6–9pt micro-float right at her head (never flying up from the bottom of the widget!).
            ZStack(alignment: .bottom) {
                if let offer = state.pendingDropOffer {
                    stardustDropActionBar(offer: offer)
                        .zIndex(20)
                        .transition(.microHeadFloat(enterY: 8, exitY: -5, enterScale: 0.94))
                } else if state.isDropTargeted {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10, weight: .bold))
                        Text("松手投喂给 Gemimi")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.45, green: 0.36, blue: 0.88).opacity(0.92),
                                        Color(red: 0.24, green: 0.68, blue: 0.88).opacity(0.92)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .overlay(Capsule().stroke(Color.white.opacity(0.55), lineWidth: 0.8))
                    )
                    .shadow(color: accent.opacity(0.32), radius: 9, y: 3)
                    .padding(.bottom, 4)
                    .transition(.microHeadFloat(enterY: 6, exitY: -4, enterScale: 0.95))
                    .allowsHitTesting(false)
                } else if let recap = state.awayRecap {
                    AwayRecapCard(recap: recap, onOpen: { item in
                        state.selectSessionInCarousel(id: item.sessionID)
                        state.awayRecap = nil
                        DropPayloadAnalyzer.activateAntigravityApp()
                    }, onDismiss: { state.awayRecap = nil })
                    .padding(.bottom, 6)
                    .zIndex(18)
                    .transition(.microHeadFloat(enterY: 8, exitY: -5, enterScale: 0.95))
                } else if let bubble = state.speechBubble {
                    porcelainSpeechCloud(text: bubble)
                        .padding(.bottom, 2)
                        .transition(.microHeadFloat(enterY: 7, exitY: -4, enterScale: 0.95))
                        .allowsHitTesting(false)
                } else if state.agyActivity != .idle, let session = state.displayedSession {
                    // 6. Minimalist Health Pill at Rest -> Expands on Hover / Option-Peek into Compact Swarm & Session Radar!
                    let ordered = state.orderedActiveSessions
                    let idx = ordered.firstIndex(where: { $0.id == session.id }) ?? 0
                    opticalAntigravityTelemetryCard(
                        session: session,
                        orderedSessions: ordered,
                        currentIndex: idx,
                        expanded: showRadarExpanded
                    )
                    .padding(.bottom, 8)
                    .zIndex(15)
                    .transition(.microHeadFloat(enterY: 8, exitY: -4, enterScale: 0.97))
                }
            }
            .padding(.bottom, sSize - (state.activeWorkMode == .swarm ? 4 : 10) + (shouldShowKeyboardPermPill ? 20 : 0))

            // 7. Sleek Optical Hover Micro-Bar (anchored neatly beside Gemimi's upper-right edge, reachable while holding `Option` ⌥!)
            if showRadarExpanded {
                HStack(spacing: 5) {
                    if state.save.clickThroughLocked && state.isOptionPeekActive {
                        Text("⌥ 互动")
                            .font(.system(size: 8.8, weight: .bold, design: .rounded))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(accent.opacity(0.12)))
                    } else if state.typingCombo >= 3 {
                        Text("×\(state.typingCombo)")
                            .font(.system(size: 9.2, weight: .bold, design: .rounded))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(Color.white.opacity(0.90)))
                    }

                    hoverIconButton(symbol: "slider.horizontal.3", tint: inkColor, help: "打开面板") {
                        onOpenPopover()
                    }
                    hoverIconButton(
                        symbol: state.save.clickThroughLocked ? "hand.point.up.left" : "eye.slash",
                        tint: state.save.clickThroughLocked ? accent : inkColor,
                        help: state.save.clickThroughLocked ? "关闭鼠标穿透" : "开启鼠标穿透（按住 ⌥ 可临时摸猫）"
                    ) {
                        state.save.clickThroughLocked.toggle()
                        state.persistSave()
                    }
                    hoverIconButton(symbol: "xmark", tint: Color(red: 0.82, green: 0.28, blue: 0.36), help: "退出") {
                        onQuitApp()
                    }
                }
                .padding(3.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 1.00, green: 0.996, blue: 1.00).opacity(0.95),
                                    Color(red: 0.968, green: 0.958, blue: 0.996).opacity(0.93)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            Capsule(style: .continuous).stroke(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.96),
                                        Color(red: 0.66, green: 0.58, blue: 0.88).opacity(0.28)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.8
                            )
                        )
                        .shadow(color: Color(red: 0.24, green: 0.16, blue: 0.44).opacity(0.09), radius: 4, y: 1.5)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.bottom, shouldShowKeyboardPermPill ? 32 : 8)
                .padding(.trailing, 6)
                .zIndex(25)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.24), value: state.speechBubble)
        .animation(.easeOut(duration: 0.26), value: state.pendingDropOffer)
        .animation(.easeOut(duration: 0.26), value: state.awayRecap)
        .animation(.easeOut(duration: 0.26), value: state.agyActivity)
        .animation(.easeOut(duration: 0.26), value: state.activeWorkMode)
        .animation(.easeInOut(duration: 0.36), value: state.focusedSessionID)
        .animation(.spring(response: 0.28, dampingFraction: 0.80), value: showRadarExpanded)
        .animation(.easeInOut(duration: 0.42), value: state.sessionCarouselIndex)
        .animation(.easeInOut(duration: 0.42), value: state.subagentTickerIndex)
        .frame(width: wSize.width, height: wSize.height, alignment: .bottom)
        .onHover { hovering in
            state.isCarouselHoverPaused = hovering
            withAnimation(.easeInOut(duration: 0.16)) {
                isHovering = hovering
            }
        }
    }

    // MARK: - Optical Glass & Porcelain Components

    private func modeTintPair(for workMode: AntigravityWorkMode) -> [Color]? {
        switch workMode {
        case .normal:
            return nil
        case .swarm:
            return [Color(red: 0.88, green: 0.58, blue: 0.12), Color(red: 0.56, green: 0.40, blue: 0.88)]
        case .boost:
            return [Color(red: 0.08, green: 0.66, blue: 0.84), Color(red: 0.90, green: 0.64, blue: 0.12)]
        case .plan:
            return [Color(red: 0.22, green: 0.48, blue: 0.88), Color(red: 0.48, green: 0.40, blue: 0.88)]
        case .goal:
            return [Color(red: 0.82, green: 0.58, blue: 0.14), Color(red: 0.16, green: 0.66, blue: 0.54)]
        case .browser:
            return [Color(red: 0.86, green: 0.52, blue: 0.14), Color(red: 0.18, green: 0.62, blue: 0.82)]
        }
    }

    private func descriptor(
        for phase: AntigravityActivityPhase,
        workMode: AntigravityWorkMode = .normal,
        hasError: Bool = false
    ) -> (status: String, isHighTempo: Bool, tint: [Color]) {
        let errorTint = [Color(red: 0.88, green: 0.34, blue: 0.32), Color(red: 0.90, green: 0.54, blue: 0.18)]
        let baseTint = hasError ? errorTint : modeTintPair(for: workMode)
        switch phase {
        case .idle:
            return ("待命中", false, baseTint ?? [accent, accent.opacity(0.65)])
        case .awaitingUser:
            return ("等你确认", false, hasError ? errorTint : [Color(red: 0.86, green: 0.40, blue: 0.66), Color(red: 0.54, green: 0.42, blue: 0.88)])
        case .thinking:
            let label: String
            switch workMode {
            case .swarm: label = "蜂群编排中"
            case .boost: label = "超频推演中"
            case .plan: label = "规划推演中"
            case .goal: label = "守望规划中"
            case .browser: label = "浏览规划中"
            case .normal: label = "思考构思中"
            }
            return (label, workMode == .boost, baseTint ?? [Color(red: 0.20, green: 0.58, blue: 0.86), Color(red: 0.52, green: 0.40, blue: 0.86)])
        case let .editingCode(fileName):
            let text = (fileName?.isEmpty == false) ? "编写 \(fileName!)" : "编写代码中"
            return (text, true, baseTint ?? [Color(red: 0.14, green: 0.68, blue: 0.52), Color(red: 0.50, green: 0.40, blue: 0.86)])
        case .runningCommand:
            return (hasError ? "命令异常" : "运行终端命令", workMode == .boost, baseTint ?? [Color(red: 0.88, green: 0.54, blue: 0.16), Color(red: 0.86, green: 0.36, blue: 0.30)])
        case let .researching(toolName):
            return (toolName, workMode == .boost, baseTint ?? [Color(red: 0.16, green: 0.62, blue: 0.82), Color(red: 0.46, green: 0.42, blue: 0.86)])
        case let .backgroundTask(label):
            let prefix = (workMode == .swarm) ? "" : "后台 · "
            return ("\(prefix)\(label)", workMode == .boost, baseTint ?? [Color(red: 0.86, green: 0.56, blue: 0.14), Color(red: 0.16, green: 0.64, blue: 0.82)])
        }
    }

    private func wispAccentColor(_ kind: SubagentWispKind) -> Color {
        switch kind {
        case .researchCyan: return Color(red: 0.12, green: 0.62, blue: 0.80)
        case .browserAmber: return Color(red: 0.86, green: 0.54, blue: 0.14)
        case .creativePink: return Color(red: 0.82, green: 0.34, blue: 0.70)
        case .generalViolet: return Color(red: 0.49, green: 0.41, blue: 0.88)
        case .swarmGold: return Color(red: 0.88, green: 0.58, blue: 0.10)
        case .urgentCoral: return Color(red: 0.88, green: 0.32, blue: 0.34)
        }
    }

    private func sessionDotColor(for session: AntigravitySessionSnapshot) -> Color {
        if session.hasActiveError() {
            return Color(red: 0.90, green: 0.32, blue: 0.32)
        }
        if session.isAwaitingUser {
            return Color(red: 0.86, green: 0.40, blue: 0.66)
        }
        if case .awaitingUser = session.phase {
            return Color(red: 0.86, green: 0.40, blue: 0.66)
        }
        if let tint = modeTintPair(for: session.workMode)?.first {
            return tint
        }
        return descriptor(for: session.phase, workMode: session.workMode).tint.first ?? accent
    }

    private func workerStatusColor(_ status: SwarmWorkerStatus) -> Color {
        switch status {
        case .working: return Color(red: 0.14, green: 0.72, blue: 0.46)
        case .background: return Color(red: 0.14, green: 0.64, blue: 0.84)
        case .waiting: return Color(red: 0.62, green: 0.58, blue: 0.76)
        case .stalled: return Color(red: 0.90, green: 0.54, blue: 0.14)
        case .alert: return Color(red: 0.90, green: 0.28, blue: 0.30)
        }
    }

    private func boardKindColor(_ kind: SwarmBoardEventKind) -> Color {
        switch kind {
        case .urgent: return Color(red: 0.90, green: 0.28, blue: 0.30)
        case .breakthrough: return Color(red: 0.88, green: 0.58, blue: 0.10)
        case .handoff: return Color(red: 0.44, green: 0.40, blue: 0.84)
        }
    }

    internal func opticalAntigravityTelemetryCard(
        session: AntigravitySessionSnapshot,
        orderedSessions: [AntigravitySessionSnapshot],
        currentIndex: Int,
        expanded: Bool = false
    ) -> some View {
        let totalSessions = orderedSessions.count
        let hasErr = session.hasActiveError() || session.hasUrgentSwarmBoard()
        let info = descriptor(for: session.phase, workMode: session.workMode, hasError: hasErr)
        let phaseAccent = info.tint.first ?? accent
        let now = Date()

        if !expanded {
            return AnyView(
                minimalistHealthPill(
                    session: session,
                    totalSessions: totalSessions,
                    hasErr: hasErr,
                    info: info,
                    phaseAccent: phaseAccent
                )
            )
        }

        // Expanded Hover / Option-Peek Swarm & Multi-Session Radar Card!
        let goalText = session.primaryGoalText
        let stepProgress = session.stepProgress
        let recentBoard = Array(session.swarmBoardRecent.prefix(2))
        let maxVisibleWorkers = recentBoard.isEmpty ? 4 : 3
        let visibleWorkers = Array(session.subagents.prefix(maxVisibleWorkers))
        let extraWorkers = max(0, session.swarmTotalAliveCount - visibleWorkers.count)

        return AnyView(
            VStack(alignment: .leading, spacing: 4.0) {
                // Row 0: Multi-Session Constellation Switcher (when >= 2 concurrent sessions)
                if totalSessions > 1 {
                    let visibleSessions = Array(orderedSessions.prefix(3))
                    HStack(spacing: 3.5) {
                        ForEach(visibleSessions) { item in
                            let isSelected = (item.id == session.id)
                            let dotCol = sessionDotColor(for: item)
                            let shortName = item.workspace.flatMap { $0.isEmpty ? nil : $0 } ?? "会话"
                            Button {
                                withAnimation(.easeInOut(duration: 0.24)) {
                                    state.selectSessionInCarousel(id: item.id)
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    if item.hasActiveError() || item.hasUrgentSwarmBoard() {
                                        Image(systemName: "exclamationmark.circle.fill")
                                            .font(.system(size: 7.5, weight: .bold))
                                            .foregroundStyle(dotCol)
                                    } else if item.workMode != .normal {
                                        Image(systemName: item.workMode.symbolName)
                                            .font(.system(size: 7.2, weight: .bold))
                                            .foregroundStyle(dotCol)
                                    } else {
                                        Circle()
                                            .fill(dotCol)
                                            .frame(width: 4.5, height: 4.5)
                                    }

                                    Text(shortName)
                                        .font(.system(size: 8.4, weight: isSelected ? .bold : .medium, design: .rounded))
                                        .foregroundStyle(isSelected ? inkColor : inkColor.opacity(0.60))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(isSelected ? Color.white.opacity(0.95) : accent.opacity(0.06))
                                )
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(isSelected ? dotCol.opacity(0.45) : Color.clear, lineWidth: 0.7)
                                )
                                .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        if totalSessions > 3 {
                            Text("+\(totalSessions - 3)")
                                .font(.system(size: 7.8, weight: .bold, design: .monospaced))
                                .foregroundStyle(inkColor.opacity(0.55))
                        }
                        Spacer(minLength: 2)
                        Text("\(currentIndex + 1)/\(totalSessions)")
                            .font(.system(size: 8.0, weight: .bold, design: .monospaced))
                            .foregroundStyle(inkColor.opacity(0.48))
                    }

                    Rectangle()
                        .fill(Color(red: 0.56, green: 0.48, blue: 0.80).opacity(0.13))
                        .frame(height: 0.6)
                }

                // Row 1: Header (Mode Badge + Status / Swarm Live Ratio)
                HStack(spacing: 5) {
                    FluidPulseBarsView(isHighTempo: info.isHighTempo, tintPair: info.tint)

                    if let modeBadge = session.workMode.shortBadge {
                        HStack(spacing: 2.5) {
                            Image(systemName: session.workMode.symbolName)
                                .font(.system(size: 7.6, weight: .bold))
                            Text(modeBadge)
                                .font(.system(size: 8.6, weight: .bold, design: .rounded))
                        }
                        .foregroundStyle(phaseAccent)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Capsule(style: .continuous).fill(phaseAccent.opacity(0.13)))
                    } else if let ws = session.workspace, !ws.isEmpty {
                        Text(ws)
                            .font(.system(size: 8.8, weight: .bold, design: .rounded))
                            .foregroundStyle(phaseAccent)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule(style: .continuous).fill(phaseAccent.opacity(0.10)))
                    }

                    let concern = state.sessionConcerns[session.id]
                    Text(concern ?? (session.workMode == .swarm ? session.swarmTitle : nil) ?? info.status)
                        .font(.system(size: 9.8, weight: .semibold, design: .rounded))
                        .foregroundStyle(concern == nil ? inkColor : AwayRecap.Kind.stalled.color)
                        .lineLimit(1)

                    Spacer(minLength: 2)

                    if session.workMode == .swarm && session.swarmTotalAliveCount > 0 {
                        let active = session.swarmWorkingCount
                        let total = session.swarmTotalAliveCount
                        Text(active > 0 ? "\(active)/\(total) 跑" : "\(total) 待命")
                            .font(.system(size: 8.2, weight: .bold, design: .rounded))
                            .foregroundStyle(active > 0 ? Color(red: 0.14, green: 0.68, blue: 0.44) : inkColor.opacity(0.55))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule().fill(
                                    (active > 0 ? Color(red: 0.14, green: 0.72, blue: 0.46) : inkColor).opacity(0.10)
                                )
                            )
                    } else if hasErr {
                        Text("异常")
                            .font(.system(size: 8.0, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(red: 0.88, green: 0.30, blue: 0.32))
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color(red: 0.90, green: 0.32, blue: 0.32).opacity(0.12)))
                    }
                }

                // Row 2: Live Plan Goal Line or Step Progress Bar
                if let stepProgress, stepProgress.total > 0 {
                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 4) {
                            Text(stepProgress.badgeText)
                                .font(.system(size: 8.2, weight: .bold, design: .monospaced))
                                .foregroundStyle(phaseAccent)
                            Text(stepProgress.currentTitle ?? goalText ?? "执行计划中")
                                .font(.system(size: 9.0, weight: .medium, design: .rounded))
                                .foregroundStyle(inkColor.opacity(0.76))
                                .lineLimit(1)
                        }
                        GeometryReader { barGeo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(phaseAccent.opacity(0.14))
                                Capsule()
                                    .fill(LinearGradient(colors: info.tint, startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(6.0, barGeo.size.width * CGFloat(stepProgress.fraction)))
                            }
                        }
                        .frame(height: 2.5)
                    }
                } else if let goalText, !goalText.isEmpty, goalText != session.swarmTitle {
                    Text(goalText)
                        .font(.system(size: 8.8, weight: .medium, design: .rounded))
                        .foregroundStyle(inkColor.opacity(0.70))
                        .lineLimit(1)
                }

                // Row 3: Live Worker Matrix (Real Status + Real Task/Board Activity!)
                if !visibleWorkers.isEmpty {
                    Rectangle()
                        .fill(Color(red: 0.56, green: 0.48, blue: 0.80).opacity(0.12))
                        .frame(height: 0.6)

                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(visibleWorkers) { w in
                            HStack(spacing: 4.5) {
                                Circle()
                                    .fill(workerStatusColor(w.status))
                                    .frame(width: 5.2, height: 5.2)

                                Text(w.role)
                                    .font(.system(size: 8.6, weight: .bold, design: .rounded))
                                    .foregroundStyle(wispAccentColor(w.kind))
                                    .lineLimit(1)
                                    .layoutPriority(1)

                                if let task = w.goal, !task.isEmpty, task != w.status.shortLabel {
                                    Text(task)
                                        .font(.system(size: 8.4, weight: .regular, design: .rounded))
                                        .foregroundStyle(inkColor.opacity(0.68))
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 2)

                                Text(w.status.shortLabel)
                                    .font(.system(size: 7.6, weight: .semibold, design: .rounded))
                                    .foregroundStyle(workerStatusColor(w.status))
                                    .lineLimit(1)
                            }
                        }
                        if extraWorkers > 0 {
                            Text("还有 \(extraWorkers) 位星灵 · 点菜单栏看完整雷达")
                                .font(.system(size: 7.8, weight: .medium, design: .rounded))
                                .foregroundStyle(inkColor.opacity(0.48))
                        }
                    }
                }

                // Row 4: Live `board.jsonl` Recent Highlights (Latest 2 posts)
                if !recentBoard.isEmpty {
                    Rectangle()
                        .fill(Color(red: 0.56, green: 0.48, blue: 0.80).opacity(0.12))
                        .frame(height: 0.6)

                    VStack(alignment: .leading, spacing: 2.5) {
                        ForEach(recentBoard) { post in
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(boardKindColor(post.kind))
                                    .frame(width: 4.5, height: 4.5)
                                Text(post.agent)
                                    .font(.system(size: 8.2, weight: .bold, design: .rounded))
                                    .foregroundStyle(inkColor.opacity(0.84))
                                    .lineLimit(1)
                                Text(post.summary)
                                    .font(.system(size: 8.2, weight: .regular, design: .rounded))
                                    .foregroundStyle(inkColor.opacity(0.66))
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                let rel = post.relativeTimeLabel(now: now)
                                if !rel.isEmpty {
                                    Text(rel)
                                        .font(.system(size: 7.4, weight: .medium, design: .monospaced))
                                        .foregroundStyle(inkColor.opacity(0.45))
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7.5)
            .frame(maxWidth: 256, alignment: .leading)
            .background(porcelainCardBackground(cornerRadius: 13, phaseAccent: phaseAccent, hasErr: hasErr, isElevatedMode: session.workMode != .normal))
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .onTapGesture { handleCardTap(session: session, totalSessions: totalSessions) }
        )
    }

    /// A session that needs the user (or is the only one) opens Antigravity; otherwise the tap cycles sessions.
    private func handleCardTap(session: AntigravitySessionSnapshot, totalSessions: Int) {
        if session.isAwaitingUser || session.hasActiveError() || totalSessions <= 1 {
            DropPayloadAnalyzer.activateAntigravityApp()
        } else {
            withAnimation(.easeInOut(duration: 0.28)) {
                state.advanceSessionCarousel(manual: true)
            }
        }
    }

    /// Ultra-clean resting single-row Health Pill: shows unmistakable Swarm worker health dots or crisp single-line mode/phase with zero text noise!
    private func minimalistHealthPill(
        session: AntigravitySessionSnapshot,
        totalSessions: Int,
        hasErr: Bool,
        info: (status: String, isHighTempo: Bool, tint: [Color]),
        phaseAccent: Color
    ) -> some View {
        HStack(spacing: 5.5) {
            FluidPulseBarsView(isHighTempo: info.isHighTempo, tintPair: info.tint)

            if session.workMode == .swarm {
                let working = session.swarmWorkingCount
                let alerts = session.swarmAlertCount
                let total = max(session.swarmTotalAliveCount, session.subagents.count)

                HStack(spacing: 2.5) {
                    Image(systemName: hasErr || alerts > 0 ? "exclamationmark.triangle.fill" : "hexagon.fill")
                        .font(.system(size: 7.8, weight: .bold))
                    Text(hasErr || alerts > 0 ? "告警" : "蜂群")
                        .font(.system(size: 9.0, weight: .bold, design: .rounded))
                }
                .foregroundStyle(hasErr || alerts > 0 ? Color(red: 0.88, green: 0.28, blue: 0.30) : phaseAccent)
                .lineLimit(1)

                // Live Worker Health Dot Matrix (vivid green=working, cyan=background, muted=waiting, coral=alert)
                if !session.subagents.isEmpty {
                    HStack(spacing: 3.0) {
                        ForEach(Array(session.subagents.prefix(6))) { worker in
                            Circle()
                                .fill(workerStatusColor(worker.status))
                                .frame(width: 5.6, height: 5.6)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.white.opacity(0.85), lineWidth: 0.6)
                                )
                        }
                    }
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(phaseAccent.opacity(0.08)))
                }

                if total > 0 {
                    Text(working > 0 ? "\(working)/\(total)" : "待命")
                        .font(.system(size: 8.8, weight: .bold, design: .monospaced))
                        .foregroundStyle(working > 0 ? inkColor.opacity(0.85) : inkColor.opacity(0.55))
                        .lineLimit(1)
                }
            } else {
                if let modeBadge = session.workMode.shortBadge {
                    HStack(spacing: 2.5) {
                        Image(systemName: session.workMode.symbolName)
                            .font(.system(size: 7.8, weight: .bold))
                        Text(modeBadge)
                            .font(.system(size: 8.8, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(phaseAccent)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule(style: .continuous).fill(phaseAccent.opacity(0.13)))
                    .lineLimit(1)
                } else if let ws = session.workspace, !ws.isEmpty {
                    Text(ws)
                        .font(.system(size: 8.8, weight: .bold, design: .rounded))
                        .foregroundStyle(phaseAccent)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule(style: .continuous).fill(phaseAccent.opacity(0.10)))
                        .lineLimit(1)
                }

                let concern = state.sessionConcerns[session.id]
                Text(concern ?? info.status)
                    .font(.system(size: 9.8, weight: .semibold, design: .rounded))
                    .foregroundStyle(concern == nil ? inkColor : AwayRecap.Kind.stalled.color)
                    .lineLimit(1)

                if let step = session.stepProgress, step.total > 0 {
                    Text(step.badgeText)
                        .font(.system(size: 8.4, weight: .bold, design: .monospaced))
                        .foregroundStyle(phaseAccent)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(phaseAccent.opacity(0.10)))
                }
            }

            if totalSessions > 1 {
                Text("+\(totalSessions - 1)")
                    .font(.system(size: 8.0, weight: .bold, design: .monospaced))
                    .foregroundStyle(inkColor.opacity(0.62))
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1.2)
                    .background(Capsule().fill(Color.black.opacity(0.055)))
            }
        }
        .padding(.horizontal, 9.5)
        .padding(.vertical, 5.0)
        .background(porcelainCardBackground(cornerRadius: 14, phaseAccent: phaseAccent, hasErr: hasErr, isElevatedMode: session.workMode != .normal))
        .contentShape(Capsule())
        .onTapGesture { handleCardTap(session: session, totalSessions: totalSessions) }
        .help("悬停查看详情；待确认或中断时点击回到 Antigravity（穿透模式下按住 ⌥）")
    }

    private func porcelainCardBackground(
        cornerRadius: CGFloat,
        phaseAccent: Color,
        hasErr: Bool,
        isElevatedMode: Bool
    ) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 1.00, green: 0.996, blue: 1.00).opacity(0.96),
                        Color(red: 0.968, green: 0.958, blue: 0.996).opacity(0.94)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.96),
                                phaseAccent.opacity(hasErr ? 0.54 : (isElevatedMode ? 0.44 : 0.30))
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: hasErr ? 1.05 : 0.85
                    )
            )
            .shadow(color: Color(red: 0.24, green: 0.16, blue: 0.44).opacity(0.10), radius: 4.5, y: 1.5)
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
                SpeechCloudShape()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 1.00, green: 0.996, blue: 1.00).opacity(0.96),
                                Color(red: 0.968, green: 0.958, blue: 0.996).opacity(0.94)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                SpeechCloudShape()
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.96),
                                Color(red: 0.66, green: 0.58, blue: 0.88).opacity(0.30)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
            )
            .shadow(color: Color(red: 0.24, green: 0.16, blue: 0.44).opacity(0.09), radius: 4.5, y: 1.5)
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

    private func stardustDropActionBar(offer: StardustDropOffer) -> some View {
        VStack(spacing: 4) {
            Text(offer.shortSummary)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .foregroundStyle(inkColor.opacity(0.68))
                .lineLimit(1)

            HStack(spacing: 5) {
                Button {
                    state.executeDropPurifyCopy()
                } label: {
                    Text(offer.kind.purifyButtonTitle)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.94))
                                .overlay(Capsule().stroke(accent.opacity(0.28), lineWidth: 0.7))
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    state.executeDropSendToAntigravity()
                } label: {
                    Text("🚀 交给 AI")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [accent, Color(red: 0.24, green: 0.62, blue: 0.86)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    state.pendingDropOffer = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(inkColor.opacity(0.55))
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.black.opacity(0.06)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6.5)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.00, green: 0.996, blue: 1.00).opacity(0.96),
                            Color(red: 0.968, green: 0.958, blue: 0.996).opacity(0.94)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.96),
                                    Color(red: 0.66, green: 0.58, blue: 0.88).opacity(0.30)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.8
                        )
                )
        )
        .shadow(color: Color(red: 0.24, green: 0.16, blue: 0.44).opacity(0.09), radius: 4.5, y: 1.5)
    }

    // MARK: - Overlay (Keycap Glow + Upward Stardust Motes)

    @ViewBuilder
    private var overlayLayer: some View {
        if hasActiveParticles {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                drawOverlayContent(now: timeline.date)
            }
        } else {
            drawOverlayContent(now: Date())
        }
    }

    private func drawOverlayContent(now: Date) -> some View {
        let s = currentSpriteSize
        let pScale = s / Self.spriteDisplaySize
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
                    let radius = (6.8 * p.scale * pScale) * CGFloat(0.45 + 0.58 * fade)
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
                let maxDur: Double = (pop.style == .heart) ? 1.25 : 1.65
                let age = min(max(now.timeIntervalSince(pop.createdAt), 0), maxDur)
                let prog = CGFloat(age / maxDur)
                switch pop.style {
                case .heart:
                    let curY = pop.y * s - prog * 24
                    Image(systemName: "heart.fill")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color(red: 0.94, green: 0.48, blue: 0.68))
                        .scaleEffect(1.0 + prog * 0.22)
                        .opacity(Double(1.0 - prog))
                        .position(x: pop.x * s, y: curY)
                case let .musicNote(alt):
                    let swayX = sin(prog * .pi * 2.0) * (alt ? -7.0 : 7.0)
                    let curY = pop.y * s - prog * 28
                    Text(alt ? "♫" : "♪")
                        .font(.system(size: alt ? 12.5 : 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.72, green: 0.60, blue: 1.00),
                                    Color(red: 0.48, green: 0.86, blue: 1.00)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: Color(red: 0.56, green: 0.44, blue: 0.92).opacity(0.35), radius: 3)
                        .rotationEffect(.degrees(Double(swayX * 1.6)))
                        .scaleEffect(0.86 + sin(.pi * prog) * 0.26)
                        .opacity(Double(sin(.pi * prog) * 0.92))
                        .position(x: pop.x * s + swayX, y: curY)
                case let .sleepZzz(alt):
                    let driftX = prog * (alt ? 10.0 : 14.0)
                    let curY = pop.y * s - prog * 26
                    Text(alt ? "Z" : "z")
                        .font(.system(size: alt ? 13 : 10.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.84, green: 0.78, blue: 1.00),
                                    Color(red: 0.64, green: 0.84, blue: 1.00)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: Color(red: 0.42, green: 0.34, blue: 0.78).opacity(0.40), radius: 3)
                        .rotationEffect(.degrees(Double(alt ? 8 : -6)))
                        .scaleEffect(0.75 + sin(.pi * prog) * 0.32)
                        .opacity(Double(sin(.pi * prog) * 0.86))
                        .position(x: pop.x * s + driftX, y: curY)
                }
            }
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
