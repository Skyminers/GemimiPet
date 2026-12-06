import Foundation
import SwiftUI

public enum TapHand: Equatable {
    case none
    case left
    case right
}

/// A glowing 4-point Gemini starlight particle that spawns from the pressed keyboard key and arcs into the flowerpot.
public struct StarlightArcParticle: Identifiable, Equatable {
    public let id = UUID()
    public let startX: CGFloat   // 0...1 from left of sprite
    public let startY: CGFloat   // 0...1 from top of sprite
    public let controlX: CGFloat
    public let controlY: CGFloat
    public let endX: CGFloat     // Flowerpot center ~0.882
    public let endY: CGFloat     // Flowerpot sprout ~0.755
    public let scale: CGFloat
    public let colorIndex: Int   // 0 = blue, 1 = violet, 2 = gold-pink
    public let createdAt: Date
    public let duration: Double = 0.68
}

public struct FloatingPopup: Identifiable, Equatable {
    public enum Style: Equatable {
        case coin(Int, Bool) // amount, isCrit
        case harvest(String, Int, Int, Bool) // symbolIcon, storedUnits, coins, isCrit
        case heart
    }
    public let id = UUID()
    public let style: Style
    public let x: CGFloat // 0...1 from left
    public let y: CGFloat // 0...1 from top
    public let createdAt: Date = Date()
}

public struct SavePayload: Codable {
    public var starCoins: Int = 35
    public var bondLevel: Int = 1
    public var bondXP: Int = 0

    public var hunger: Double = 86
    public var mood: Double = 90
    public var compute: Double = 92

    public var plots: [CropPlot] = [
        CropPlot(id: 0, crop: .catGrass, progress: 0.25)
    ]

    public var seedInventory: [CropType: Int] = [
        .fishBerry: 2
    ]
    public var snackInventory: [SnackItem: Int] = [
        .driedFish: 2,
        .icedAmericano: 1
    ]

    // MARK: - Barn, Visitor Orders, Brews & Workshop Upgrades
    public var cropBarn: [CropType: Int] = [
        .catGrass: 1
    ]
    public var activeOrders: [VisitorOrder] = []
    public var shopReputation: Int = 0
    public var completedOrders: Int = 0
    public var smartOrderPlanting: Bool = false

    public var activeBrewBuff: ActiveBrewBuff? = nil

    public var barnLevel: Int = 0
    public var potLevel: Int = 0
    public var chimeLevel: Int = 0

    // MARK: - Automation & Stats
    public var preferredAutoSeed: CropType = .catGrass
    public var autoReplantEnabled: Bool = true
    public var autoHarvestEnabled: Bool = true

    public var unlockedMemes: Set<MemeCardID> = []

    public var totalKeystrokes: Int = 0
    public var totalHarvests: Int = 0
    public var totalFeeds: Int = 0

    public var soundMuted: Bool = false
    public var typingSoundEnabled: Bool = false
    public var clickThroughLocked: Bool = false

    public var petNickname: String = "哈基米"
    public var lastSavedAt: Date = Date()

    public init() {}

    enum CodingKeys: String, CodingKey {
        case starCoins, bondLevel, bondXP
        case hunger, mood, compute
        case plots, seedInventory, snackInventory
        case cropBarn, activeOrders, shopReputation, completedOrders, smartOrderPlanting
        case activeBrewBuff, barnLevel, potLevel, chimeLevel
        case preferredAutoSeed, autoReplantEnabled, autoHarvestEnabled
        case unlockedMemes, totalKeystrokes, totalHarvests, totalFeeds
        case soundMuted, typingSoundEnabled, clickThroughLocked
        case petNickname, lastSavedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = SavePayload()

        self.starCoins = try c.decodeIfPresent(Int.self, forKey: .starCoins) ?? defaults.starCoins
        self.bondLevel = try c.decodeIfPresent(Int.self, forKey: .bondLevel) ?? defaults.bondLevel
        self.bondXP = try c.decodeIfPresent(Int.self, forKey: .bondXP) ?? defaults.bondXP

        self.hunger = try c.decodeIfPresent(Double.self, forKey: .hunger) ?? defaults.hunger
        self.mood = try c.decodeIfPresent(Double.self, forKey: .mood) ?? defaults.mood
        self.compute = try c.decodeIfPresent(Double.self, forKey: .compute) ?? defaults.compute

        self.plots = try c.decodeIfPresent([CropPlot].self, forKey: .plots) ?? defaults.plots
        self.seedInventory = try c.decodeIfPresent([CropType: Int].self, forKey: .seedInventory) ?? defaults.seedInventory
        self.snackInventory = try c.decodeIfPresent([SnackItem: Int].self, forKey: .snackInventory) ?? defaults.snackInventory

        self.cropBarn = try c.decodeIfPresent([CropType: Int].self, forKey: .cropBarn) ?? [:]
        self.activeOrders = try c.decodeIfPresent([VisitorOrder].self, forKey: .activeOrders) ?? []
        self.shopReputation = try c.decodeIfPresent(Int.self, forKey: .shopReputation) ?? 0
        self.completedOrders = try c.decodeIfPresent(Int.self, forKey: .completedOrders) ?? 0
        self.smartOrderPlanting = try c.decodeIfPresent(Bool.self, forKey: .smartOrderPlanting) ?? false

        self.activeBrewBuff = try c.decodeIfPresent(ActiveBrewBuff.self, forKey: .activeBrewBuff)
        self.barnLevel = try c.decodeIfPresent(Int.self, forKey: .barnLevel) ?? 0
        self.potLevel = try c.decodeIfPresent(Int.self, forKey: .potLevel) ?? 0
        self.chimeLevel = try c.decodeIfPresent(Int.self, forKey: .chimeLevel) ?? 0

        self.preferredAutoSeed = try c.decodeIfPresent(CropType.self, forKey: .preferredAutoSeed) ?? defaults.preferredAutoSeed
        self.autoReplantEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoReplantEnabled) ?? defaults.autoReplantEnabled
        self.autoHarvestEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoHarvestEnabled) ?? defaults.autoHarvestEnabled

        self.unlockedMemes = try c.decodeIfPresent(Set<MemeCardID>.self, forKey: .unlockedMemes) ?? defaults.unlockedMemes
        self.totalKeystrokes = try c.decodeIfPresent(Int.self, forKey: .totalKeystrokes) ?? defaults.totalKeystrokes
        self.totalHarvests = try c.decodeIfPresent(Int.self, forKey: .totalHarvests) ?? defaults.totalHarvests
        self.totalFeeds = try c.decodeIfPresent(Int.self, forKey: .totalFeeds) ?? defaults.totalFeeds

        self.soundMuted = try c.decodeIfPresent(Bool.self, forKey: .soundMuted) ?? defaults.soundMuted
        self.typingSoundEnabled = try c.decodeIfPresent(Bool.self, forKey: .typingSoundEnabled) ?? defaults.typingSoundEnabled
        self.clickThroughLocked = try c.decodeIfPresent(Bool.self, forKey: .clickThroughLocked) ?? defaults.clickThroughLocked

        self.petNickname = try c.decodeIfPresent(String.self, forKey: .petNickname) ?? defaults.petNickname
        self.lastSavedAt = try c.decodeIfPresent(Date.self, forKey: .lastSavedAt) ?? defaults.lastSavedAt
    }
}

@MainActor
public final class GameState: ObservableObject {
    // MARK: - Persisted Save
    @Published public var save: SavePayload

    // MARK: - Live Typing & Direct Metal Animation Bridge
    public let live2dBridge = Live2DAnimationBridge()
    @Published public var tapHand: TapHand = .none
    public var tapHandReleaseAt: Date?
    public var nextTapUsesLeft: Bool = true

    @Published public var currentMood: HakimiMood = .happy
    public var moodOverrideUntil: Date?

    @Published public var speechBubble: String?
    public var speechExpiresAt: Date?

    // Typing Combo & Permission
    @Published public var typingCombo: Int = 0
    public var lastKeystrokeAt: Date?
    @Published public var hasInputPermission: Bool = false

    // Keyboard Starlight FX & Pot Glow
    @Published public var starlightParticles: [StarlightArcParticle] = []
    @Published public var popups: [FloatingPopup] = []
    @Published public var lastKeyGlowPoint: CGPoint?
    @Published public var lastKeyGlowKind: KeyZoneImpact.SpecialKind = .normal
    @Published public var lastKeyGlowAt: Date?
    @Published public var potGlowAt: Date?

    // Order Refresh Cooldown (Free refresh every 45s, or 5 coins instant)
    public var lastFreeOrderRefreshAt: Date?

    // Rapid poke tracking -> Tsundere Pout!
    private var recentPokeTimestamps: [Date] = []

    private let saveFileURL: URL?
    public var onSoundEvent: ((SoundEffectKind) -> Void)?

    public static let orderSlotCount: Int = 3
    public static let instantRefreshCost: Int = 5

    public init(saveFileURL: URL? = GameState.defaultSaveURL(), loadExisting: Bool = true) {
        self.saveFileURL = saveFileURL
        if loadExisting, let url = saveFileURL,
           let data = try? Data(contentsOf: url),
           var decoded = try? JSONDecoder().decode(SavePayload.self, from: data) {
            if decoded.plots.isEmpty {
                decoded.plots = [CropPlot(id: 0, crop: .catGrass, progress: 0.0)]
            } else if decoded.plots.count > 1 {
                decoded.plots = [decoded.plots[0]]
            }
            self.save = decoded
            applyOfflineCatchUp(since: decoded.lastSavedAt)
        } else {
            self.save = SavePayload()
        }
        ensureOrdersPopulated()
    }

    nonisolated public static func defaultSaveURL() -> URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = appSupport.appendingPathComponent("GemimiPet", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("save_v2.json")
    }

    public func persistSave() {
        save.lastSavedAt = Date()
        guard let url = saveFileURL,
              let data = try? JSONEncoder().encode(save) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func applyOfflineCatchUp(since previousDate: Date) {
        let elapsed = min(max(Date().timeIntervalSince(previousDate), 0), 7200)
        guard elapsed > 5 else { return }
        if let crop = activePlot.crop, activePlot.progress < 1.0 {
            let potBoost = 1.0 + Double(save.potLevel) * 0.12
            let delta = (elapsed * potBoost) / crop.passiveDurationSeconds
            save.plots[0].progress = min(1.0, save.plots[0].progress + delta)
        }
        if let buff = save.activeBrewBuff, !buff.isActive() {
            save.activeBrewBuff = nil
        }
        save.hunger = max(35, save.hunger - elapsed * 0.003)
    }

    // MARK: - Computed Barn, Buff & Upgrade Properties

    public var activePlot: CropPlot {
        get {
            if save.plots.isEmpty {
                return CropPlot(id: 0, crop: .catGrass, progress: 0)
            }
            return save.plots[0]
        }
        set {
            if save.plots.isEmpty {
                save.plots = [newValue]
            } else {
                save.plots[0] = newValue
            }
        }
    }

    public var barnCapacity: Int {
        WorkshopUpgradeTrack.barnCapacity(for: save.barnLevel)
    }

    public var totalBarnCount: Int {
        save.cropBarn.values.reduce(0, +)
    }

    public var totalBarnRetailValue: Int {
        save.cropBarn.reduce(0) { $0 + $1.key.retailPrice * $1.value }
    }

    public var currentShopRank: ShopRank {
        ShopRank.from(reputation: save.shopReputation)
    }

    public var readyOrderCount: Int {
        save.activeOrders.filter { $0.canFulfill(using: save.cropBarn) }.count
    }

    public func currentGrowthMultiplier(at now: Date = Date()) -> Double {
        let potMultiplier = 1.0 + Double(save.potLevel) * 0.12
        let brewMultiplier = (save.activeBrewBuff?.isActive(at: now) == true)
            ? save.activeBrewBuff!.recipe.growthSpeedMultiplier
            : 1.0
        return potMultiplier * brewMultiplier
    }

    public func currentCritChance(at now: Date = Date()) -> Double {
        let moodBase = save.mood >= 80 ? 0.22 : 0.06
        let chimeBonus = Double(save.chimeLevel) * 0.07
        let brewBonus = (save.activeBrewBuff?.isActive(at: now) == true)
            ? save.activeBrewBuff!.recipe.flatCritBonus
            : 0.0
        return min(0.85, moodBase + chimeBonus + brewBonus)
    }

    public func currentOrderPayoutMultiplier(at now: Date = Date()) -> Double {
        (save.activeBrewBuff?.isActive(at: now) == true)
            ? save.activeBrewBuff!.recipe.orderPayoutMultiplier
            : 1.0
    }

    public func upgradeLevel(for track: WorkshopUpgradeTrack) -> Int {
        switch track {
        case .barnExpansion: return save.barnLevel
        case .starlightPot: return save.potLevel
        case .luckyWindChime: return save.chimeLevel
        }
    }

    public var xpForNextLevel: Int {
        save.bondLevel * 55
    }

    public func addBondXP(_ amount: Int) {
        save.bondXP += amount
        var leveledUp = false
        while save.bondXP >= xpForNextLevel {
            save.bondXP -= xpForNextLevel
            save.bondLevel += 1
            leveledUp = true
        }
        if leveledUp {
            triggerSpringImpulse(scaleX: 1.06, scaleY: 0.94)
            say("升级到 Lv.\(save.bondLevel) 啦，委托板解锁新鲜果订单咯喵~", mood: .proud, duration: 4.2)
            onSoundEvent?(.levelUp)
            if save.bondLevel >= 5 {
                unlockMeme(.cyberSoulmate)
            }
        }
    }

    public func unlockMeme(_ card: MemeCardID) {
        guard !save.unlockedMemes.contains(card) else { return }
        save.unlockedMemes.insert(card)
        persistSave()
    }

    // MARK: - Speech & Spring Physics

    public func say(_ text: String, mood: HakimiMood? = nil, duration: TimeInterval = 3.5) {
        speechBubble = text
        speechExpiresAt = Date().addingTimeInterval(duration)
        if let mood {
            currentMood = mood
            moodOverrideUntil = Date().addingTimeInterval(duration)
        }
    }

    public func triggerSpringImpulse(scaleX: CGFloat = 1.04, scaleY: CGFloat = 0.96) {
        live2dBridge.notifyPokeOrPet()
    }

    // MARK: - Petting & Poking

    public func handlePetClickOrPoke() {
        let now = Date()
        recentPokeTimestamps = recentPokeTimestamps.filter { now.timeIntervalSince($0) < 1.8 }
        recentPokeTimestamps.append(now)

        if recentPokeTimestamps.count >= 4 {
            recentPokeTimestamps.removeAll()
            triggerSpringImpulse(scaleX: 0.96, scaleY: 1.05)
            onSoundEvent?(.hiss)
            say(DialogueBank.randomLine(for: .hiss), mood: .hiss, duration: 3.6)
            unlockMeme(.hissWarning)
        } else {
            triggerSpringImpulse(scaleX: 1.04, scaleY: 0.96)
            save.mood = min(100, save.mood + 4)
            popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.24))
            onSoundEvent?(.purr)
            let targetMood: HakimiMood = Bool.random() ? .happy : .proud
            say(DialogueBank.randomLine(for: targetMood), mood: targetMood, duration: 3.0)
        }
    }

    // MARK: - Planting & Harvesting into Barn

    public func selectAndPlantCrop(_ crop: CropType) -> Bool {
        guard save.bondLevel >= crop.unlockLevel else { return false }
        if crop != .catGrass {
            if save.seedInventory[crop, default: 0] <= 0 {
                guard save.starCoins >= crop.seedCost else { return false }
                save.starCoins -= crop.seedCost
                save.seedInventory[crop, default: 0] += 1
            }
        }
        save.preferredAutoSeed = crop
        if activePlot.isEmpty || (activePlot.crop == .catGrass && activePlot.progress < 0.15 && crop != .catGrass) {
            if crop != .catGrass {
                save.seedInventory[crop, default: 0] = max(0, save.seedInventory[crop, default: 0] - 1)
            }
            activePlot = CropPlot(id: 0, crop: crop, progress: 0.02)
        }
        onSoundEvent?(.pop)
        persistSave()
        return true
    }

    public func harvestActivePot(forceCrit: Bool? = nil) {
        guard let crop = activePlot.crop, activePlot.isMature else { return }
        activePlot.crop = nil
        activePlot.progress = 0.0

        let isCrit = forceCrit ?? (Double.random(in: 0...1) < currentCritChance())
        let totalUnits = isCrit ? 2 : 1

        let freeSpace = max(0, barnCapacity - totalBarnCount)
        let storedUnits = min(totalUnits, freeSpace)
        let overflowUnits = totalUnits - storedUnits

        if storedUnits > 0 {
            save.cropBarn[crop, default: 0] += storedUnits
        }

        // Immediate dew coins guarantee seed sustainability; overflow fruits auto-sell at 100% retailPrice!
        let dewCoins = crop.harvestDewCoins * totalUnits
        let overflowCoins = overflowUnits * crop.retailPrice
        let earnedCoins = dewCoins + overflowCoins

        save.starCoins += earnedCoins
        save.totalHarvests += 1
        addBondXP(crop.bondXP)

        popups.append(
            FloatingPopup(
                style: .harvest(crop.symbolIcon, storedUnits, earnedCoins, isCrit),
                x: 0.85,
                y: 0.66
            )
        )
        triggerSpringImpulse(scaleX: 1.05, scaleY: 0.95)
        onSoundEvent?(isCrit ? .levelUp : .coin)

        if save.totalHarvests == 1 {
            unlockMeme(.youngHakimi)
        }
        if isCrit {
            unlockMeme(.champagneEarly)
            if storedUnits > 0 {
                say("双倍丰收！\(crop.displayName)×\(storedUnits) 入仓啦喵✦", mood: .proud, duration: 3.0)
            } else {
                say("满仓暴击折现 +\(earnedCoins) ✦！发财啦~", mood: .proud, duration: 3.0)
            }
        }

        if save.autoReplantEnabled {
            autoReplantActivePot()
        }
        persistSave()
    }

    public func autoReplantActivePot() {
        guard activePlot.isEmpty else { return }

        // 1. Smart Order Queue: automatically rotate through unlocked crops missing from active orders!
        if save.smartOrderPlanting, let neededCrop = nextSmartOrderCropToPlant() {
            if tryPlantingCropFromStockOrCoins(neededCrop) {
                return
            }
        }

        // 2. Fallback to user's preferredAutoSeed -> free catGrass
        let preferred = save.preferredAutoSeed
        if preferred != .catGrass, tryPlantingCropFromStockOrCoins(preferred) {
            return
        }
        activePlot = CropPlot(id: 0, crop: .catGrass, progress: 0.02)
    }

    private func nextSmartOrderCropToPlant() -> CropType? {
        // Prioritize orders closest to completion so players unlock payouts faster!
        let prioritizedOrders = save.activeOrders.sorted {
            $0.completionRatio(using: save.cropBarn) > $1.completionRatio(using: save.cropBarn)
        }
        for order in prioritizedOrders {
            for req in order.requirements {
                let have = save.cropBarn[req.crop, default: 0]
                guard have < req.count else { continue }
                guard save.bondLevel >= req.crop.unlockLevel else { continue }
                let affordable = (req.crop == .catGrass)
                    || (save.seedInventory[req.crop, default: 0] > 0)
                    || (save.starCoins >= req.crop.seedCost)
                if affordable {
                    return req.crop
                }
            }
        }
        return nil
    }

    private func tryPlantingCropFromStockOrCoins(_ crop: CropType) -> Bool {
        if crop == .catGrass {
            activePlot = CropPlot(id: 0, crop: .catGrass, progress: 0.02)
            return true
        }
        if save.seedInventory[crop, default: 0] > 0 {
            save.seedInventory[crop, default: 0] -= 1
            activePlot = CropPlot(id: 0, crop: crop, progress: 0.02)
            return true
        }
        if save.starCoins >= crop.seedCost {
            save.starCoins -= crop.seedCost
            activePlot = CropPlot(id: 0, crop: crop, progress: 0.02)
            return true
        }
        return false
    }

    // MARK: - Barn Retail Selling

    @discardableResult
    public func sellBarnCrop(_ crop: CropType, count: Int = 1) -> Int {
        let available = save.cropBarn[crop, default: 0]
        let toSell = min(max(0, count), available)
        guard toSell > 0 else { return 0 }

        save.cropBarn[crop] = available - toSell
        if save.cropBarn[crop] == 0 {
            save.cropBarn.removeValue(forKey: crop)
        }
        let earned = toSell * crop.retailPrice
        save.starCoins += earned
        onSoundEvent?(.coin)
        persistSave()
        return earned
    }

    /// Sells only fruits exceeding the combined demand of all active Visitor Orders.
    @discardableResult
    public func sellSurplusBarnCrops() -> Int {
        var reserved: [CropType: Int] = [:]
        for order in save.activeOrders {
            for req in order.requirements {
                reserved[req.crop, default: 0] += req.count
            }
        }

        var totalEarned = 0
        for crop in CropType.allCases {
            let have = save.cropBarn[crop, default: 0]
            let keep = reserved[crop, default: 0]
            if have > keep {
                let surplus = have - keep
                save.cropBarn[crop] = keep
                if keep == 0 {
                    save.cropBarn.removeValue(forKey: crop)
                }
                totalEarned += surplus * crop.retailPrice
            }
        }

        if totalEarned > 0 {
            save.starCoins += totalEarned
            onSoundEvent?(.coin)
            say("富余鲜果零卖入账 +\(totalEarned) ✦ 喵~", mood: .happy, duration: 2.8)
            persistSave()
        }
        return totalEarned
    }

    public var surplusBarnRetailValue: Int {
        var reserved: [CropType: Int] = [:]
        for order in save.activeOrders {
            for req in order.requirements {
                reserved[req.crop, default: 0] += req.count
            }
        }
        return CropType.allCases.reduce(0) { sum, crop in
            let surplus = max(0, save.cropBarn[crop, default: 0] - reserved[crop, default: 0])
            return sum + surplus * crop.retailPrice
        }
    }

    // MARK: - Visitor Order Board Management

    public func ensureOrdersPopulated() {
        while save.activeOrders.count < Self.orderSlotCount {
            let order = VisitorOrderGenerator.generate(
                bondLevel: save.bondLevel,
                rank: currentShopRank,
                chimeLevel: save.chimeLevel,
                existingOrders: save.activeOrders
            )
            save.activeOrders.append(order)
        }
        if save.activeOrders.count > Self.orderSlotCount {
            save.activeOrders = Array(save.activeOrders.prefix(Self.orderSlotCount))
        }
    }

    public func displayedOrderPayout(for order: VisitorOrder, at now: Date = Date()) -> Int {
        Int((Double(order.rewardCoins) * currentOrderPayoutMultiplier(at: now)).rounded())
    }

    @discardableResult
    public func fulfillOrder(_ orderID: UUID) -> Bool {
        guard let idx = save.activeOrders.firstIndex(where: { $0.id == orderID }) else { return false }
        let order = save.activeOrders[idx]
        guard order.canFulfill(using: save.cropBarn) else { return false }

        let oldRank = currentShopRank

        for req in order.requirements {
            let remaining = max(0, save.cropBarn[req.crop, default: 0] - req.count)
            if remaining == 0 {
                save.cropBarn.removeValue(forKey: req.crop)
            } else {
                save.cropBarn[req.crop] = remaining
            }
        }

        let payout = displayedOrderPayout(for: order)
        save.starCoins += payout
        save.shopReputation += order.rewardReputation
        save.completedOrders += 1
        if let snack = order.bonusSnack {
            save.snackInventory[snack, default: 0] += 1
        }
        addBondXP(order.isVIP ? 28 : 16)

        // Generate fresh order in the same slot
        var others = save.activeOrders
        others.remove(at: idx)
        let replacement = VisitorOrderGenerator.generate(
            bondLevel: save.bondLevel,
            rank: currentShopRank,
            chimeLevel: save.chimeLevel,
            existingOrders: others
        )
        save.activeOrders[idx] = replacement

        popups.append(FloatingPopup(style: .coin(payout, order.isVIP), x: 0.52, y: 0.28))
        triggerSpringImpulse(scaleX: 1.06, scaleY: 0.94)

        let newRank = currentShopRank
        if newRank.rawValue > oldRank.rawValue {
            onSoundEvent?(.levelUp)
            say("小店晋升【\(newRank.title)】！订单赏金永久 +\(Int(newRank.orderBountyBonus * 100))% 喵✦", mood: .proud, duration: 4.2)
        } else if let snack = order.bonusSnack {
            onSoundEvent?(.levelUp)
            say("\(order.visitorName)超满意！赏金 +\(payout)✦ 还送了\(snack.displayName)喵~", mood: .proud, duration: 3.6)
        } else {
            onSoundEvent?(.coin)
            say("成功交单给\(order.visitorName)，大赚 +\(payout) ✦！", mood: .happy, duration: 3.0)
        }

        persistSave()
        return true
    }

    public func canFreeRefreshOrder(at now: Date = Date()) -> Bool {
        guard let last = lastFreeOrderRefreshAt else { return true }
        return now.timeIntervalSince(last) >= 45.0
    }

    @discardableResult
    public func refreshOrder(_ orderID: UUID, now: Date = Date()) -> Bool {
        guard let idx = save.activeOrders.firstIndex(where: { $0.id == orderID }) else { return false }
        if canFreeRefreshOrder(at: now) {
            lastFreeOrderRefreshAt = now
        } else {
            guard save.starCoins >= Self.instantRefreshCost else { return false }
            save.starCoins -= Self.instantRefreshCost
        }

        var others = save.activeOrders
        others.remove(at: idx)
        save.activeOrders[idx] = VisitorOrderGenerator.generate(
            bondLevel: save.bondLevel,
            rank: currentShopRank,
            chimeLevel: save.chimeLevel,
            existingOrders: others
        )
        onSoundEvent?(.pop)
        persistSave()
        return true
    }

    // MARK: - Handcrafted Crop Brews & Regular Treats

    @discardableResult
    public func brewSpecialtyDrink(_ recipe: CraftBrewRecipe, now: Date = Date()) -> Bool {
        guard recipe.canBrew(using: save.cropBarn) else { return false }

        for ing in recipe.ingredients {
            let rem = max(0, save.cropBarn[ing.crop, default: 0] - ing.count)
            if rem == 0 {
                save.cropBarn.removeValue(forKey: ing.crop)
            } else {
                save.cropBarn[ing.crop] = rem
            }
        }

        save.hunger = min(100, save.hunger + recipe.hungerDelta)
        save.mood = min(100, save.mood + recipe.moodDelta)
        save.compute = min(100, save.compute + 20)
        save.totalFeeds += 1
        save.activeBrewBuff = ActiveBrewBuff(
            recipe: recipe,
            expiresAt: now.addingTimeInterval(recipe.durationSeconds)
        )
        addBondXP(12)

        triggerSpringImpulse(scaleX: 1.05, scaleY: 0.95)
        popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.24))
        onSoundEvent?(.meow)
        say("吨吨吨~ \(recipe.displayName)超好喝！干活效率拉满喵✦", mood: .happy, duration: 3.4)

        if save.totalFeeds >= 5 {
            unlockMeme(.topEater)
        }
        persistSave()
        return true
    }

    public func buyOrFeedSnack(_ snack: SnackItem) -> Bool {
        if save.snackInventory[snack, default: 0] > 0 {
            save.snackInventory[snack, default: 0] -= 1
        } else {
            guard save.starCoins >= snack.cost else { return false }
            save.starCoins -= snack.cost
        }

        save.hunger = min(100, save.hunger + snack.hungerDelta)
        save.mood = min(100, save.mood + snack.moodDelta)
        save.compute = min(100, save.compute + snack.computeDelta)
        save.totalFeeds += 1
        addBondXP(8)

        triggerSpringImpulse(scaleX: 1.05, scaleY: 0.95)
        popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.24))
        onSoundEvent?(.meow)
        say(DialogueBank.randomLine(for: .eating), mood: .happy, duration: 3.2)

        if save.totalFeeds >= 5 {
            unlockMeme(.topEater)
        }
        persistSave()
        return true
    }

    // MARK: - Workshop Infrastructure Upgrades

    @discardableResult
    public func upgradeWorkshop(_ track: WorkshopUpgradeTrack) -> Bool {
        let cur = upgradeLevel(for: track)
        guard let cost = track.cost(forNextLevel: cur), save.starCoins >= cost else { return false }

        save.starCoins -= cost
        switch track {
        case .barnExpansion:
            save.barnLevel = cur + 1
        case .starlightPot:
            save.potLevel = cur + 1
        case .luckyWindChime:
            save.chimeLevel = cur + 1
        }

        addBondXP(20)
        triggerSpringImpulse(scaleX: 1.06, scaleY: 0.94)
        onSoundEvent?(.unlockCard)
        say("【\(track.title)】升至 Lv.\(cur + 1) 啦！小花房越来越气派咯喵✦", mood: .proud, duration: 3.5)

        if save.barnLevel + save.potLevel + save.chimeLevel >= 6 {
            unlockMeme(.masterGardener)
        }
        persistSave()
        return true
    }
}
