import Foundation

public enum DialogueBank {
    public static func lines(for mood: HakimiMood) -> [String] {
        switch mood {
        case .happy:
            return [
                "看你认真专注的样子，旁边的小星芒也跟着亮起来啦~",
                "敲键盘的声音温温柔柔的，听着心情特别放松呢喵~",
                "热奶咖还在冒着暖暖的香气，按自己的节奏慢慢来就好~",
                "呼噜… 头顶的星芒发卡也在跟着你的节拍轻轻闪着光呢✦"
            ]
        case .proud:
            return [
                "哇~ 这段复杂逻辑写得好利落，给你鼓鼓掌喵✦",
                "我会一直乖乖在桌角帮你守着进度，放心往下写吧！",
                "今天的状态超级稳呀，真想给你端来一杯热呼呼的拿铁~",
                "有我安安静静陪在旁边加油，Bug 都会乖乖散开的喵~"
            ]
        case .blush:
            return [
                "唔… 一直盯着我的猫耳和发卡看，会有点不好意思啦…",
                "能留在桌角安安静静陪着你，其实我特别开心呢喵~",
                "轻、轻一点摸头啦，呆毛都被你揉得软乎乎翘起来了喵~"
            ]
        case .hiss, .cpuOverheat:
            return [
                "呜哇~ 一直戳脑门会晕乎乎的啦，先饶了我吧喵~",
                "好痒好痒~ 别拿鼠标戳额头啦，轻轻摸头我会更开心哦！",
                "呜喵… 再戳下去小耳朵都要耷拉下来啦，歇一小会儿嘛~"
            ]
        case .typing:
            return [
                "哒哒哒~ 每一声敲击都像落在轻快的节拍上一样舒服。",
                "节奏好丝滑呀，星尘都在指尖轻轻飘起来了呢~",
                "保持这份松弛的呼吸感，慢慢写出来的代码最漂亮啦✦"
            ]
        default:
            return [
                "累了就点点旁边的热拿铁歇口气，我一直都在桌角陪你呢~",
                "认真思考的样子很棒，偶尔放空发会儿呆也没关系哦~",
                "深呼吸，把肩膀放松下来，我们慢慢来就好喵~"
            ]
        }
    }

    /// Gentle reminders shown probabilistically when the user repeatedly hovers or clicks Gemimi while click-through is enabled.
    public static let clickThroughHintLines: [String] = [
        "想摸摸我吗？按住 Option 可临时互动，或去菜单关穿透哦~",
        "现在开着穿透呢喵~ 按住 Option 临时触摸，或去菜单关闭✦",
        "鼠标蹭过来啦~ 按住 Option 就能摸我，或在菜单关穿透喵",
        "想和我互动的话，按住 Option 临时摸我，或去菜单关穿透~",
        "点不到我啦喵~ 按住 Option 可临时互动，或去菜单关穿透✦"
    ]

    public static func randomClickThroughHint() -> String {
        clickThroughHintLines.randomElement() ?? clickThroughHintLines[0]
    }

    public static func randomLine(for mood: HakimiMood, now: Date = Date(), calendar: Calendar = .current) -> String {
        let circadian = GameState.evaluateCircadianAmbient(for: now, calendar: calendar)
        if circadian.isLateNight && (mood == .happy || mood == .idle) && Bool.random() {
            let lateNightLines = [
                "夜深啦，我把小台灯调成了暖金色，记得早点休息哦喵~",
                "静悄悄的深夜最适合理顺思路了，我轻点呼噜陪着你~",
                "杯子里换成了温润的晚安星光茶，写完这一小段就去歇息吧✦"
            ]
            if let line = lateNightLines.randomElement() {
                return line
            }
        }
        return lines(for: mood).randomElement() ?? "我在桌角安安静静陪着你哦喵~"
    }
}
