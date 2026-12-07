import SwiftUI

public struct NestDashboardView: View {
    @ObservedObject public var state: GameState
    public let typingMonitor: GlobalTypingMonitor
    public let onResetPosition: () -> Void
    public let onQuitApp: () -> Void

    @State private var agyPluginInstalled: Bool = AntigravityBridgeService.isGlobalPluginInstalled()

    public static let panelWidth: CGFloat = 312
    public static let panelHeight: CGFloat = 372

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
            dailyPulseCard
            modeAndRadarCard
            wellnessCard
            Spacer(minLength: 0)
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
                    } else {
                        Button {
                            state.setAntigravityActivity(.researching(label: "查阅 Live2DPetMetalView.swift"), ttl: 4.5)
                            state.onSoundEvent?(.agyComplete)
                            state.say("✦ 悬浮全息屏查阅分析试演中喵~", mood: .typing, duration: 2.6)
                        } label: {
                            Text("试演")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(accent)
                                .padding(.horizontal, 7.5)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(accent.opacity(0.10)))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 3)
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
            // Row 1: 25-Minute Pomodoro Focus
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
                         : "25 分钟沉浸推进，到点轻音提醒")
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
                        Text("开启 25:00")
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

            Divider()

            // Row 2: Smart Idle-Aware Eye-Care Rest Reminder
            HStack(spacing: 8) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 0.30, green: 0.68, blue: 0.44))
                    .frame(width: 18)

                VStack(alignment: .leading, spacing: 1) {
                    Text("连续久坐护眼提醒")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                    Text("离席满 5 分钟自动重置计时")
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
        }
        .padding(10.5)
        .background(cardSurface)
    }

    // MARK: - 5. Footer Preferences Row

    private var footerRow: some View {
        HStack {
            Toggle("温润麻将键音", isOn: Binding(
                get: { state.save.typingSoundEnabled },
                set: { state.save.typingSoundEnabled = $0; state.persistSave() }
            ))
            .font(.system(size: 11.5, design: .rounded))
            .toggleStyle(.switch)
            .controlSize(.mini)

            Spacer()

            Button {
                onResetPosition()
            } label: {
                Text("归位右下角")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(accent)
                    .padding(.vertical, 3)
                    .padding(.horizontal, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 3)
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
