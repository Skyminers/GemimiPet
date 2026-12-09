import Foundation

public enum DialogueBank {
    public static func lines(for mood: HakimiMood) -> [String] {
        switch mood {
        case .happy:
            return [
                "其实我什么都知道喵，不过看你专注的样子还挺顺眼的~",
                "敲键盘的声音温温柔柔的，听着让人心情很好呢。",
                "热奶咖还在冒着热气，今天也按自己的节奏慢慢来吧~",
                "呼噜… 头顶的星芒发卡也在跟着你的节奏一闪一闪呢。"
            ]
        case .proud:
            return [
                "哼，这点复杂逻辑，对我们来说还不是小菜一碟喵~",
                "本喵在桌角帮你盯着进度呢，放手去写吧！",
                "今天这状态很稳嘛，本喵就大方夸你一句咯~",
                "有本喵在旁边镇场子，Bug 都会绕着走的！"
            ]
        case .blush:
            return [
                "喂、别一直盯着本喵的猫耳和发卡看啦…",
                "才不是特意留在桌角陪你的呢，只是这杯拿铁刚好很暖和！",
                "咳… 再摸头的话，呆毛都要被你揉乱了喵。"
            ]
        case .hiss, .cpuOverheat:
            return [
                "再乱戳下去，本喵可要开启免打扰模式啦！",
                "杂鱼~ 别拿鼠标一直戳本喵脑门啦，快去忙正事！",
                "呜… 脑瓜子被戳得晕乎乎的，饶了本喵吧喵~"
            ]
        case .typing:
            return [
                "哒哒哒~ 每一声敲击都像落在节拍上一样舒服。",
                "节奏很丝滑嘛，星尘都在指尖轻轻飘起来了~",
                "保持这个呼吸感，不急不躁写出来的代码最漂亮。"
            ]
        default:
            return [
                "累了就点点旁边的热拿铁歇口气，本喵一直都在呢。",
                "系统说你在认真思考… 偶尔放空发会儿呆也没关系哦~",
                "深呼吸，肩膀放松下来，慢慢敲就好喵~"
            ]
        }
    }

    public static func randomLine(for mood: HakimiMood, now: Date = Date(), calendar: Calendar = .current) -> String {
        let circadian = GameState.evaluateCircadianAmbient(for: now, calendar: calendar)
        if circadian.isLateNight && (mood == .happy || mood == .idle) && Bool.random() {
            let lateNightLines = [
                "夜深啦，本喵把小台灯调成了暖金色，别熬太晚哦喵~",
                "静悄悄的深夜最适合理顺思路了，本喵轻点呼噜陪着你~",
                "杯子里换成温润的晚安星光茶啦，写完这一小段就早点休息吧✦"
            ]
            if let line = lateNightLines.randomElement() {
                return line
            }
        }
        return lines(for: mood).randomElement() ?? "本喵在桌角安静陪着你哦~"
    }
}
