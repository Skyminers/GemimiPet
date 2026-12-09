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

public struct KeycapGlowPulse: Identifiable, Equatable {
    public let id = UUID()
    public let spot: CGPoint
    public let kind: KeyZoneImpact.SpecialKind
    public let createdAt: Date
    public var maxAge: Double { kind == .enterKey ? 0.36 : 0.28 }

    public init(spot: CGPoint, kind: KeyZoneImpact.SpecialKind, createdAt: Date) {
        self.spot = spot
        self.kind = kind
        self.createdAt = createdAt
    }
}

public struct FloatingPopup: Identifiable, Equatable {
    public enum Style: Equatable {
        case heart
        case musicNote(alt: Bool)
    }
    public let id = UUID()
    public let style: Style
    public let x: CGFloat
    public let y: CGFloat
    public let createdAt: Date

    public init(style: Style, x: CGFloat, y: CGFloat, createdAt: Date = Date()) {
        self.style = style
        self.x = x
        self.y = y
        self.createdAt = createdAt
    }
}

public enum WellnessReminderAlert: Equatable, Identifiable {
    case pomodoroCompleted(completedToday: Int, minutes: Int = 25)
    case sedentaryRestDue(minutes: Int)

    public var id: String {
        switch self {
        case let .pomodoroCompleted(n, m): return "pomodoro-\(n)-\(m)"
        case let .sedentaryRestDue(m): return "rest-\(m)"
        }
    }

    public var title: String {
        switch self {
        case let .pomodoroCompleted(_, m): return "🍅 \(m) 分钟专注圆满达成"
        case let .sedentaryRestDue(m): return "🌿 已连续久坐 \(m) 分钟"
        }
    }

    public var subtitle: String {
        switch self {
        case let .pomodoroCompleted(n, _): return "今日第 \(n) 轮达成，伸个懒腰放松 5 分钟吧✦"
        case .sedentaryRestDue: return "起身喝口水、远眺 20 秒让眼睛歇歇吧✦"
        }
    }

    public var menuBarLabel: String {
        switch self {
        case .pomodoroCompleted: return " 🍅 完工"
        case .sedentaryRestDue: return " 🌿 歇眼"
        }
    }
}

public struct SavePayload: Codable {
    public var dailyPulse: DailyPulseStats = DailyPulseStats()
    public var totalKeystrokes: Int = 0

    public var inputMode: CompanionInputMode = .both
    public var soundMuted: Bool = false
    public var typingSoundTheme: TypingSoundTheme = .off
    public var clickThroughLocked: Bool = false
    public var widgetOpacityPercent: Int = 100

    public var typingSoundEnabled: Bool {
        get { typingSoundTheme != .off }
        set {
            if newValue {
                if typingSoundTheme == .off {
                    typingSoundTheme = .creamyThock
                }
            } else {
                typingSoundTheme = .off
            }
        }
    }

    public var restReminderEnabled: Bool = true
    public var restInterval: RestIntervalOption = .fortyFive
    public var focusDuration: FocusDurationOption = .twentyFive

    public var petNickname: String = "哈基米"
    public var lastSavedAt: Date = Date()

    public init() {}

    enum CodingKeys: String, CodingKey {
        case dailyPulse, totalKeystrokes
        case inputMode, soundMuted, typingSoundTheme, typingSoundEnabled, clickThroughLocked, widgetOpacityPercent
        case restReminderEnabled, restInterval, focusDuration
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
        if let explicitTheme = try c.decodeIfPresent(TypingSoundTheme.self, forKey: .typingSoundTheme) {
            self.typingSoundTheme = explicitTheme
        } else if let legacyTypingSound = try c.decodeIfPresent(Bool.self, forKey: .typingSoundEnabled) {
            self.typingSoundTheme = legacyTypingSound ? .creamyThock : .off
        } else {
            self.typingSoundTheme = defaults.typingSoundTheme
        }
        self.clickThroughLocked = try c.decodeIfPresent(Bool.self, forKey: .clickThroughLocked) ?? defaults.clickThroughLocked
        let decodedOpacity = try c.decodeIfPresent(Int.self, forKey: .widgetOpacityPercent) ?? defaults.widgetOpacityPercent
        self.widgetOpacityPercent = min(max(decodedOpacity, 25), 100)

        self.restReminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .restReminderEnabled) ?? true
        self.restInterval = try c.decodeIfPresent(RestIntervalOption.self, forKey: .restInterval) ?? .fortyFive
        self.focusDuration = try c.decodeIfPresent(FocusDurationOption.self, forKey: .focusDuration) ?? .twentyFive

        self.petNickname = try c.decodeIfPresent(String.self, forKey: .petNickname) ?? defaults.petNickname
        self.lastSavedAt = try c.decodeIfPresent(Date.self, forKey: .lastSavedAt) ?? defaults.lastSavedAt
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(dailyPulse, forKey: .dailyPulse)
        try c.encode(totalKeystrokes, forKey: .totalKeystrokes)
        try c.encode(inputMode, forKey: .inputMode)
        try c.encode(soundMuted, forKey: .soundMuted)
        try c.encode(typingSoundTheme, forKey: .typingSoundTheme)
        try c.encode(typingSoundEnabled, forKey: .typingSoundEnabled)
        try c.encode(clickThroughLocked, forKey: .clickThroughLocked)
        try c.encode(widgetOpacityPercent, forKey: .widgetOpacityPercent)
        try c.encode(restReminderEnabled, forKey: .restReminderEnabled)
        try c.encode(restInterval, forKey: .restInterval)
        try c.encode(focusDuration, forKey: .focusDuration)
        try c.encode(petNickname, forKey: .petNickname)
        try c.encode(lastSavedAt, forKey: .lastSavedAt)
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
    @Published public var activeExpression: FacialExpression = .neutral
    public var moodOverrideUntil: Date?

    @Published public var speechBubble: String?
    public var speechExpiresAt: Date?
    @Published public var isDropTargeted: Bool = false
    @Published public var pendingDropOffer: StardustDropOffer?

    // Typing Rhythm, Pitch Hint & Media Groove
    @Published public var typingCombo: Int = 0
    public var lastKeystrokeAt: Date?
    public var lastUserKeystrokeAt: Date?
    public var lastKeyPitchHint: Double = 0.5
    @Published public var hasInputPermission: Bool = false
    @Published public var isGroovingToMusic: Bool = false

    // Keyboard Starlight Motes & Simultaneous Multi-Keycap Glow Queue
    @Published public var starlightParticles: [StarlightArcParticle] = []
    @Published public var keyGlowPulses: [KeycapGlowPulse] = []
    @Published public var popups: [FloatingPopup] = []

    // MARK: - Antigravity Multi-Session Radar & Subagent Cat-Star Wisps
    public struct SpawnedSubagentWispEntry: Equatable {
        public let id: String
        public let parentSessionID: String
        public let kind: SubagentWispKind
        public let expiresAt: Date
    }

    @Published public var activeSessions: [String: AntigravitySessionSnapshot] = [:]
    @Published public var spawnedWisps: [SpawnedSubagentWispEntry] = []
    @Published public var agyActivity: AntigravityActivityPhase = .idle
    @Published public var sessionCarouselIndex: Int = 0
    @Published public var subagentTickerIndex: Int = 0
    public var carouselHoldUntil: Date = .distantPast
    public var isCarouselHoverPaused: Bool = false
    nonisolated public static let carouselManualHoldDuration: TimeInterval = 25.0
    @Published public var lastCompletedWorkspace: String?
    @Published public var activeWorkspacePath: String?
    public var onInputModeChanged: ((CompanionInputMode) -> Void)?
    public var onActiveWorkspacePathChanged: ((String) -> Void)?

    // MARK: - Pomodoro Focus, Living Drink Prop, Git Pulse & Circadian Ambient State
    @Published public var focusEndAt: Date?
    @Published public var focusDurationTotal: TimeInterval = GameState.defaultPomodoroSeconds
    @Published public var activeWellnessAlert: WellnessReminderAlert?
    public var wellnessAlertExpiresAt: Date?
    @Published public var drinkFillLevel: Float = 1.0
    @Published public var isGitRepoTracked: Bool = false
    @Published public var hasUncommittedCheckpointBookmark: Bool = false
    public var keystrokesSinceLastCommit: Int = 0
    public var flowSecondsSinceLastCommit: Double = 0
    public var didWhisperCommitCheckpointInCycle: Bool = false
    @Published public var continuousActiveSeconds: Double = 0
    public var idleGapSeconds: Double = 0

    nonisolated public static let gitCheckpointFlowSecondsThreshold: Double = 45 * 60
    nonisolated public static let gitCheckpointKeystrokesThreshold: Int = 600

    public struct CircadianAmbientSnapshot: Equatable {
        public let nightAmbient: Float       // 0 = daytime studio, 1 = late-night warm desk lamp + moonlight
        public let chamomileTeaBlend: Float  // 0 = espresso latte, 1 = after-midnight chamomile starlight tea
        public let isLateNight: Bool
    }

    nonisolated public static func evaluateCircadianAmbient(
        for date: Date = Date(),
        calendar: Calendar = .current
    ) -> CircadianAmbientSnapshot {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        let hourFloat = Float(comps.hour ?? 12) + Float(comps.minute ?? 0) / 60.0

        let night: Float
        if hourFloat >= 22.5 || hourFloat < 5.5 {
            night = 1.0
        } else if hourFloat >= 19.5 && hourFloat < 22.5 {
            night = (hourFloat - 19.5) / 3.0
        } else if hourFloat >= 5.5 && hourFloat < 7.0 {
            night = 1.0 - (hourFloat - 5.5) / 1.5
        } else {
            night = 0.0
        }

        let tea: Float
        if hourFloat >= 0.0 && hourFloat < 5.0 {
            tea = min(1.0, 0.4 + hourFloat * 0.4)
        } else if hourFloat >= 5.0 && hourFloat < 5.75 {
            tea = max(0.0, 1.0 - (hourFloat - 5.0) / 0.75)
        } else {
            tea = 0.0
        }

        let isLate = (hourFloat >= 22.5 || hourFloat < 5.5)
        return CircadianAmbientSnapshot(
            nightAmbient: min(max(night, 0.0), 1.0),
            chamomileTeaBlend: min(max(tea, 0.0), 1.0),
            isLateNight: isLate
        )
    }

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

    /// Stable sorted list of active sessions/workspaces so multi-workspace carousel order never jumps erratically.
    public var orderedActiveSessions: [AntigravitySessionSnapshot] {
        activeSessions.values.sorted { lhs, rhs in
            let lw = (lhs.workspace ?? lhs.id).lowercased()
            let rw = (rhs.workspace ?? rhs.id).lowercased()
            if lw != rw { return lw < rw }
            return lhs.id < rhs.id
        }
    }

    /// The session currently showcased on Hakimi's floating AI telemetry card (auto-rotates across workspaces!).
    public var displayedSession: AntigravitySessionSnapshot? {
        let list = orderedActiveSessions
        guard !list.isEmpty else { return nil }
        return list[sessionCarouselIndex % list.count]
    }

    public func advanceSessionCarousel(manual: Bool = false, now: Date = Date()) {
        let list = orderedActiveSessions
        if list.count > 1 {
            sessionCarouselIndex = (sessionCarouselIndex + 1) % list.count
        } else {
            sessionCarouselIndex = 0
        }
        subagentTickerIndex += 1
        if manual {
            carouselHoldUntil = now.addingTimeInterval(Self.carouselManualHoldDuration)
            onSoundEvent?(.pop)
        }
    }

    public func selectSessionInCarousel(id: String, now: Date = Date()) {
        let list = orderedActiveSessions
        if let idx = list.firstIndex(where: { $0.id == id }) {
            sessionCarouselIndex = idx
            carouselHoldUntil = now.addingTimeInterval(Self.carouselManualHoldDuration)
        }
    }

    public func upsertAntigravitySession(
        id: String,
        workspace: String?,
        phase: AntigravityActivityPhase,
        workGoal: String? = nil,
        focusDetail: String? = nil,
        ttl: TimeInterval,
        now: Date = Date()
    ) {
        guard save.inputMode.allowsAntigravity, phase != .idle else { return }
        let sid = id.isEmpty ? "default" : id
        let existing = activeSessions[sid]
        let preservedWorkspace = workspace ?? existing?.workspace
        let resolvedGoal = (workGoal?.isEmpty == false) ? workGoal : existing?.workGoal
        let resolvedFocus = (focusDetail?.isEmpty == false) ? focusDetail : existing?.focusDetail
        let preservedSubagents = (existing?.subagents ?? []).filter { $0.expiresAt > now }

        activeSessions[sid] = AntigravitySessionSnapshot(
            id: sid,
            workspace: preservedWorkspace,
            phase: phase,
            workGoal: resolvedGoal,
            focusDetail: resolvedFocus,
            subagents: preservedSubagents,
            updatedAt: now,
            expiresAt: now.addingTimeInterval(max(5, ttl))
        )
        clampCarouselIndex()
        recomputePrimaryAntigravityActivity()
    }

    public func registerSubagentActivity(
        sessionID: String,
        id: String,
        role: String,
        goal: String?,
        kind: SubagentWispKind,
        ttl: TimeInterval = 85,
        now: Date = Date()
    ) {
        guard save.inputMode.allowsAntigravity else { return }
        let sid = sessionID.isEmpty ? "default" : sessionID
        if var snap = activeSessions[sid] {
            snap.subagents.removeAll { $0.id == id || $0.expiresAt <= now }
            if snap.subagents.count >= 4 {
                snap.subagents.removeFirst()
            }
            snap.subagents.append(SubagentActivityDetail(
                id: id,
                role: role,
                goal: goal,
                kind: kind,
                updatedAt: now,
                expiresAt: now.addingTimeInterval(max(5, ttl))
            ))
            snap.updatedAt = now
            activeSessions[sid] = snap
        }
        spawnSubagentWisp(id: id, parentSessionID: sid, kind: kind, ttl: ttl, now: now)
    }

    private func clampCarouselIndex() {
        let count = activeSessions.count
        if count <= 1 {
            sessionCarouselIndex = 0
        } else if sessionCarouselIndex >= count {
            sessionCarouselIndex = sessionCarouselIndex % count
        }
    }

    public func removeAntigravitySession(id: String) -> AntigravitySessionSnapshot? {
        let sid = id.isEmpty ? "default" : id
        let wasMultiOrHadWisps = (activeSessions.count > 1) || spawnedWisps.contains(where: { $0.parentSessionID == sid })
        let removed = activeSessions.removeValue(forKey: sid)
        spawnedWisps.removeAll { $0.parentSessionID == sid || $0.id == "session:\(sid)" }
        clampCarouselIndex()
        recomputePrimaryAntigravityActivity()
        if wasMultiOrHadWisps && removed != nil {
            live2dBridge.playSignatureMotion(.subagentRecall)
            starlightParticles.append(
                StarlightArcParticle(
                    startX: 0.699,
                    startY: 0.252,
                    driftX: 0.012,
                    riseY: 0.055,
                    scale: 1.15,
                    colorIndex: 3,
                    createdAt: Date()
                )
            )
        }
        return removed
    }

    public func pruneExpiredAntigravitySessions(now: Date = Date()) {
        let beforeCount = activeSessions.count
        let beforeWisps = spawnedWisps.count
        var subagentsChanged = false
        activeSessions = activeSessions.filter { $0.value.expiresAt > now }
        for key in Array(activeSessions.keys) {
            if var snap = activeSessions[key] {
                let prevSubCount = snap.subagents.count
                snap.subagents.removeAll { $0.expiresAt <= now }
                if snap.subagents.count != prevSubCount {
                    activeSessions[key] = snap
                    subagentsChanged = true
                }
            }
        }
        spawnedWisps.removeAll { $0.expiresAt <= now }
        if activeSessions.count != beforeCount || spawnedWisps.count != beforeWisps || subagentsChanged {
            clampCarouselIndex()
            recomputePrimaryAntigravityActivity()
        }
    }

    public func clearAllAntigravitySessions() {
        activeSessions.removeAll()
        spawnedWisps.removeAll()
        sessionCarouselIndex = 0
        recomputePrimaryAntigravityActivity()
    }

    public func spawnSubagentWisp(
        id: String = UUID().uuidString,
        parentSessionID: String,
        kind: SubagentWispKind,
        ttl: TimeInterval = 75,
        now: Date = Date()
    ) {
        guard save.inputMode.allowsAntigravity else { return }
        spawnedWisps.removeAll { $0.id == id }
        if spawnedWisps.count >= 3 {
            spawnedWisps.removeFirst()
        }
        spawnedWisps.append(SpawnedSubagentWispEntry(
            id: id,
            parentSessionID: parentSessionID,
            kind: kind,
            expiresAt: now.addingTimeInterval(max(4, ttl))
        ))
        syncSubagentWispsToBridge()
        live2dBridge.playSignatureMotion(.subagentSummon)
    }

    public func updateActiveWorkspacePath(_ rawPath: String?) {
        guard let rawPath, !rawPath.isEmpty else { return }
        if activeWorkspacePath != rawPath {
            activeWorkspacePath = rawPath
            onActiveWorkspacePathChanged?(rawPath)
        }
    }

    private func syncSubagentWispsToBridge() {
        guard save.inputMode.allowsAntigravity else {
            live2dBridge.setSubagentWisps([])
            return
        }
        var specs: [SubagentWispSpec] = spawnedWisps.map {
            SubagentWispSpec(id: $0.id, kind: $0.kind)
        }
        // Any additional concurrent Antigravity sessions beyond the primary session materialize as orbiting wisps too!
        let sortedSessions = activeSessions.values.sorted { $0.updatedAt > $1.updatedAt }
        if sortedSessions.count > 1 {
            for secondary in sortedSessions.dropFirst() where specs.count < 3 {
                let wispID = "session:\(secondary.id)"
                if !specs.contains(where: { $0.id == wispID }) {
                    let kind: SubagentWispKind
                    switch secondary.phase {
                    case .researching: kind = .researchCyan
                    case .runningCommand, .backgroundTask: kind = .browserAmber
                    case .editingCode: kind = .creativePink
                    case .thinking, .idle: kind = .generalViolet
                    }
                    specs.append(SubagentWispSpec(id: wispID, kind: kind))
                }
            }
        }
        live2dBridge.setSubagentWisps(Array(specs.prefix(3)))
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
            live2dBridge.setHoloScreenMode(.hidden)
            syncSubagentWispsToBridge()
            refreshBaselineExpression()
            return
        }
        agyActivity = latest.phase
        switch latest.phase {
        case .idle:
            live2dBridge.setAIChoreographyMode(.none)
            live2dBridge.setHoloScreenMode(.hidden)
        case .thinking:
            live2dBridge.setAIChoreographyMode(.pondering)
            live2dBridge.setHoloScreenMode(.deepAnalysis)
        case .editingCode:
            live2dBridge.setAIChoreographyMode(.codingSprint)
            live2dBridge.setHoloScreenMode(.hidden)
        case .runningCommand, .backgroundTask:
            live2dBridge.setAIChoreographyMode(.scanning)
            live2dBridge.setHoloScreenMode(.terminalMatrix)
        case .researching:
            live2dBridge.setAIChoreographyMode(.scanning)
            live2dBridge.setHoloScreenMode(.fileInspector)
        }
        syncSubagentWispsToBridge()
        refreshBaselineExpression()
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

    public func setWidgetOpacityPercent(_ percent: Int) {
        let clamped = min(max(percent, 25), 100)
        guard save.widgetOpacityPercent != clamped else { return }
        save.widgetOpacityPercent = clamped
        persistSave()
    }

    public var effectiveWidgetOpacity: Double {
        let base = Double(min(max(save.widgetOpacityPercent, 25), 100)) / 100.0
        return save.clickThroughLocked ? max(0.22, base * 0.78) : base
    }

    // MARK: - Pomodoro Focus Session & Prominent Wellness Alerts

    public func presentWellnessAlert(_ alert: WellnessReminderAlert, duration: TimeInterval = 32.0, now: Date = Date()) {
        activeWellnessAlert = alert
        wellnessAlertExpiresAt = now.addingTimeInterval(duration)
    }

    public func dismissWellnessAlert() {
        activeWellnessAlert = nil
        wellnessAlertExpiresAt = nil
    }

    public func snoozeSedentaryReminder(minutes: Int = 10) {
        let threshold = Double(save.restInterval.rawValue * 60)
        continuousActiveSeconds = max(0, threshold - Double(minutes * 60))
        dismissWellnessAlert()
        onSoundEvent?(.pop)
        say("收到，\(minutes) 分钟后再提醒你起身活动喵~", mood: .happy, duration: 2.8)
    }

    public func acknowledgeSedentaryBreakAndRefill(now: Date = Date(), calendar: Calendar = .current) {
        continuousActiveSeconds = 0
        dismissWellnessAlert()
        handleCozyMugClick(now: now, calendar: calendar)
    }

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

    public func focusProgressFraction(at now: Date = Date()) -> Double {
        guard let rem = remainingFocusSeconds(at: now), focusDurationTotal > 0 else { return 0 }
        return min(max(1.0 - Double(rem) / focusDurationTotal, 0.0), 1.0)
    }

    public func selectFocusDuration(_ option: FocusDurationOption) {
        guard save.focusDuration != option else { return }
        save.focusDuration = option
        persistSave()
    }

    public func startFocusTimer(option: FocusDurationOption, now: Date = Date()) {
        save.focusDuration = option
        persistSave()
        focusEndAt = nil
        toggleFocusTimer(duration: option.durationSeconds, now: now)
    }

    public func toggleFocusTimer(duration: TimeInterval? = nil, now: Date = Date()) {
        if isFocusTimerRunning(at: now) {
            focusEndAt = nil
            onSoundEvent?(.pop)
            say("已结束本轮专注计时，随时再出发喵~", mood: .idle, duration: 2.6)
        } else {
            dismissWellnessAlert()
            let chosenSeconds = max(1, duration ?? save.focusDuration.durationSeconds)
            let chosenMins = max(1, Int((chosenSeconds / 60.0).rounded()))
            focusDurationTotal = chosenSeconds
            focusEndAt = now.addingTimeInterval(chosenSeconds)
            triggerSpringImpulse(scaleX: 1.05, scaleY: 0.95)
            onSoundEvent?(.pop)
            say("\(chosenMins) 分钟专注开启，本喵在桌角安静陪你推进", mood: .happy, duration: 3.4)
            activeExpression = .playfulWink
            live2dBridge.setContextExpression(.playfulWink)
            live2dBridge.flashExpression(.playfulWink, duration: 2.8)
        }
    }

    public func handleCozyMugClick(now: Date = Date(), calendar: Calendar = .current) {
        let wasLow = (drinkFillLevel < 0.75)
        drinkFillLevel = 1.0
        live2dBridge.setDrinkFillLevel(1.0)
        live2dBridge.playSignatureMotion(.drinkRefillSavor)
        popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.24, createdAt: now))
        onSoundEvent?(.cozySip)
        let circadian = Self.evaluateCircadianAmbient(for: now, calendar: calendar)
        if circadian.chamomileTeaBlend > 0.5 {
            say(wasLow ? "夜深啦，帮你重新续满热呼呼的无咖啡因洋甘菊星光茶喵✦" : "咪~ 深夜喝口温润洋甘菊茶，不伤神还暖胃哦~", mood: .happy, duration: 3.6)
        } else if wasLow {
            say("叮~ 刚喝浅的拿铁重新续满热拉花啦，元气满满继续喵✦", mood: .happy, duration: 3.6)
        } else {
            let lines = [
                "咪~ 热拿铁暖呼呼的，深呼吸放轻松喵~",
                "累了就抿口热饮歇半拍，慢慢来不着急~",
                "呼噜噜…奶咖香气飘上来好治愈呀~"
            ]
            say(lines.randomElement()!, mood: .happy, duration: 3.4)
        }
    }

    // MARK: - Speech, Mood-to-Expression Mapping & Progressive Petting Interaction

    public static func expression(for mood: HakimiMood) -> FacialExpression {
        switch mood {
        case .happy, .eating:
            return .happySmile
        case .proud:
            return .starryAwe
        case .blush:
            return .shyBlush
        case .typing, .gardening:
            return .curiousFocus
        case .sleeping, .hungry:
            return .cozyPeace
        case .hiss, .cpuOverheat, .squished, .dragged:
            return .pout
        case .idle:
            return .neutral
        }
    }

    public func refreshBaselineExpression(now: Date = Date(), calendar: Calendar = .current) {
        if let lockUntil = moodOverrideUntil, now < lockUntil {
            let lockedExpr = Self.expression(for: currentMood)
            if activeExpression != lockedExpr {
                activeExpression = lockedExpr
            }
            live2dBridge.setContextExpression(lockedExpr)
            return
        }

        let target: FacialExpression
        if agyActivity != .idle {
            target = .curiousFocus
        } else if typingCombo >= 36 {
            target = .starryAwe
        } else if typingCombo >= 10 {
            target = .curiousFocus
        } else {
            target = .neutral
        }

        if activeExpression != target {
            activeExpression = target
        }
        live2dBridge.setContextExpression(target)
    }

    public func say(_ text: String, mood: HakimiMood? = nil, duration: TimeInterval = 3.5) {
        let now = Date()
        speechBubble = text
        speechExpiresAt = now.addingTimeInterval(duration)
        live2dBridge.notifySpeechStarted(duration: Float(duration))
        if let mood {
            currentMood = mood
            moodOverrideUntil = now.addingTimeInterval(duration)
            let expr = Self.expression(for: mood)
            activeExpression = expr
            live2dBridge.setContextExpression(expr)
            if expr != .neutral {
                live2dBridge.flashExpression(expr, duration: Float(min(duration, 4.2)))
            }
        }
    }

    public func triggerSpringImpulse(scaleX: CGFloat = 1.04, scaleY: CGFloat = 0.96) {
        live2dBridge.notifyPokeOrPet()
    }

    public func recordKeyGlow(spot: CGPoint, kind: KeyZoneImpact.SpecialKind, at now: Date) {
        if keyGlowPulses.count >= 10 {
            keyGlowPulses.removeFirst(keyGlowPulses.count - 9)
        }
        keyGlowPulses.append(KeycapGlowPulse(spot: spot, kind: kind, createdAt: now))
    }

    public func setDropTargeted(_ targeted: Bool) {
        guard isDropTargeted != targeted else { return }
        isDropTargeted = targeted
        live2dBridge.setDropHoverAnticipation(targeted)
        if targeted {
            live2dBridge.flashExpression(.curiousFocus, duration: 2.0)
            if agyActivity == .idle {
                live2dBridge.setHoloScreenMode(.deepAnalysis)
            }
        } else if agyActivity == .idle {
            live2dBridge.setHoloScreenMode(.hidden)
        }
    }

    public func presentDropOffer(_ offer: StardustDropOffer) {
        pendingDropOffer = offer
        live2dBridge.playSignatureMotion(.dropReceivedInspect)
        onSoundEvent?(.pop)
    }

    public func executeDropPurifyCopy(now: Date = Date()) {
        guard let offer = pendingDropOffer else { return }
        DropPayloadAnalyzer.copyToPasteboard(offer.purifiedClipboardText)
        pendingDropOffer = nil
        live2dBridge.playSignatureMotion(.dropMagicPurify)
        live2dBridge.triggerHoloSuccessSweep(duration: 1.2)
        // 6-star golden & lavender purify burst blooming around her holographic workspace!
        if starlightParticles.count > 24 {
            starlightParticles.removeFirst(starlightParticles.count - 24)
        }
        for i in 0..<6 {
            let spread = CGFloat(i) / 5.0 - 0.5
            starlightParticles.append(
                StarlightArcParticle(
                    startX: 0.568 + spread * 0.16,
                    startY: 0.645,
                    driftX: spread * 0.14,
                    riseY: 0.14 + CGFloat(i % 2) * 0.04,
                    scale: 1.12,
                    colorIndex: (i % 2 == 0) ? 1 : 2,
                    createdAt: now
                )
            )
        }
        onSoundEvent?(.agyComplete)
        say("✦ 已净化写入剪贴板（\(offer.shortSummary)）喵~", mood: .proud, duration: 3.6)
    }

    public func executeDropSendToAntigravity(now: Date = Date()) {
        guard let offer = pendingDropOffer else { return }
        DropPayloadAnalyzer.copyToPasteboard(offer.antigravityPromptText)
        let activated = DropPayloadAnalyzer.activateAntigravityApp()
        pendingDropOffer = nil
        live2dBridge.playSignatureMotion(.dropMagicLaunch)
        // 5-star upward aurora-cyan launch stream shooting skyward toward Antigravity!
        if starlightParticles.count > 25 {
            starlightParticles.removeFirst(starlightParticles.count - 25)
        }
        for i in 0..<5 {
            let spread = CGFloat(i) / 4.0 - 0.5
            starlightParticles.append(
                StarlightArcParticle(
                    startX: 0.568 + spread * 0.08,
                    startY: 0.62 - CGFloat(i) * 0.014,
                    driftX: spread * 0.05,
                    riseY: 0.22 + CGFloat(i) * 0.025,
                    scale: 1.08 + CGFloat(i) * 0.05,
                    colorIndex: 3,
                    createdAt: now
                )
            )
        }
        onSoundEvent?(.agyComplete)
        let hint = activated ? "已唤起 Antigravity，直接 ⌘V 发送喵✦" : "排查 Prompt 已复制，切到 Antigravity 粘贴即可喵✦"
        say(hint, mood: .happy, duration: 4.0)
        activeExpression = .playfulWink
        live2dBridge.setContextExpression(.playfulWink)
        live2dBridge.flashExpression(.playfulWink, duration: 2.6)
    }

    public func handlePetClickOrPoke() {
        let now = Date()
        recentPokeTimestamps = recentPokeTimestamps.filter { now.timeIntervalSince($0) < 2.4 }
        recentPokeTimestamps.append(now)

        if recentPokeTimestamps.count >= 4 {
            // 4+ rapid pokes -> Tsundere puffed-cheek pout!
            recentPokeTimestamps.removeAll()
            triggerSpringImpulse(scaleX: 0.96, scaleY: 1.05)
            onSoundEvent?(.hiss)
            say(DialogueBank.randomLine(for: .hiss), mood: .hiss, duration: 3.6)
        } else if recentPokeTimestamps.count == 3 {
            // 3rd pet -> Bashful rosy shy blush!
            triggerSpringImpulse(scaleX: 1.02, scaleY: 0.98)
            popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.24))
            onSoundEvent?(.purr)
            say(DialogueBank.randomLine(for: .blush), mood: .blush, duration: 3.2)
        } else {
            // 1st–2nd gentle pet -> Warm happy crescent laugh, playful wink, or starry-eyed pride!
            triggerSpringImpulse(scaleX: 1.04, scaleY: 0.96)
            popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.24))
            onSoundEvent?(.purr)
            if recentPokeTimestamps.count == 2 {
                say(DialogueBank.randomLine(for: .happy), mood: .happy, duration: 3.0)
                activeExpression = .playfulWink
                live2dBridge.setContextExpression(.playfulWink)
                live2dBridge.flashExpression(.playfulWink, duration: 2.8)
            } else {
                let targetMood: HakimiMood = Bool.random() ? .happy : .proud
                say(DialogueBank.randomLine(for: targetMood), mood: targetMood, duration: 3.0)
            }
        }
    }
}
