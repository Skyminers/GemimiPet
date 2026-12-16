import SwiftUI

public struct NestDashboardView: View {
    @ObservedObject public var state: GameState
    public let typingMonitor: GlobalTypingMonitor
    public let onResetPosition: () -> Void
    public let onQuitApp: () -> Void

    @State private var agyPluginInstalled: Bool = AntigravityBridgeService.isGlobalPluginInstalled()
    @State private var launchAtLoginEnabled: Bool = LaunchAtLoginManager.isEnabled

    public static let panelWidth: CGFloat = 312
    public static let panelHeight: CGFloat = 382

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
            launchAtLoginEnabled = LaunchAtLoginManager.isEnabled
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
            .help(state.save.clickThroughLocked ? "关闭鼠标穿透（穿透时按住 ⌥ 可临时互动）" : "开启鼠标穿透（按住 ⌥ 可临时互动）")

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
        } else {
            Text("安静陪伴中")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.black.opacity(0.045)))
        }
    }

    // MARK: - 2. Today's Clean Pulse Card (Keystrokes + AI Completions)

    private var dailyPulseCard: some View {
        HStack(spacing: 0) {
            pulseMetric(
                value: "\(state.save.dailyPulse.keystrokes)",
                label: "今日敲击"
            )
            Divider().frame(height: 26)
            pulseMetric(
                value: "\(state.save.dailyPulse.aiTasksCompleted)",
                label: "AI 完工"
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

    // MARK: - 4. Footer Preferences Area (Widget Scale + Dual Opacity Sliders + Launch-at-Login + Reset Position)

    private var footerRow: some View {
        VStack(spacing: 8) {
            VStack(spacing: 6) {
                scaleSliderRow()

                Divider()

                opacitySliderRow(
                    icon: "hand.point.up.left",
                    title: "常规透明度",
                    isActive: !state.save.clickThroughLocked,
                    percent: state.save.widgetOpacityPercent,
                    defaultPercent: 100,
                    onChange: { state.setWidgetOpacityPercent($0) }
                )

                Divider()

                opacitySliderRow(
                    icon: "eye.slash.fill",
                    title: "穿透透明度",
                    isActive: state.save.clickThroughLocked,
                    percent: state.save.clickThroughOpacityPercent,
                    defaultPercent: 78,
                    onChange: { state.setClickThroughOpacityPercent($0) }
                )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7.5)
            .background(cardSurface)

            HStack(spacing: 6) {
                if LaunchAtLoginManager.isSupportedAppBundle {
                    Button {
                        let next = !launchAtLoginEnabled
                        _ = LaunchAtLoginManager.setEnabled(next)
                        launchAtLoginEnabled = LaunchAtLoginManager.isEnabled
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: launchAtLoginEnabled ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(launchAtLoginEnabled ? accent : .secondary)
                            Text("开机自启")
                                .font(.system(size: 10.5, weight: launchAtLoginEnabled ? .semibold : .medium, design: .rounded))
                                .foregroundStyle(launchAtLoginEnabled ? textPrimary : .secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Text("穿透按住 ⌥ 摸猫")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Button {
                    onResetPosition()
                } label: {
                    Text("归位右下角")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(accent)
                        .padding(.vertical, 2.5)
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 3)
        }
    }

    private func scaleSliderRow() -> some View {
        let percent = state.save.widgetScalePercent
        return HStack(spacing: 6) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 14)

            Text("挂件大小")
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(textPrimary)
                .lineLimit(1)

            Slider(
                value: Binding(
                    get: { Double(percent) },
                    set: { state.setWidgetScalePercent(Int($0.rounded())) }
                ),
                in: 70...135,
                step: 1
            )
            .controlSize(.mini)
            .tint(accent)

            Button {
                state.setWidgetScalePercent(100)
            } label: {
                Text("\(percent)%")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .frame(width: 34, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("点击恢复默认 100%")
        }
    }

    private func opacitySliderRow(
        icon: String,
        title: String,
        isActive: Bool,
        percent: Int,
        defaultPercent: Int,
        onChange: @escaping (Int) -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(isActive ? accent : .secondary)
                .frame(width: 14)

            Text(title)
                .font(.system(size: 10.5, weight: isActive ? .bold : .medium, design: .rounded))
                .foregroundStyle(isActive ? textPrimary : .secondary)
                .lineLimit(1)

            if isActive {
                Text("当前")
                    .font(.system(size: 8.5, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(accent.opacity(0.12)))
            }

            Slider(
                value: Binding(
                    get: { Double(percent) },
                    set: { onChange(Int($0.rounded())) }
                ),
                in: 25...100,
                step: 1
            )
            .controlSize(.mini)
            .tint(isActive ? accent : Color.gray.opacity(0.55))

            Button {
                onChange(defaultPercent)
            } label: {
                Text("\(percent)%")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(isActive ? accent : .secondary)
                    .frame(width: 34, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("点击恢复默认 \(defaultPercent)%")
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
