import Foundation
import SwiftUI

public enum CropType: String, Codable, CaseIterable, Identifiable {
    case catGrass
    case fishBerry
    case cyberCatnip
    case auroraMelon
    case goldenBean

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .catGrass: return "鲜嫩猫草"
        case .fishBerry: return "发光鱼干果"
        case .cyberCatnip: return "赛博猫薄荷"
        case .auroraMelon: return "极光星芒瓜"
        case .goldenBean: return "黄金哈基米豆"
        }
    }

    public var subtitle: String {
        switch self {
        case .catGrass: return "免费基础草种，脆嫩清香，也可直接喂猫"
        case .fishBerry: return "结出小鱼干形状的神奇浆果，哈基米最爱"
        case .cyberCatnip: return "散发蓝紫微光，收获时帮猫猫提神恢复算力"
        case .auroraMelon: return "凝聚双子星芒的圆滚滚甜瓜，高产值作物"
        case .goldenBean: return "传说中的暴富金豆，日进斗金不是梦"
        }
    }

    public var unlockLevel: Int {
        switch self {
        case .catGrass: return 1
        case .fishBerry: return 2
        case .cyberCatnip: return 3
        case .auroraMelon: return 4
        case .goldenBean: return 5
        }
    }

    public var seedCost: Int {
        switch self {
        case .catGrass: return 0
        case .fishBerry: return 6
        case .cyberCatnip: return 16
        case .auroraMelon: return 35
        case .goldenBean: return 70
        }
    }

    public var sellPrice: Int {
        switch self {
        case .catGrass: return 8
        case .fishBerry: return 22
        case .cyberCatnip: return 48
        case .auroraMelon: return 95
        case .goldenBean: return 180
        }
    }

    /// Immediate starlight dew coins dropped upon harvest (always >= seedCost so continuous coding never stalls!).
    public var harvestDewCoins: Int {
        switch self {
        case .catGrass: return 2
        case .fishBerry: return 7
        case .cyberCatnip: return 18
        case .auroraMelon: return 38
        case .goldenBean: return 75
        }
    }

    /// Base Barn retail value per harvested fruit (`harvestDewCoins + retailPrice == sellPrice`).
    /// Fulfilling Visitor Orders pays 1.55x ~ 2.1x of `retailPrice` plus shop reputation & bonus snacks!
    public var retailPrice: Int {
        sellPrice - harvestDewCoins
    }

    /// Natural passive maturation duration in seconds (without typing).
    public var passiveDurationSeconds: Double {
        switch self {
        case .catGrass: return 90
        case .fishBerry: return 180
        case .cyberCatnip: return 300
        case .auroraMelon: return 480
        case .goldenBean: return 720
        }
    }

    /// Base keystrokes needed to go 0 -> 100% purely by typing (at 1.0x combo).
    public var baseKeystrokesToMature: Double {
        switch self {
        case .catGrass: return 60
        case .fishBerry: return 150
        case .cyberCatnip: return 280
        case .auroraMelon: return 480
        case .goldenBean: return 750
        }
    }

    public var bondXP: Int {
        switch self {
        case .catGrass: return 6
        case .fishBerry: return 14
        case .cyberCatnip: return 26
        case .auroraMelon: return 45
        case .goldenBean: return 80
        }
    }

    public var primaryColor: Color {
        switch self {
        case .catGrass: return Color(red: 0.44, green: 0.82, blue: 0.48)
        case .fishBerry: return Color(red: 1.00, green: 0.64, blue: 0.42)
        case .cyberCatnip: return Color(red: 0.56, green: 0.52, blue: 0.98)
        case .auroraMelon: return Color(red: 0.38, green: 0.78, blue: 0.98)
        case .goldenBean: return Color(red: 0.99, green: 0.80, blue: 0.25)
        }
    }

    public var accentColor: Color {
        switch self {
        case .catGrass: return Color(red: 0.72, green: 0.94, blue: 0.62)
        case .fishBerry: return Color(red: 1.00, green: 0.84, blue: 0.58)
        case .cyberCatnip: return Color(red: 0.85, green: 0.55, blue: 0.98)
        case .auroraMelon: return Color(red: 0.78, green: 0.52, blue: 0.99)
        case .goldenBean: return Color(red: 1.00, green: 0.95, blue: 0.65)
        }
    }

    public var symbolIcon: String {
        switch self {
        case .catGrass: return "leaf.fill"
        case .fishBerry: return "fish.fill"
        case .cyberCatnip: return "sparkles"
        case .auroraMelon: return "moon.stars.fill"
        case .goldenBean: return "sun.max.fill"
        }
    }
}

public struct CropPlot: Identifiable, Codable, Equatable {
    public var id: Int
    public var crop: CropType?
    public var progress: Double // 0.0 ... 1.0
    public var starChargeFlash: Date?

    public init(id: Int, crop: CropType? = .catGrass, progress: Double = 0.0) {
        self.id = id
        self.crop = crop
        self.progress = progress
        self.starChargeFlash = nil
    }

    public var isMature: Bool {
        crop != nil && progress >= 1.0
    }

    public var isEmpty: Bool {
        crop == nil
    }

    /// 0 = seed, 1 = sprout, 2 = growing bud, 3 = mature fruit
    public var growthStage: Int {
        guard crop != nil else { return 0 }
        if progress >= 1.0 { return 3 }
        if progress >= 0.55 { return 2 }
        if progress >= 0.18 { return 1 }
        return 0
    }
}
