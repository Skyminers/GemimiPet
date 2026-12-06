import SwiftUI

public enum CompanionSection: String, CaseIterable, Identifiable {
    case garden = "花盆"
    case orders = "委托"
    case treats = "茶点"
    case workshop = "基建"

    public var id: String { rawValue }
}

public struct NestDashboardView: View {
    @ObservedObject public var state: GameState
    public let typingMonitor: GlobalTypingMonitor
    public let onResetPosition: () -> Void
    public let onQuitApp: () -> Void

    @State private var section: CompanionSection = .garden

    public static let panelWidth: CGFloat = 320
    public static let panelHeight: CGFloat = 418

    private let accent = Color(red: 0.49, green: 0.41, blue: 0.88)
    private let gold = Color(red: 0.76, green: 0.53, blue: 0.12)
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
                case .orders:
                    ordersPage
                case .treats:
                    treatsPage
                case .workshop:
                    workshopPage
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: Self.panelWidth, height: Self.panelHeight)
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
                .foregroundStyle(gold)
                .lineLimit(1)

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
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    // MARK: - 4-Segment Switcher with Subtle Badges

    private var sectionBar: some View {
        let readyCount = state.readyOrderCount
        let buffActive = state.save.activeBrewBuff?.isActive() == true

        return HStack(spacing: 4) {
            ForEach(CompanionSection.allCases) { item in
                let active = (section == item)
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        section = item
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(item.rawValue)
                            .font(.system(size: 11.5, weight: active ? .bold : .medium, design: .rounded))
                            .foregroundStyle(active ? accent : textPrimary.opacity(0.58))

                        if item == .orders && readyCount > 0 {
                            Text("\(readyCount)")
                                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color(red: 0.92, green: 0.52, blue: 0.18)))
                        } else if item == .treats && buffActive {
                            Circle()
                                .fill(accent)
                                .frame(width: 5, height: 5)
                        }
                    }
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

    // MARK: - Tab 1: Flowerpot + Barn + Seeds

    private var gardenPage: some View {
        VStack(spacing: 8) {
            // 1. Active Flowerpot Card + Smart Order Toggle
            HStack(spacing: 10) {
                let plot = state.activePlot
                let crop = plot.crop ?? .catGrass
                let speedMult = state.currentGrowthMultiplier()

                ZStack {
                    Circle()
                        .stroke(Color.black.opacity(0.07), lineWidth: 3.5)
                        .frame(width: 40, height: 40)
                    Circle()
                        .trim(from: 0, to: CGFloat(plot.progress))
                        .stroke(accent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 40, height: 40)
                    Image(systemName: crop.symbolIcon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(crop.primaryColor)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(crop.displayName)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                        if speedMult > 1.01 {
                            Text(String(format: "⚡%.2gx", speedMult))
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(accent)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(accent.opacity(0.11)))
                        }
                    }
                    Text("\(Int(plot.progress * 100))% · 敲击 \(state.save.totalKeystrokes)")
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if plot.isMature {
                    Button {
                        state.harvestActivePot()
                    } label: {
                        Text("收果入仓")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5.5)
                            .background(Capsule().fill(accent))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        state.save.smartOrderPlanting.toggle()
                        state.persistSave()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: state.save.smartOrderPlanting ? "sparkles" : "arrow.triangle.2.circlepath")
                                .font(.system(size: 9.5, weight: .bold))
                            Text(state.save.smartOrderPlanting ? "追单中" : "追单轮种")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(state.save.smartOrderPlanting ? .white : accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(state.save.smartOrderPlanting ? accent : accent.opacity(0.10))
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("开启后每次收获自动优先补种「委托板」紧缺的已解锁鲜果；集齐后恢复下方常驻种子")
                }
            }
            .padding(10)
            .background(cardSurface)

            // 2. Compact Crop Barn Strip
            barnStrip

            // 3. Permission Hint (Only shown if untrusted)
            if !typingMonitor.isAccessibilityTrusted {
                HStack {
                    Text("后台码字感应未开启")
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()
                    HStack(spacing: 8) {
                        Button {
                            typingMonitor.requestSystemPermissionPrompt()
                            typingMonitor.openSystemInputMonitoringSettings()
                        } label: {
                            Text("去设置")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(accent)
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            typingMonitor.relaunchSelf()
                        } label: {
                            Text("↻生效")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .foregroundStyle(accent)
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 9).fill(accent.opacity(0.08)))
            }

            // 4. Seed Selector
            VStack(spacing: 4) {
                ForEach(CropType.allCases) { crop in
                    let unlocked = state.save.bondLevel >= crop.unlockLevel
                    let selected = state.save.preferredAutoSeed == crop
                    let barnStock = state.save.cropBarn[crop, default: 0]
                    let canSwitch = unlocked && !selected && (crop.seedCost == 0 || state.save.starCoins >= crop.seedCost || state.save.seedInventory[crop, default: 0] > 0)

                    Button {
                        if canSwitch {
                            _ = state.selectAndPlantCrop(crop)
                        }
                    } label: {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(unlocked ? crop.primaryColor : Color.gray.opacity(0.25))
                                .frame(width: 7.5, height: 7.5)

                            Text(crop.displayName)
                                .font(.system(size: 11.5, weight: selected ? .bold : .medium, design: .rounded))
                                .foregroundStyle(unlocked ? textPrimary : .secondary)

                            Text("果值\(crop.retailPrice)✦")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundStyle(.secondary)

                            if barnStock > 0 {
                                Text("仓\(barnStock)")
                                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color(red: 0.24, green: 0.56, blue: 0.34))
                                    .padding(.horizontal, 4.5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.green.opacity(0.12)))
                            }

                            Spacer()

                            if !unlocked {
                                Text("Lv.\(crop.unlockLevel)")
                                    .font(.system(size: 10, design: .rounded))
                                    .foregroundStyle(.secondary)
                            } else if selected {
                                Text(state.save.smartOrderPlanting ? "常驻备选" : "常驻种")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(accent)
                            } else {
                                Text(crop.seedCost == 0 ? "切换" : "✦\(crop.seedCost)")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundStyle(accent)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Capsule().fill(accent.opacity(0.10)))
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5.5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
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

    private var barnStrip: some View {
        let stockedCrops = CropType.allCases.filter { state.save.cropBarn[$0, default: 0] > 0 }
        let surplusVal = state.surplusBarnRetailValue

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 10.5))
                    .foregroundStyle(accent)
                Text("星芒粮仓 \(state.totalBarnCount)/\(state.barnCapacity)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))

                Spacer()

                if surplusVal > 0 {
                    Button {
                        _ = state.sellSurplusBarnCrops()
                    } label: {
                        Text("清余粮 +\(surplusVal)✦")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(gold)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(gold.opacity(0.13)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("一键按零售价卖出超出当前委托单需求量的富余鲜果")
                } else if state.readyOrderCount > 0 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.14)) {
                            section = .orders
                        }
                    } label: {
                        Text("去交单 (\(state.readyOrderCount)) →")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            if stockedCrops.isEmpty {
                Text("暂无库存鲜果 · 敲键盘催熟花盆自动收果入仓")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 5) {
                    ForEach(stockedCrops) { crop in
                        let cnt = state.save.cropBarn[crop, default: 0]
                        Button {
                            _ = state.sellBarnCrop(crop, count: 1)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: crop.symbolIcon)
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(crop.primaryColor)
                                Text("×\(cnt)")
                                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            }
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(Color.black.opacity(0.04))
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .help("点击零卖 1 个\(crop.displayName) (+\(crop.retailPrice)✦)，留着交委托单更赚哦")
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7.5)
        .background(cardSurface)
    }

    // MARK: - Tab 2: Visitor Order Board & Shop Reputation

    private var ordersPage: some View {
        let rank = state.currentShopRank
        let freeRefresh = state.canFreeRefreshOrder()

        return VStack(spacing: 8) {
            // Shop Reputation Banner
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(rank.title)
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        if rank.orderBountyBonus > 0 {
                            Text("赏金+\(Int(rank.orderBountyBonus * 100))%")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(accent)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(accent.opacity(0.11)))
                        }
                    }
                    if let next = rank.nextThreshold {
                        Text("声望 \(state.save.shopReputation)/\(next) · 已成单 \(state.save.completedOrders)")
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("满级传奇花房 · 已成单 \(state.save.completedOrders)")
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Button {
                    state.save.smartOrderPlanting.toggle()
                    state.persistSave()
                } label: {
                    Text(state.save.smartOrderPlanting ? "⚡自动追单中" : "开启追单轮种")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(state.save.smartOrderPlanting ? .white : accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(state.save.smartOrderPlanting ? accent : accent.opacity(0.11)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(cardSurface)

            // 3 Active Visitor Orders
            ForEach(state.save.activeOrders) { order in
                let ready = order.canFulfill(using: state.save.cropBarn)
                let payout = state.displayedOrderPayout(for: order)
                let canRefresh = freeRefresh || state.save.starCoins >= GameState.instantRefreshCost

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: order.visitorIcon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(order.isVIP ? gold : accent)

                        Text(order.visitorName)
                            .font(.system(size: 12, weight: .bold, design: .rounded))

                        if order.isVIP {
                            Text("★急单")
                                .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                                .foregroundStyle(gold)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(gold.opacity(0.14)))
                        }

                        if let gift = order.bonusSnack {
                            Text("🎁\(gift.displayName)")
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(red: 0.85, green: 0.36, blue: 0.58))
                                .lineLimit(1)
                        }

                        Spacer(minLength: 2)

                        Button {
                            _ = state.refreshOrder(order.id)
                        } label: {
                            HStack(spacing: 2) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 9.5, weight: .semibold))
                                if !freeRefresh {
                                    Text("\(GameState.instantRefreshCost)✦")
                                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                                }
                            }
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!canRefresh)
                        .help(freeRefresh ? "免费换一单（每45秒可免费刷新一次）" : "花费 \(GameState.instantRefreshCost)✦ 立即更换委托单")
                    }

                    HStack(spacing: 6) {
                        HStack(spacing: 5) {
                            ForEach(order.requirements) { req in
                                let have = state.save.cropBarn[req.crop, default: 0]
                                let met = have >= req.count
                                HStack(spacing: 3) {
                                    Image(systemName: req.crop.symbolIcon)
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(req.crop.primaryColor)
                                    Text("\(req.crop.displayName) \(min(have, req.count))/\(req.count)")
                                        .font(.system(size: 10, weight: met ? .bold : .medium, design: .rounded))
                                        .foregroundStyle(met ? Color(red: 0.20, green: 0.55, blue: 0.30) : textPrimary.opacity(0.78))
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(met ? Color.green.opacity(0.11) : Color.black.opacity(0.04))
                                )
                            }
                        }

                        Spacer(minLength: 4)

                        Button {
                            if ready {
                                _ = state.fulfillOrder(order.id)
                            }
                        } label: {
                            Text(ready ? "交付 +\(payout)✦" : "+\(payout)✦")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(ready ? .white : gold)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule().fill(ready ? accent : gold.opacity(0.12))
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(!ready)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.white)
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(ready ? accent.opacity(0.45) : (order.isVIP ? gold.opacity(0.32) : .clear), lineWidth: 1.2)
                        )
                        .shadow(color: .black.opacity(0.035), radius: 3, y: 1)
                )
            }
        }
    }

    // MARK: - Tab 3: Handcrafted Crop Brews & Treats

    private var treatsPage: some View {
        VStack(spacing: 8) {
            // 1. Pet Status + Active Buff Pill
            VStack(spacing: 6) {
                HStack(spacing: 14) {
                    miniMeter(label: "饱腹", value: state.save.hunger, tint: Color(red: 0.95, green: 0.58, blue: 0.36))
                    miniMeter(label: "心情", value: state.save.mood, tint: Color(red: 0.92, green: 0.45, blue: 0.68))
                }
                if let buff = state.save.activeBrewBuff, buff.isActive() {
                    let rem = max(1, Int(buff.expiresAt.timeIntervalSinceNow))
                    HStack(spacing: 5) {
                        Image(systemName: buff.recipe.icon)
                            .font(.system(size: 10))
                        Text("\(buff.recipe.displayName)生效中 · 剩余 \(rem / 60)分\(String(format: "%02d", rem % 60))秒")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                        Spacer()
                    }
                    .foregroundStyle(accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 7).fill(accent.opacity(0.09)))
                }
            }
            .padding(9)
            .background(cardSurface)

            // 2. Handcrafted Specialty Brews (Uses Barn Crops!)
            VStack(alignment: .leading, spacing: 5) {
                Text("鲜果手作特饮（消耗粮仓鲜果 · 触发增益）")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 2)

                ForEach(CraftBrewRecipe.allCases) { recipe in
                    let canMake = recipe.canBrew(using: state.save.cropBarn)
                    Button {
                        if canMake {
                            _ = state.brewSpecialtyDrink(recipe)
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: recipe.icon)
                                .font(.system(size: 13))
                                .foregroundStyle(accent)
                                .frame(width: 20)

                            VStack(alignment: .leading, spacing: 1.5) {
                                Text(recipe.displayName)
                                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(textPrimary)
                                Text(recipe.effectSummary)
                                    .font(.system(size: 9.5, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            HStack(spacing: 3) {
                                ForEach(recipe.ingredients) { ing in
                                    let ok = state.save.cropBarn[ing.crop, default: 0] >= ing.count
                                    HStack(spacing: 1.5) {
                                        Image(systemName: ing.crop.symbolIcon)
                                            .font(.system(size: 9))
                                            .foregroundStyle(ing.crop.primaryColor)
                                        Text("\(ing.count)")
                                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                            .foregroundStyle(ok ? textPrimary : .secondary)
                                    }
                                }
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(canMake ? accent.opacity(0.12) : Color.black.opacity(0.04)))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(cardSurface)
                        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .opacity(canMake ? 1.0 : 0.55)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canMake)
                }
            }

            // 3. Compact Classic Snacks Strip (Coin / Stock Rescue)
            HStack(spacing: 6) {
                ForEach(SnackItem.allCases) { item in
                    let stock = state.save.snackInventory[item, default: 0]
                    let canAfford = stock > 0 || state.save.starCoins >= item.cost
                    Button {
                        _ = state.buyOrFeedSnack(item)
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: item.icon)
                                .font(.system(size: 12))
                                .foregroundStyle(accent)
                            Text(shortSnackName(item))
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                            Text(stock > 0 ? "x\(stock)" : "✦\(item.cost)")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(stock > 0 ? Color.green : gold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(cardSurface)
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .opacity(canAfford ? 1.0 : 0.45)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canAfford)
                    .help("\(item.displayName)：\(item.subtitle)")
                }
            }
        }
    }

    private func shortSnackName(_ snack: SnackItem) -> String {
        switch snack {
        case .driedFish: return "小鱼干"
        case .catStrip: return "主子猫条"
        case .icedAmericano: return "冰美式"
        case .auroraPudding: return "星芒布丁"
        }
    }

    // MARK: - Tab 4: Cozy Workshop Infrastructure Upgrades & Settings

    private var workshopPage: some View {
        VStack(spacing: 9) {
            ForEach(WorkshopUpgradeTrack.allCases) { track in
                let level = state.upgradeLevel(for: track)
                let nextCost = track.cost(forNextLevel: level)
                let canUpgrade = (nextCost != nil) && (state.save.starCoins >= nextCost!)

                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(accent.opacity(0.10))
                            .frame(width: 34, height: 34)
                        Image(systemName: track.icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(accent)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(track.title)
                                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            HStack(spacing: 2.5) {
                                ForEach(0..<WorkshopUpgradeTrack.maxLevel, id: \.self) { i in
                                    Circle()
                                        .fill(i < level ? accent : Color.black.opacity(0.10))
                                        .frame(width: 5, height: 5)
                                }
                            }
                        }
                        Text(track.effectLabel(at: level))
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    if let cost = nextCost {
                        Button {
                            _ = state.upgradeWorkshop(track)
                        } label: {
                            Text("✦\(cost)")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(canUpgrade ? .white : accent.opacity(0.5))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5.5)
                                .background(
                                    Capsule().fill(canUpgrade ? accent : Color.black.opacity(0.05))
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(!canUpgrade)
                    } else {
                        Text("已满级")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(gold)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(gold.opacity(0.12)))
                    }
                }
                .padding(11)
                .background(cardSurface)
            }

            Spacer(minLength: 2)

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
                        .padding(.vertical, 4)
                        .padding(.horizontal, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
        }
    }

    private func miniMeter(label: String, value: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(Int(value))%")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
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
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(Color.white)
            .shadow(color: .black.opacity(0.035), radius: 3, y: 1)
    }
}
