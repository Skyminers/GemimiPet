import XCTest
@testable import GemimiPet

@MainActor
final class OrderAndWorkshopTests: XCTestCase {

    private func makeIsolatedState() -> (GameState, URL) {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("gemimi_order_test_\(UUID().uuidString).json")
        let state = GameState(saveFileURL: tempURL, loadExisting: false)
        return (state, tempURL)
    }

    func testHarvestIntoBarnCritAndOverflowAutoSell() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        state.save.autoReplantEnabled = false
        state.save.starCoins = 0
        state.save.cropBarn.removeAll()

        // 1. Normal harvest: +1 fruit in Barn + harvestDewCoins
        state.activePlot = CropPlot(id: 0, crop: .fishBerry, progress: 1.0)
        state.harvestActivePot(forceCrit: false)
        XCTAssertEqual(state.save.cropBarn[.fishBerry], 1)
        XCTAssertEqual(state.save.starCoins, CropType.fishBerry.harvestDewCoins)

        // 2. Forced Crit harvest: +2 fruits in Barn + 2x harvestDewCoins
        state.activePlot = CropPlot(id: 0, crop: .cyberCatnip, progress: 1.0)
        state.harvestActivePot(forceCrit: true)
        XCTAssertEqual(state.save.cropBarn[.cyberCatnip], 2)
        XCTAssertEqual(
            state.save.starCoins,
            CropType.fishBerry.harvestDewCoins + CropType.cyberCatnip.harvestDewCoins * 2
        )

        // 3. Fill Barn to capacity (18) -> next harvest must auto-sell overflow at full sellPrice!
        state.save.cropBarn = [.catGrass: state.barnCapacity]
        let coinsBeforeOverflow = state.save.starCoins
        state.activePlot = CropPlot(id: 0, crop: .goldenBean, progress: 1.0)
        state.harvestActivePot(forceCrit: false)

        XCTAssertEqual(state.totalBarnCount, state.barnCapacity, "Barn must not exceed capacity")
        XCTAssertEqual(
            state.save.starCoins - coinsBeforeOverflow,
            CropType.goldenBean.sellPrice,
            "Overflow harvest must award harvestDewCoins + retailPrice == full sellPrice"
        )
    }

    func testVisitorOrderGenerationRespectsBondLevelAndFulfillment() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        // Verify generated orders across bond levels 1...5 never ask for locked crops
        for level in 1...5 {
            for _ in 0..<15 {
                let order = VisitorOrderGenerator.generate(
                    bondLevel: level,
                    rank: .cornerStall,
                    chimeLevel: 0
                )
                for req in order.requirements {
                    XCTAssertLessThanOrEqual(
                        req.crop.unlockLevel,
                        level,
                        "Order at Lv.\(level) must not require \(req.crop) (Lv.\(req.crop.unlockLevel))"
                    )
                }
            }
        }

        // Construct a deterministic VIP order with bonus snack and verify fulfillment
        let customOrder = VisitorOrder(
            visitorName: "熬夜程序员",
            visitorIcon: "crown.fill",
            note: "求提神薄荷！",
            requirements: [
                OrderRequirement(crop: .cyberCatnip, count: 1),
                OrderRequirement(crop: .catGrass, count: 2)
            ],
            rewardCoins: 96,
            rewardReputation: 65,
            bonusSnack: .icedAmericano,
            isVIP: true
        )
        state.save.activeOrders = [customOrder]
        state.ensureOrdersPopulated()
        XCTAssertEqual(state.save.activeOrders.count, GameState.orderSlotCount)

        // Insufficient Barn stock -> cannot fulfill
        state.save.cropBarn = [.cyberCatnip: 1, .catGrass: 1]
        XCTAssertFalse(state.fulfillOrder(customOrder.id))

        // Stock exact crops -> fulfillment succeeds, deducts stock, awards coins + reputation + snack, and promotes ShopRank!
        state.save.cropBarn = [.cyberCatnip: 1, .catGrass: 2]
        state.save.starCoins = 10
        state.save.snackInventory[.icedAmericano] = 0

        XCTAssertTrue(state.fulfillOrder(customOrder.id))
        XCTAssertEqual(state.save.starCoins, 10 + 96)
        XCTAssertEqual(state.save.shopReputation, 65)
        XCTAssertEqual(state.currentShopRank, .starlightStand, "65 reputation should promote shop to 星光花铺")
        XCTAssertEqual(state.save.snackInventory[.icedAmericano], 1)
        XCTAssertEqual(state.save.cropBarn[.cyberCatnip, default: 0], 0)
        XCTAssertEqual(state.save.cropBarn[.catGrass, default: 0], 0)
        XCTAssertEqual(state.save.activeOrders.count, GameState.orderSlotCount, "Fulfilled slot must replenish immediately")
        XCTAssertNotEqual(state.save.activeOrders[0].id, customOrder.id)
    }

    func testSmartOrderPlantingRotatesMissingCropsThenReverts() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        state.save.bondLevel = 4
        state.save.starCoins = 200
        state.save.preferredAutoSeed = .auroraMelon
        state.save.smartOrderPlanting = true
        state.save.cropBarn.removeAll()

        let order = VisitorOrder(
            visitorName: "橘猫学长",
            visitorIcon: "cat.fill",
            note: "下午茶订单",
            requirements: [
                OrderRequirement(crop: .fishBerry, count: 1),
                OrderRequirement(crop: .catGrass, count: 1)
            ],
            rewardCoins: 45,
            rewardReputation: 15
        )
        state.save.activeOrders = [order]

        // 1. Missing `.fishBerry` first -> Smart Queue plants `.fishBerry` instead of `.auroraMelon`!
        state.activePlot = CropPlot(id: 0, crop: nil, progress: 0)
        state.autoReplantActivePot()
        XCTAssertEqual(state.activePlot.crop, .fishBerry)

        // 2. Stock `.fishBerry = 1`, still missing `.catGrass = 1` -> Smart Queue plants `.catGrass`!
        state.save.cropBarn[.fishBerry] = 1
        state.activePlot = CropPlot(id: 0, crop: nil, progress: 0)
        state.autoReplantActivePot()
        XCTAssertEqual(state.activePlot.crop, .catGrass)

        // 3. Stock `.catGrass = 1` as well (order 100% stocked) -> Smart Queue seamlessly reverts to `preferredAutoSeed` (`.auroraMelon`)!
        state.save.cropBarn[.catGrass] = 1
        state.activePlot = CropPlot(id: 0, crop: nil, progress: 0)
        state.autoReplantActivePot()
        XCTAssertEqual(state.activePlot.crop, .auroraMelon)
    }

    func testSellSurplusBarnCropsPreservesOrderReservedStock() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        state.save.starCoins = 0
        state.save.activeOrders = [
            VisitorOrder(
                visitorName: "测试访客",
                visitorIcon: "cat.fill",
                note: "保留定额",
                requirements: [OrderRequirement(crop: .catGrass, count: 3)],
                rewardCoins: 30,
                rewardReputation: 12
            )
        ]
        state.save.cropBarn = [.catGrass: 5, .fishBerry: 2]

        // Should sell 2 surplus catGrass (2 * 6 = 12) + 2 surplus fishBerry (2 * 15 = 30) = 42, keeping 3 catGrass!
        let earned = state.sellSurplusBarnCrops()
        XCTAssertEqual(earned, 2 * CropType.catGrass.retailPrice + 2 * CropType.fishBerry.retailPrice)
        XCTAssertEqual(state.save.cropBarn[.catGrass], 3, "Must preserve crops reserved by active orders")
        XCTAssertNil(state.save.cropBarn[.fishBerry])
    }

    func testCraftBrewBuffAcceleratesGrowthBoostsOrderPayoutAndExpires() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        let brain = GardenerBrain(state: state)
        state.save.cropBarn = [.cyberCatnip: 1, .fishBerry: 1, .catGrass: 2]
        state.save.hunger = 50

        let order = VisitorOrder(
            visitorName: "甜品师",
            visitorIcon: "birthday.cake.fill",
            note: "收草",
            requirements: [OrderRequirement(crop: .catGrass, count: 2)],
            rewardCoins: 50,
            rewardReputation: 14
        )
        state.save.activeOrders = [order]

        let baseSpeed = state.currentGrowthMultiplier()
        XCTAssertEqual(baseSpeed, 1.0, accuracy: 0.001)

        // Brew Mint Aurora Latte (+50% speed, +20% order payout)
        XCTAssertTrue(state.brewSpecialtyDrink(.mintAuroraLatte))
        XCTAssertNil(state.save.cropBarn[.cyberCatnip])
        XCTAssertNil(state.save.cropBarn[.fishBerry])
        XCTAssertGreaterThan(state.save.hunger, 50)
        XCTAssertEqual(state.currentGrowthMultiplier(), 1.50, accuracy: 0.001)
        XCTAssertEqual(state.displayedOrderPayout(for: order), 60, "50 * 1.20 = 60")

        // Fulfill order while buff is active -> receives boosted 60 coins!
        state.save.starCoins = 0
        XCTAssertTrue(state.fulfillOrder(order.id))
        XCTAssertEqual(state.save.starCoins, 60)

        // Expire buff and step GardenerBrain -> multiplier returns to 1.0
        state.save.activeBrewBuff?.expiresAt = Date().addingTimeInterval(-1)
        brain.step(dt: 0.2)
        XCTAssertNil(state.save.activeBrewBuff)
        XCTAssertEqual(state.currentGrowthMultiplier(), 1.0, accuracy: 0.001)
    }

    func testWorkshopUpgradesScaleCapacityAndRespectMaxLevel() {
        let (state, url) = makeIsolatedState()
        defer { try? FileManager.default.removeItem(at: url) }

        state.save.starCoins = 5_000
        XCTAssertEqual(state.barnCapacity, 18)

        for expectedLevel in 1...WorkshopUpgradeTrack.maxLevel {
            XCTAssertTrue(state.upgradeWorkshop(.barnExpansion))
            XCTAssertEqual(state.save.barnLevel, expectedLevel)
        }
        XCTAssertEqual(state.barnCapacity, 90)
        // Upgrading past maxLevel (4) must return false
        XCTAssertFalse(state.upgradeWorkshop(.barnExpansion))

        // Upgrade pot twice -> total upgrade levels = 4 + 2 = 6 -> unlocks `.masterGardener`!
        XCTAssertTrue(state.upgradeWorkshop(.starlightPot))
        XCTAssertTrue(state.upgradeWorkshop(.starlightPot))
        XCTAssertTrue(state.save.unlockedMemes.contains(.masterGardener))
        XCTAssertEqual(state.currentGrowthMultiplier(), 1.24, accuracy: 0.001)
    }
}
