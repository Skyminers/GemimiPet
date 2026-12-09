import SwiftUI

public struct NestDashboardView: View {
    @ObservedObject public var state: GameState
    public let typingMonitor: GlobalTypingMonitor
    public let onResetPosition: () -> Void
    public let onQuitApp: () -> Void

    @State private var agyPluginInstalled: Bool = AntigravityBridgeService.isGlobalPluginInstalled()

    public static let panelWidth: CGFloat = 312
    public static let panelHeight: CGFloat = 446

    private let accent = Color(red: 0.49, green: 0.41, blue: 0.88)
    private let cyanAccent = Color(red: 0.14, green: 0.62, blue: 0.80)
    private let bg = Color(red: 0.98, green: 0.975, blue: 0.995)
    private let textPrimary = Color(red: 0.18, green: 0.15, blue: 0.25)

    public init(
        state: GameState,
        typingMonitor: GlobalTypingMonitor,
        onResetPosition: @escaping () -> Void,
        onQuitApp: @escaping () -> Void
    ) {
        self.state = state
        self.typingMonitor = typingMonitor
        self.onResetPosition = onResetPosition
        self.onQuitApp = onQuitApp
    }

    public var body: some View {
        VStack(spacing: 10) {
            topBar
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    dailyPulseCard
                    modeAndRadarCard
                    wellnessCard
                }
            }
            footerRow
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: Self.panelWidth, height: Self.panelHeight)
        .background(bg)
        .foregroundStyle(textPrimary)
        .onAppear {
            agyPluginInstalled = AntigravityBridgeService.isGlobalPluginInstalled()
            state.rolloverDailyPulseIfNeeded()
        }
    }

    // MARK: - 1. Clean Top Header

    private var topBar: some View {
        HStack(spacing: 7) {
            Text(state.save.petNickname)
                .font(.system(size: 14.5, weight: .bold, design: .rounded))
                .lineLimit(1)

            statusBadge

            Spacer(minLength: 4)

            Button {
                state.save.soundMuted.toggle()
                state.persistSave()
            } label: {
                Image(systemName: state.save.soundMuted ? "speaker.slash" : "speaker.wave.2")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(state.save.soundMuted ? .secondary : textPrimary)
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(state.save.soundMuted ? "取消静音" : "静音")

            Button {
                state.save.clickThroughLocked.toggle()
                state.persistSave()
            } label: {
                Image(systemName: state.save.clickThroughLocked ? "eye.slash.fill" : "hand.point.up.left")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(state.save.clickThroughLocked ? accent : textPrimary)
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help(state.save.clickThroughLocked ? "关闭鼠标穿透" : "开启鼠标穿透")

            Button(action: onQuitApp) {
                Image(systemName: "power")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Color(red: 0.85, green: 0.25, blue: 0.32))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color(red: 0.85, green: 0.25, blue: 0.32).opacity(0.10)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("退出")
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if state.activeSessionCount > 0 {
            HStack(spacing: 4) {
                Circle().fill(Color(red: 0.20, green: 0.78, blue: 0.88)).frame(width: 5.5, height: 5.5)
                Text(state.activeSessionCount > 1 ? "AI \(state.activeSessionCount)会话" : "AI 伴随中")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(cyanAccent)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(cyanAccent.opacity(0.12)))
        } else if state.isFocusTimerRunning() {
            HStack(spacing: 3.5) {
                Image(systemName: "timer")
                    .font(.system(size: 9, weight: .semibold))
                Text("专注中")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(accent)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(accent.opacity(0.11)))
        } else if state.hasUncommittedCheckpointBookmark {
            HStack(spacing: 3.5) {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: 8.5, weight: .bold))
                Text("待存星签")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Color(red: 0.85, green: 0.52, blue: 0.12))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color(red: 0.96, green: 0.72, blue: 0.22).opacity(0.16)))
        } else {
            Text("安静陪伴中")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.black.opacity(0.045)))
        }
    }

    // MARK: - 2. Today's Flow Pulse Card

    private var dailyPulseCard: some View {
        HStack(spacing: 0) {
            pulseMetric(
                value: "\(state.save.dailyPulse.keystrokes)",
                label: "今日敲击"
            )
            Divider().frame(height: 26)
            pulseMetric(
                value: state.save.dailyPulse.formattedFlowDuration,
                label: "有效心流"
            )
            Divider().frame(height: 26)
            pulseMetric(
                value: "\(state.save.dailyPulse.aiTasksCompleted)",
                label: "AI 完工"
            )
            Divider().frame(height: 26)
            pulseMetric(
                value: "\(state.save.dailyPulse.gitCommitsToday)",
                label: "Git 星签"
            )
        }
        .padding(.vertical, 10)
        .background(cardSurface)
    }

    private func pulseMetric(value: String, label: String) -> some View {
        VStack(spacing: 2.5) {
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(textPrimary)
                .lineLimit(1)
            Text(label)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 3. Input Mode & Antigravity Radar Card

    private var modeAndRadarCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(CompanionInputMode.allCases) { mode in
                    let selected = (state.save.inputMode == mode)
                    Button {
                        withAnimation(.easeInOut(duration: 0.14)) {
                            state.setInputMode(mode)
                        }
                    } label: {
                        Text(mode.shortTitle)
                            .font(.system(size: 11.5, weight: selected ? .bold : .medium, design: .rounded))
                            .foregroundStyle(selected ? accent : textPrimary.opacity(0.60))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5.5)
                            .background(
                                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                    .fill(selected ? Color.white : .clear)
                                    .shadow(color: .black.opacity(selected ? 0.05 : 0), radius: 2, y: 1)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 9.5, style: .continuous).fill(Color.black.opacity(0.045)))

            // Contextual Radar / Permission Status Rows
            if state.save.inputMode.allowsAntigravity {
                HStack(spacing: 6) {
                    Circle()
                        .fill(agyPluginInstalled ? Color.green : Color.orange)
                        .frame(width: 6, height: 6)

                    Text(radarSubtitleText)
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if !agyPluginInstalled {
                        Button {
                            if AntigravityBridgeService.installOrUpdateGlobalPlugin() {
                                agyPluginInstalled = true
                                state.onSoundEvent?(.agyComplete)
                                state.say("✦ Antigravity 全局插件已装好啦喵~", mood: .proud, duration: 3.6)
                            }
                        } label: {
                            Text("一键装插件")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Capsule().fill(accent))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 3)

                let sessions = state.orderedActiveSessions
                if !sessions.isEmpty {
                    VStack(spacing: 5) {
                        ForEach(Array(sessions.prefix(3).enumerated()), id: \.element.id) { idx, session in
                            let isFeatured = (sessions.count == 1) || (idx == state.sessionCarouselIndex % sessions.count)
                            Button {
                                state.selectSessionInCarousel(id: session.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(isFeatured ? cyanAccent : Color.black.opacity(0.22))
                                            .frame(width: 5.5, height: 5.5)

                                        Text(session.workspace ?? "Antigravity")
                                            .font(.system(size: 10, weight: .bold, design: .rounded))
                                            .foregroundStyle(textPrimary)
                                            .lineLimit(1)

                                        Text(phaseShortLabel(session.phase))
                                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                            .foregroundStyle(accent)
                                            .lineLimit(1)

                                        Spacer(minLength: 2)

                                        if sessions.count > 1 && isFeatured {
                                            Text("轮播中")
                                                .font(.system(size: 8.2, weight: .bold, design: .rounded))
                                                .foregroundStyle(cyanAccent)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(Capsule().fill(cyanAccent.opacity(0.12)))
                                        }
                                    }

                                    if let goal = session.primaryGoalText {
                                        Text("目标：\(goal)")
                                            .font(.system(size: 9.2, design: .rounded))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .padding(.leading, 10.5)
                                    }

                                    if let sub = session.subagents.first {
                                        HStack(spacing: 4) {
                                            Circle()
                                                .fill(wispDotColor(sub.kind))
                                                .frame(width: 4.5, height: 4.5)
                                            Text(sub.role)
                                                .font(.system(size: 8.8, weight: .bold, design: .rounded))
                                                .foregroundStyle(textPrimary.opacity(0.82))
                                            if let subGoal = sub.goal, !subGoal.isEmpty {
                                                Text("· \(subGoal)")
                                                    .font(.system(size: 8.8, design: .rounded))
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                            if session.subagents.count > 1 {
                                                Text("+\(session.subagents.count - 1)")
                                                    .font(.system(size: 8.2, weight: .bold, design: .monospaced))
                                                    .foregroundStyle(accent)
                                            }
                                        }
                                        .padding(.leading, 10.5)
                                    }
                                }
                                .padding(.horizontal, 7.5)
                                .padding(.vertical, 5.5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(isFeatured ? accent.opacity(0.065) : Color.black.opacity(0.025))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(isFeatured ? accent.opacity(0.22) : .clear, lineWidth: 0.6)
                                        )
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if state.save.inputMode.allowsUserKeyboard && (!state.hasInputPermission || !state.save.inputMode.allowsAntigravity) {
                HStack(spacing: 6) {
                    if !state.hasInputPermission {
                        Circle().fill(Color.orange).frame(width: 6, height: 6)
                        Text("键盘感应需重新授权")
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            typingMonitor.requestSystemPermissionPrompt()
                            typingMonitor.openSystemInputMonitoringSettings()
                        } label: {
                            Text("去授权")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(accent)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            typingMonitor.relaunchSelf()
                        } label: {
                            Text("↻生效")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(accent)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Circle().fill(Color.green).frame(width: 6, height: 6)
                        Text("硬件级物理键盘监听就绪")
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
                .padding(.horizontal, 3)
            }
        }
        .padding(10)
        .background(cardSurface)
    }

    private func phaseShortLabel(_ phase: AntigravityActivityPhase) -> String {
        switch phase {
        case .idle: return "待命"
        case .thinking: return "思考构思"
        case let .editingCode(file): return file.map { "编写 \($0)" } ?? "改写代码"
        case .runningCommand: return "终端命令"
        case let .researching(label): return label
        case let .backgroundTask(label): return "后台 · \(label)"
        }
    }

    private func wispDotColor(_ kind: SubagentWispKind) -> Color {
        switch kind {
        case .researchCyan: return Color(red: 0.14, green: 0.72, blue: 0.88)
        case .browserAmber: return Color(red: 0.92, green: 0.60, blue: 0.16)
        case .creativePink: return Color(red: 0.86, green: 0.36, blue: 0.76)
        case .generalViolet: return accent
        }
    }

    private var radarSubtitleText: String {
        if !agyPluginInstalled {
            return "尚未安装 Antigravity 全局联动插件"
        }
        if state.activeSessionCount > 0 {
            switch state.agyActivity {
            case let .thinking(ws):
                return "正在思考\(ws.map { " [\($0)]" } ?? "")…"
            case let .editingCode(file):
                return "正在改写 \(file ?? "代码")…"
            case .runningCommand:
                return "正在执行终端命令…"
            case let .researching(tool):
                return "正在\(tool)…"
            case let .backgroundTask(label):
                return "后台巡航：\(label)…"
            case .idle:
                break
            }
        }
        if let lastWS = state.lastCompletedWorkspace, !lastWS.isEmpty {
            return "最近完工：[\(lastWS)] · 守望待命中"
        }
        return state.save.inputMode.detailSubtitle
    }

    // MARK: - 4. Pomodoro Focus & Smart Eye-Care Card

    private var wellnessCard: some View {
        VStack(spacing: 9) {
            // Row 1: Multi-Tier Pomodoro Focus (`15 / 25 / 35 / 45 / 60` min) + Live Progress Bar
            VStack(spacing: 6.5) {
                HStack(spacing: 8) {
                    Image(systemName: "timer")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 18)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("番茄专注钟")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                        Text(state.save.dailyPulse.focusSessionsCompleted > 0
                             ? "今日已完成 \(state.save.dailyPulse.focusSessionsCompleted) 轮专注"
                             : "自选专注时长，到点醒目弹窗与铃声提醒")
                            .font(.system(size: 9.5, design: .rounded))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if state.focusEndAt != nil {
                        TimelineView(.periodic(from: .now, by: 1.0)) { context in
                            let rem = state.remainingFocusSeconds(at: context.date) ?? 0
                            Button {
                                state.toggleFocusTimer(now: context.date)
                            } label: {
                                Text(String(format: "%02d:%02d · 结束", rem / 60, rem % 60))
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4.5)
                                    .background(Capsule().fill(accent))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        Button {
                            state.toggleFocusTimer()
                        } label: {
                            Text("开启 \(state.save.focusDuration.rawValue):00")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .foregroundStyle(accent)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4.5)
                                .background(Capsule().fill(accent.opacity(0.11)))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if state.focusEndAt != nil {
                    TimelineView(.periodic(from: .now, by: 1.0)) { context in
                        let ratio = state.focusProgressFraction(at: context.date)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.black.opacity(0.06))
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color(red: 0.94, green: 0.44, blue: 0.46), accent],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .frame(width: max(ratio > 0.005 ? 6 : 0, geo.size.width * CGFloat(ratio)))
                            }
                        }
                        .frame(height: 4.5)
                        .padding(.leading, 26)
                    }
                } else {
                    HStack(spacing: 4) {
                        ForEach(FocusDurationOption.allCases) { option in
                            let selected = (state.save.focusDuration == option)
                            Button {
                                state.selectFocusDuration(option)
                            } label: {
                                Text(option.label)
                                    .font(.system(size: 10, weight: selected ? .bold : .medium, design: .rounded))
                                    .foregroundStyle(selected ? accent : textPrimary.opacity(0.62))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 3.5)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(selected ? Color.white : Color.black.opacity(0.035))
                                            .overlay(
                                                Capsule(style: .continuous)
                                                    .strokeBorder(selected ? accent.opacity(0.32) : .clear, lineWidth: 0.7)
                                            )
                                            .shadow(color: .black.opacity(selected ? 0.04 : 0), radius: 1.5, y: 0.5)
                                    )
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.leading, 26)
                }
            }

            Divider()

            // Row 2: Smart Idle-Aware Eye-Care Rest Reminder + Live Progress Bar
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 0.24, green: 0.68, blue: 0.44))
                        .frame(width: 18)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("连续久坐护眼提醒")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                        let satMins = Int((state.continuousActiveSeconds / 60.0).rounded(.down))
                        let limitMins = state.save.restInterval.rawValue
                        Text(state.save.restReminderEnabled
                             ? "已连续专注 \(satMins) / \(limitMins) 分钟（离席 5 分重置）"
                             : "离席满 5 分钟自动重置计时")
                            .font(.system(size: 9.5, design: .rounded))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        state.save.restInterval = state.save.restInterval.next()
                        state.persistSave()
                    } label: {
                        Text(state.save.restInterval.label)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(state.save.restReminderEnabled ? accent : .secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.05)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("点击切换连续专注提醒间隔（30 / 45 / 60 分钟）")

                    Toggle("", isOn: Binding(
                        get: { state.save.restReminderEnabled },
                        set: {
                            state.save.restReminderEnabled = $0
                            if !$0 { state.continuousActiveSeconds = 0 }
                            state.persistSave()
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                }

                if state.save.restReminderEnabled {
                    let threshold = Double(max(1, state.save.restInterval.rawValue * 60))
                    let ratio = min(max(state.continuousActiveSeconds / threshold, 0.0), 1.0)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.06))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: ratio >= 0.78
                                            ? [Color(red: 0.96, green: 0.64, blue: 0.22), Color(red: 0.90, green: 0.36, blue: 0.32)]
                                            : [Color(red: 0.32, green: 0.78, blue: 0.56), Color(red: 0.22, green: 0.66, blue: 0.80)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(ratio > 0.005 ? 6 : 0, geo.size.width * CGFloat(ratio)))
                        }
                    }
                    .frame(height: 4.5)
                    .padding(.leading, 26)
                }
            }
        }
        .padding(10.5)
        .background(cardSurface)
    }

    // MARK: - 5. Footer Preferences Area (Opacity Percentage Slider + Sound Theme + Reset)

    private var footerRow: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(accent)

                Text("透明度")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                Slider(
                    value: Binding(
                        get: { Double(state.save.widgetOpacityPercent) },
                        set: { state.setWidgetOpacityPercent(Int($0.rounded())) }
                    ),
                    in: 25...100,
                    step: 1
                )
                .controlSize(.mini)
                .tint(accent)

                Button {
                    state.setWidgetOpacityPercent(100)
                } label: {
                    Text("\(state.save.widgetOpacityPercent)%")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(accent)
                        .frame(width: 36, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("点击恢复 100% 不透明")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(cardSurface)

            HStack(spacing: 6) {
                Text("键音")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                HStack(spacing: 2) {
                    ForEach(TypingSoundTheme.allCases) { theme in
                        let selected = (state.save.typingSoundTheme == theme)
                        Button {
                            state.save.typingSoundTheme = theme
                            state.persistSave()
                            if theme != .off {
                                state.lastKeyPitchHint = 0.5
                                state.onSoundEvent?(.typePop)
                            }
                        } label: {
                            Text(theme.shortLabel)
                                .font(.system(size: 10, weight: selected ? .bold : .medium, design: .rounded))
                                .foregroundStyle(selected ? accent : textPrimary.opacity(0.62))
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 3)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(selected ? Color.white : .clear)
                                        .shadow(color: .black.opacity(selected ? 0.05 : 0), radius: 1.5, y: 0.5)
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(Capsule(style: .continuous).fill(Color.black.opacity(0.045)))

                Spacer(minLength: 4)

                Button {
                    onResetPosition()
                } label: {
                    Text("归位右下角")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(accent)
                        .padding(.vertical, 3)
                        .padding(.horizontal, 5)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 3)
        }
    }

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color.white, Color(red: 0.992, green: 0.988, blue: 1.0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.95),
                                Color(red: 0.56, green: 0.48, blue: 0.82).opacity(0.11)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.7
                    )
            )
            .shadow(color: Color(red: 0.22, green: 0.16, blue: 0.38).opacity(0.045), radius: 5, y: 2)
    }
}
