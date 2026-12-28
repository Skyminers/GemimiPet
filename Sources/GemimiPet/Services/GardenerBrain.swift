import Foundation
import simd
import SwiftUI

public enum AICatMicroAct: String, CaseIterable {
    case wordClusterFlow         // 词组簇自然变速码字（短词 -> 空格 -> 标识符 -> 停顿 -> 回车）
    case inspirationFlurry       // 竖耳灵感爆发狂飙疾打
    case hesitantPeckAndFix      // 犹豫单指慢戳 -> 敲错扁嘴狂拍退格键 -> 重新流利写出
    case curiousTiltPonder       // 悬爪左右歪头斜看沉思 + 耳朵微动
    case screenScanAndDoubleNod  // 逐行视线扫读屏幕 + 小鸡啄米双点头确认
    case catStretchAndEarWiggle  // 猫猫本能闭眼享受眯半秒 + 左右猫耳交替抖三下
    case suddenAlertPerk         // 突然警觉立正竖耳盯屏排查 + 快捷键敲击
    case groovySpaceRhythm       // 随节拍左右轻晃脑袋 + 重音空格切分点拍
    case swarmOrchestrate        // 蜂群指挥官：依次巡视环绕星灵节点 -> 双耳微动点头调度 -> 轻点派发星尘
    case boostHyperFlow          // 极速超频态：星眸发亮连贯疾打 -> 利落回车确认（抗抽搐顺滑加速）
}

private enum AICatBeat {
    case keyTap(
        forcedHand: TapHand?,
        kind: KeyZoneImpact.SpecialKind,
        spotOverride: CGPoint?,
        intensity: Float,
        delayAfter: Double
    )
    case pose(
        look: SIMD2<Float>?,
        headTilt: Float?,
        tailSpeed: Float,
        releaseHands: Bool,
        delayAfter: Double
    )
    case nod(intensity: Float, delayAfter: Double)
    case cozySquint(duration: Float, ear: EarFlutterSide?, delayAfter: Double)
    case earFlutter(side: EarFlutterSide, delayAfter: Double)
    case poutFlash(duration: Float, delayAfter: Double)
    case expression(FacialExpression, duration: Float, delayAfter: Double)
    case mumble(candidates: [String], delayAfter: Double)
}

@MainActor
public final class GardenerBrain {
    private weak var state: GameState?
    private var tickTimer: Timer?
    private var aiCadenceTimer: Timer?
    private var aiBeatQueue: [AICatBeat] = []
    public private(set) var recentMicroActs: [AICatMicroAct] = []
    private var lastAIMumbleAt: Date = .distantPast
    private var lastDirectAIPulseAt: Date = .distantPast
    private var musicNoteAccumulator: Double = 0
    private var musicNoteToggle: Bool = false
    private var sleepZzzAccumulator: Double = 0
    private var sleepZzzToggle: Bool = false
    private var carouselAccumulator: Double = 0
    private var autoSaveAccumulator: Double = 0
    private var pendingDrinkSip: Float = 0
    private var lastSyncedNightAmbient: Float = -1
    private var lastSyncedChamomileBlend: Float = -1

    nonisolated public static let carouselAutoRotateInterval: TimeInterval = 15.0

    public init(state: GameState) {
        self.state = state
    }

    public func start() {
        stop()
        let timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.step(dt: 0.25)
            }
        }
        timer.tolerance = 0.06
        tickTimer = timer
    }

    public func stop() {
        tickTimer?.invalidate()
        tickTimer = nil
        stopAIChoreographyLoop()
    }

    // MARK: - Keystroke Handlers (User Physical Keyboard vs Generic Pulse)

    public func handleUserKeyImpact(_ impact: KeyZoneImpact, now: Date = Date()) {
        guard let state, state.save.inputMode.allowsUserKeyboard else { return }
        state.lastUserKeystrokeAt = now
        handleKeyImpact(impact, now: now)
    }

    public func handleKeystrokePulse() {
        guard let state else { return }
        let useLeft = state.nextTapUsesLeft
        let fallbackSpot = KeyZoneImpact.isometricPoint(col: useLeft ? 0.24 : 0.74, row: 0.48)
        handleKeyImpact(KeyZoneImpact(hand: nil, keySpot: fallbackSpot, kind: .normal))
    }

    public func handleKeyImpact(_ impact: KeyZoneImpact, now: Date = Date()) {
        guard let state else { return }

        // 1. Resolve left / right hand from real physical keyboard zone (or alternate on Spacebar)
        let hand: TapHand
        if let explicitHand = impact.hand {
            hand = explicitHand
            state.nextTapUsesLeft = (explicitHand == .right)
        } else {
            hand = state.nextTapUsesLeft ? .left : .right
            state.nextTapUsesLeft.toggle()
        }

        // If user physically types while Hakimi is pouting (`.hiss`/`.pout`) or dozing, wake her cleanly back to the keyboard immediately!
        let wasDozing = state.isCozyDozing
        let priorIdle = state.idleGapSeconds
        if state.isCozyDozing {
            state.isCozyDozing = false
        }
        if state.isHandsOffKeyboard {
            state.explicitExpressionLock = nil
            state.moodOverrideUntil = nil
            state.currentMood = .typing
            state.refreshBaselineExpression(now: now)
        }
        if wasDozing {
            state.triggerDozingWakeupReflex(priorIdleSeconds: priorIdle, now: now)
        }
        state.tapHand = hand
        state.tapHandReleaseAt = now.addingTimeInterval(0.30)
        let tapIntensity: Float = (impact.kind == .enterKey) ? 1.18 : (impact.kind == .spacebar ? 1.06 : 0.92)
        state.live2dBridge.notifyKeyTap(hand: hand, intensity: tapIntensity, keySpotX: Float(impact.keySpot.x))

        // 2. Combo & Daily Pulse tracking + Contextual Flow Expressions + Lively Listening/Duang Ear Reactions
        let wasIdlePause = state.idleGapSeconds >= 6.0
        if let prev = state.lastKeystrokeAt, now.timeIntervalSince(prev) <= 3.0 {
            state.typingCombo += 1
        } else {
            state.typingCombo = 1
        }
        state.lastKeystrokeAt = now
        state.idleGapSeconds = 0
        if wasIdlePause && state.typingCombo == 1 {
            // Ears perk upright & forward to listen attentively as user begins typing!
            state.live2dBridge.flashEarPosture(.listeningForward, duration: 2.6, flickAfter: false)
        }
        state.rolloverDailyPulseIfNeeded(now: now)
        state.save.dailyPulse.keystrokes += 1
        state.save.totalKeystrokes += 1

        if state.typingCombo == 16 {
            state.live2dBridge.flashExpression(.gentleSmile, duration: 2.2)
            state.live2dBridge.triggerEarFlutter(Bool.random() ? .left : .right)
        } else if state.typingCombo == 28 || (state.typingCombo >= 60 && state.typingCombo % 50 == 10) {
            state.live2dBridge.flashExpression(.happySmile, duration: 2.2)
            state.live2dBridge.triggerEarFlutter(.both)
        } else if state.typingCombo == 45 {
            // Warm encouraging smile / tasty delight on a deep typing streak!
            state.live2dBridge.flashExpression(Bool.random() ? .gentleSmile : .tastyLick, duration: 2.0)
            state.live2dBridge.triggerEarFlutter(.both)
        } else if impact.kind == .enterKey && state.typingCombo >= 14 {
            state.live2dBridge.flashExpression(Bool.random() ? .gentleSmile : .happySmile, duration: 1.5)
            state.live2dBridge.triggerEarFlutter(Bool.random() ? .left : .right)
        }
        state.refreshBaselineExpression(now: now)

        // 3. Exact per-keycap glow & zero-offset stardust rising directly from the illuminated keycap!
        state.recordKeyGlow(spot: impact.keySpot, kind: impact.kind, at: now)

        if state.starlightParticles.count > 28 {
            state.starlightParticles.removeFirst(state.starlightParticles.count - 28)
        }

        switch impact.kind {
        case .enterKey:
            for i in 0..<3 {
                state.starlightParticles.append(
                    StarlightArcParticle(
                        startX: impact.keySpot.x,
                        startY: impact.keySpot.y - 0.006,
                        driftX: CGFloat(i - 1) * 0.022,
                        riseY: 0.12 + CGFloat(i) * 0.022,
                        scale: 1.12 + CGFloat(i) * 0.10,
                        colorIndex: (i == 1) ? 2 : i,
                        createdAt: now
                    )
                )
            }
        case .spacebar:
            state.starlightParticles.append(
                StarlightArcParticle(
                    startX: impact.keySpot.x,
                    startY: impact.keySpot.y - 0.006,
                    driftX: CGFloat.random(in: -0.008...0.008),
                    riseY: 0.13,
                    scale: 1.22,
                    colorIndex: 2,
                    createdAt: now
                )
            )
        case .normal:
            state.starlightParticles.append(
                StarlightArcParticle(
                    startX: impact.keySpot.x,
                    startY: impact.keySpot.y - 0.006,
                    driftX: CGFloat.random(in: -0.006...0.006),
                    riseY: CGFloat.random(in: 0.095...0.13),
                    scale: CGFloat.random(in: 0.88...1.08),
                    colorIndex: state.save.totalKeystrokes % 3,
                    createdAt: now
                )
            )
        }
    }

    // MARK: - Non-Repeating 8-Act Cat Behavior Director

    public func syncAIChoreographyLoop(initialDelay: TimeInterval? = nil) {
        guard let state else { return }
        guard state.save.inputMode.allowsAntigravity, state.agyActivity != .idle else {
            stopAIChoreographyLoop()
            return
        }
        if let delay = initialDelay {
            aiCadenceTimer?.invalidate()
            aiBeatQueue.removeAll()
            enqueueNextMicroAct(for: state.agyActivity)
            scheduleNextAICadenceTick(after: delay)
        } else if aiCadenceTimer == nil {
            if aiBeatQueue.isEmpty {
                enqueueNextMicroAct(for: state.agyActivity)
            }
            scheduleNextAICadenceTick(after: 0.08)
        }
    }

    public func stopAIChoreographyLoop() {
        aiCadenceTimer?.invalidate()
        aiCadenceTimer = nil
        aiBeatQueue.removeAll()
        state?.live2dBridge.setAIExpressiveTargets(look: nil, headTilt: nil, tailMoodSpeed: 1.0)
    }

    private func scheduleNextAICadenceTick(after delay: TimeInterval) {
        aiCadenceTimer?.invalidate()
        aiCadenceTimer = Timer.scheduledTimer(withTimeInterval: max(0.035, delay), repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.fireAICadenceStep()
            }
        }
    }

    public func fireAICadenceStep() {
        guard let state, state.save.inputMode.allowsAntigravity, state.agyActivity != .idle else {
            stopAIChoreographyLoop()
            return
        }

        let now = Date()
        if state.save.inputMode == .both,
           let lastUser = state.lastUserKeystrokeAt,
           now.timeIntervalSince(lastUser) < 0.85 {
            scheduleNextAICadenceTick(after: 0.30)
            return
        }

        // Never strike keys, glow keycaps, or emit typing stardust while Hakimi's hand is resting on her cheek (`.pout` / `.hiss`)!
        if state.isHandsOffKeyboard {
            scheduleNextAICadenceTick(after: 0.45)
            return
        }

        if aiBeatQueue.isEmpty {
            enqueueNextMicroAct(for: state.agyActivity)
        }
        guard !aiBeatQueue.isEmpty else { return }

        let beat = aiBeatQueue.removeFirst()
        let rawDelay = executeBeat(beat, now: now)
        let tempoMultiplier: Double = (state.activeWorkMode == .boost) ? 0.84 : (state.activeWorkMode == .goal ? 1.15 : 1.0)
        scheduleNextAICadenceTick(after: max(0.055, rawDelay * tempoMultiplier))
    }

    private func executeBeat(_ beat: AICatBeat, now: Date) -> Double {
        guard let state else { return 0.25 }

        switch beat {
        case let .keyTap(forcedHand, kind, spotOverride, intensity, delayAfter):
            performAIKeyStrike(
                forcedHand: forcedHand,
                kind: kind,
                spotOverride: spotOverride,
                intensity: intensity,
                now: now
            )
            return delayAfter

        case let .pose(look, headTilt, tailSpeed, releaseHands, delayAfter):
            if releaseHands {
                state.tapHand = .none
                state.tapHandReleaseAt = nil
                state.live2dBridge.releaseTapHand()
            }
            state.live2dBridge.setAIExpressiveTargets(
                look: look,
                headTilt: headTilt,
                tailMoodSpeed: tailSpeed
            )
            return delayAfter

        case let .nod(intensity, delayAfter):
            state.live2dBridge.triggerHeadNod(intensity: intensity)
            return delayAfter

        case let .cozySquint(duration, ear, delayAfter):
            state.tapHand = .none
            state.live2dBridge.releaseTapHand()
            state.live2dBridge.triggerCozySquintBlink(duration: duration)
            if let ear {
                state.live2dBridge.triggerEarFlutter(ear)
            }
            return delayAfter

        case let .earFlutter(side, delayAfter):
            state.live2dBridge.triggerEarFlutter(side)
            return delayAfter

        case let .poutFlash(duration, delayAfter):
            state.tapHand = .none
            state.live2dBridge.releaseTapHand()
            state.live2dBridge.flashExpression(.pout, duration: duration)
            return delayAfter

        case let .expression(expr, duration, delayAfter):
            state.live2dBridge.flashExpression(expr, duration: duration)
            return delayAfter

        case let .mumble(candidates, delayAfter):
            if state.speechBubble == nil,
               now.timeIntervalSince(lastAIMumbleAt) >= 26.0,
               Double.random(in: 0...1) < 0.50,
               let line = candidates.randomElement() {
                lastAIMumbleAt = now
                state.announce(line, mood: nil, duration: 2.8)
            }
            return delayAfter
        }
    }

    public func enqueueNextMicroAct(for phase: AntigravityActivityPhase) {
        let mode = state?.activeWorkMode ?? .normal
        let weights: [(AICatMicroAct, Double)]
        switch phase {
        case .awaitingUser:
            // Politely pause typing, look warmly toward user with perked listening ears!
            aiBeatQueue.append(.expression(.gentleSmile, duration: 2.6, delayAfter: 0.05))
            aiBeatQueue.append(.pose(look: SIMD2<Float>(0.0, -0.06), headTilt: 0.022, tailSpeed: 0.72, releaseHands: true, delayAfter: 2.2))
            aiBeatQueue.append(.earFlutter(side: .left, delayAfter: 1.6))
            return
        case .editingCode:
            if mode == .boost {
                weights = [
                    (.boostHyperFlow, 3.6),
                    (.inspirationFlurry, 2.8),
                    (.wordClusterFlow, 2.2),
                    (.groovySpaceRhythm, 1.5),
                    (.screenScanAndDoubleNod, 1.0)
                ]
            } else if mode == .swarm {
                weights = [
                    (.swarmOrchestrate, 3.0),
                    (.wordClusterFlow, 2.4),
                    (.screenScanAndDoubleNod, 1.8),
                    (.inspirationFlurry, 1.6),
                    (.curiousTiltPonder, 1.1)
                ]
            } else {
                weights = [
                    (.wordClusterFlow, 3.0),
                    (.inspirationFlurry, 2.6),
                    (.hesitantPeckAndFix, 2.0),
                    (.groovySpaceRhythm, 1.8),
                    (.screenScanAndDoubleNod, 1.3),
                    (.curiousTiltPonder, 0.9),
                    (.catStretchAndEarWiggle, 0.8),
                    (.suddenAlertPerk, 0.8)
                ]
            }
        case .thinking:
            if mode == .swarm {
                weights = [
                    (.swarmOrchestrate, 3.4),
                    (.screenScanAndDoubleNod, 2.4),
                    (.curiousTiltPonder, 2.2),
                    (.suddenAlertPerk, 1.4),
                    (.wordClusterFlow, 1.2)
                ]
            } else if mode == .boost {
                weights = [
                    (.boostHyperFlow, 3.0),
                    (.inspirationFlurry, 2.4),
                    (.suddenAlertPerk, 2.0),
                    (.screenScanAndDoubleNod, 1.8),
                    (.curiousTiltPonder, 1.5)
                ]
            } else if mode == .plan {
                weights = [
                    (.curiousTiltPonder, 3.4),
                    (.screenScanAndDoubleNod, 3.0),
                    (.hesitantPeckAndFix, 1.6),
                    (.catStretchAndEarWiggle, 1.2),
                    (.wordClusterFlow, 1.0)
                ]
            } else {
                weights = [
                    (.curiousTiltPonder, 2.8),
                    (.wordClusterFlow, 2.2),
                    (.hesitantPeckAndFix, 2.1),
                    (.screenScanAndDoubleNod, 1.6),
                    (.catStretchAndEarWiggle, 1.3),
                    (.groovySpaceRhythm, 1.2),
                    (.inspirationFlurry, 1.1),
                    (.suddenAlertPerk, 1.0)
                ]
            }
        case .runningCommand, .researching, .backgroundTask:
            if mode == .swarm {
                weights = [
                    (.swarmOrchestrate, 3.8),
                    (.screenScanAndDoubleNod, 2.6),
                    (.suddenAlertPerk, 2.0),
                    (.curiousTiltPonder, 1.6),
                    (.catStretchAndEarWiggle, 1.1)
                ]
            } else if mode == .boost {
                weights = [
                    (.boostHyperFlow, 2.8),
                    (.suddenAlertPerk, 2.6),
                    (.screenScanAndDoubleNod, 2.4),
                    (.inspirationFlurry, 1.8),
                    (.curiousTiltPonder, 1.1)
                ]
            } else {
                weights = [
                    (.screenScanAndDoubleNod, 3.0),
                    (.suddenAlertPerk, 2.4),
                    (.curiousTiltPonder, 2.0),
                    (.wordClusterFlow, 1.5),
                    (.catStretchAndEarWiggle, 1.5),
                    (.groovySpaceRhythm, 1.1),
                    (.hesitantPeckAndFix, 0.9),
                    (.inspirationFlurry, 0.7)
                ]
            }
        case .idle:
            return
        }

        let blocked = Set(recentMicroActs.suffix(2))
        let filtered = weights.filter { !blocked.contains($0.0) }
        let pool = filtered.isEmpty ? weights : filtered
        let totalW = pool.reduce(0.0) { $0 + $1.1 }
        var pick = Double.random(in: 0..<max(0.001, totalW))
        var chosen: AICatMicroAct = pool[0].0
        for (act, w) in pool {
            pick -= w
            if pick <= 0 {
                chosen = act
                break
            }
        }

        recentMicroActs.append(chosen)
        if recentMicroActs.count > 6 {
            recentMicroActs.removeFirst(recentMicroActs.count - 6)
        }

        aiBeatQueue.append(contentsOf: buildBeats(for: chosen))
    }

    private func buildBeats(for act: AICatMicroAct) -> [AICatBeat] {
        var beats: [AICatBeat] = []

        switch act {
        case .wordClusterFlow:
            // Unhurried, musical two-phrase typing (~4.5 keys/sec) followed by calm resting paws
            beats.append(.pose(look: SIMD2<Float>(0.04, 0.46), headTilt: Float.random(in: -0.022...0.022), tailSpeed: 1.0, releaseHands: false, delayAfter: 0.24))
            let clusterCount = 2
            for c in 0..<clusterCount {
                let wordLen = Int.random(in: 2...4)
                for _ in 0..<wordLen {
                    beats.append(.keyTap(forcedHand: nil, kind: .normal, spotOverride: nil, intensity: Float.random(in: 0.82...0.96), delayAfter: Double.random(in: 0.19...0.28)))
                }
                if c == 0 {
                    beats.append(.keyTap(forcedHand: nil, kind: .spacebar, spotOverride: nil, intensity: 1.04, delayAfter: Double.random(in: 0.45...0.68)))
                } else {
                    beats.append(.keyTap(forcedHand: .left, kind: .enterKey, spotOverride: nil, intensity: 1.15, delayAfter: 0.34))
                }
            }
            beats.append(.pose(look: SIMD2<Float>(0.0, 0.18), headTilt: 0.0, tailSpeed: 0.90, releaseHands: true, delayAfter: Double.random(in: 1.15...1.65)))

        case .inspirationFlurry:
            // Smooth flowing phrase (~5.5 keys/sec, never twitchy!) with sparkling starry-eyed inspiration!
            beats.append(.expression(.gentleSmile, duration: 2.3, delayAfter: 0.02))
            beats.append(.earFlutter(side: .both, delayAfter: 0.24))
            beats.append(.pose(look: SIMD2<Float>(0.08, 0.50), headTilt: Float.random(in: -0.016...0.016), tailSpeed: 1.18, releaseHands: false, delayAfter: 0.18))
            beats.append(.mumble(candidates: ["思路顺起来啦，慢慢写好它~", "这段结构看着真舒服喵~"], delayAfter: 0.04))
            let count = Int.random(in: 5...7)
            for _ in 0..<count {
                beats.append(.keyTap(forcedHand: nil, kind: .normal, spotOverride: nil, intensity: 0.94, delayAfter: Double.random(in: 0.155...0.215)))
            }
            beats.append(.keyTap(forcedHand: .left, kind: .enterKey, spotOverride: nil, intensity: 1.18, delayAfter: 0.20))
            beats.append(.expression(.happySmile, duration: 1.35, delayAfter: 0.16))
            beats.append(.nod(intensity: 0.55, delayAfter: 0.30))
            beats.append(.pose(look: SIMD2<Float>(0.12, 0.24), headTilt: 0.0, tailSpeed: 0.90, releaseHands: true, delayAfter: Double.random(in: 1.20...1.70)))

        case .hesitantPeckAndFix:
            // Focused hesitant 2 pecks -> cool deadpan half-lidded sigh (hands stay calmly on keyboard — ZERO cheek-teleport twitch!) -> 3 measured Backspace taps -> rewrite -> satisfied smile!
            let peckHand: TapHand = Bool.random() ? .right : .left
            beats.append(.expression(.curiousFocus, duration: 1.5, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(-0.18, 0.34), headTilt: 0.036, tailSpeed: 0.80, releaseHands: true, delayAfter: 0.50))
            beats.append(.keyTap(forcedHand: peckHand, kind: .normal, spotOverride: nil, intensity: 0.78, delayAfter: 0.46))
            beats.append(.keyTap(forcedHand: peckHand, kind: .normal, spotOverride: nil, intensity: 0.78, delayAfter: 0.62))
            beats.append(.expression(.curiousPonder, duration: 1.25, delayAfter: 0.38))
            beats.append(.mumble(candidates: ["唔…换个更优雅的写法喵~", "敲歪一个字，改一下下~"], delayAfter: 0.04))
            let backspaceSpot = KeyZoneImpact.isometricPoint(col: 0.10, row: 0.18)
            for _ in 0..<3 {
                beats.append(.keyTap(forcedHand: .left, kind: .normal, spotOverride: backspaceSpot, intensity: 0.92, delayAfter: 0.21))
            }
            beats.append(.pose(look: SIMD2<Float>(0.12, 0.46), headTilt: -0.018, tailSpeed: 1.0, releaseHands: false, delayAfter: 0.38))
            for _ in 0..<3 {
                beats.append(.keyTap(forcedHand: nil, kind: .normal, spotOverride: nil, intensity: 0.88, delayAfter: Double.random(in: 0.19...0.25)))
            }
            beats.append(.keyTap(forcedHand: nil, kind: .spacebar, spotOverride: nil, intensity: 1.04, delayAfter: 0.20))
            beats.append(.expression(.gentleSmile, duration: 1.4, delayAfter: 0.14))
            beats.append(.pose(look: SIMD2<Float>(0.10, 0.24), headTilt: 0.0, tailSpeed: 0.88, releaseHands: true, delayAfter: 1.15))

        case .curiousTiltPonder:
            // Pure calm contemplation with adorable pondering expression: slow left tilt, slow right tilt, soft nod
            let dir: Float = Bool.random() ? 1.0 : -1.0
            beats.append(.expression(.curiousPonder, duration: 4.2, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(0.16 - 0.50 * dir, -0.22), headTilt: 0.052 * dir, tailSpeed: 0.68, releaseHands: true, delayAfter: Double.random(in: 1.75...2.35)))
            beats.append(.earFlutter(side: dir > 0 ? .left : .right, delayAfter: 0.35))
            beats.append(.mumble(candidates: ["唔…让我安静捋一捋逻辑~", "慢慢想清楚再落爪喵~"], delayAfter: 0.04))
            beats.append(.pose(look: SIMD2<Float>(0.16 + 0.48 * dir, -0.16), headTilt: -0.048 * dir, tailSpeed: 0.72, releaseHands: true, delayAfter: Double.random(in: 1.70...2.25)))
            beats.append(.pose(look: SIMD2<Float>(0.16, 0.30), headTilt: 0.0, tailSpeed: 0.92, releaseHands: true, delayAfter: 0.45))
            beats.append(.nod(intensity: 0.55, delayAfter: 0.65))

        case .screenScanAndDoubleNod:
            // Focused reading across two lines on the 3D holographic screen -> gentle warm double-nod approval!
            beats.append(.expression(.curiousFocus, duration: 1.6, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(-0.36, 0.28), headTilt: -0.022, tailSpeed: 0.80, releaseHands: true, delayAfter: 0.85))
            beats.append(.pose(look: SIMD2<Float>(0.68, 0.28), headTilt: 0.020, tailSpeed: 0.80, releaseHands: true, delayAfter: 1.05))
            beats.append(.pose(look: SIMD2<Float>(-0.34, 0.38), headTilt: -0.018, tailSpeed: 0.84, releaseHands: true, delayAfter: 0.85))
            beats.append(.pose(look: SIMD2<Float>(0.66, 0.38), headTilt: 0.022, tailSpeed: 0.86, releaseHands: true, delayAfter: 0.95))
            beats.append(.expression(.gentleSmile, duration: 1.6, delayAfter: 0.02))
            beats.append(.nod(intensity: 0.52, delayAfter: 0.36))
            beats.append(.nod(intensity: 0.45, delayAfter: 0.45))
            beats.append(.mumble(candidates: ["嗯嗯，这几行看着很稳妥~", "核对好啦，继续往下走~"], delayAfter: 0.04))
            beats.append(.keyTap(forcedHand: nil, kind: .normal, spotOverride: nil, intensity: 0.86, delayAfter: 0.24))
            beats.append(.keyTap(forcedHand: nil, kind: .normal, spotOverride: nil, intensity: 0.86, delayAfter: 0.34))
            beats.append(.pose(look: SIMD2<Float>(0.16, 0.26), headTilt: 0.0, tailSpeed: 0.85, releaseHands: true, delayAfter: 0.95))

        case .catStretchAndEarWiggle:
            // Glances fondly at her steaming latte mug -> adorable tasty lick -> gentle smile & soft ear wiggle
            beats.append(.pose(look: SIMD2<Float>(0.70, 0.36), headTilt: 0.044, tailSpeed: 0.58, releaseHands: true, delayAfter: 0.45))
            beats.append(.expression(.tastyLick, duration: 1.55, delayAfter: 0.40))
            beats.append(.earFlutter(side: .left, delayAfter: 0.55))
            beats.append(.expression(.gentleSmile, duration: 1.50, delayAfter: 0.25))
            beats.append(.earFlutter(side: .right, delayAfter: 0.55))
            beats.append(.mumble(candidates: ["热拿铁香香的，状态正好喵~", "深呼吸一下，继续稳稳推进~"], delayAfter: 0.04))
            beats.append(.pose(look: SIMD2<Float>(0.16, 0.28), headTilt: 0.0, tailSpeed: 0.88, releaseHands: true, delayAfter: 1.05))

        case .suddenAlertPerk:
            // Cute wide-eyed "Oh!!" discovery -> starry sparkle -> soft shortcut chord -> rest
            beats.append(.expression(.softSurprised, duration: 0.95, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(0.16, 0.18), headTilt: 0.0, tailSpeed: 0.95, releaseHands: true, delayAfter: 0.25))
            beats.append(.earFlutter(side: .both, delayAfter: 0.85))
            beats.append(.expression(.happySmile, duration: 1.35, delayAfter: 0.20))
            beats.append(.nod(intensity: 0.48, delayAfter: 0.35))
            beats.append(.keyTap(forcedHand: .right, kind: .normal, spotOverride: nil, intensity: 0.90, delayAfter: 0.24))
            beats.append(.keyTap(forcedHand: .left, kind: .normal, spotOverride: nil, intensity: 0.90, delayAfter: 0.26))
            beats.append(.keyTap(forcedHand: nil, kind: .spacebar, spotOverride: nil, intensity: 1.02, delayAfter: 0.34))
            beats.append(.pose(look: SIMD2<Float>(0.16, 0.26), headTilt: 0.0, tailSpeed: 0.86, releaseHands: true, delayAfter: 1.10))

        case .groovySpaceRhythm:
            // Lo-fi happy sway rhythm: warm gentle smile while tapping Spacebar/Enter accents!
            beats.append(.expression(.gentleSmile, duration: 2.4, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(-0.18, 0.42), headTilt: 0.042, tailSpeed: 1.05, releaseHands: false, delayAfter: 0.38))
            beats.append(.keyTap(forcedHand: .right, kind: .normal, spotOverride: nil, intensity: 0.88, delayAfter: 0.23))
            beats.append(.keyTap(forcedHand: .left, kind: .normal, spotOverride: nil, intensity: 0.88, delayAfter: 0.24))
            beats.append(.keyTap(forcedHand: nil, kind: .spacebar, spotOverride: nil, intensity: 1.05, delayAfter: 0.62))
            beats.append(.pose(look: SIMD2<Float>(0.32, 0.42), headTilt: -0.042, tailSpeed: 1.05, releaseHands: false, delayAfter: 0.38))
            beats.append(.keyTap(forcedHand: .left, kind: .normal, spotOverride: nil, intensity: 0.88, delayAfter: 0.23))
            beats.append(.keyTap(forcedHand: .right, kind: .normal, spotOverride: nil, intensity: 0.88, delayAfter: 0.24))
            beats.append(.keyTap(forcedHand: .left, kind: .enterKey, spotOverride: nil, intensity: 1.12, delayAfter: 0.36))
            beats.append(.pose(look: SIMD2<Float>(0.12, 0.24), headTilt: 0.0, tailSpeed: 0.88, releaseHands: true, delayAfter: 1.25))

        case .swarmOrchestrate:
            // Swarm Commander: surveys orbiting worker wisps left -> right -> approving conductor nod -> crisp dispatch key!
            beats.append(.expression(.curiousFocus, duration: 1.4, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(-0.46, 0.14), headTilt: -0.036, tailSpeed: 1.08, releaseHands: true, delayAfter: 0.85))
            beats.append(.earFlutter(side: .left, delayAfter: 0.28))
            beats.append(.pose(look: SIMD2<Float>(0.54, 0.10), headTilt: 0.036, tailSpeed: 1.08, releaseHands: true, delayAfter: 0.85))
            beats.append(.earFlutter(side: .right, delayAfter: 0.25))
            beats.append(.expression(.gentleSmile, duration: 1.6, delayAfter: 0.04))
            beats.append(.nod(intensity: 0.58, delayAfter: 0.38))
            beats.append(.mumble(candidates: ["蜂群各节点都在稳稳推进中喵✦", "星灵分队配合得好默契~"], delayAfter: 0.04))
            beats.append(.keyTap(forcedHand: .right, kind: .normal, spotOverride: nil, intensity: 0.90, delayAfter: 0.22))
            beats.append(.keyTap(forcedHand: nil, kind: .spacebar, spotOverride: nil, intensity: 1.05, delayAfter: 0.36))
            beats.append(.pose(look: SIMD2<Float>(0.14, 0.24), headTilt: 0.0, tailSpeed: 0.95, releaseHands: true, delayAfter: 1.05))

        case .boostHyperFlow:
            // Boost Overdrive: crisp, confident, smooth high-velocity coding phrase with starry focus & bright finish!
            beats.append(.expression(.gentleSmile, duration: 2.6, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(0.10, 0.48), headTilt: -0.015, tailSpeed: 1.28, releaseHands: false, delayAfter: 0.16))
            beats.append(.mumble(candidates: ["极速超频运转中，思路超清晰喵⚡", "全速深度推演中✦"], delayAfter: 0.04))
            let count = Int.random(in: 6...8)
            for _ in 0..<count {
                beats.append(.keyTap(forcedHand: nil, kind: .normal, spotOverride: nil, intensity: 0.96, delayAfter: Double.random(in: 0.145...0.195)))
            }
            beats.append(.keyTap(forcedHand: .left, kind: .enterKey, spotOverride: nil, intensity: 1.18, delayAfter: 0.20))
            beats.append(.earFlutter(side: .both, delayAfter: 0.22))
            beats.append(.nod(intensity: 0.56, delayAfter: 0.28))
            beats.append(.pose(look: SIMD2<Float>(0.14, 0.26), headTilt: 0.0, tailSpeed: 1.02, releaseHands: true, delayAfter: 0.90))
        }

        return beats
    }

    private func performAIKeyStrike(
        forcedHand: TapHand? = nil,
        kind: KeyZoneImpact.SpecialKind,
        spotOverride: CGPoint? = nil,
        intensity: Float = 1.0,
        now: Date
    ) {
        guard let state, !state.isHandsOffKeyboard else { return }

        let hand: TapHand
        if let forcedHand {
            hand = forcedHand
            state.nextTapUsesLeft = (forcedHand == .right)
        } else {
            if Double.random(in: 0...1) < 0.78 {
                state.nextTapUsesLeft.toggle()
            }
            hand = state.nextTapUsesLeft ? .left : .right
        }
        let useLeft = (hand == .left)

        let spot: CGPoint
        if let spotOverride {
            spot = spotOverride
        } else {
            switch kind {
            case .enterKey:
                spot = KeyZoneImpact.enterKeyCenter
            case .spacebar:
                spot = KeyZoneImpact.spacebarCenter
            case .normal:
                spot = KeyZoneImpact.isometricPoint(
                    col: useLeft ? CGFloat.random(in: 0.16...0.44) : CGFloat.random(in: 0.56...0.84),
                    row: CGFloat.random(in: 0.24...0.72)
                )
            }
        }

        state.tapHand = hand
        state.tapHandReleaseAt = now.addingTimeInterval(0.32)
        state.live2dBridge.notifyKeyTap(hand: hand, intensity: intensity)

        // Both keycap highlight AND rising stardust lock 1:1 to `spot`!
        state.recordKeyGlow(spot: spot, kind: kind, at: now)

        let particleBurst = (kind == .enterKey) ? 3 : 1
        let isModeBoost = (state.activeWorkMode == .boost)
        let isModeSwarm = (state.activeWorkMode == .swarm)
        for i in 0..<particleBurst where state.starlightParticles.count <= 28 {
            let colorIdx: Int
            if isModeSwarm {
                colorIdx = (i % 2 == 0) ? 2 : 3 // Warm Honey Gold & Aurora Cyan
            } else if isModeBoost {
                colorIdx = (i == 1) ? 2 : 3     // Electric Cyan & Bright Gold Overdrive
            } else {
                colorIdx = 3                    // Classic Antigravity Aurora Cyan
            }
            state.starlightParticles.append(
                StarlightArcParticle(
                    startX: spot.x,
                    startY: spot.y - 0.006,
                    driftX: particleBurst > 1 ? CGFloat(i - 1) * 0.022 : CGFloat.random(in: -0.006...0.006),
                    riseY: 0.105 + CGFloat(i) * 0.022 + (isModeBoost ? 0.024 : 0.0),
                    scale: (kind == .enterKey ? 1.20 : CGFloat(intensity) * 0.96) * (isModeBoost ? 1.08 : 1.0),
                    colorIndex: colorIdx,
                    createdAt: now
                )
            )
        }
    }

    public func triggerAntigravityPulse(isCodeEdit: Bool) {
        guard let state, state.save.inputMode.allowsAntigravity else { return }
        let now = Date()
        // Debounce parallel tool completions & never strike keys while Hakimi is pouting with hand on cheek!
        if !state.isHandsOffKeyboard && now.timeIntervalSince(lastDirectAIPulseAt) >= 0.65 && aiBeatQueue.isEmpty {
            lastDirectAIPulseAt = now
            performAIKeyStrike(
                kind: isCodeEdit ? .spacebar : .normal,
                intensity: isCodeEdit ? 1.02 : 0.88,
                now: now
            )
        }
        syncAIChoreographyLoop()
    }

    public func emitModeActivationBurst(colorIndexA: Int = 2, colorIndexB: Int = 3, now: Date = Date()) {
        guard let state else { return }
        if state.starlightParticles.count > 22 {
            state.starlightParticles.removeFirst(state.starlightParticles.count - 22)
        }
        let origin = KeyZoneImpact.spacebarCenter
        for i in 0..<6 {
            let phase = CGFloat(i) / 5.0
            let spread = (phase - 0.5) * 0.16
            state.starlightParticles.append(
                StarlightArcParticle(
                    startX: origin.x + spread * 0.6,
                    startY: origin.y - 0.015,
                    driftX: spread * 0.8,
                    riseY: 0.15 + CGFloat(i % 3) * 0.045,
                    scale: 1.12,
                    colorIndex: (i % 2 == 0) ? colorIndexA : colorIndexB,
                    createdAt: now
                )
            )
        }
    }

    public func triggerSwarmFormationLaunch(
        sessionID: String,
        workspace: String?,
        workerCount: Int,
        newlyEnteredSwarm: Bool,
        now: Date = Date()
    ) {
        guard let state, state.save.inputMode.allowsAntigravity else { return }
        state.isCozyDozing = false
        state.live2dBridge.playSignatureMotion(.swarmFormationCommand)
        state.live2dBridge.flashEarPosture(.listeningForward, duration: 3.6, flickAfter: false)
        emitModeActivationBurst(colorIndexA: 2, colorIndexB: 3, now: now)

        let tag = workspace.map { "[\($0)] " } ?? ""
        if newlyEnteredSwarm {
            state.announce("✦ \(tag)蜂群编队已集结（\(workerCount) 节点），全员并行推进中喵~", mood: .happy, expression: .gentleSmile, duration: 3.8)
        } else {
            state.announce("✦ \(tag)蜂群扩容至 \(workerCount) 个协同节点喵~", mood: .happy, expression: .gentleSmile, duration: 3.0)
        }
        syncAIChoreographyLoop(initialDelay: 1.25)
    }

    public func triggerBackgroundTaskLaunch(
        sessionID: String,
        workspace: String?,
        label: String,
        workMode: AntigravityWorkMode? = nil,
        workGoal: String? = nil,
        ttl: TimeInterval = 300,
        now: Date = Date()
    ) {
        guard let state, state.save.inputMode.allowsAntigravity else { return }
        let shortLabel = label.count > 14 ? String(label.prefix(14)) + "…" : label
        state.upsertAntigravitySession(
            id: sessionID,
            workspace: workspace,
            phase: .backgroundTask(label: shortLabel),
            workMode: workMode,
            workGoal: workGoal,
            ttl: ttl,
            now: now
        )
        // Spawn a dedicated amber orbital sentinel wisp circling the 3D holo-screen while the background task runs!
        state.spawnSubagentWisp(
            id: "bg-sentinel:\(sessionID)",
            parentSessionID: sessionID,
            kind: .browserAmber,
            ttl: ttl,
            now: now
        )
        state.isCozyDozing = false
        // Override with the dedicated `backgroundTaskLaunch` signature animation (dual launch tap -> upward beacon gaze -> wink)!
        state.live2dBridge.playSignatureMotion(.backgroundTaskLaunch)
        if !state.isHandsOffKeyboard {
            state.recordKeyGlow(spot: KeyZoneImpact.spacebarCenter, kind: .spacebar, at: now)
        }

        // 6-star spiral ascending orbital beacon launching upward from the keyboard into the holographic orbit!
        if state.starlightParticles.count > 24 {
            state.starlightParticles.removeFirst(state.starlightParticles.count - 24)
        }
        let origin = KeyZoneImpact.spacebarCenter
        for i in 0..<6 {
            let phase = CGFloat(i) / 5.0
            let spiralX = sin(phase * .pi * 2.0) * 0.085
            state.starlightParticles.append(
                StarlightArcParticle(
                    startX: origin.x + spiralX * 0.35,
                    startY: origin.y - 0.012 - phase * 0.03,
                    driftX: spiralX,
                    riseY: 0.16 + phase * 0.14,
                    scale: 1.05 + (1.0 - phase * 0.25) * 0.22,
                    colorIndex: (i % 2 == 0) ? 3 : 2, // Aurora Cyan & Warm Gold spiral!
                    createdAt: now
                )
            )
        }

        let tag = workspace.map { "[\($0)] " } ?? ""
        state.announce("✦ \(tag)后台任务「\(shortLabel)」已起飞，我帮你乖乖盯着喵~", mood: .happy, duration: 3.6)
        syncAIChoreographyLoop(initialDelay: 1.55)
    }

    public func triggerAntigravityCompletionCelebration(resumeOtherSessions: Bool = false) {
        guard let state else { return }
        if !resumeOtherSessions {
            stopAIChoreographyLoop()
            state.tapHand = .none
            state.live2dBridge.releaseTapHand()
        } else {
            syncAIChoreographyLoop(initialDelay: 0.85)
        }

        let now = Date()
        state.live2dBridge.playSignatureMotion(.holoVictoryCheer)

        let spot = KeyZoneImpact.spacebarCenter
        for i in 0..<3 where state.starlightParticles.count <= 28 {
            state.starlightParticles.append(
                StarlightArcParticle(
                    startX: spot.x + CGFloat(i - 1) * 0.032,
                    startY: spot.y - 0.02,
                    driftX: CGFloat(i - 1) * 0.038,
                    riseY: 0.15 + CGFloat(i) * 0.03,
                    scale: 1.28 + CGFloat(i) * 0.10,
                    colorIndex: 3,
                    createdAt: now
                )
            )
        }
    }

    // MARK: - Low-Frequency Companion Pulse & Wellness Step

    public func step(dt: Double, now: Date = Date()) {
        guard let state else { return }

        state.rolloverDailyPulseIfNeeded(now: now)

        if state.tapHand != .none, let releaseAt = state.tapHandReleaseAt, now >= releaseAt {
            state.tapHand = .none
            state.tapHandReleaseAt = nil
        }

        if !state.starlightParticles.isEmpty {
            state.starlightParticles.removeAll { now.timeIntervalSince($0.createdAt) > $0.duration }
        }
        if !state.keyGlowPulses.isEmpty {
            state.keyGlowPulses.removeAll { now.timeIntervalSince($0.createdAt) > $0.maxAge }
        }
        if !state.popups.isEmpty {
            state.popups.removeAll { now.timeIntervalSince($0.createdAt) > 1.65 }
        }
        if state.isGroovingToMusic && state.agyActivity == .idle && state.typingCombo == 0 {
            musicNoteAccumulator += dt
            if musicNoteAccumulator >= 4.2 {
                musicNoteAccumulator = 0
                musicNoteToggle.toggle()
                let nx: CGFloat = musicNoteToggle ? 0.27 : 0.75
                let ny: CGFloat = musicNoteToggle ? 0.30 : 0.26
                state.popups.append(FloatingPopup(style: .musicNote(alt: musicNoteToggle), x: nx, y: ny, createdAt: now))
            }
        } else {
            musicNoteAccumulator = 0
        }
        if let exp = state.speechExpiresAt, now >= exp {
            state.speechBubble = nil
            state.speechExpiresAt = nil
        }
        if let offer = state.pendingDropOffer, now >= offer.expiresAt {
            state.pendingDropOffer = nil
        }
        if state.typingCombo > 0, let lastKey = state.lastKeystrokeAt, now.timeIntervalSince(lastKey) > 3.0 {
            state.typingCombo = 0
        }

        // Gentle floating pastel `zZz` stardust while Hakimi is peacefully dozing with closed eyes!
        if state.isCozyDozing {
            sleepZzzAccumulator += dt
            if sleepZzzAccumulator >= 2.8 {
                sleepZzzAccumulator = 0
                sleepZzzToggle.toggle()
                let zx: CGFloat = sleepZzzToggle ? 0.62 : 0.66
                state.popups.append(FloatingPopup(style: .sleepZzz(alt: sleepZzzToggle), x: zx, y: 0.28, createdAt: now))
            }
        } else {
            sleepZzzAccumulator = 0
        }

        // 1. Prune expired Antigravity sessions, rotate multi-workspace carousel calmly (15s, paused on hover) & keep choreography aligned
        state.pruneExpiredAntigravitySessions(now: now)
        let shouldRotateCarousel = state.activeSessionCount > 1 || (state.displayedSession?.subagents.count ?? 0) > 1
        if shouldRotateCarousel && !state.isCarouselHoverPaused && now >= state.carouselHoldUntil {
            carouselAccumulator += dt
            if carouselAccumulator >= Self.carouselAutoRotateInterval {
                carouselAccumulator = 0
                state.advanceSessionCarousel(manual: false, now: now)
            }
        } else if !shouldRotateCarousel || now < state.carouselHoldUntil {
            carouselAccumulator = 0
        }
        if state.agyActivity == .idle && aiCadenceTimer != nil {
            stopAIChoreographyLoop()
        } else if state.agyActivity != .idle && state.save.inputMode.allowsAntigravity && aiCadenceTimer == nil {
            syncAIChoreographyLoop()
        }

        // 2. Living Drink Sip & Idle Doze Rhythm
        let recentlyTyped = (state.lastKeystrokeAt != nil && now.timeIntervalSince(state.lastKeystrokeAt!) <= 45.0)
        let isCompanionActive = recentlyTyped || (state.agyActivity != .idle)

        if isCompanionActive {
            state.idleGapSeconds = 0
            if state.isCozyDozing {
                state.isCozyDozing = false
            }
            // Slowly sip down the warm desk drink over ~45 minutes of active companionship (bottoming gently at 0.25)
            // A single 0.25s tick is far below the publish threshold, so sips accumulate until they're visible.
            pendingDrinkSip += Float(dt / 2700.0)
            if pendingDrinkSip > 0.002 {
                let nextLevel = max(Float(0.25), state.drinkFillLevel - pendingDrinkSip)
                pendingDrinkSip = 0
                if nextLevel != state.drinkFillLevel {
                    state.drinkFillLevel = nextLevel
                    state.live2dBridge.setDrinkFillLevel(nextLevel)
                }
            }
        } else {
            state.idleGapSeconds += dt

            // Calm, Low-Distraction Idle Rhythm: adorable sleepy yawn around 3.5-4 mins, peaceful closed-eye snooze + `zZz` after 5 mins!
            if state.speechBubble == nil && state.pendingDropOffer == nil && !state.isHandsOffKeyboard {
                if state.idleGapSeconds >= 300.0 {
                    if !state.isCozyDozing {
                        state.isCozyDozing = true
                        state.live2dBridge.setContextExpression(.cozyPeace)
                    }
                } else if state.idleGapSeconds >= 245.0 && state.idleGapSeconds < 252.0 {
                    if state.activeExpression != .sleepyYawn {
                        state.live2dBridge.flashExpression(.sleepyYawn, duration: 5.5)
                    }
                } else if state.idleGapSeconds >= 210.0 && state.idleGapSeconds < 215.0 {
                    if state.activeExpression != .sleepyYawn {
                        state.live2dBridge.flashExpression(.sleepyYawn, duration: 4.5)
                    }
                }
            }

            if state.idleGapSeconds >= GameState.naturalBreakResetSeconds {
                if state.drinkFillLevel < 1.0 {
                    state.drinkFillLevel = 1.0
                    state.live2dBridge.setDrinkFillLevel(1.0)
                }
            }
        }

        // Sync circadian desk-lamp & midnight chamomile tea blend ONLY when changed (zero redundant bridge calls!)
        let circadian = GameState.evaluateCircadianAmbient(for: now)
        if abs(circadian.nightAmbient - lastSyncedNightAmbient) > 0.004
            || abs(circadian.chamomileTeaBlend - lastSyncedChamomileBlend) > 0.004 {
            lastSyncedNightAmbient = circadian.nightAmbient
            lastSyncedChamomileBlend = circadian.chamomileTeaBlend
            state.live2dBridge.setCircadianAmbient(
                nightAmbient: circadian.nightAmbient,
                chamomileTeaBlend: circadian.chamomileTeaBlend
            )
        }

        // 3. Default Happy Companion Mood & Dynamic Contextual Facial Expression
        let moodLocked = (state.moodOverrideUntil != nil && now < state.moodOverrideUntil!)
        if !moodLocked && state.currentMood != .happy {
            state.currentMood = .happy
        }
        state.refreshBaselineExpression(now: now)

        autoSaveAccumulator += dt
        if autoSaveAccumulator >= 30.0 {
            autoSaveAccumulator = 0
            state.persistSave()
        }
    }
}
