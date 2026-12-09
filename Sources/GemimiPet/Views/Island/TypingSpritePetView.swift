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

/// Alcove-inspired 3-bar fluid light waveform for active Antigravity sessions.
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
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate * (isHighTempo ? 6.2 : 3.2)
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { idx in
                    let wave = 0.5 + 0.5 * sin(t + Double(idx) * 1.15)
                    let barH = 3.5 + CGFloat(wave) * 6.5
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: tintPair,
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

    public static let widgetWidth: CGFloat = 264
    public static let widgetHeight: CGFloat = 318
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
                // 1. Direct-bridged Metal Live2D Renderer (decoupled 8-expression facial rig + 3D hologram + latte steam!)
                Live2DPetMetalView(
                    idleOrMoodPose: baseMoodPose,
                    facialExpression: state.activeExpression,
                    bridge: state.live2dBridge
                )
                .frame(width: Self.spriteDisplaySize, height: Self.spriteDisplaySize)
                .shadow(
                    color: wellnessHaloColor,
                    radius: state.activeWellnessAlert != nil ? 16 : 10,
                    y: state.activeWellnessAlert != nil ? 0 : 5
                )
                .allowsHitTesting(false)

                // 2. Keycap Glow + Gentle Upward Stardust Layer
                overlayLayer
                    .frame(width: Self.spriteDisplaySize, height: Self.spriteDisplaySize)
                    .allowsHitTesting(false)

                // 3. Interactive Hit Surface (Mug Sip + Keyboard Tap + Head Pet + Drag; Drop is handled by AppKit IslandDragDestinationView)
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
                if state.isFocusTimerRunning() {
                    Button("结束当前专注计时") {
                        state.toggleFocusTimer()
                    }
                } else {
                    Menu("开启番茄专注（\(state.save.focusDuration.label)）") {
                        ForEach(FocusDurationOption.allCases) { option in
                            Button {
                                state.startFocusTimer(option: option)
                            } label: {
                                Text(state.save.focusDuration == option ? "✓ \(option.rawValue) 分钟" : "\(option.rawValue) 分钟")
                            }
                        }
                    }
                }
                Menu("透明度（当前：\(state.save.widgetOpacityPercent)%）") {
                    ForEach([100, 85, 70, 50, 35], id: \.self) { pct in
                        Button {
                            state.setWidgetOpacityPercent(pct)
                        } label: {
                            Text(state.save.widgetOpacityPercent == pct ? "✓ \(pct)%" : "\(pct)%")
                        }
                    }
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

            // 4b. Persistent Visible Pomodoro Countdown Pill (always clear on desktop while focusing!)
            if state.focusEndAt != nil && !shouldShowKeyboardPermPill {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    if let rem = state.remainingFocusSeconds(at: context.date) {
                        let progress = state.focusProgressFraction(at: context.date)
                        let finalMinute = rem <= 60
                        HStack(spacing: 5.5) {
                            ZStack {
                                Circle()
                                    .stroke(Color.white.opacity(0.24), lineWidth: 2.0)
                                Circle()
                                    .trim(from: 0, to: CGFloat(progress))
                                    .stroke(
                                        finalMinute ? Color(red: 1.0, green: 0.72, blue: 0.32) : Color(red: 1.0, green: 0.56, blue: 0.50),
                                        style: StrokeStyle(lineWidth: 2.0, lineCap: .round)
                                    )
                                    .rotationEffect(.degrees(-90))
                            }
                            .frame(width: 11, height: 11)

                            Text(String(format: "专注 %02d:%02d", rem / 60, rem % 60))
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.96))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: finalMinute
                                            ? [Color(red: 0.86, green: 0.34, blue: 0.24).opacity(0.92), Color(red: 0.64, green: 0.22, blue: 0.28).opacity(0.92)]
                                            : [Color(red: 0.30, green: 0.22, blue: 0.54).opacity(0.88), Color(red: 0.20, green: 0.16, blue: 0.38).opacity(0.90)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 0.7))
                        )
                        .shadow(color: (finalMinute ? Color.orange : accent).opacity(0.32), radius: 7, y: 2)
                        .padding(.bottom, 2)
                        .onTapGesture {
                            onOpenPopover()
                        }
                    }
                }
            }

            // 5. Head-Anchored Floating Slot (Wellness Alert / Stardust Drop / Drop Halo / Speech Cloud / AI Telemetry Card)
            //    Outer `.padding(.bottom, ...)` anchors the slot right above Hakimi's head so every transition travels
            //    only a crisp ~6–9pt micro-float right at her head (never flying up from the bottom of the widget!).
            ZStack(alignment: .bottom) {
                if let alert = state.activeWellnessAlert {
                    wellnessReminderBanner(alert: alert)
                        .zIndex(25)
                        .transition(.microHeadFloat(enterY: 8, exitY: -5, enterScale: 0.94))
                } else if let offer = state.pendingDropOffer {
                    stardustDropActionBar(offer: offer)
                        .zIndex(20)
                        .transition(.microHeadFloat(enterY: 8, exitY: -5, enterScale: 0.94))
                } else if state.isDropTargeted {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10, weight: .bold))
                        Text("松手投喂给哈基米")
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
                } else if let bubble = state.speechBubble {
                    porcelainSpeechCloud(text: bubble)
                        .padding(.bottom, 2)
                        .transition(.microHeadFloat(enterY: 7, exitY: -4, enterScale: 0.95))
                        .allowsHitTesting(false)
                } else if state.agyActivity != .idle, let session = state.displayedSession {
                    // 6. Optical Velvet-Glass Antigravity Live Telemetry Card (Work Goal + Subagents + Calm Multi-Workspace Carousel)
                    let ordered = state.orderedActiveSessions
                    let idx = ordered.isEmpty ? 0 : (state.sessionCarouselIndex % ordered.count)
                    opticalAntigravityTelemetryCard(
                        session: session,
                        totalSessions: ordered.count,
                        currentIndex: idx
                    )
                    .padding(.bottom, 8)
                    .zIndex(15)
                    .transition(.microHeadFloat(enterY: 9, exitY: -5, enterScale: 0.97))
                }
            }
            .padding(.bottom, Self.spriteDisplaySize - 12 + (shouldShowKeyboardPermPill ? 20 : 0))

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
        .animation(.easeOut(duration: 0.24), value: state.speechBubble)
        .animation(.easeOut(duration: 0.26), value: state.pendingDropOffer)
        .animation(.easeOut(duration: 0.26), value: state.activeWellnessAlert)
        .animation(.easeOut(duration: 0.26), value: state.agyActivity)
        .animation(.easeInOut(duration: 0.42), value: state.sessionCarouselIndex)
        .animation(.easeInOut(duration: 0.42), value: state.subagentTickerIndex)
        .frame(width: Self.widgetWidth, height: Self.widgetHeight, alignment: .bottom)
        .opacity(state.effectiveWidgetOpacity)
        .animation(.easeOut(duration: 0.14), value: state.save.widgetOpacityPercent)
        .onHover { hovering in
            state.isCarouselHoverPaused = hovering
            withAnimation(.easeInOut(duration: 0.16)) {
                isHovering = hovering
            }
        }
    }

    // MARK: - Optical Glass & Porcelain Components

    private func descriptor(for phase: AntigravityActivityPhase) -> (status: String, isHighTempo: Bool, tint: [Color]) {
        switch phase {
        case .idle:
            return ("待命中", false, [Color.white, Color.white.opacity(0.7)])
        case .thinking:
            return ("思考构思中", false, [Color(red: 0.56, green: 0.90, blue: 1.00), Color(red: 0.78, green: 0.68, blue: 1.00)])
        case let .editingCode(fileName):
            let text = (fileName?.isEmpty == false) ? "编写 \(fileName!)" : "编写代码中"
            return (text, true, [Color(red: 0.45, green: 0.96, blue: 0.82), Color(red: 0.74, green: 0.66, blue: 1.00)])
        case .runningCommand:
            return ("运行终端命令", false, [Color(red: 1.00, green: 0.84, blue: 0.46), Color(red: 0.98, green: 0.60, blue: 0.40)])
        case let .researching(toolName):
            return (toolName, false, [Color(red: 0.50, green: 0.92, blue: 1.00), Color(red: 0.68, green: 0.74, blue: 1.00)])
        case let .backgroundTask(label):
            return ("后台 · \(label)", false, [Color(red: 1.00, green: 0.86, blue: 0.48), Color(red: 0.48, green: 0.92, blue: 1.00)])
        }
    }

    private func wispAccentColor(_ kind: SubagentWispKind) -> Color {
        switch kind {
        case .researchCyan: return Color(red: 0.40, green: 0.94, blue: 1.00)
        case .browserAmber: return Color(red: 1.00, green: 0.82, blue: 0.40)
        case .creativePink: return Color(red: 0.98, green: 0.62, blue: 0.92)
        case .generalViolet: return Color(red: 0.78, green: 0.68, blue: 1.00)
        }
    }

    private func opticalAntigravityTelemetryCard(
        session: AntigravitySessionSnapshot,
        totalSessions: Int,
        currentIndex: Int
    ) -> some View {
        let info = descriptor(for: session.phase)
        let goalText = session.primaryGoalText
        let activeSubagent: SubagentActivityDetail? = session.subagents.isEmpty
            ? nil
            : session.subagents[state.subagentTickerIndex % session.subagents.count]
        let isRichCard = (goalText != nil) || (activeSubagent != nil) || (totalSessions > 1)
        let cornerRadius: CGFloat = isRichCard ? 13.5 : 16

        return ZStack(alignment: .leading) {
            VStack(alignment: .leading, spacing: 4.5) {
            // Row 1: Waveform + Workspace Tag + Live Status + Multi-Workspace Carousel Indicator
            HStack(spacing: 5.5) {
                FluidPulseBarsView(isHighTempo: info.isHighTempo, tintPair: info.tint)

                if let ws = session.workspace, !ws.isEmpty {
                    Text(ws)
                        .font(.system(size: 9.2, weight: .bold, design: .rounded))
                        .foregroundStyle(info.tint.first ?? .white)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.11))
                        )
                        .lineLimit(1)
                }

                Text(info.status)
                    .font(.system(size: 10.2, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.95))
                    .lineLimit(1)

                if totalSessions > 1 {
                    Spacer(minLength: 4)
                    HStack(spacing: 3) {
                        ForEach(0..<min(totalSessions, 4), id: \.self) { i in
                            let isCurrent = (i == currentIndex % min(totalSessions, 4))
                            Capsule()
                                .fill(isCurrent ? Color.white.opacity(0.92) : Color.white.opacity(0.28))
                                .frame(width: isCurrent ? 8 : 3.5, height: 3.5)
                        }
                        Text("\(currentIndex + 1)/\(totalSessions)")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.72))
                            .padding(.leading, 1)
                    }
                }
            }

            // Row 2: Current Work Goal (`lastUserInput` / `update_focus`)
            if let goalText, !goalText.isEmpty {
                Rectangle()
                    .fill(Color.white.opacity(0.09))
                    .frame(height: 0.5)

                HStack(spacing: 4.5) {
                    Image(systemName: "scope")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color(red: 0.68, green: 0.88, blue: 1.00))

                    Text(goalText)
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.84))
                        .lineLimit(1)
                }
            }

            // Row 3: Active Subagent Role & Goal Strip
            if let sub = activeSubagent {
                HStack(spacing: 4.5) {
                    Circle()
                        .fill(wispAccentColor(sub.kind))
                        .frame(width: 5.5, height: 5.5)
                        .shadow(color: wispAccentColor(sub.kind).opacity(0.75), radius: 3)

                    Text(sub.role)
                        .font(.system(size: 9.0, weight: .bold, design: .rounded))
                        .foregroundStyle(wispAccentColor(sub.kind))
                        .lineLimit(1)

                    if let subGoal = sub.goal, !subGoal.isEmpty {
                        Text("·")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color.white.opacity(0.35))
                        Text(subGoal)
                            .font(.system(size: 9.0, weight: .medium, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.78))
                            .lineLimit(1)
                    }

                    if session.subagents.count > 1 {
                        Spacer(minLength: 2)
                        Text("+\(session.subagents.count - 1)")
                            .font(.system(size: 8.2, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.76))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 0.5)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                }
                .padding(.horizontal, 6.5)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(0.075))
                )
            }
            }
            .id("\(session.id)-\(activeSubagent?.id ?? "none")")
            .transition(.microHeadFloat(enterY: 3, exitY: -3, enterScale: 1.0))
        }
        .padding(.horizontal, 10.5)
        .padding(.vertical, isRichCard ? 7 : 5.5)
        .frame(maxWidth: 244, alignment: .leading)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.16, green: 0.13, blue: 0.25).opacity(0.86),
                                Color(red: 0.10, green: 0.09, blue: 0.17).opacity(0.92)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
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
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.42),
                            (info.tint.first ?? Color(red: 0.80, green: 0.72, blue: 1.00)).opacity(0.28),
                            Color.white.opacity(0.07)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.7
                )
        )
        .shadow(color: Color(red: 0.22, green: 0.16, blue: 0.44).opacity(0.26), radius: 11, y: 4)
        .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .onTapGesture {
            if totalSessions > 1 || session.subagents.count > 1 {
                withAnimation(.easeInOut(duration: 0.32)) {
                    state.advanceSessionCarousel(manual: true)
                }
            }
        }
        .help(totalSessions > 1 ? "点击立即切换工作区（每 15 秒静默轮播，悬停暂停）" : "Antigravity 实时工作状态")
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

    private var wellnessHaloColor: Color {
        switch state.activeWellnessAlert {
        case .pomodoroCompleted:
            return Color(red: 0.96, green: 0.42, blue: 0.46).opacity(0.62)
        case .sedentaryRestDue:
            return Color(red: 0.24, green: 0.82, blue: 0.54).opacity(0.62)
        case nil:
            return Color(red: 0.16, green: 0.10, blue: 0.30).opacity(0.22)
        }
    }

    private func wellnessReminderBanner(alert: WellnessReminderAlert) -> some View {
        let isPomodoro: Bool
        if case .pomodoroCompleted = alert { isPomodoro = true } else { isPomodoro = false }
        let primaryTint = isPomodoro
            ? Color(red: 0.90, green: 0.34, blue: 0.38)
            : Color(red: 0.16, green: 0.66, blue: 0.44)
        let secondaryTint = isPomodoro
            ? Color(red: 0.56, green: 0.36, blue: 0.88)
            : Color(red: 0.18, green: 0.58, blue: 0.68)

        return TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
            let pulse = 0.5 + 0.5 * sin(timeline.date.timeIntervalSinceReferenceDate * 4.2)
            VStack(spacing: 5) {
                Text(alert.title)
                    .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(alert.subtitle)
                    .font(.system(size: 9.8, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.90))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                HStack(spacing: 6) {
                    if isPomodoro {
                        Button {
                            state.toggleFocusTimer()
                        } label: {
                            Text("再来一轮")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(primaryTint)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.95)))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            state.dismissWellnessAlert()
                        } label: {
                            Text("去歇会儿")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.22)))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            state.acknowledgeSedentaryBreakAndRefill()
                        } label: {
                            Text("喝口水休息")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(primaryTint)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.95)))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            state.snoozeSedentaryReminder(minutes: 10)
                        } label: {
                            Text("稍后 10 分")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.white.opacity(0.22)))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8.5)
            .frame(maxWidth: 232)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [primaryTint.opacity(0.95), secondaryTint.opacity(0.95)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.42 + pulse * 0.42), lineWidth: 1.35)
                    )
            )
            .shadow(color: primaryTint.opacity(0.32 + pulse * 0.28), radius: 10 + CGFloat(pulse) * 6, y: 3)
        }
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
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.82))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.92), lineWidth: 0.8)
                )
        )
        .shadow(color: Color(red: 0.22, green: 0.16, blue: 0.42).opacity(0.16), radius: 10, y: 4)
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
                }
            }
            if state.hasUncommittedCheckpointBookmark {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [
                                Color(red: 1.0, green: 0.84, blue: 0.36),
                                Color(red: 0.94, green: 0.56, blue: 0.18)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: Color(red: 0.96, green: 0.66, blue: 0.20).opacity(0.55), radius: 4)
                    .position(x: 0.315 * s, y: 0.815 * s)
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
