import Foundation
import SwiftUI

@MainActor
public final class GardenerBrain {
    private weak var state: GameState?
    private var tickTimer: Timer?
    private var autoSaveAccumulator: Double = 0
    private var matureHoldAccumulator: Double = 0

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
    }

    // MARK: - Keystroke Handlers (Zone-Aligned & Generic Fallback)

    public func handleKeystrokePulse() {
        guard let state else { return }
        let useLeft = state.nextTapUsesLeft
        let fallbackSpot = KeyZoneImpact.isometricPoint(col: useLeft ? 0.24 : 0.74, row: 0.48)
        handleKeyImpact(KeyZoneImpact(hand: nil, keySpot: fallbackSpot, kind: .normal))
    }

    public func handleKeyImpact(_ impact: KeyZoneImpact) {
        guard let state else { return }
        let now = Date()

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
        state.tapHandReleaseAt = now.addingTimeInterval(0.23)
        let tapIntensity: Float = (impact.kind == .enterKey) ? 1.42 : (impact.kind == .spacebar ? 1.20 : 1.0)
        state.live2dBridge.notifyKeyTap(hand: hand, intensity: tapIntensity)

        // 2. Combo tracking
        if let prev = state.lastKeystrokeAt, now.timeIntervalSince(prev) <= 3.0 {
            state.typingCombo += 1
        } else {
            state.typingCombo = 1
        }
        state.lastKeystrokeAt = now
        state.save.totalKeystrokes += 1

        if state.typingCombo == 60 {
            state.unlockMeme(.keyboardGod)
        }

        // 3. Column-aligned keycap glow & special Spacebar / Enter starlight bursts!
        state.lastKeyGlowPoint = impact.keySpot
        state.lastKeyGlowKind = impact.kind
        state.lastKeyGlowAt = now

        if state.starlightParticles.count > 28 {
            state.starlightParticles.removeFirst(state.starlightParticles.count - 28)
        }

        switch impact.kind {
        case .enterKey:
            // Enter Key Finale: Burst 3 radiant golden-violet stars into the flowerpot!
            for i in 0..<3 {
                let jitterX = CGFloat(i - 1) * 0.022
                state.starlightParticles.append(
                    StarlightArcParticle(
                        startX: impact.keySpot.x + jitterX,
                        startY: impact.keySpot.y,
                        controlX: (impact.keySpot.x + 0.88) * 0.5 + CGFloat(i - 1) * 0.05,
                        controlY: impact.keySpot.y - (0.18 + CGFloat(i) * 0.045),
                        endX: 0.882,
                        endY: 0.755,
                        scale: 1.25 + CGFloat(i) * 0.14,
                        colorIndex: (i == 1) ? 2 : i,
                        createdAt: now
                    )
                )
            }
        case .spacebar:
            // Plump warm-gold Spacebar starlight crystal!
            state.starlightParticles.append(
                StarlightArcParticle(
                    startX: impact.keySpot.x + CGFloat.random(in: -0.04...0.04),
                    startY: impact.keySpot.y,
                    controlX: (impact.keySpot.x + 0.88) * 0.5,
                    controlY: impact.keySpot.y - 0.21,
                    endX: 0.882,
                    endY: 0.755,
                    scale: 1.42,
                    colorIndex: 2,
                    createdAt: now
                )
            )
        case .normal:
            state.starlightParticles.append(
                StarlightArcParticle(
                    startX: impact.keySpot.x + CGFloat.random(in: -0.015...0.015),
                    startY: impact.keySpot.y + CGFloat.random(in: -0.01...0.01),
                    controlX: (impact.keySpot.x + 0.88) * 0.5 + CGFloat.random(in: -0.04...0.04),
                    controlY: min(impact.keySpot.y, 0.76) - CGFloat.random(in: 0.14...0.24),
                    endX: 0.882,
                    endY: 0.755,
                    scale: CGFloat.random(in: 0.88...1.22),
                    colorIndex: state.save.totalKeystrokes % 3,
                    createdAt: now
                )
            )
        }
        state.potGlowAt = now

        // 4. Advance crop progress (Spacebar = 1.35x, Enter = 2.2x paragraph bonus, plus Pot & Brew multipliers!)
        let keyBonus: Double = (impact.kind == .enterKey) ? 2.2 : (impact.kind == .spacebar ? 1.35 : 1.0)
        let comboMultiplier = min(2.4, 1.0 + Double(state.typingCombo) * 0.02)
            * keyBonus
            * state.currentGrowthMultiplier(at: now)
        if state.activePlot.isEmpty && state.save.autoReplantEnabled {
            state.autoReplantActivePot()
        }
        if let crop = state.activePlot.crop, state.activePlot.progress < 1.0 {
            let inc = comboMultiplier / crop.baseKeystrokesToMature
            state.save.plots[0].progress = min(1.0, state.save.plots[0].progress + inc)
        }

        state.onSoundEvent?(.typePop)
    }

    // MARK: - Low-Frequency Simulation Step

    public func step(dt: Double) {
        guard let state else { return }
        let now = Date()

        if state.tapHand != .none, let releaseAt = state.tapHandReleaseAt, now >= releaseAt {
            state.tapHand = .none
            state.tapHandReleaseAt = nil
        }

        if !state.starlightParticles.isEmpty {
            state.starlightParticles.removeAll { now.timeIntervalSince($0.createdAt) > $0.duration }
        }
        if !state.popups.isEmpty {
            state.popups.removeAll { now.timeIntervalSince($0.createdAt) > 1.25 }
        }
        if let exp = state.speechExpiresAt, now >= exp {
            state.speechBubble = nil
            state.speechExpiresAt = nil
        }
        if state.typingCombo > 0, let lastKey = state.lastKeystrokeAt, now.timeIntervalSince(lastKey) > 3.0 {
            state.typingCombo = 0
        }

        if let buff = state.save.activeBrewBuff, !buff.isActive(at: now) {
            state.save.activeBrewBuff = nil
        }

        if let crop = state.activePlot.crop, state.activePlot.progress < 1.0 {
            let delta = (dt * state.currentGrowthMultiplier(at: now)) / crop.passiveDurationSeconds
            state.save.plots[0].progress = min(1.0, state.save.plots[0].progress + delta)
        }

        state.save.hunger = max(12, state.save.hunger - dt * 0.020)
        state.save.mood = max(20, state.save.mood - dt * 0.010)

        let moodLocked = (state.moodOverrideUntil != nil && now < state.moodOverrideUntil!)
        if !moodLocked {
            let desired: HakimiMood = state.save.hunger < 25 ? .hungry : .happy
            if state.currentMood != desired {
                state.currentMood = desired
            }
        }

        if state.activePlot.isMature {
            matureHoldAccumulator += dt
            if state.save.autoHarvestEnabled && state.save.hunger >= 25 && matureHoldAccumulator >= 2.2 {
                matureHoldAccumulator = 0
                state.harvestActivePot()
            }
        } else {
            matureHoldAccumulator = 0
        }

        autoSaveAccumulator += dt
        if autoSaveAccumulator >= 25.0 {
            autoSaveAccumulator = 0
            state.persistSave()
        }
    }
}
