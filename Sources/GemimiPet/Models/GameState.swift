import Foundation
import SwiftUI

public enum TapHand: Equatable {
    case none
    case left
    case right
}

/// A glowing 4-point Gemini starlight particle that spawns from the pressed keyboard key and arcs into the flowerpot.
public struct StarlightArcParticle: Identifiable, Equatable {
    public let id = UUID()
    public let startX: CGFloat   // 0...1 from left of sprite
    public let startY: CGFloat   // 0...1 from top of sprite
    public let controlX: CGFloat
    public let controlY: CGFloat
    public let endX: CGFloat     // Flowerpot center ~0.882
    public let endY: CGFloat     // Flowerpot sprout ~0.755
    public let scale: CGFloat
    public let colorIndex: Int   // 0 = blue, 1 = violet, 2 = gold-pink
    public let createdAt: Date
    public let duration: Double = 0.68
}

public struct FloatingPopup: Identifiable, Equatable {
    public enum Style: Equatable {
        case coin(Int, Bool) // amount, isCrit
        case heart
    }
    public let id = UUID()
    public let style: Style
    public let x: CGFloat // 0...1 from left
    public let y: CGFloat // 0...1 from top
    public let createdAt: Date = Date()
}

public struct SavePayload: Codable {
    public var starCoins: Int = 35
    public var bondLevel: Int = 1
    public var bondXP: Int = 0

    public var hunger: Double = 86
    public var mood: Double = 90
    public var compute: Double = 92

    public var plots: [CropPlot] = [
        CropPlot(id: 0, crop: .catGrass, progress: 0.25)
    ]

    public var seedInventory: [CropType: Int] = [
        .fishBerry: 2
    ]
    public var snackInventory: [SnackItem: Int] = [
        .driedFish: 2,
        .icedAmericano: 1
    ]

    public var preferredAutoSeed: CropType = .catGrass
    public var autoReplantEnabled: Bool = true
    public var autoHarvestEnabled: Bool = true

    public var unlockedMemes: Set<MemeCardID> = []

    public var totalKeystrokes: Int = 0
    public var totalHarvests: Int = 0
    public var totalFeeds: Int = 0

    public var soundMuted: Bool = false
    public var typingSoundEnabled: Bool = false
    public var clickThroughLocked: Bool = false

    public var petNickname: String = "哈基米"
    public var lastSavedAt: Date = Date()

    public init() {}
}

@MainActor
public final class GameState: ObservableObject {
    // MARK: - Persisted Save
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

    // Typing Combo & Permission
    @Published public var typingCombo: Int = 0
    public var lastKeystrokeAt: Date?
    @Published public var hasInputPermission: Bool = false

    // Keyboard Starlight FX & Pot Glow
    @Published public var starlightParticles: [StarlightArcParticle] = []
    @Published public var popups: [FloatingPopup] = []
    @Published public var lastKeyGlowPoint: CGPoint?
    @Published public var lastKeyGlowKind: KeyZoneImpact.SpecialKind = .normal
    @Published public var lastKeyGlowAt: Date?
    @Published public var potGlowAt: Date?

    // Mature harvest timer for gentle auto-harvest
    public var matureSince: Date?

    // Rapid poke tracking -> Tsundere Pout!
    private var recentPokeTimestamps: [Date] = []

    private let saveFileURL: URL?
    public var onSoundEvent: ((SoundEffectKind) -> Void)?

    public init(saveFileURL: URL? = GameState.defaultSaveURL(), loadExisting: Bool = true) {
        self.saveFileURL = saveFileURL
        if loadExisting, let url = saveFileURL,
           let data = try? Data(contentsOf: url),
           var decoded = try? JSONDecoder().decode(SavePayload.self, from: data) {
            if decoded.plots.isEmpty {
                decoded.plots = [CropPlot(id: 0, crop: .catGrass, progress: 0.0)]
            } else if decoded.plots.count > 1 {
                decoded.plots = [decoded.plots[0]]
            }
            self.save = decoded
            applyOfflineCatchUp(since: decoded.lastSavedAt)
        } else {
            self.save = SavePayload()
        }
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

    private func applyOfflineCatchUp(since previousDate: Date) {
        let elapsed = min(max(Date().timeIntervalSince(previousDate), 0), 7200)
        guard elapsed > 5 else { return }
        if let crop = activePlot.crop, activePlot.progress < 1.0 {
            let delta = elapsed / crop.passiveDurationSeconds
            save.plots[0].progress = min(1.0, save.plots[0].progress + delta)
        }
        save.hunger = max(35, save.hunger - elapsed * 0.003)
    }

    // MARK: - Single Desk Pot Accessor

    public var activePlot: CropPlot {
        get {
            if save.plots.isEmpty {
                return CropPlot(id: 0, crop: .catGrass, progress: 0)
            }
            return save.plots[0]
        }
        set {
            if save.plots.isEmpty {
                save.plots = [newValue]
            } else {
                save.plots[0] = newValue
            }
        }
    }

    public var xpForNextLevel: Int {
        save.bondLevel * 55
    }

    public func addBondXP(_ amount: Int) {
        save.bondXP += amount
        while save.bondXP >= xpForNextLevel {
            save.bondXP -= xpForNextLevel
            save.bondLevel += 1
            triggerSpringImpulse(scaleX: 1.06, scaleY: 0.94)
            say("升级到 Lv.\(save.bondLevel) 啦，解锁新花种咯喵~", mood: .proud, duration: 4.2)
            onSoundEvent?(.levelUp)
        }
    }

    public func unlockMeme(_ card: MemeCardID) {
        guard !save.unlockedMemes.contains(card) else { return }
        save.unlockedMemes.insert(card)
        persistSave()
    }

    // MARK: - Speech & Spring Physics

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

    // MARK: - Petting & Poking

    public func handlePetClickOrPoke() {
        let now = Date()
        recentPokeTimestamps = recentPokeTimestamps.filter { now.timeIntervalSince($0) < 1.8 }
        recentPokeTimestamps.append(now)

        if recentPokeTimestamps.count >= 4 {
            recentPokeTimestamps.removeAll()
            triggerSpringImpulse(scaleX: 0.96, scaleY: 1.05)
            onSoundEvent?(.hiss)
            say(DialogueBank.randomLine(for: .hiss), mood: .hiss, duration: 3.6)
            unlockMeme(.hissWarning)
        } else {
            triggerSpringImpulse(scaleX: 1.04, scaleY: 0.96)
            save.mood = min(100, save.mood + 4)
            popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.24))
            onSoundEvent?(.purr)
            let targetMood: HakimiMood = Bool.random() ? .happy : .proud
            say(DialogueBank.randomLine(for: targetMood), mood: targetMood, duration: 3.0)
        }
    }

    // MARK: - Planting, Harvesting & Feeding

    public func selectAndPlantCrop(_ crop: CropType) -> Bool {
        guard save.bondLevel >= crop.unlockLevel else { return false }
        if crop != .catGrass {
            if save.seedInventory[crop, default: 0] <= 0 {
                guard save.starCoins >= crop.seedCost else { return false }
                save.starCoins -= crop.seedCost
                save.seedInventory[crop, default: 0] += 1
            }
        }
        save.preferredAutoSeed = crop
        if activePlot.isEmpty || (activePlot.crop == .catGrass && activePlot.progress < 0.15 && crop != .catGrass) {
            if crop != .catGrass {
                save.seedInventory[crop, default: 0] = max(0, save.seedInventory[crop, default: 0] - 1)
            }
            activePlot = CropPlot(id: 0, crop: crop, progress: 0.02)
        }
        onSoundEvent?(.pop)
        persistSave()
        return true
    }

    public func harvestActivePot() {
        guard let crop = activePlot.crop, activePlot.isMature else { return }
        matureSince = nil
        activePlot.crop = nil
        activePlot.progress = 0.0

        let isCrit = save.mood >= 80 && Double.random(in: 0...1) < 0.22
        let earned = isCrit ? crop.sellPrice * 2 : crop.sellPrice

        save.starCoins += earned
        save.totalHarvests += 1
        addBondXP(crop.bondXP)

        popups.append(FloatingPopup(style: .coin(earned, isCrit), x: 0.86, y: 0.66))
        triggerSpringImpulse(scaleX: 1.05, scaleY: 0.95)
        onSoundEvent?(isCrit ? .levelUp : .coin)

        if save.totalHarvests == 1 {
            unlockMeme(.youngHakimi)
        }
        if isCrit {
            unlockMeme(.champagneEarly)
            say("双倍收成 +\(earned) ✦！谁弱还不好说呢~", mood: .proud, duration: 3.2)
        }

        if save.autoReplantEnabled {
            autoReplantActivePot()
        }
        persistSave()
    }

    public func autoReplantActivePot() {
        guard activePlot.isEmpty else { return }
        let preferred = save.preferredAutoSeed
        if preferred != .catGrass {
            if save.seedInventory[preferred, default: 0] > 0 {
                save.seedInventory[preferred, default: 0] -= 1
                activePlot = CropPlot(id: 0, crop: preferred, progress: 0.02)
                return
            } else if save.starCoins >= preferred.seedCost {
                save.starCoins -= preferred.seedCost
                activePlot = CropPlot(id: 0, crop: preferred, progress: 0.02)
                return
            }
        }
        activePlot = CropPlot(id: 0, crop: .catGrass, progress: 0.02)
    }

    public func buyOrFeedSnack(_ snack: SnackItem) -> Bool {
        if save.snackInventory[snack, default: 0] > 0 {
            save.snackInventory[snack, default: 0] -= 1
        } else {
            guard save.starCoins >= snack.cost else { return false }
            save.starCoins -= snack.cost
        }

        save.hunger = min(100, save.hunger + snack.hungerDelta)
        save.mood = min(100, save.mood + snack.moodDelta)
        save.compute = min(100, save.compute + snack.computeDelta)
        save.totalFeeds += 1
        addBondXP(8)

        triggerSpringImpulse(scaleX: 1.05, scaleY: 0.95)
        popups.append(FloatingPopup(style: .heart, x: 0.50, y: 0.24))
        onSoundEvent?(.meow)
        say(DialogueBank.randomLine(for: .eating), mood: .happy, duration: 3.2)

        if save.totalFeeds >= 5 {
            unlockMeme(.topEater)
        }
        persistSave()
        return true
    }
}
