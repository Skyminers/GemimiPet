import Foundation
import SwiftUI

public enum TapHand: Equatable {
    case none
    case left
    case right
}

public enum CompanionInputMode: String, Codable, CaseIterable, Identifiable {
    case keyboardOnly
    case antigravityOnly
    case both

    public var id: String { rawValue }

    public var shortTitle: String {
        switch self {
        case .keyboardOnly: return "仅键盘"
        case .antigravityOnly: return "仅AI"
        case .both: return "双端兼听"
        }
    }

    public var detailSubtitle: String {
        switch self {
        case .keyboardOnly: return "仅响应物理键盘敲击，屏蔽 Antigravity 动作与播报"
        case .antigravityOnly: return "仅守望 Antigravity 状态与完工风铃，忽略个人键盘"
        case .both: return "同时响应个人键盘与 Antigravity（手指敲字优先跟手）"
        }
    }

    public var allowsUserKeyboard: Bool {
        self == .keyboardOnly || self == .both
    }

    public var allowsAntigravity: Bool {
        self == .antigravityOnly || self == .both
    }
}

/// Gentle upward-floating 4-point starlight mote rising off the pressed mechanical keycap.
public struct StarlightArcParticle: Identifiable, Equatable {
    public let id = UUID()
    public let startX: CGFloat   // 0...1 from left of sprite
    public let startY: CGFloat   // 0...1 from top of sprite
    public let driftX: CGFloat   // subtle horizontal breeze
    public let riseY: CGFloat    // upward float distance (normalized)
    public let scale: CGFloat
    public let colorIndex: Int   // 0 = blue, 1 = violet, 2 = gold, 3 = Antigravity cyan
    public let createdAt: Date
    public let duration: Double = 0.62

    public init(
        startX: CGFloat,
        startY: CGFloat,
        driftX: CGFloat,
        riseY: CGFloat,
        scale: CGFloat,
        colorIndex: Int,
        createdAt: Date
    ) {
        self.startX = startX
        self.startY = startY
        self.driftX = driftX
        self.riseY = riseY
        self.scale = scale
        self.colorIndex = colorIndex
        self.createdAt = createdAt
    }
}

public struct FloatingPopup: Identifiable, Equatable {
    public enum Style: Equatable {
        case heart
    }
    public let id = UUID()
    public let style: Style
    public let x: CGFloat
    public let y: CGFloat
    public let createdAt: Date = Date()
}

public struct SavePayload: Codable {
    public var dailyPulse: DailyPulseStats = DailyPulseStats()
    public var totalKeystrokes: Int = 0

    public var inputMode: CompanionInputMode = .both
    public var soundMuted: Bool = false
    public var typingSoundEnabled: Bool = false
    public var clickThroughLocked: Bool = false

    public var restReminderEnabled: Bool = true
    public var restInterval: RestIntervalOption = .fortyFive

    public var petNickname: String = "哈基米"
    public var lastSavedAt: Date = Date()

    public init() {}

    enum CodingKeys: String, CodingKey {
        case dailyPulse, totalKeystrokes
        case inputMode, soundMuted, typingSoundEnabled, clickThroughLocked
        case restReminderEnabled, restInterval
        case petNickname, lastSavedAt
    }

    private enum LegacyKeys: String, CodingKey {
        case antigravityLinkEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = SavePayload()

        let decodedTotalKeys = try c.decodeIfPresent(Int.self, forKey: .totalKeystrokes) ?? 0
        self.totalKeystrokes = decodedTotalKeys

        let today = DailyPulseStats.todayKey()
        if let pulse = try c.decodeIfPresent(DailyPulseStats.self, forKey: .dailyPulse),
           pulse.dateKey == today {
            self.dailyPulse = pulse
        } else {
            self.dailyPulse = DailyPulseStats(dateKey: today)
        }

        if let explicitMode = try c.decodeIfPresent(CompanionInputMode.self, forKey: .inputMode) {
            self.inputMode = explicitMode
        } else if let legacy = try? decoder.container(keyedBy: LegacyKeys.self),
                  let legacyEnabled = try legacy.decodeIfPresent(Bool.self, forKey: .antigravityLinkEnabled) {
            self.inputMode = legacyEnabled ? .both : .keyboardOnly
        } else {
            self.inputMode = defaults.inputMode
        }

        self.soundMuted = try c.decodeIfPresent(Bool.self, forKey: .soundMuted) ?? defaults.soundMuted
        self.typingSoundEnabled = try c.decodeIfPresent(Bool.self, forKey: .typingSoundEnabled) ?? defaults.typingSoundEnabled
        self.clickThroughLocked = try c.decodeIfPresent(Bool.self, forKey: .clickThroughLocked) ?? defaults.clickThroughLocked

        self.restReminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .restReminderEnabled) ?? true
        self.restInterval = try c.decodeIfPresent(RestIntervalOption.self, forKey: .restInterval) ?? .fortyFive

        self.petNickname = try c.decodeIfPresent(String.self, forKey: .petNickname) ?? defaults.petNickname
        self.lastSavedAt = try c.decodeIfPresent(Date.self, forKey: .lastSavedAt) ?? defaults.lastSavedAt
    }
}

@MainActor
public final class GameState: ObservableObject {
    // MARK: - Persisted Companion Preferences & Daily Pulse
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

    // Typing Rhythm & Permission
    @Published public var typingCombo: Int = 0
    public var lastKeystrokeAt: Date?
    public var lastUserKeystrokeAt: Date?
    @Published public var hasInputPermission: Bool = false

    // Keyboard Starlight Motes & Keycap Glow
    @Published public var starlightParticles: [StarlightArcParticle] = []
    @Published public var popups: [FloatingPopup] = []
    @Published public var lastKeyGlowPoint: CGPoint?
    @Published public var lastKeyGlowKind: KeyZoneImpact.SpecialKind = .normal
    @Published public var lastKeyGlowAt: Date?

    // MARK: - Antigravity Multi-Session Radar
    @Published public var activeSessions: [String: AntigravitySessionSnapshot] = [:]
    @Published public var agyActivity: AntigravityActivityPhase = .idle
    @Published public var lastCompletedWorkspace: String?
    public var onInputModeChanged: ((CompanionInputMode) -> Void)?

    // MARK: - Pomodoro Focus & Smart Eye-Care Rest Tracker
    @Published public var focusEndAt: Date?
    public var continuousActiveSeconds: Double = 0
    public var idleGapSeconds: Double = 0

    // Rapid poke tracking -> Tsundere Pout!
    private var recentPokeTimestamps: [Date] = []

    private let saveFileURL: URL?
    public var onSoundEvent: ((SoundEffectKind) -> Void)?

    nonisolated public static let defaultPomodoroSeconds: TimeInterval = 25 * 60
    /// Stepping away for >= 5 minutes counts as a natural break and resets continuous sitting time!
    nonisolated public static let naturalBreakResetSeconds: Double = 5 * 60

    public init(saveFileURL: URL? = GameState.defaultSaveURL(), loadExisting: Bool = true) {
        self.saveFileURL = saveFileURL
        if loadExisting, let url = saveFileURL,
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(SavePayload.self, from: data) {
            self.save = decoded
        } else {
            self.save = SavePayload()
        }
        rolloverDailyPulseIfNeeded()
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

    public func rolloverDailyPulseIfNeeded(now: Date = Date()) {
        let today = DailyPulseStats.todayKey(for: now)
        if save.dailyPulse.dateKey != today {
            save.dailyPulse = DailyPulseStats(dateKey: today)
        }
    }

    // MARK: - Multi-Session Antigravity State Management

    public var activeSessionCount: Int {
        activeSessions.count
    }

    public func upsertAntigravitySession(
        id: String,
        workspace: String?,
        phase: AntigravityActivityPhase,
        ttl: TimeInterval,
        now: Date = Date()
    ) {
        guard save.inputMode.allowsAntigravity, phase != .idle else { return }
        let sid = id.isEmpty ? "default" : id
        let preservedWorkspace = workspace ?? activeSessions[sid]?.workspace
        activeSessions[sid] = AntigravitySessionSnapshot(
            id: sid,
            workspace: preservedWorkspace,
            phase: phase,
            updatedAt: now,
            expiresAt: now.addingTimeInterval(max(5, ttl))
        )
        recomputePrimaryAntigravityActivity()
    }

    public func removeAntigravitySession(id: String) -> AntigravitySessionSnapshot? {
        let sid = id.isEmpty ? "default" : id
        let removed = activeSessions.removeValue(forKey: sid)
        recomputePrimaryAntigravityActivity()
        return removed
    }

    public func pruneExpiredAntigravitySessions(now: Date = Date()) {
        let beforeCount = activeSessions.count
        activeSessions = activeSessions.filter { $0.value.expiresAt > now }
        if activeSessions.count != beforeCount {
            recomputePrimaryAntigravityActivity()
        }
    }

    public func clearAllAntigravitySessions() {
        activeSessions.removeAll()
        recomputePrimaryAntigravityActivity()
    }

    /// Convenience single-session setter (used by quick preview & tests).
    public func setAntigravityActivity(_ phase: AntigravityActivityPhase, ttl: TimeInterval) {
        if phase == .idle || !save.inputMode.allowsAntigravity || ttl <= 0 {
            clearAllAntigravitySessions()
        } else {
            upsertAntigravitySession(id: "preview", workspace: nil, phase: phase, ttl: ttl)
        }
    }

    private func recomputePrimaryAntigravityActivity() {
        guard save.inputMode.allowsAntigravity,
              let latest = activeSessions.values.max(by: { $0.updatedAt < $1.updatedAt }) else {
            agyActivity = .idle
            live2dBridge.setAIChoreographyMode(.none)
            return
        }
        agyActivity = latest.phase
        switch latest.phase {
        case .idle:
            live2dBridge.setAIChoreographyMode(.none)
        case .thinking:
            live2dBridge.setAIChoreographyMode(.pondering)
        case .editingCode:
            live2dBridge.setAIChoreographyMode(.codingSprint)
        case .runningCommand, .researching:
            live2dBridge.setAIChoreographyMode(.scanning)
        }
    }

    public func setInputMode(_ mode: CompanionInputMode) {
        guard save.inputMode != mode else { return }
        save.inputMode = mode
        if !mode.allowsAntigravity {
            clearAllAntigravitySessions()
            if speechBubble != nil {
                speechBubble = nil
                speechExpiresAt = nil
            }
        }
        if !mode.allowsUserKeyboard {
            typingCombo = 0
            if agyActivity == .idle {
                tapHand = .none
                live2dBridge.releaseTapHand()
            }
        }
        persistSave()
        onInputModeChanged?(mode)
    }

    // MARK: - Pomodoro Focus Session

    public func isFocusTimerRunning(at now: Date = Date()) -> Bool {
        if let end = focusEndAt {
            return end > now
        }
        return false
    }

    public func remainingFocusSeconds(at now: Date = Date()) -> Int? {
        guard let end = focusEndAt else { return nil }
        let rem = Int(ceil(end.timeIntervalSince(now)))
        return rem > 0 ? rem : nil
    }

    public func toggleFocusTimer(duration: TimeInterval = GameState.defaultPomodoroSeconds, now: Date = Date()) {
        if isFocusTimerRunning(at: now) {
            focusEndAt = nil
            onSoundEvent?(.pop)
            say("已结束本轮专注计时，随时再出发喵~", mood: .idle, duration: 2.6)
        } else {
            focusEndAt = now.addingTimeInterval(duration)
            triggerSpringImpulse(scaleX: 1.05, scaleY: 0.95)
            onSoundEvent?(.pop)
            say("25 分钟专注开启，本喵在桌角安静陪你推进", mood: .happy, duration: 3.4)
        }
    }

    public func handleCozyMugClick() {
        live2dBridge.triggerCozySquintBlink(duration: 0.65)
        live2dBridge.triggerEarFlutter(.both)
        popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.24))
        onSoundEvent?(.cozySip)
        let lines = [
            "咪~ 热拿铁暖呼呼的，深呼吸放轻松喵~",
            "累了就抿口热饮歇半拍，慢慢来不着急~",
            "呼噜噜…奶咖香气飘上来好治愈呀~"
        ]
        say(lines.randomElement()!, mood: .happy, duration: 3.4)
    }

    // MARK: - Speech & Petting Interaction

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

    public func handlePetClickOrPoke() {
        let now = Date()
        recentPokeTimestamps = recentPokeTimestamps.filter { now.timeIntervalSince($0) < 1.8 }
        recentPokeTimestamps.append(now)

        if recentPokeTimestamps.count >= 4 {
            recentPokeTimestamps.removeAll()
            triggerSpringImpulse(scaleX: 0.96, scaleY: 1.05)
            onSoundEvent?(.hiss)
            say(DialogueBank.randomLine(for: .hiss), mood: .hiss, duration: 3.6)
        } else {
            triggerSpringImpulse(scaleX: 1.04, scaleY: 0.96)
            popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.24))
            onSoundEvent?(.purr)
            let targetMood: HakimiMood = Bool.random() ? .happy : .proud
            say(DialogueBank.randomLine(for: targetMood), mood: targetMood, duration: 3.0)
        }
    }
}
