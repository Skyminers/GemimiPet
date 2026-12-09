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
    private var carouselAccumulator: Double = 0
    private var autoSaveAccumulator: Double = 0

    nonisolated public static let carouselAutoRotateInterval: TimeInterval = 15.0

    public init(state: GameState) {
        self.state = state
    }

    public func start() {
        stop()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.20, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.step(dt: 0.20)
            }
        }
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

        state.tapHand = hand
        state.tapHandReleaseAt = now.addingTimeInterval(0.30)
        let tapIntensity: Float = (impact.kind == .enterKey) ? 1.18 : (impact.kind == .spacebar ? 1.06 : 0.92)
        state.live2dBridge.notifyKeyTap(hand: hand, intensity: tapIntensity)

        // 2. Combo & Daily Pulse tracking + Contextual Flow Expressions
        if let prev = state.lastKeystrokeAt, now.timeIntervalSince(prev) <= 3.0 {
            state.typingCombo += 1
        } else {
            state.typingCombo = 1
        }
        state.lastKeystrokeAt = now
        // Map physical mini-keyboard X `[0.35...0.74]` to normalized `0...1` left->right pitch contour!
        state.lastKeyPitchHint = Double(min(max((impact.keySpot.x - 0.35) / 0.39, 0.0), 1.0))
        if state.save.typingSoundTheme == .starlightMusicBox {
            state.live2dBridge.notifyMusicBoxPitchSway(
                pitchHint: Float(state.lastKeyPitchHint),
                isChordResolve: impact.kind == .enterKey
            )
        }
        state.idleGapSeconds = 0
        state.rolloverDailyPulseIfNeeded(now: now)
        state.save.dailyPulse.keystrokes += 1
        state.save.totalKeystrokes += 1
        if state.isGitRepoTracked {
            state.keystrokesSinceLastCommit += 1
        }

        if state.typingCombo == 25 || (state.typingCombo >= 50 && state.typingCombo % 40 == 10) {
            state.live2dBridge.flashExpression(.starryAwe, duration: 2.2)
            state.live2dBridge.triggerEarFlutter(.both)
        } else if impact.kind == .enterKey && state.typingCombo >= 14 {
            state.live2dBridge.flashExpression(.happySmile, duration: 1.5)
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

        switch impact.kind {
        case .enterKey:
            state.onSoundEvent?(.typeEnter)
        case .spacebar:
            state.onSoundEvent?(.typeSpace)
        case .normal:
            state.onSoundEvent?(.typePop)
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

        if aiBeatQueue.isEmpty {
            enqueueNextMicroAct(for: state.agyActivity)
        }
        guard !aiBeatQueue.isEmpty else { return }

        let beat = aiBeatQueue.removeFirst()
        let nextDelay = executeBeat(beat, now: now)
        scheduleNextAICadenceTick(after: nextDelay)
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
                state.say(line, mood: nil, duration: 2.8)
            }
            return delayAfter
        }
    }

    public func enqueueNextMicroAct(for phase: AntigravityActivityPhase) {
        let weights: [(AICatMicroAct, Double)]
        switch phase {
        case .editingCode:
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
        case .thinking:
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
        case .runningCommand, .researching, .backgroundTask:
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
            beats.append(.expression(.starryAwe, duration: 2.3, delayAfter: 0.02))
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
            // Focused hesitant 2 pecks -> cute pout -> 3 measured Backspace taps -> rewrite -> satisfied smile!
            let peckHand: TapHand = Bool.random() ? .right : .left
            beats.append(.expression(.curiousFocus, duration: 1.5, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(-0.18, 0.34), headTilt: 0.042, tailSpeed: 0.80, releaseHands: true, delayAfter: 0.50))
            beats.append(.keyTap(forcedHand: peckHand, kind: .normal, spotOverride: nil, intensity: 0.78, delayAfter: 0.46))
            beats.append(.keyTap(forcedHand: peckHand, kind: .normal, spotOverride: nil, intensity: 0.78, delayAfter: 0.62))
            beats.append(.poutFlash(duration: 0.98, delayAfter: 0.38))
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
            beats.append(.expression(.happySmile, duration: 1.2, delayAfter: 0.14))
            beats.append(.pose(look: SIMD2<Float>(0.10, 0.24), headTilt: 0.0, tailSpeed: 0.88, releaseHands: true, delayAfter: 1.15))

        case .curiousTiltPonder:
            // Pure calm contemplation with focused curious `'o'` expression: slow left tilt, slow right tilt, soft nod
            let dir: Float = Bool.random() ? 1.0 : -1.0
            beats.append(.expression(.curiousFocus, duration: 4.2, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(0.16 - 0.50 * dir, -0.22), headTilt: 0.052 * dir, tailSpeed: 0.68, releaseHands: true, delayAfter: Double.random(in: 1.75...2.35)))
            beats.append(.earFlutter(side: dir > 0 ? .left : .right, delayAfter: 0.35))
            beats.append(.mumble(candidates: ["唔…让我安静捋一捋逻辑~", "慢慢想清楚再落爪喵~"], delayAfter: 0.04))
            beats.append(.pose(look: SIMD2<Float>(0.16 + 0.48 * dir, -0.16), headTilt: -0.048 * dir, tailSpeed: 0.72, releaseHands: true, delayAfter: Double.random(in: 1.70...2.25)))
            beats.append(.pose(look: SIMD2<Float>(0.16, 0.30), headTilt: 0.0, tailSpeed: 0.92, releaseHands: true, delayAfter: 0.45))
            beats.append(.nod(intensity: 0.55, delayAfter: 0.65))

        case .screenScanAndDoubleNod:
            // Focused reading across two lines on the 3D holographic screen -> happy double-nod approval!
            beats.append(.expression(.curiousFocus, duration: 3.7, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(-0.36, 0.28), headTilt: -0.022, tailSpeed: 0.80, releaseHands: true, delayAfter: 0.85))
            beats.append(.pose(look: SIMD2<Float>(0.68, 0.28), headTilt: 0.020, tailSpeed: 0.80, releaseHands: true, delayAfter: 1.05))
            beats.append(.pose(look: SIMD2<Float>(-0.34, 0.38), headTilt: -0.018, tailSpeed: 0.84, releaseHands: true, delayAfter: 0.85))
            beats.append(.pose(look: SIMD2<Float>(0.66, 0.38), headTilt: 0.022, tailSpeed: 0.86, releaseHands: true, delayAfter: 0.95))
            beats.append(.expression(.happySmile, duration: 1.5, delayAfter: 0.02))
            beats.append(.nod(intensity: 0.52, delayAfter: 0.36))
            beats.append(.nod(intensity: 0.45, delayAfter: 0.45))
            beats.append(.mumble(candidates: ["嗯嗯，这几行看着很稳妥~", "核对好啦，继续往下走~"], delayAfter: 0.04))
            beats.append(.keyTap(forcedHand: nil, kind: .normal, spotOverride: nil, intensity: 0.86, delayAfter: 0.24))
            beats.append(.keyTap(forcedHand: nil, kind: .normal, spotOverride: nil, intensity: 0.86, delayAfter: 0.34))
            beats.append(.pose(look: SIMD2<Float>(0.16, 0.26), headTilt: 0.0, tailSpeed: 0.85, releaseHands: true, delayAfter: 0.95))

        case .catStretchAndEarWiggle:
            // Glances fondly at her steaming latte mug -> blissful crescent smile -> soft ear wiggle
            beats.append(.pose(look: SIMD2<Float>(0.70, 0.36), headTilt: 0.044, tailSpeed: 0.58, releaseHands: true, delayAfter: 0.45))
            beats.append(.expression(.happySmile, duration: 2.2, delayAfter: 0.40))
            beats.append(.earFlutter(side: .left, delayAfter: 0.55))
            beats.append(.earFlutter(side: .right, delayAfter: 0.65))
            beats.append(.mumble(candidates: ["热拿铁香香的，状态正好喵~", "深呼吸一下，继续稳稳推进~"], delayAfter: 0.04))
            beats.append(.pose(look: SIMD2<Float>(0.16, 0.28), headTilt: 0.0, tailSpeed: 0.88, releaseHands: true, delayAfter: 1.05))

        case .suddenAlertPerk:
            // Starry-eyed "Aha!" discovery -> soft shortcut chord -> rest
            beats.append(.expression(.starryAwe, duration: 1.65, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(0.16, 0.18), headTilt: 0.0, tailSpeed: 0.95, releaseHands: true, delayAfter: 0.25))
            beats.append(.earFlutter(side: .both, delayAfter: 1.35))
            beats.append(.nod(intensity: 0.48, delayAfter: 0.35))
            beats.append(.keyTap(forcedHand: .right, kind: .normal, spotOverride: nil, intensity: 0.90, delayAfter: 0.24))
            beats.append(.keyTap(forcedHand: .left, kind: .normal, spotOverride: nil, intensity: 0.90, delayAfter: 0.26))
            beats.append(.keyTap(forcedHand: nil, kind: .spacebar, spotOverride: nil, intensity: 1.02, delayAfter: 0.34))
            beats.append(.pose(look: SIMD2<Float>(0.16, 0.26), headTilt: 0.0, tailSpeed: 0.86, releaseHands: true, delayAfter: 1.10))

        case .groovySpaceRhythm:
            // Lo-fi happy sway rhythm: joyful crescent smile while tapping warm Spacebar/Enter accents!
            beats.append(.expression(.happySmile, duration: 2.4, delayAfter: 0.02))
            beats.append(.pose(look: SIMD2<Float>(-0.18, 0.42), headTilt: 0.042, tailSpeed: 1.05, releaseHands: false, delayAfter: 0.38))
            beats.append(.keyTap(forcedHand: .right, kind: .normal, spotOverride: nil, intensity: 0.88, delayAfter: 0.23))
            beats.append(.keyTap(forcedHand: .left, kind: .normal, spotOverride: nil, intensity: 0.88, delayAfter: 0.24))
            beats.append(.keyTap(forcedHand: nil, kind: .spacebar, spotOverride: nil, intensity: 1.05, delayAfter: 0.62))
            beats.append(.pose(look: SIMD2<Float>(0.32, 0.42), headTilt: -0.042, tailSpeed: 1.05, releaseHands: false, delayAfter: 0.38))
            beats.append(.keyTap(forcedHand: .left, kind: .normal, spotOverride: nil, intensity: 0.88, delayAfter: 0.23))
            beats.append(.keyTap(forcedHand: .right, kind: .normal, spotOverride: nil, intensity: 0.88, delayAfter: 0.24))
            beats.append(.keyTap(forcedHand: .left, kind: .enterKey, spotOverride: nil, intensity: 1.12, delayAfter: 0.36))
            beats.append(.pose(look: SIMD2<Float>(0.12, 0.24), headTilt: 0.0, tailSpeed: 0.88, releaseHands: true, delayAfter: 1.25))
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
        guard let state else { return }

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
        for i in 0..<particleBurst where state.starlightParticles.count <= 28 {
            state.starlightParticles.append(
                StarlightArcParticle(
                    startX: spot.x,
                    startY: spot.y - 0.006,
                    driftX: particleBurst > 1 ? CGFloat(i - 1) * 0.022 : CGFloat.random(in: -0.006...0.006),
                    riseY: 0.105 + CGFloat(i) * 0.022,
                    scale: (kind == .enterKey ? 1.20 : CGFloat(intensity) * 0.96),
                    colorIndex: 3, // Antigravity Aurora Cyan stardust!
                    createdAt: now
                )
            )
        }
    }

    public func triggerAntigravityPulse(isCodeEdit: Bool) {
        guard let state, state.save.inputMode.allowsAntigravity else { return }
        let now = Date()
        // Debounce parallel tool completions so simultaneous hooks never stack spasms!
        if now.timeIntervalSince(lastDirectAIPulseAt) >= 0.65 && aiBeatQueue.isEmpty {
            lastDirectAIPulseAt = now
            performAIKeyStrike(
                kind: isCodeEdit ? .spacebar : .normal,
                intensity: isCodeEdit ? 1.02 : 0.88,
                now: now
            )
        }
        syncAIChoreographyLoop()
    }

    public func triggerBackgroundTaskLaunch(
        sessionID: String,
        workspace: String?,
        label: String,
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
        // Override with the dedicated `backgroundTaskLaunch` signature animation (dual launch tap -> upward beacon gaze -> wink)!
        state.live2dBridge.playSignatureMotion(.backgroundTaskLaunch)
        state.recordKeyGlow(spot: KeyZoneImpact.spacebarCenter, kind: .spacebar, at: now)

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

        state.onSoundEvent?(.backgroundLaunch)
        let tag = workspace.map { "[\($0)] " } ?? ""
        state.say("✦ \(tag)后台任务「\(shortLabel)」已起飞，本喵帮你盯着喵~", mood: .happy, duration: 3.6)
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
        state.live2dBridge.flashExpression(.starryAwe, duration: 3.6)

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

    public func triggerGitCommitCelebration(summary: String, now: Date = Date()) {
        guard let state else { return }
        state.rolloverDailyPulseIfNeeded(now: now)
        state.save.dailyPulse.gitCommitsToday += 1
        state.keystrokesSinceLastCommit = 0
        state.flowSecondsSinceLastCommit = 0
        state.hasUncommittedCheckpointBookmark = false
        state.didWhisperCommitCheckpointInCycle = false
        state.persistSave()

        state.live2dBridge.playSignatureMotion(.gitCommitCelebrate)
        state.live2dBridge.triggerHoloSuccessSweep(duration: 1.7)
        state.recordKeyGlow(spot: KeyZoneImpact.enterKeyCenter, kind: .enterKey, at: now)

        // 10-particle Golden & Aurora-Cyan Constellation Firework Fan rising from the Enter keycap!
        let origin = KeyZoneImpact.enterKeyCenter
        if state.starlightParticles.count > 24 {
            state.starlightParticles.removeFirst(state.starlightParticles.count - 24)
        }
        for i in 0..<10 {
            let spread = CGFloat(i) / 9.0 - 0.5 // -0.5 ... +0.5
            state.starlightParticles.append(
                StarlightArcParticle(
                    startX: origin.x + spread * 0.04,
                    startY: origin.y - 0.008,
                    driftX: spread * 0.19,
                    riseY: 0.17 + CGFloat(1.0 - abs(spread) * 1.1) * 0.11,
                    scale: 1.15 + CGFloat(i % 3) * 0.14,
                    colorIndex: (i % 2 == 0) ? 2 : 3, // Gold & Aurora Cyan!
                    createdAt: now
                )
            )
        }

        state.onSoundEvent?(.gitCommitChord)
        state.say("✦ Commit 星火升空！「\(summary)」已铭刻喵~", mood: .proud, duration: 4.5)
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
        if let alertExp = state.wellnessAlertExpiresAt, now >= alertExp {
            state.dismissWellnessAlert()
        }
        if state.typingCombo > 0, let lastKey = state.lastKeystrokeAt, now.timeIntervalSince(lastKey) > 3.0 {
            state.typingCombo = 0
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

        // 2. Active Flow Duration & Smart Idle-Aware Eye-Care Rest Reminder
        let recentlyTyped = (state.lastKeystrokeAt != nil && now.timeIntervalSince(state.lastKeystrokeAt!) <= 45.0)
        let isFlowActive = recentlyTyped || (state.agyActivity != .idle)

        if isFlowActive {
            state.save.dailyPulse.activeFlowSeconds += dt
            state.continuousActiveSeconds += dt
            state.idleGapSeconds = 0
            if state.isGitRepoTracked {
                state.flowSecondsSinceLastCommit += dt
                if !state.didWhisperCommitCheckpointInCycle,
                   state.flowSecondsSinceLastCommit >= GameState.gitCheckpointFlowSecondsThreshold,
                   state.keystrokesSinceLastCommit >= GameState.gitCheckpointKeystrokesThreshold {
                    state.hasUncommittedCheckpointBookmark = true
                    state.didWhisperCommitCheckpointInCycle = true
                    state.live2dBridge.triggerEarFlutter(.left)
                    state.onSoundEvent?(.cozySip)
                    state.say("敲了好多灵感代码啦，记得适时 git commit 存枚星签喵✦", mood: .happy, duration: 4.6)
                }
            }
            // Slowly sip down the warm desk drink over ~45 minutes of active flow (bottoming gently at 0.25)
            let nextLevel = max(Float(0.25), state.drinkFillLevel - Float(dt / 2700.0))
            if abs(nextLevel - state.drinkFillLevel) > 0.002 {
                state.drinkFillLevel = nextLevel
                state.live2dBridge.setDrinkFillLevel(nextLevel)
            }

            if state.save.restReminderEnabled {
                let threshold = Double(state.save.restInterval.rawValue * 60)
                if state.continuousActiveSeconds >= threshold {
                    let mins = state.save.restInterval.rawValue
                    state.continuousActiveSeconds = 0
                    state.drinkFillLevel = 1.0
                    state.live2dBridge.setDrinkFillLevel(1.0)
                    state.live2dBridge.playSignatureMotion(.drinkRefillSavor)
                    state.live2dBridge.triggerHoloSuccessSweep(duration: 2.0)
                    state.popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.24, createdAt: now))
                    state.presentWellnessAlert(.sedentaryRestDue(minutes: mins), duration: 35.0, now: now)
                    state.onSoundEvent?(.wellnessChime)
                    state.say(
                        "已经连续专注 \(mins) 分钟啦，杯子帮你续满热饮咯，望望远处歇歇眼睛吧",
                        mood: .sleeping,
                        duration: 5.5
                    )
                }
            }
        } else {
            state.idleGapSeconds += dt
            if state.idleGapSeconds >= GameState.naturalBreakResetSeconds {
                state.continuousActiveSeconds = 0
                if state.drinkFillLevel < 1.0 {
                    state.drinkFillLevel = 1.0
                    state.live2dBridge.setDrinkFillLevel(1.0)
                }
            }
        }

        // Sync circadian desk-lamp & midnight chamomile tea blend smoothly
        let circadian = GameState.evaluateCircadianAmbient(for: now)
        state.live2dBridge.setCircadianAmbient(
            nightAmbient: circadian.nightAmbient,
            chamomileTeaBlend: circadian.chamomileTeaBlend
        )

        // 3. Pomodoro Focus Timer Completion
        if let focusEnd = state.focusEndAt, now >= focusEnd {
            state.focusEndAt = nil
            state.save.dailyPulse.focusSessionsCompleted += 1
            let doneCount = state.save.dailyPulse.focusSessionsCompleted
            state.live2dBridge.playSignatureMotion(.holoVictoryCheer)
            state.live2dBridge.triggerHoloSuccessSweep(duration: 2.2)
            state.popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.22, createdAt: now))

            // Burst 8 warm celebration stars so Pomodoro completion is unmistakable!
            let origin = KeyZoneImpact.spacebarCenter
            for i in 0..<8 where state.starlightParticles.count <= 28 {
                let spread = CGFloat(i) / 7.0 - 0.5
                state.starlightParticles.append(
                    StarlightArcParticle(
                        startX: origin.x + spread * 0.08,
                        startY: origin.y - 0.012,
                        driftX: spread * 0.20,
                        riseY: 0.16 + CGFloat(1.0 - abs(spread)) * 0.10,
                        scale: 1.18,
                        colorIndex: (i % 2 == 0) ? 2 : 1,
                        createdAt: now
                    )
                )
            }

            let completedMinutes = max(1, Int((state.focusDurationTotal / 60.0).rounded()))
            state.presentWellnessAlert(.pomodoroCompleted(completedToday: doneCount, minutes: completedMinutes), duration: 32.0, now: now)
            state.onSoundEvent?(.wellnessChime)
            state.say("\(completedMinutes) 分钟专注圆满达成，伸个懒腰放松 5 分钟吧", mood: .proud, duration: 5.2)
            state.persistSave()
        }

        // 4. Default Happy Companion Mood & Dynamic Contextual Facial Expression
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
