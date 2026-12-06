import Foundation
import SwiftUI

public enum HakimiMood: String, Codable, CaseIterable {
    case idle
    case happy
    case proud
    case blush
    case hungry
    case cpuOverheat
    case hiss
    case typing
    case gardening
    case sleeping
    case eating
    case dragged
    case squished

    public var label: String {
        switch self {
        case .idle: return "悠闲散步"
        case .happy: return "软萌开心"
        case .proud: return "傲娇得意"
        case .blush: return "害羞脸红"
        case .hungry: return "委屈讨食"
        case .cpuOverheat: return "CPU干烧"
        case .hiss: return "哈气警告"
        case .typing: return "狂敲键盘"
        case .gardening: return "勤劳种田"
        case .sleeping: return "呼噜打盹"
        case .eating: return "疯狂干饭"
        case .dragged: return "命运后颈皮"
        case .squished: return "Q弹猫饼"
        }
    }
}

public enum IslandWorkMode: String, Codable, CaseIterable, Identifiable {
    case interactive
    case stayInNest
    case focusClickThrough

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .interactive: return "自由互动"
        case .stayInNest: return "乖乖趴窝"
        case .focusClickThrough: return "穿透免打扰"
        }
    }

    public var icon: String {
        switch self {
        case .interactive: return "pawprint.fill"
        case .stayInNest: return "bed.double.fill"
        case .focusClickThrough: return "eye.slash.fill"
        }
    }
}

public enum FurStyle: String, Codable, CaseIterable, Identifiable {
    case starlightWhite
    case orangeTabby
    case cyberNight

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .starlightWhite: return "星芒糯米白"
        case .orangeTabby: return "经典橘白哈基米"
        case .cyberNight: return "幻彩深空黑猫"
        }
    }

    public var description: String {
        switch self {
        case .starlightWhite: return "发面馒头般的奶白团子，带蓝紫极光星芒"
        case .orangeTabby: return "十只橘猫九只胖，元气满满的暖橘奶白花色"
        case .cyberNight: return "暗夜丝绒毛色搭配霓虹双子星瞳，酷萌拉满"
        }
    }

    public var cost: Int {
        switch self {
        case .starlightWhite: return 0
        case .orangeTabby: return 120
        case .cyberNight: return 260
        }
    }

    public var bodyColor: Color {
        switch self {
        case .starlightWhite: return Color(red: 0.99, green: 0.98, blue: 0.96)
        case .orangeTabby: return Color(red: 1.00, green: 0.95, blue: 0.88)
        case .cyberNight: return Color(red: 0.22, green: 0.21, blue: 0.29)
        }
    }

    public var patchColor: Color {
        switch self {
        case .starlightWhite: return Color(red: 0.86, green: 0.88, blue: 0.99)
        case .orangeTabby: return Color(red: 0.98, green: 0.68, blue: 0.36)
        case .cyberNight: return Color(red: 0.42, green: 0.36, blue: 0.72)
        }
    }

    public var outlineColor: Color {
        switch self {
        case .starlightWhite: return Color(red: 0.33, green: 0.24, blue: 0.22)
        case .orangeTabby: return Color(red: 0.38, green: 0.23, blue: 0.16)
        case .cyberNight: return Color(red: 0.11, green: 0.10, blue: 0.16)
        }
    }

    public var cheekColor: Color {
        switch self {
        case .starlightWhite: return Color(red: 1.00, green: 0.71, blue: 0.76)
        case .orangeTabby: return Color(red: 1.00, green: 0.62, blue: 0.62)
        case .cyberNight: return Color(red: 0.95, green: 0.55, blue: 0.82)
        }
    }
}

public enum HatAccessory: String, Codable, CaseIterable, Identifiable {
    case none
    case strawHat
    case cyberShades
    case wealthHat
    case starCrown

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "不戴头饰"
        case .strawHat: return "田园小草帽"
        case .cyberShades: return "赛博黑客墨镜"
        case .wealthHat: return "暴富小财神帽"
        case .starCrown: return "双子星芒皇冠"
        }
    }

    public var cost: Int {
        switch self {
        case .none: return 0
        case .strawHat: return 45
        case .cyberShades: return 95
        case .wealthHat: return 160
        case .starCrown: return 240
        }
    }
}

public enum NeckAccessory: String, Codable, CaseIterable, Identifiable {
    case none
    case googleScarf
    case bellCollar

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "不戴颈饰"
        case .googleScarf: return "四色极客小领巾"
        case .bellCollar: return "招财金铃铛项圈"
        }
    }

    public var cost: Int {
        switch self {
        case .none: return 0
        case .googleScarf: return 65
        case .bellCollar: return 85
        }
    }
}

public enum SnackItem: String, Codable, CaseIterable, Identifiable {
    case driedFish
    case catStrip
    case icedAmericano
    case auroraPudding

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .driedFish: return "香脆小鱼干"
        case .catStrip: return "鲜美主子猫条"
        case .icedAmericano: return "液冷冰美式"
        case .auroraPudding: return "星芒Q弹布丁"
        }
    }

    public var subtitle: String {
        switch self {
        case .driedFish: return "干饭值 +28 · 心情 +8"
        case .catStrip: return "干饭值 +18 · 心情 +26（专治哈气傲娇）"
        case .icedAmericano: return "算力值 +45 · 瞬间解除 CPU 干烧冒烟"
        case .auroraPudding: return "三围全面恢复 +25 · 好感经验 +15"
        }
    }

    public var cost: Int {
        switch self {
        case .driedFish: return 12
        case .catStrip: return 20
        case .icedAmericano: return 24
        case .auroraPudding: return 42
        }
    }

    public var hungerDelta: Double {
        switch self {
        case .driedFish: return 28
        case .catStrip: return 18
        case .icedAmericano: return 5
        case .auroraPudding: return 25
        }
    }

    public var moodDelta: Double {
        switch self {
        case .driedFish: return 8
        case .catStrip: return 26
        case .icedAmericano: return 10
        case .auroraPudding: return 25
        }
    }

    public var computeDelta: Double {
        switch self {
        case .driedFish: return 6
        case .catStrip: return 8
        case .icedAmericano: return 45
        case .auroraPudding: return 25
        }
    }

    public var icon: String {
        switch self {
        case .driedFish: return "fish.fill"
        case .catStrip: return "heart.circle.fill"
        case .icedAmericano: return "cup.and.saucer.fill"
        case .auroraPudding: return "sparkles.rectangle.stack.fill"
        }
    }
}

public enum MemeCardID: String, Codable, CaseIterable, Identifiable {
    case youngHakimi
    case topEater
    case hissWarning
    case cpuBurned
    case champagneEarly
    case keyboardGod
    case masterGardener
    case cyberSoulmate

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .youngHakimi: return "《年轻的哈基米》"
        case .topEater: return "《干饭第一名》"
        case .hissWarning: return "《哈气警告！》"
        case .cpuBurned: return "《CPU 烧了》"
        case .champagneEarly: return "《半场开香槟》"
        case .keyboardGod: return "《键盘侠本喵》"
        case .masterGardener: return "《满配大庄园主》"
        case .cyberSoulmate: return "《赛博最佳拍档》"
        }
    }

    public var quote: String {
        switch self {
        case .youngHakimi: return "「年轻的哈基米渴望建立功勋（和赚小鱼干）！」"
        case .topEater: return "「腮帮子塞满只是基本操作，再来一根猫条！」"
        case .hissWarning: return "「哈——！！再乱戳本喵百万上下文脑瓜试试？！」"
        case .cpuBurned: return "「脑瓜子嗡嗡的… 推理线程死锁啦…」"
        case .champagneEarly: return "「双倍收成！这波稳了，先开香槟庆祝喵✨」"
        case .keyboardGod: return "「噼里啪啦！这就是人猫合一的码字残影！」"
        case .masterGardener: return "「六块良田在手，全桌面的小鱼干都被我承包了！」"
        case .cyberSoulmate: return "「哼，才不是特意留在你桌面陪你的呢… 喵~」"
        }
    }

    public var unlockRequirementText: String {
        switch self {
        case .youngHakimi: return "完成首次作物收获出货"
        case .topEater: return "累计投喂哈基米 5 次零食或鲜嫩猫草"
        case .hissWarning: return "连续快速戳哈基米把它惹得炸毛哈气"
        case .cpuBurned: return "让哈基米触发一次算力不足「CPU干烧」状态"
        case .champagneEarly: return "高心情状态下收获触发一次双倍暴击金币"
        case .keyboardGod: return "单次打字连击 Combo 达到 60 连击以上"
        case .masterGardener: return "将星芒草坪浮岛扩建至满配 6 块菜地"
        case .cyberSoulmate: return "好感等级达到 Lv.5 或完成一次 Gemini AI 对话"
        }
    }

    public var previewMood: HakimiMood {
        switch self {
        case .youngHakimi: return .gardening
        case .topEater: return .eating
        case .hissWarning: return .hiss
        case .cpuBurned: return .cpuOverheat
        case .champagneEarly: return .proud
        case .keyboardGod: return .typing
        case .masterGardener: return .happy
        case .cyberSoulmate: return .blush
        }
    }
}
