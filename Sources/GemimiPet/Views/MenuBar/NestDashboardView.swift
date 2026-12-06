import SwiftUI

public enum CompanionSection: String, CaseIterable, Identifiable {
    case garden = "花盆"
    case treats = "点心"

    public var id: String { rawValue }
}

public struct NestDashboardView: View {
    @ObservedObject public var state: GameState
    public let typingMonitor: GlobalTypingMonitor
    public let onResetPosition: () -> Void
    public let onQuitApp: () -> Void

    @State private var section: CompanionSection = .garden

    private let accent = Color(red: 0.49, green: 0.41, blue: 0.88)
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
        VStack(spacing: 0) {
            topBar
            sectionBar

            Group {
                switch section {
                case .garden:
                    gardenPage
                case .treats:
                    treatsPage
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: 304, height: 356)
        .background(bg)
        .foregroundStyle(textPrimary)
    }

    // MARK: - Top Header (Clean Icon-Only Controls)

    private var topBar: some View {
        HStack(spacing: 7) {
            Text(state.save.petNickname)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .lineLimit(1)

            Text("Lv.\(state.save.bondLevel)")
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .foregroundStyle(accent)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(accent.opacity(0.12)))

            Text("✦ \(state.save.starCoins)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 0.72, green: 0.52, blue: 0.14))
                .lineLimit(1)

            Spacer(minLength: 4)

            // Sound Toggle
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

            // Click-through Toggle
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

            // Clean Icon-Only Power Quit Button (No text!)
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
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Minimalist 2-Segment Switcher

    private var sectionBar: some View {
        HStack(spacing: 4) {
            ForEach(CompanionSection.allCases) { item in
                let active = (section == item)
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        section = item
                    }
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 12, weight: active ? .bold : .medium, design: .rounded))
                        .foregroundStyle(active ? accent : textPrimary.opacity(0.55))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(active ? Color.white : .clear)
                                .shadow(color: .black.opacity(active ? 0.05 : 0), radius: 2, y: 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.045)))
        .padding(.horizontal, 14)
    }

    // MARK: - Page 1: Flowerpot & Seeds

    private var gardenPage: some View {
        VStack(spacing: 10) {
            HStack(spacing: 11) {
                let plot = state.activePlot
                let crop = plot.crop ?? .catGrass

                ZStack {
                    Circle()
                        .stroke(Color.black.opacity(0.07), lineWidth: 3.5)
                        .frame(width: 42, height: 42)
                    Circle()
                        .trim(from: 0, to: CGFloat(plot.progress))
                        .stroke(accent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 42, height: 42)
                    Image(systemName: crop.symbolIcon)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(crop.primaryColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(crop.displayName)
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    Text("\(Int(plot.progress * 100))% · 敲击 \(state.save.totalKeystrokes)")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 4)

                if plot.isMature {
                    Button {
                        state.harvestActivePot()
                    } label: {
                        Text("收获 +\(crop.sellPrice)")
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(accent))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(11)
            .background(cardSurface)

            if !typingMonitor.isAccessibilityTrusted {
                HStack {
                    Text("后台码字感应未开启")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()
                    HStack(spacing: 8) {
                        Button("去设置") {
                            typingMonitor.requestSystemPermissionPrompt()
                            typingMonitor.openSystemInputMonitoringSettings()
                        }
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(accent)
                        .buttonStyle(.plain)

                        Button("↻生效") {
                            typingMonitor.relaunchSelf()
                        }
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(accent)
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 10).fill(accent.opacity(0.08)))
            }

            VStack(spacing: 5) {
                ForEach(CropType.allCases) { crop in
                    let unlocked = state.save.bondLevel >= crop.unlockLevel
                    let selected = state.save.preferredAutoSeed == crop
                    let canSwitch = unlocked && !selected && (crop.seedCost == 0 || state.save.starCoins >= crop.seedCost || state.save.seedInventory[crop, default: 0] > 0)

                    Button {
                        if canSwitch {
                            _ = state.selectAndPlantCrop(crop)
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(unlocked ? crop.primaryColor : Color.gray.opacity(0.25))
                                .frame(width: 8, height: 8)

                            Text(crop.displayName)
                                .font(.system(size: 12, weight: selected ? .bold : .medium, design: .rounded))
                                .foregroundStyle(unlocked ? textPrimary : .secondary)

                            Text("+\(crop.sellPrice)✦")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)

                            Spacer()

                            if !unlocked {
                                Text("Lv.\(crop.unlockLevel)")
                                    .font(.system(size: 10.5, design: .rounded))
                                    .foregroundStyle(.secondary)
                            } else if selected {
                                Text("种植中")
                                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(accent)
                            } else {
                                Text(crop.seedCost == 0 ? "切换" : "✦\(crop.seedCost)")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(accent)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(accent.opacity(0.10)))
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(selected ? Color.white : Color.white.opacity(0.55))
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSwitch)
                }
            }
        }
    }

    // MARK: - Page 2: Treats & Preferences

    private var treatsPage: some View {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                miniMeter(label: "饱腹", value: state.save.hunger, tint: Color(red: 0.95, green: 0.58, blue: 0.36))
                miniMeter(label: "心情", value: state.save.mood, tint: Color(red: 0.92, green: 0.45, blue: 0.68))
            }
            .padding(11)
            .background(cardSurface)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(SnackItem.allCases) { item in
                    let stock = state.save.snackInventory[item, default: 0]
                    let canAfford = stock > 0 || state.save.starCoins >= item.cost
                    Button {
                        _ = state.buyOrFeedSnack(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: item.icon)
                                    .font(.system(size: 14))
                                    .foregroundStyle(accent)
                                Spacer()
                                Text(stock > 0 ? "x\(stock)" : "✦\(item.cost)")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(stock > 0 ? Color.green : accent)
                            }
                            Text(item.displayName)
                                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                                .foregroundStyle(textPrimary)
                            Text("饱腹 +\(Int(item.hungerDelta)) · 心情 +\(Int(item.moodDelta))")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(cardSurface)
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .opacity(canAfford ? 1.0 : 0.45)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canAfford)
                }
            }

            HStack {
                Toggle("打字轻音", isOn: Binding(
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
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
            .padding(.top, 2)
        }
    }

    private func miniMeter(label: String, value: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(value))%")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.06))
                    Capsule()
                        .fill(tint)
                        .frame(width: max(4, geo.size.width * CGFloat(value / 100.0)))
                }
            }
            .frame(height: 5)
        }
    }

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.white)
            .shadow(color: .black.opacity(0.035), radius: 3, y: 1)
    }
}
