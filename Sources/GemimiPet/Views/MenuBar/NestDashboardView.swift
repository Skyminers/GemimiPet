import SwiftUI

public struct NestDashboardView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject public var state: GameState
    public let typingMonitor: GlobalTypingMonitor
    private let updater: AppUpdater?
    private let onInstallUpdate: () -> Void
    public let onResetPosition: () -> Void
    public let onQuitApp: () -> Void

    @StateObject private var fx: SakugaFXEngine

    @State private var agyPluginInstalled: Bool = AntigravityBridgeService.isGlobalPluginInstalled()
    @State private var launchAtLoginEnabled: Bool = LaunchAtLoginManager.isEnabled
    @State private var recentDoneFlash: Bool = false
    @State private var appeared: Bool = false
    @State private var keystrokePulse: Bool = false
    @State private var pulseCardFrame: CGRect = .zero
    @State private var showSwarmRadar: Bool = false
    @State private var showTimeline: Bool = false

    public static let panelWidth: CGFloat = PanelGrid.panelWidth
    public static let panelHeight: CGFloat = PanelGrid.panelHeight

    private let forceShowLaunchAtLoginForPreview: Bool
    private let disableEntranceAnimationForPreview: Bool

    private let segmentedOptions: [SakugaSegmentedOption] = [
        SakugaSegmentedOption(id: CompanionInputMode.keyboardOnly.rawValue, title: "键盘", icon: "keyboard"),
        SakugaSegmentedOption(id: CompanionInputMode.antigravityOnly.rawValue, title: "AI", icon: "sparkles"),
        SakugaSegmentedOption(id: CompanionInputMode.both.rawValue, title: "双端", icon: "bolt.horizontal.fill")
    ]

    public init(
        state: GameState,
        typingMonitor: GlobalTypingMonitor,
        updater: AppUpdater? = nil,
        onInstallUpdate: @escaping () -> Void = {},
        onResetPosition: @escaping () -> Void,
        onQuitApp: @escaping () -> Void,
        fxEngine: SakugaFXEngine? = nil,
        forceShowLaunchAtLoginForPreview: Bool = false,
        disableEntranceAnimationForPreview: Bool = false,
        initialShowSwarmRadar: Bool = false,
        initialShowTimeline: Bool = false
    ) {
        self.state = state
        self.typingMonitor = typingMonitor
        self.updater = updater
        self.onInstallUpdate = onInstallUpdate
        self.onResetPosition = onResetPosition
        self.onQuitApp = onQuitApp
        self.forceShowLaunchAtLoginForPreview = forceShowLaunchAtLoginForPreview
        self.disableEntranceAnimationForPreview = disableEntranceAnimationForPreview
        _fx = StateObject(wrappedValue: fxEngine ?? SakugaFXEngine())
        _appeared = State(initialValue: disableEntranceAnimationForPreview)
        _showSwarmRadar = State(initialValue: initialShowSwarmRadar)
        _showTimeline = State(initialValue: initialShowTimeline)
    }

    public var body: some View {
        ZStack {
            // Native macOS frosted backdrop blended with subtle lilac air
            SakugaPalette.panelTint(for: colorScheme)
                .ignoresSafeArea()

            // Back micro-VFX layer (pastel halo ripples)
            SakugaFXCanvasView(engine: fx, layer: .back)

            // Strict 14pt outer rail & 10pt uniform vertical rhythm — 0px window size jump!
            VStack(spacing: PanelGrid.sectionGap) {
                headerRow
                    .staggeredReveal(shown: appeared, index: 0)

                if showSwarmRadar, state.activeSessionCount > 0 {
                    swarmRadarDeck
                        .frame(height: 216)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else if showTimeline {
                    TodayTimelineView(journal: state.journal, isStatic: disableEntranceAnimationForPreview) {
                        showTimeline = false
                    }
                    .frame(height: 216)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else {
                    VStack(spacing: PanelGrid.sectionGap) {
                        dailyPulseCard
                            .staggeredReveal(shown: appeared, index: 1)

                        modeSwitcherCard
                            .staggeredReveal(shown: appeared, index: 2)

                        slidersCard
                            .staggeredReveal(shown: appeared, index: 3)
                    }
                    .frame(height: 216)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }

                footerRow
                    .staggeredReveal(shown: appeared, index: 4)
            }
            .padding(PanelGrid.outerPad)
            .animation(.spring(response: 0.28, dampingFraction: 0.82), value: showSwarmRadar)
            .animation(.spring(response: 0.28, dampingFraction: 0.82), value: showTimeline)

            // Front micro-VFX layer (delicate stardust & pastel glints)
            SakugaFXCanvasView(engine: fx, layer: .front)
        }
        .coordinateSpace(name: "sakugaStage")
        .frame(width: Self.panelWidth, height: Self.panelHeight)
        .foregroundStyle(SakugaPalette.textPrimary(for: colorScheme))
        .onAppear {
            agyPluginInstalled = AntigravityBridgeService.isGlobalPluginInstalled()
            launchAtLoginEnabled = LaunchAtLoginManager.refresh()
            state.rolloverDailyPulseIfNeeded()
            if !disableEntranceAnimationForPreview {
                appeared = false
                withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
                    appeared = true
                }
            }
        }
        .onDisappear {
            fx.clearAll()
        }
        .onChange(of: state.save.dailyPulse.keystrokes) { oldVal, newVal in
            guard newVal > oldVal else { return }
            withAnimation(.spring(response: 0.18, dampingFraction: 0.55)) { keystrokePulse = true }
            fx.later(150) {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.72)) { keystrokePulse = false }
            }
        }
        .onChange(of: state.activeSessionCount) { _, count in
            if count == 0 && showSwarmRadar {
                showSwarmRadar = false
            }
        }
        .onChange(of: state.save.dailyPulse.aiTasksCompleted) { oldVal, newVal in
            guard newVal > oldVal else { return }
            recentDoneFlash = true
            fx.later(1600) { recentDoneFlash = false }
            if pulseCardFrame != .zero {
                fx.spawnStarlightGlint(at: CGPoint(x: pulseCardFrame.maxX - 18, y: pulseCardFrame.minY + 12), radius: 7.5, life: 0.48, color: SakugaPalette.rose)
                fx.spawnStardustBurst(at: CGPoint(x: pulseCardFrame.maxX - 24, y: pulseCardFrame.midY), count: 5, speed: 36, radius: 2.5, life: 0.42)
            }
        }
    }

    // MARK: - 1. Clean Native Header (Gemimi + Status Pill + Actions)

    private var headerRow: some View {
        HStack(spacing: 8) {
            Text("Gemimi")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(SakugaPalette.textPrimary(for: colorScheme))
                .lineLimit(1)

            Button {
                guard state.activeSessionCount > 0 else { return }
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    showSwarmRadar.toggle()
                }
            } label: {
                SakugaAgentStatusPill(
                    engine: fx,
                    visualState: resolvedAgentVisualState,
                    sessionCount: state.activeSessionCount,
                    isRadarToggleable: state.activeSessionCount > 0,
                    isRadarOpen: showSwarmRadar
                )
            }
            .buttonStyle(.plain)
            .help(state.activeSessionCount > 0 ? (showSwarmRadar ? "返回主控制面板" : "点击展开蜂群与会话详情雷达") : "Antigravity 待命中")

            Spacer(minLength: 4)

            SakugaToggleIconButton(
                engine: fx,
                isActive: state.save.clickThroughLocked,
                activeIcon: "eye.slash.fill",
                inactiveIcon: "hand.point.up.left"
            ) {
                state.save.clickThroughLocked.toggle()
                state.persistSave()
            }
            .help(state.save.clickThroughLocked ? "关闭鼠标穿透（穿透时按住 ⌥ 可临时互动）" : "开启鼠标穿透（穿透时按住 ⌥ 可临时互动）")

            SakugaActionButton(engine: fx, style: .dangerIcon, cornerRadius: 13, action: onQuitApp) { _ in
                Image(systemName: "power")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 26, height: 26)
            }
            .help("退出")
        }
        .frame(height: 26)
    }

    private var resolvedAgentVisualState: SakugaAgentVisualState {
        if recentDoneFlash && state.activeSessionCount == 0 {
            return .done
        }
        guard state.activeSessionCount > 0 else { return .idle }
        if state.orderedActiveSessions.contains(where: { $0.hasActiveError() || $0.hasUrgentSwarmBoard() }) {
            return .error
        }
        if case .awaitingUser = state.agyActivity {
            return .awaitingUser
        }
        switch state.activeWorkMode {
        case .swarm: return .swarm
        case .boost: return .boost
        case .plan: return .plan
        case .goal: return .goal
        case .browser: return .tool
        case .normal: break
        }
        switch state.agyActivity {
        case .idle: return .idle
        case .awaitingUser: return .awaitingUser
        case .thinking: return .thinking
        case .editingCode: return .editing
        case .runningCommand, .researching: return .tool
        case .backgroundTask: return .background
        }
    }

    // MARK: - 1B. In-Place Fixed-Height Swarm & Session Detail Radar (0px Window Size Jump!)

    @ViewBuilder
    internal var swarmRadarDeck: some View {
        let ordered = state.orderedActiveSessions
        let session = state.displayedSession ?? ordered.first
        let now = Date()

        VStack(alignment: .leading, spacing: 7) {
            if ordered.count > 1 {
                HStack(spacing: 4) {
                    ForEach(Array(ordered.prefix(3))) { item in
                        let isSelected = (item.id == session?.id)
                        let shortName = item.workspace.flatMap { $0.isEmpty ? nil : $0 } ?? "会话"
                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                state.selectSessionInCarousel(id: item.id)
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: item.workMode.symbolName)
                                    .font(.system(size: 8, weight: .bold))
                                Text(shortName)
                                    .font(.system(size: 9.2, weight: isSelected ? .bold : .medium, design: .rounded))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isSelected ? SakugaPalette.accent(for: colorScheme) : SakugaPalette.textSecondary(for: colorScheme))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isSelected ? SakugaPalette.violet.opacity(0.14) : SakugaPalette.trackBg(for: colorScheme))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 2)
                }
            }

            if let session {
                if disableEntranceAnimationForPreview {
                    swarmRadarCardsBody(session: session, now: now)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .clipped()
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        swarmRadarCardsBody(session: session, now: now)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func swarmRadarCardsBody(session: AntigravitySessionSnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // Plan Objective / Goal Line
            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    Image(systemName: session.workMode.symbolName)
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(session.workMode == .swarm ? Color(red: 0.86, green: 0.56, blue: 0.14) : SakugaPalette.accent(for: colorScheme))
                    Text(session.swarmTitle ?? session.workspace ?? "Antigravity 会话")
                        .font(.system(size: 10.2, weight: .bold, design: .rounded))
                        .foregroundStyle(SakugaPalette.textPrimary(for: colorScheme))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if session.workMode == .swarm && session.swarmTotalAliveCount > 0 {
                        Text("\(session.swarmWorkingCount)/\(session.swarmTotalAliveCount) 运行")
                            .font(.system(size: 8.6, weight: .bold, design: .monospaced))
                            .foregroundStyle(session.swarmWorkingCount > 0 ? Color(red: 0.14, green: 0.68, blue: 0.44) : SakugaPalette.textSecondary(for: colorScheme))
                    }
                }

                if let line = session.swarmGoalLine ?? session.focusDetail ?? session.workGoal, !line.isEmpty {
                    Text(line)
                        .font(.system(size: 9.0, weight: .regular, design: .rounded))
                        .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 9.5)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SakugaCardSurface(cornerRadius: 10))

            // Worker Roster
            if !session.subagents.isEmpty {
                VStack(alignment: .leading, spacing: 3.5) {
                    Text("星灵成员（\(session.swarmTotalAliveCount)）")
                        .font(.system(size: 8.6, weight: .bold, design: .rounded))
                        .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))

                    ForEach(session.subagents) { w in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(radarWorkerColor(w.status))
                                .frame(width: 5.5, height: 5.5)
                            Text(w.role)
                                .font(.system(size: 9.0, weight: .bold, design: .rounded))
                                .foregroundStyle(SakugaPalette.textPrimary(for: colorScheme))
                                .lineLimit(1)
                                .layoutPriority(1)
                            if let g = w.goal, !g.isEmpty, g != w.status.shortLabel {
                                Text(g)
                                    .font(.system(size: 8.6, weight: .regular, design: .rounded))
                                    .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 2)
                            Text(w.status.shortLabel)
                                .font(.system(size: 8.0, weight: .bold, design: .rounded))
                                .foregroundStyle(radarWorkerColor(w.status))
                        }
                    }
                }
                .padding(.horizontal, 9.5)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SakugaCardSurface(cornerRadius: 10))
            }

            // Recent `board.jsonl` Feed
            if !session.swarmBoardRecent.isEmpty {
                VStack(alignment: .leading, spacing: 3.5) {
                    Text("看板动态")
                        .font(.system(size: 8.6, weight: .bold, design: .rounded))
                        .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))

                    ForEach(Array(session.swarmBoardRecent.prefix(3))) { entry in
                        VStack(alignment: .leading, spacing: 1.0) {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(radarBoardColor(entry.kind))
                                    .frame(width: 4.8, height: 4.8)
                                Text(entry.agent)
                                    .font(.system(size: 8.6, weight: .bold, design: .rounded))
                                    .foregroundStyle(SakugaPalette.textPrimary(for: colorScheme))
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Text(entry.relativeTimeLabel(now: now))
                                    .font(.system(size: 7.8, weight: .medium, design: .monospaced))
                                    .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
                            }
                            Text(entry.summary)
                                .font(.system(size: 8.5, weight: .regular, design: .rounded))
                                .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
                                .lineLimit(1)
                        }
                        if entry.id != session.swarmBoardRecent.prefix(3).last?.id {
                            Rectangle()
                                .fill(SakugaPalette.divider(for: colorScheme))
                                .frame(height: 0.6)
                        }
                    }
                }
                .padding(.horizontal, 9.5)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SakugaCardSurface(cornerRadius: 10))
            }
        }
    }

    private func radarWorkerColor(_ status: SwarmWorkerStatus) -> Color {
        switch status {
        case .working: return Color(red: 0.14, green: 0.72, blue: 0.46)
        case .background: return SakugaPalette.sky
        case .waiting: return SakugaPalette.textSecondary(for: colorScheme)
        case .stalled: return Color(red: 0.90, green: 0.56, blue: 0.14)
        case .alert: return SakugaPalette.danger
        }
    }

    private func radarBoardColor(_ kind: SwarmBoardEventKind) -> Color {
        switch kind {
        case .urgent: return SakugaPalette.danger
        case .breakthrough: return Color(red: 0.88, green: 0.58, blue: 0.10)
        case .handoff: return SakugaPalette.accent(for: colorScheme)
        }
    }

    // MARK: - 2. Minimal 2-Metric Pulse Card (Rolling Numeric Animation)

    private var dailyPulseCard: some View {
        HStack(spacing: 0) {
            pulseMetric(
                icon: "keyboard",
                value: state.save.dailyPulse.keystrokes,
                label: "敲击",
                pop: keystrokePulse
            )

            Rectangle()
                .fill(SakugaPalette.divider(for: colorScheme))
                .frame(width: 1, height: 24)

            pulseMetric(
                icon: "sparkles",
                value: state.save.dailyPulse.aiTasksCompleted,
                label: "完工",
                pop: recentDoneFlash
            )

            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme).opacity(0.7))
        }
        .padding(.horizontal, PanelGrid.cardPadH)
        .padding(.vertical, 9)
        .frame(height: 52)
        .background(SakugaCardSurface(cornerRadius: PanelGrid.cardRadius))
        .trackSakugaFrame { pulseCardFrame = $0 }
        .contentShape(Rectangle())
        .onTapGesture { showTimeline = true }
        .help("查看今日时间线")
    }

    private func pulseMetric(icon: String, value: Int, label: String, pop: Bool) -> some View {
        VStack(spacing: 2) {
            Text("\(value)")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: false))
                .foregroundStyle(SakugaPalette.textPrimary(for: colorScheme))
                .scaleEffect(pop ? 1.07 : 1.0)
                .lineLimit(1)

            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(SakugaPalette.accent(for: colorScheme).opacity(0.80))
                Text(label)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.24, dampingFraction: 0.68), value: value)
    }

    // MARK: - 3. Clean Mode Switcher Card (Concentric 12pt Card + 8pt Spring Pill)

    private var modeSwitcherCard: some View {
        SakugaSegmentedBar(
            engine: fx,
            options: segmentedOptions,
            selectedID: state.save.inputMode.rawValue
        ) { nextID in
            if let nextMode = CompanionInputMode(rawValue: nextID) {
                state.setInputMode(nextMode)
            }
        }
        .padding(4)
        .frame(height: 40)
        .background(SakugaCardSurface(cornerRadius: PanelGrid.cardRadius))
    }

    // MARK: - 4. Three Smooth Sliders (Exact 12pt Inner Rail Alignment)

    private var slidersCard: some View {
        VStack(spacing: 6) {
            SakugaSliderRow(
                engine: fx,
                icon: "arrow.up.left.and.arrow.down.right",
                label: "大小",
                isAccentTrack: true,
                showActiveDot: false,
                value: state.save.widgetScalePercent,
                range: 70...135,
                defaultValue: 100
            ) { state.setWidgetScalePercent($0) }

            Rectangle()
                .fill(SakugaPalette.divider(for: colorScheme))
                .frame(height: 0.75)

            SakugaSliderRow(
                engine: fx,
                icon: "hand.point.up.left",
                label: "常规",
                isAccentTrack: !state.save.clickThroughLocked,
                showActiveDot: !state.save.clickThroughLocked,
                value: state.save.widgetOpacityPercent,
                range: 25...100,
                defaultValue: 100
            ) { state.setWidgetOpacityPercent($0) }

            Rectangle()
                .fill(SakugaPalette.divider(for: colorScheme))
                .frame(height: 0.75)

            SakugaSliderRow(
                engine: fx,
                icon: "eye.slash",
                label: "穿透",
                isAccentTrack: state.save.clickThroughLocked,
                showActiveDot: state.save.clickThroughLocked,
                value: state.save.clickThroughOpacityPercent,
                range: 25...100,
                defaultValue: 78
            ) { state.setClickThroughOpacityPercent($0) }
        }
        .padding(.horizontal, PanelGrid.cardPadH)
        .padding(.vertical, 9)
        .frame(height: 104)
        .background(SakugaCardSurface(cornerRadius: PanelGrid.cardRadius))
    }

    // MARK: - 5. Ultra-Clean Footer (Flush with 14pt Left & Right Rails)

    private var needsPluginAlert: Bool {
        state.save.inputMode.allowsAntigravity && !agyPluginInstalled
    }

    private var needsKeyboardAlert: Bool {
        state.save.inputMode.allowsUserKeyboard && !state.hasInputPermission
    }

    private var footerRow: some View {
        HStack(spacing: 8) {
            if LaunchAtLoginManager.isSupportedAppBundle || forceShowLaunchAtLoginForPreview {
                SakugaCheckbox(
                    engine: fx,
                    label: "自启",
                    isChecked: launchAtLoginEnabled
                ) {
                    let next = !launchAtLoginEnabled
                    if LaunchAtLoginManager.isSupportedAppBundle {
                        _ = LaunchAtLoginManager.setEnabled(next)
                        launchAtLoginEnabled = LaunchAtLoginManager.isEnabled
                    } else {
                        launchAtLoginEnabled = next
                    }
                }
            }

            Spacer(minLength: 4)

            // Only shown in exceptional missing-permission / missing-plugin setup states (0px height change!)
            if needsKeyboardAlert {
                HStack(spacing: 5) {
                    Circle().fill(Color.orange).frame(width: 5.5, height: 5.5)
                    SakugaActionButton(engine: fx, style: .subtle, cornerRadius: 6.5) {
                        typingMonitor.requestSystemPermissionPrompt()
                        typingMonitor.openSystemInputMonitoringSettings()
                    } label: { _ in
                        Text("授权")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                    }
                    SakugaActionButton(engine: fx, style: .primary, cornerRadius: 6.5) {
                        typingMonitor.relaunchSelf()
                    } label: { _ in
                        Text("重试")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            } else if needsPluginAlert {
                HStack(spacing: 5) {
                    Circle().fill(Color.orange).frame(width: 5.5, height: 5.5)
                    SakugaActionButton(engine: fx, style: .primary, cornerRadius: 6.5) {
                        if AntigravityBridgeService.installOrUpdateGlobalPlugin() {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                                agyPluginInstalled = true
                            }
                            state.say("✦ Antigravity 全局插件已装好啦喵~", mood: .proud, duration: 3.6)
                        }
                    } label: { _ in
                        Text("装插件")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            } else if let updater {
                UpdateFooterButton(updater: updater, engine: fx, action: onInstallUpdate)
            }

            SakugaActionButton(engine: fx, style: .primary, cornerRadius: PanelGrid.innerRadius, action: onResetPosition) { _ in
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.right.square")
                        .font(.system(size: 10, weight: .semibold))
                    Text("归位")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
            }
            .help("归位到屏幕右下角")
        }
        .frame(height: 26)
        .animation(.spring(response: 0.26, dampingFraction: 0.78), value: needsKeyboardAlert)
        .animation(.spring(response: 0.26, dampingFraction: 0.78), value: needsPluginAlert)
    }
}

// MARK: - Available Update

private struct UpdateFooterButton: View {
    @ObservedObject var updater: AppUpdater
    let engine: SakugaFXEngine
    let action: () -> Void

    var body: some View {
        if let title = updater.phase.shortTitle {
            SakugaActionButton(engine: engine, style: .primary, cornerRadius: 6.5, action: action) { _ in
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
            }
            .help("更新 Gemimi")
        }
    }
}

// MARK: - Subtle Staggered Entrance Modifier

private extension View {
    func staggeredReveal(shown: Bool, index: Int) -> some View {
        self
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 6)
            .animation(
                .spring(response: 0.34, dampingFraction: 0.82).delay(Double(index) * 0.032),
                value: shown
            )
    }
}
