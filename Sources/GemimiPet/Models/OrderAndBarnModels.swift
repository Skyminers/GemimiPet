import Foundation
import SwiftUI

// MARK: - Shop Reputation Ranks

public enum ShopRank: Int, CaseIterable {
    case cornerStall = 0
    case starlightStand = 1
    case catCafeSupplier = 2
    case geminiManor = 3
    case galaxyGreenhouse = 4

    public var title: String {
        switch self {
        case .cornerStall: return "街角草摊"
        case .starlightStand: return "星光花铺"
        case .catCafeSupplier: return "猫咖供货商"
        case .geminiManor: return "双子星花房"
        case .galaxyGreenhouse: return "银河传奇庄园"
        }
    }

    public var minReputation: Int {
        switch self {
        case .cornerStall: return 0
        case .starlightStand: return 60
        case .catCafeSupplier: return 180
        case .geminiManor: return 380
        case .galaxyGreenhouse: return 700
        }
    }

    /// Permanent percentage bonus applied to all Visitor Order coin payouts.
    public var orderBountyBonus: Double {
        switch self {
        case .cornerStall: return 0.0
        case .starlightStand: return 0.08
        case .catCafeSupplier: return 0.16
        case .geminiManor: return 0.25
        case .galaxyGreenhouse: return 0.35
        }
    }

    public var nextThreshold: Int? {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self), idx + 1 < all.count else { return nil }
        return all[idx + 1].minReputation
    }

    public static func from(reputation: Int) -> ShopRank {
        for rank in Self.allCases.reversed() {
            if reputation >= rank.minReputation {
                return rank
            }
        }
        return .cornerStall
    }
}

// MARK: - Visitor Order System

public struct OrderRequirement: Codable, Equatable, Identifiable {
    public var crop: CropType
    public var count: Int

    public var id: String { crop.rawValue }

    public init(crop: CropType, count: Int) {
        self.crop = crop
        self.count = count
    }
}

public struct VisitorOrder: Codable, Equatable, Identifiable {
    public var id: UUID
    public var visitorName: String
    public var visitorIcon: String
    public var note: String
    public var requirements: [OrderRequirement]
    public var rewardCoins: Int
    public var rewardReputation: Int
    public var bonusSnack: SnackItem?
    public var isVIP: Bool

    public init(
        id: UUID = UUID(),
        visitorName: String,
        visitorIcon: String,
        note: String,
        requirements: [OrderRequirement],
        rewardCoins: Int,
        rewardReputation: Int,
        bonusSnack: SnackItem? = nil,
        isVIP: Bool = false
    ) {
        self.id = id
        self.visitorName = visitorName
        self.visitorIcon = visitorIcon
        self.note = note
        self.requirements = requirements
        self.rewardCoins = rewardCoins
        self.rewardReputation = rewardReputation
        self.bonusSnack = bonusSnack
        self.isVIP = isVIP
    }

    public func canFulfill(using barn: [CropType: Int]) -> Bool {
        requirements.allSatisfy { barn[$0.crop, default: 0] >= $0.count }
    }

    public func completionRatio(using barn: [CropType: Int]) -> Double {
        let totalNeeded = requirements.reduce(0) { $0 + max(1, $1.count) }
        guard totalNeeded > 0 else { return 1.0 }
        let have = requirements.reduce(0) { acc, req in
            acc + min(req.count, barn[req.crop, default: 0])
        }
        return Double(have) / Double(totalNeeded)
    }
}

public enum VisitorOrderGenerator {
    private struct VisitorPersona {
        let name: String
        let icon: String
        let notes: [String]
        let favoriteSnack: SnackItem
    }

    private static let personas: [VisitorPersona] = [
        VisitorPersona(
            name: "橘猫学长",
            icon: "cat.fill",
            notes: ["社团下午茶急需新鲜草叶果子喵！", "帮学长备点鲜货，回头请你吃小鱼干~"],
            favoriteSnack: .driedFish
        ),
        VisitorPersona(
            name: "熬夜程序员",
            icon: "laptopcomputer",
            notes: ["重构代码掉发中，急需植物星光提神！", "今晚发版冲刺，收一波高品质鲜果！"],
            favoriteSnack: .icedAmericano
        ),
        VisitorPersona(
            name: "双子甜品师",
            icon: "birthday.cake.fill",
            notes: ["研发新款星芒慕斯，高价收购当季果材~", "店里甜品卖爆啦，求稳定供货喵！"],
            favoriteSnack: .auroraPudding
        ),
        VisitorPersona(
            name: "富婆布偶猫",
            icon: "crown.fill",
            notes: ["本小姐包场采购！凑齐重重有赏✦", "只要新鲜现摘的，赏金绝不亏待你喵~"],
            favoriteSnack: .catStrip
        ),
        VisitorPersona(
            name: "屯粮小仓鼠",
            icon: "shippingbox.fill",
            notes: ["小推车拉来啦，混合鲜果统统收走吱！", "拼单采购最划算，快帮我装满小篮子~"],
            favoriteSnack: .driedFish
        )
    ]

    public static func generate(
        bondLevel: Int,
        rank: ShopRank,
        chimeLevel: Int,
        existingOrders: [VisitorOrder] = []
    ) -> VisitorOrder {
        let unlocked = CropType.allCases.filter { $0.unlockLevel <= max(1, bondLevel) }
        let vipChance = min(0.55, 0.18 + Double(chimeLevel) * 0.07 + Double(rank.rawValue) * 0.04)
        let isVIP = Double.random(in: 0...1) < vipChance

        let persona = personas.randomElement()!
        let note = persona.notes.randomElement()!

        // Always mix tiers when multiple crops are unlocked so early & fast crops stay permanently useful!
        var chosenReqs: [OrderRequirement] = []
        if unlocked.count == 1 {
            let count = isVIP ? Int.random(in: 3...4) : Int.random(in: 2...3)
            chosenReqs = [OrderRequirement(crop: .catGrass, count: count)]
        } else {
            // Pick 1 primary crop (weighted toward mid/top unlocked) + 1 companion crop from earlier/faster tier
            let sorted = unlocked.sorted { $0.unlockLevel < $1.unlockLevel }
            let highPool = Array(sorted.suffix(max(1, (sorted.count + 1) / 2)))
            let primary = highPool.randomElement() ?? sorted.last!
            let primaryCount: Int
            switch primary {
            case .catGrass: primaryCount = Int.random(in: 2...4)
            case .fishBerry: primaryCount = Int.random(in: 2...3)
            case .cyberCatnip: primaryCount = isVIP ? 2 : Int.random(in: 1...2)
            case .auroraMelon, .goldenBean: primaryCount = isVIP ? 2 : 1
            }
            chosenReqs.append(OrderRequirement(crop: primary, count: primaryCount))

            let secondaryPool = sorted.filter { $0 != primary }
            if let secondary = secondaryPool.randomElement() {
                let secCount: Int = (secondary == .catGrass || secondary == .fishBerry)
                    ? Int.random(in: 1...3)
                    : 1
                chosenReqs.append(OrderRequirement(crop: secondary, count: secCount))
            }
        }

        // Base retail sum of required fruits, multiplied by generous order premium + shop rank bonus!
        let baseRetailSum = chosenReqs.reduce(0) { $0 + $1.crop.retailPrice * $1.count }
        let tierMultiplier = isVIP ? Double.random(in: 1.88...2.12) : Double.random(in: 1.52...1.72)
        let totalMultiplier = tierMultiplier * (1.0 + rank.orderBountyBonus)
        let rewardCoins = max(14, Int((Double(baseRetailSum) * totalMultiplier).rounded()))
        let rewardRep = (isVIP ? 22 : 12) + chosenReqs.reduce(0) { $0 + $1.crop.unlockLevel * $1.count * 2 }

        // Avoid duplicate identical visitor names when possible
        let usedNames = Set(existingOrders.map(\.visitorName))
        let finalPersona = personas.first(where: { !usedNames.contains($0.name) }) ?? persona

        return VisitorOrder(
            visitorName: finalPersona.name,
            visitorIcon: isVIP ? "crown.fill" : finalPersona.icon,
            note: note,
            requirements: chosenReqs,
            rewardCoins: rewardCoins,
            rewardReputation: rewardRep,
            bonusSnack: isVIP ? finalPersona.favoriteSnack : nil,
            isVIP: isVIP
        )
    }
}

// MARK: - Handcrafted Crop Brews (Barn Crops -> Timed Buff + Pet Care)

public enum CraftBrewRecipe: String, Codable, CaseIterable, Identifiable {
    case grassSparkTea
    case berryLuckyNectar
    case mintAuroraLatte

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .grassSparkTea: return "鲜草元气露"
        case .berryLuckyNectar: return "鱼果锦鲤茶"
        case .mintAuroraLatte: return "薄荷极光特调"
        }
    }

    public var effectSummary: String {
        switch self {
        case .grassSparkTea: return "5分钟催熟 +35% · 饱腹+20"
        case .berryLuckyNectar: return "6分钟双倍果实率 55% · 饱腹+28"
        case .mintAuroraLatte: return "8分钟催熟+50% & 订单赏金+20%"
        }
    }

    public var icon: String {
        switch self {
        case .grassSparkTea: return "leaf.circle.fill"
        case .berryLuckyNectar: return "sparkles"
        case .mintAuroraLatte: return "wineglass.fill"
        }
    }

    public var durationSeconds: TimeInterval {
        switch self {
        case .grassSparkTea: return 300
        case .berryLuckyNectar: return 360
        case .mintAuroraLatte: return 480
        }
    }

    public var ingredients: [OrderRequirement] {
        switch self {
        case .grassSparkTea:
            return [OrderRequirement(crop: .catGrass, count: 2)]
        case .berryLuckyNectar:
            return [
                OrderRequirement(crop: .fishBerry, count: 1),
                OrderRequirement(crop: .catGrass, count: 1)
            ]
        case .mintAuroraLatte:
            return [
                OrderRequirement(crop: .cyberCatnip, count: 1),
                OrderRequirement(crop: .fishBerry, count: 1)
            ]
        }
    }

    public var hungerDelta: Double {
        switch self {
        case .grassSparkTea: return 20
        case .berryLuckyNectar: return 28
        case .mintAuroraLatte: return 34
        }
    }

    public var moodDelta: Double {
        switch self {
        case .grassSparkTea: return 16
        case .berryLuckyNectar: return 24
        case .mintAuroraLatte: return 32
        }
    }

    public var growthSpeedMultiplier: Double {
        switch self {
        case .grassSparkTea: return 1.35
        case .berryLuckyNectar: return 1.15
        case .mintAuroraLatte: return 1.50
        }
    }

    public var flatCritBonus: Double {
        switch self {
        case .grassSparkTea: return 0.05
        case .berryLuckyNectar: return 0.35
        case .mintAuroraLatte: return 0.18
        }
    }

    public var orderPayoutMultiplier: Double {
        switch self {
        case .grassSparkTea: return 1.0
        case .berryLuckyNectar: return 1.0
        case .mintAuroraLatte: return 1.20
        }
    }

    public func canBrew(using barn: [CropType: Int]) -> Bool {
        ingredients.allSatisfy { barn[$0.crop, default: 0] >= $0.count }
    }
}

public struct ActiveBrewBuff: Codable, Equatable {
    public var recipe: CraftBrewRecipe
    public var expiresAt: Date

    public init(recipe: CraftBrewRecipe, expiresAt: Date) {
        self.recipe = recipe
        self.expiresAt = expiresAt
    }

    public func isActive(at date: Date = Date()) -> Bool {
        date < expiresAt
    }
}

// MARK: - Cozy Workshop Infrastructure Upgrades

public enum WorkshopUpgradeTrack: String, Codable, CaseIterable, Identifiable {
    case barnExpansion
    case starlightPot
    case luckyWindChime

    public var id: String { rawValue }

    public static let maxLevel: Int = 4

    public var title: String {
        switch self {
        case .barnExpansion: return "扩建星芒粮仓"
        case .starlightPot: return "恒温聚星花盆"
        case .luckyWindChime: return "双子招财风铃"
        }
    }

    public var icon: String {
        switch self {
        case .barnExpansion: return "archivebox.fill"
        case .starlightPot: return "sparkles.tv.fill"
        case .luckyWindChime: return "bell.and.waves.left.and.right.fill"
        }
    }

    public func cost(forNextLevel currentLevel: Int) -> Int? {
        guard currentLevel < Self.maxLevel else { return nil }
        switch self {
        case .barnExpansion:
            return [45, 110, 230, 460][currentLevel]
        case .starlightPot:
            return [60, 140, 290, 560][currentLevel]
        case .luckyWindChime:
            return [75, 165, 330, 640][currentLevel]
        }
    }

    public func effectLabel(at level: Int) -> String {
        switch self {
        case .barnExpansion:
            let cap = Self.barnCapacity(for: level)
            return "容量 \(cap) 格 · 溢出自动按零售价折现"
        case .starlightPot:
            return "打字与自然生长速度 +\(level * 12)%"
        case .luckyWindChime:
            return "双倍收获率 +\(level * 7)% · 精品急单率提升"
        }
    }

    public static func barnCapacity(for level: Int) -> Int {
        let clamped = min(max(0, level), maxLevel)
        return [18, 30, 46, 66, 90][clamped]
    }
}
