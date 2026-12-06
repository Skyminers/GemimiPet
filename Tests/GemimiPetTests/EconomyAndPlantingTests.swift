import XCTest
@testable import GemimiPet

@MainActor
final class EconomyAndPlantingTests: XCTestCase {

    private func makeIsolatedState() -> (GameState, URL) {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_econ_test_\(UUID().uuidString).json")
        let state = GameState(saveFileURL: tempURL, loadExisting: false)
        return (state, tempURL)
    }

    func testCropUnlockLevelAndCoinGuards() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        state.save.bondLevel = 1
        state.save.starCoins = 500
        state.save.seedInventory.removeAll()

        // Locked crop (`auroraMelon` requires Lv.4) must be rejected even with plenty of coins
        XCTAssertFalse(state.selectAndPlantCrop(.auroraMelon))
        XCTAssertEqual(state.save.starCoins, 500)
        XCTAssertEqual(state.save.preferredAutoSeed, .catGrass)

        // Unlock Lv.5, but set coins below `goldenBean` cost (70)
        state.save.bondLevel = 5
        state.save.starCoins = 20
        XCTAssertFalse(state.selectAndPlantCrop(.goldenBean))
        XCTAssertEqual(state.save.starCoins, 20)

        // Give enough coins -> succeeds, deducts 70, and sets preferredAutoSeed
        state.save.starCoins = 100
        state.activePlot = CropPlot(id: 0, crop: .catGrass, progress: 0.05)
        XCTAssertTrue(state.selectAndPlantCrop(.goldenBean))
        XCTAssertEqual(state.save.starCoins, 30)
        XCTAssertEqual(state.save.preferredAutoSeed, .goldenBean)
        XCTAssertEqual(state.activePlot.crop, .goldenBean, "Freshly sown catGrass (<15%) should swap immediately")
    }

    func testSelectingSeedPreservesNearlyMaturePotUntilHarvest() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        state.save.bondLevel = 3
        state.save.starCoins = 100
        state.save.seedInventory = [.cyberCatnip: 1]
        // Pot is already 80% grown -> switching preferred seed should NOT wipe current progress!
        state.activePlot = CropPlot(id: 0, crop: .catGrass, progress: 0.80)

        XCTAssertTrue(state.selectAndPlantCrop(.cyberCatnip))
        XCTAssertEqual(state.activePlot.crop, .catGrass, "80% grown pot must not be uprooted")
        XCTAssertEqual(state.activePlot.progress, 0.80, accuracy: 0.001)
        XCTAssertEqual(state.save.seedInventory[.cyberCatnip], 1, "Seed stays in bag until actual replant")

        // Now finish maturing and harvest -> auto-replant should plant `.cyberCatnip` from bag!
        state.activePlot.progress = 1.0
        state.harvestActivePot()
        XCTAssertEqual(state.activePlot.crop, .cyberCatnip)
        XCTAssertEqual(state.save.seedInventory[.cyberCatnip], 0)
    }

    func testAutoReplantFallbackChainNeverSoftLocks() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        state.save.bondLevel = 2
        state.save.preferredAutoSeed = .fishBerry // seedCost = 6
        state.save.seedInventory = [.fishBerry: 1]
        state.save.starCoins = 10
        state.activePlot = CropPlot(id: 0, crop: nil, progress: 0)

        // Step 1: Uses inventory first without spending coins
        state.autoReplantActivePot()
        XCTAssertEqual(state.activePlot.crop, .fishBerry)
        XCTAssertEqual(state.save.seedInventory[.fishBerry], 0)
        XCTAssertEqual(state.save.starCoins, 10)

        // Step 2: Inventory is 0, but coins (10) >= cost (6) -> auto-buys seed
        state.activePlot = CropPlot(id: 0, crop: nil, progress: 0)
        state.autoReplantActivePot()
        XCTAssertEqual(state.activePlot.crop, .fishBerry)
        XCTAssertEqual(state.save.starCoins, 4)

        // Step 3: Inventory is 0 AND coins (4) < cost (6) -> falls back to free `.catGrass`!
        state.activePlot = CropPlot(id: 0, crop: nil, progress: 0)
        state.autoReplantActivePot()
        XCTAssertEqual(state.activePlot.crop, .catGrass)
        XCTAssertEqual(state.save.starCoins, 4)
    }

    func testSnackInventoryPriorityStatClampingAndTopEaterUnlock() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        state.save.starCoins = 25
        state.save.hunger = 90
        state.save.mood = 95
        state.save.snackInventory = [.driedFish: 2] // cost = 12

        // First 2 feeds consume inventory without spending coins, clamping stats to <= 100
        XCTAssertTrue(state.buyOrFeedSnack(.driedFish))
        XCTAssertEqual(state.save.starCoins, 25)
        XCTAssertEqual(state.save.hunger, 100.0, accuracy: 0.001)
        XCTAssertEqual(state.save.mood, 100.0, accuracy: 0.001)

        XCTAssertTrue(state.buyOrFeedSnack(.driedFish))
        XCTAssertEqual(state.save.snackInventory[.driedFish], 0)
        XCTAssertEqual(state.save.starCoins, 25)

        // Next 2 feeds buy with coins (25 -> 13 -> 1)
        XCTAssertTrue(state.buyOrFeedSnack(.driedFish))
        XCTAssertEqual(state.save.starCoins, 13)
        XCTAssertTrue(state.buyOrFeedSnack(.driedFish))
        XCTAssertEqual(state.save.starCoins, 1)

        // 5th attempt with 1 coin (< 12) must fail
        XCTAssertFalse(state.buyOrFeedSnack(.driedFish))
        XCTAssertFalse(state.save.unlockedMemes.contains(.topEater))

        // Give coins for 5th feed -> unlocks `.topEater`!
        state.save.starCoins = 20
        XCTAssertTrue(state.buyOrFeedSnack(.driedFish))
        XCTAssertEqual(state.save.totalFeeds, 5)
        XCTAssertTrue(state.save.unlockedMemes.contains(.topEater))
    }

    func testMultiLevelBondXPOverflow() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        state.save.bondLevel = 1
        state.save.bondXP = 0
        // Lv.1 -> Lv.2 needs 55 XP; Lv.2 -> Lv.3 needs 110 XP (total 165 XP)
        state.addBondXP(200)

        XCTAssertEqual(state.save.bondLevel, 3)
        XCTAssertEqual(state.save.bondXP, 35)
    }
}
