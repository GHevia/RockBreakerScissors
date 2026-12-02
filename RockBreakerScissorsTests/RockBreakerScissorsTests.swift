import CoreGraphics
import SpriteKit
import XCTest
@testable import RockBreakerScissors

@MainActor
final class RockBreakerScissorsTests: XCTestCase {
    private func withModel(_ body: (GameViewModel, UserDefaults) -> Void) {
        let suite = "RockBreakerScissorsTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        body(GameViewModel(defaults: defaults), defaults)
    }

    func testCampaignProgression() {
        let levels = LevelLibrary.allLevels
        XCTAssertEqual(levels.map(\.levelNumber), Array(1...100))
        for level in levels {
            XCTAssertGreaterThan(level.startingAmmo, 0)
            XCTAssertGreaterThan(level.launchSpeed, 0)
            XCTAssertFalse(level.initialObjects.isEmpty)
            for object in level.initialObjects {
                XCTAssertTrue((0...1).contains(object.xPercent))
                XCTAssertTrue((0...1).contains(object.yPercent))
                XCTAssertGreaterThan(object.radius, 0)
            }
        }
        for level in levels.dropFirst(5) {
            XCTAssertFalse(level.initialObjects.allSatisfy { $0.type == .scissors }, "Level \(level.levelNumber)")
        }
        XCTAssertTrue(levels.prefix(10).allSatisfy(\.isTutorial))
        XCTAssertTrue(levels.dropFirst(10).allSatisfy { !$0.isTutorial })
        XCTAssertTrue(levels.prefix(5).allSatisfy(\.allowsScissorsWithAmmo))
        XCTAssertTrue(levels.dropFirst(5).allSatisfy { !$0.allowsScissorsWithAmmo })
        for level in levels.prefix(3) {
            XCTAssertFalse(level.initialObjects.contains { $0.type == .paper })
        }
        for level in levels[10..<15] {
            XCTAssertLessThanOrEqual(level.launchSpeed, 120)
            XCTAssertLessThanOrEqual(level.initialObjects.count, 4)
            XCTAssertGreaterThanOrEqual(level.startingAmmo, 8)
            XCTAssertTrue(level.walls.isEmpty)
        }
        for level in levels[10..<35] {
            XCTAssertFalse(level.initialObjects.contains { $0.type == .rock })
        }
        for level in levels[10..<45] { XCTAssertTrue(level.walls.isEmpty) }
        for level in levels[10..<65] {
            for object in level.initialObjects where object.velocity.length > 0 {
                XCTAssertEqual(object.velocity.length, level.launchSpeed, accuracy: 0.001)
            }
        }
        for number in stride(from: 16, through: 96, by: 10) {
            XCTAssertNotNil(levels[number - 1].introMessage)
        }
        XCTAssertTrue(levels[35].initialObjects.contains { $0.type == .rock })
        XCTAssertFalse(levels[45].walls.isEmpty)
        XCTAssertTrue(levels[55].initialObjects.allSatisfy { $0.velocity.length == 0 })
    }

    func testSelectingEveryLessonShowsItsOwnTextWithExistingProgress() {
        withModel { model, defaults in
            model.highestUnlockedLevel = 100
            // Old completion flags must never suppress an explicitly selected lesson.
            defaults.set(31, forKey: "completedTutorialLevels")
            for index in 0..<10 {
                model.selectLevel(index)
                XCTAssertTrue(model.showTutorial)
                XCTAssertEqual(model.levelTitle, "Lesson \(index + 1)")
                XCTAssertEqual(model.currentTutorialMessage, model.tutorialMessages.first)
                while model.showTutorial { model.advanceTutorial() }
                model.restartLevel()
                XCTAssertFalse(model.showTutorial)
                model.showInstructions()
                XCTAssertEqual(model.currentTutorialMessage, model.tutorialMessages.first)
                model.goToMenu()
            }
            let reopened = GameViewModel(defaults: defaults)
            reopened.selectLevel(0)
            XCTAssertTrue(reopened.showTutorial)
            reopened.startGame(at: 99)
            XCTAssertEqual(reopened.levelTitle, "Level 100")
            XCTAssertEqual(reopened.currentTutorialMessage, LevelLibrary.level100.introMessage)
            XCTAssertFalse(reopened.currentTutorialMessage?.contains("Tap a target") ?? true)
        }
    }

    func testLessonMessagesRemainUntilAcknowledged() {
        withModel { model, _ in
            model.startGame(at: 0)
            let first = model.currentTutorialMessage
            XCTAssertTrue(model.showTutorial)
            XCTAssertEqual(model.currentTutorialMessage, first)
            model.advanceTutorial()
            XCTAssertTrue(model.showTutorial)
            XCTAssertNotEqual(model.currentTutorialMessage, first)
            model.advanceTutorial()
            XCTAssertFalse(model.showTutorial)
            model.restartLevel()
            XCTAssertFalse(model.showTutorial)
            model.showInstructions()
            model.skipTutorial()
            XCTAssertFalse(model.showTutorial)
        }
    }

    func testFinalLessonLeadsToFirstRegularLevel() {
        withModel { model, _ in
            model.highestUnlockedLevel = 10
            model.selectLevel(9)
            XCTAssertEqual(model.levelTitle, "Lesson 10")
            XCTAssertTrue(model.currentLevel.isTutorial)
            XCTAssertTrue(model.showTutorial)
            model.skipTutorial()
            model.completeLevel(finalObjectType: .rock)
            XCTAssertEqual(model.highestUnlockedLevel, 11)
            model.goToNextLevel()
            XCTAssertEqual(model.levelTitle, "Level 11")
            XCTAssertFalse(model.currentLevel.isTutorial)
            XCTAssertFalse(model.currentLevel.allowsScissorsWithAmmo)
            XCTAssertTrue(model.showTutorial)
        }
    }

    func testContinueRemembersAcknowledgedLessonButSelectionCanReplayIt() {
        withModel { model, defaults in
            model.startGame(at: 0)
            model.skipTutorial()
            model.goToMenu()
            let reopened = GameViewModel(defaults: defaults)
            reopened.startGame(at: reopened.continueLevelIndex)
            XCTAssertFalse(reopened.showTutorial)
            reopened.selectLevel(0)
            XCTAssertTrue(reopened.showTutorial)
            reopened.skipTutorial()
            reopened.resetProgress()
            reopened.startGame(at: 0)
            XCTAssertTrue(reopened.showTutorial)
        }
    }

    func testCampaignCompletionAndRandomModeDoNotShareProgress() {
        withModel { model, defaults in
            model.highestUnlockedLevel = 100
            model.selectLevel(99)
            model.skipTutorial()
            model.completeLevel(finalObjectType: .rock)
            XCTAssertTrue(model.isCampaignVictory)
            XCTAssertTrue(model.campaignCompleted)
            XCTAssertTrue(GameViewModel(defaults: defaults).campaignCompleted)
            model.startRandomGame()
            XCTAssertTrue(model.isRandomMode)
            XCTAssertFalse(model.showTutorial)
            XCTAssertFalse(model.hasNextLevel)
            let original = model.currentLevel.initialObjects.map(\.xPercent)
            model.useAmmo()
            model.restartLevel()
            XCTAssertEqual(model.currentLevel.initialObjects.map(\.xPercent), original)
            XCTAssertEqual(model.ammoRemaining, model.currentLevel.startingAmmo)
            model.skipRandomLevel()
            XCTAssertEqual(model.randomRound, 2)
            model.completeLevel(finalObjectType: .rock)
            XCTAssertFalse(model.isCampaignVictory)
            XCTAssertEqual(model.highestUnlockedLevel, 100)
            model.selectLevel(0)
            XCTAssertFalse(model.isRandomMode)
            XCTAssertTrue(model.showTutorial)
            model.resetProgress()
            XCTAssertFalse(model.campaignCompleted)
            XCTAssertEqual(model.highestUnlockedLevel, 1)
        }
        withModel { model, _ in
            model.startRandomGame()
            model.completeLevel(finalObjectType: .rock)
            XCTAssertEqual(model.highestUnlockedLevel, 1)
            XCTAssertFalse(model.campaignCompleted)
            model.goToNextLevel()
            XCTAssertTrue(model.isRandomMode)
            XCTAssertEqual(model.randomRound, 2)
        }
    }

    func testRandomLayoutsHaveBothTypesAndNoStartupOverlaps() {
        var generator = SeededGenerator(state: 42)
        var counts = Set<Int>()
        var firstPositions = Set<CGFloat>()
        for _ in 0..<300 {
            let level = LevelLibrary.randomLevel(using: &generator)
            XCTAssertTrue((3...8).contains(level.initialObjects.count))
            XCTAssertTrue(level.initialObjects.contains { $0.type == .paper })
            XCTAssertTrue(level.initialObjects.contains { $0.type == .scissors })
            XCTAssertTrue(level.initialObjects.allSatisfy { (90...200.001).contains($0.velocity.length) })
            XCTAssertTrue(level.walls.isEmpty)
            counts.insert(level.initialObjects.count)
            firstPositions.insert(level.initialObjects[0].xPercent)
            assertClearLayout(level, size: CGSize(width: 320, height: 568))
        }
        XCTAssertEqual(counts.count, 6)
        XCTAssertGreaterThan(firstPositions.count, 250)
    }

    func testCampaignLayoutsDoNotStartOverlappingObjectsOrWalls() {
        for level in LevelLibrary.allLevels {
            for size in [CGSize(width: 320, height: 400), CGSize(width: 320, height: 568), CGSize(width: 390, height: 600), CGSize(width: 768, height: 900)] {
                assertClearLayout(level, size: size)
            }
        }
    }

    private func assertClearLayout(_ level: LevelDefinition, size: CGSize) {
        let width = size.width - 48, height = size.height - 72
        for (i, object) in level.initialObjects.enumerated() {
            let point = CGPoint(x: 24 + object.xPercent * width, y: 48 + object.yPercent * height)
            let radius = object.radius * 0.8
            XCTAssertGreaterThanOrEqual(point.x - radius, 24)
            XCTAssertLessThanOrEqual(point.x + radius, size.width - 24)
            XCTAssertGreaterThanOrEqual(point.y - radius, 48)
            XCTAssertLessThanOrEqual(point.y + radius, size.height - 24)
            for other in level.initialObjects.dropFirst(i + 1) {
                let dx = (object.xPercent - other.xPercent) * width
                let dy = (object.yPercent - other.yPercent) * height
                XCTAssertGreaterThan(hypot(dx, dy), (object.radius + other.radius) * 0.8, "Level \(level.levelNumber)")
            }
            for wall in level.walls {
                let wallWidth = max(8, wall.widthPercent * width)
                let wallHeight = max(8, wall.heightPercent * height)
                let expanded = CGRect(x: 24 + wall.xPercent * width - wallWidth / 2,
                                      y: 48 + wall.yPercent * height - wallHeight / 2,
                                      width: wallWidth, height: wallHeight).insetBy(dx: -radius, dy: -radius)
                XCTAssertFalse(expanded.contains(point), "Level \(level.levelNumber) starts inside a wall")
            }
        }
    }

    func testTutorialPausesMovementAndFiring() {
        let scene = GameScene(size: CGSize(width: 320, height: 568))
        var shots = 0
        scene.didUseAmmo = { shots += 1 }
        scene.load(level: LevelLibrary.level3)
        let scissors = scene.children.filter { $0.name == "scissors" }
        let positions = scissors.map(\.position)
        scene.isGameplayPaused = true
        for frame in 0..<180 { scene.update(Double(frame) / 60) }
        scene.launchRock(toward: CGPoint(x: 160, y: 300))
        XCTAssertEqual(scissors.map(\.position), positions)
        XCTAssertEqual(shots, 0)
        scene.isGameplayPaused = false
        scene.launchRock(toward: CGPoint(x: 160, y: 300))
        XCTAssertEqual(shots, 1)
    }

    func testMixedRocksAndPaperDoesNotTriggerALoss() {
        let scene = GameScene(size: CGSize(width: 320, height: 568))
        let level = LevelDefinition(levelNumber: 0, startingAmmo: 8, launchSpeed: 100, launchedRockRadius: 20, initialObjects: [
            InitialObjectDefinition(type: .rock, xPercent: 0.3, yPercent: 0.5, angleDegrees: 0, speed: 0, radius: 20),
            InitialObjectDefinition(type: .paper, xPercent: 0.7, yPercent: 0.5, angleDegrees: 0, speed: 0, radius: 20)
        ])
        var lost = false
        scene.onLose = { _ in lost = true }
        scene.load(level: level)
        for frame in 0..<600 { scene.update(Double(frame) / 60) }
        XCTAssertFalse(lost)
    }

    func testScissorsOnlySetupIsSafeBeforeTheFirstShot() {
        let scene = GameScene(size: CGSize(width: 320, height: 568))
        var ammo = 1
        var lost = false
        scene.canLaunchRock = { ammo > 0 }
        scene.onLose = { _ in lost = true }
        scene.load(level: LevelLibrary.level1)
        scene.update(0)
        XCTAssertFalse(lost)
        ammo = 0
        scene.update(1.0 / 60)
        XCTAssertTrue(lost)
    }

    func testLaterLessonsRegularLevelsAndRandomRoundsLoseToAllScissorsBeforeFiring() {
        for number in [0, 6, 10, 11, 100] {
            let scene = GameScene(size: CGSize(width: 320, height: 568))
            var lostTo: ObjectType?
            scene.canLaunchRock = { true }
            scene.onLose = { lostTo = $0 }
            scene.load(level: LevelDefinition(levelNumber: number, startingAmmo: 8, launchSpeed: 100, launchedRockRadius: 20,
                                              initialObjects: LevelLibrary.level1.initialObjects))
            scene.update(0)
            XCTAssertEqual(lostTo, .scissors, "Level \(number) must lose before any shot")
        }
    }

    func testAllScissorsAfterFiringLosesEvenWithAmmoRemaining() {
        let scene = GameScene(size: CGSize(width: 320, height: 568))
        var ammo = 8
        var lostTo: ObjectType?
        scene.canLaunchRock = { ammo > 0 }
        scene.didUseAmmo = { ammo -= 1 }
        scene.onLose = { lostTo = $0 }
        scene.load(level: LevelDefinition(levelNumber: 0, startingAmmo: 8, launchSpeed: 100, launchedRockRadius: 20, initialObjects: [
            InitialObjectDefinition(type: .paper, xPercent: 0.5, yPercent: 0.08, angleDegrees: 0, speed: 0, radius: 20),
            InitialObjectDefinition(type: .scissors, xPercent: 0.5, yPercent: 0.4, angleDegrees: 0, speed: 0, radius: 20)
        ]))
        scene.launchRock(toward: CGPoint(x: 160, y: 500))
        for frame in 0..<1800 {
            scene.update(Double(frame) / 60)
            if lostTo != nil { break }
        }
        XCTAssertEqual(lostTo, .scissors)
        XCTAssertEqual(ammo, 7)
    }

    func testBalanceScoreIsSavedAndSeparateFromRockProgress() {
        withModel { model, defaults in
            model.highestUnlockedLevel = 25
            model.startBalanceGame()
            XCTAssertTrue(model.showTutorial)
            XCTAssertFalse(model.canFire)
            model.skipTutorial()
            XCTAssertTrue(model.canFire)
            for _ in 0..<20 { model.useAmmo() }
            XCTAssertTrue(model.canFire)
            model.finishBalance(at: 12.5, missing: [.paper])
            XCTAssertEqual(model.phase, .lost)
            XCTAssertEqual(model.balanceBestTime, 12.5)
            XCTAssertEqual(GameViewModel(defaults: defaults).balanceBestTime, 12.5)
            XCTAssertEqual(model.highestUnlockedLevel, 25)
            model.startBalanceGame()
            model.skipTutorial()
            model.finishBalance(at: 3, missing: [.scissors])
            XCTAssertEqual(model.balanceBestTime, 12.5)
            model.resetProgress()
            XCTAssertEqual(model.balanceBestTime, 12.5)
            model.startGame(at: 0)
            XCTAssertEqual(model.mode, .rock)
        }
    }

    func testBalanceReplaySkipsInstructionsAndReportsTheMissingType() {
        withModel { model, _ in
            model.startBalanceGame()
            XCTAssertTrue(model.showTutorial)
            model.skipTutorial()
            model.finishBalance(at: 4, missing: [.paper])
            XCTAssertEqual(model.balanceLossMessage, "Paper ran out.")
            model.restartLevel()
            XCTAssertFalse(model.showTutorial)
            XCTAssertTrue(model.canFire)
            XCTAssertTrue(model.balanceMissingTypes.isEmpty)
            model.finishBalance(at: 5, missing: [.scissors])
            XCTAssertEqual(model.balanceLossMessage, "Scissors ran out.")
            model.restartLevel()
            model.finishBalance(at: 6, missing: [.paper, .scissors])
            XCTAssertEqual(model.balanceLossMessage, "Paper and scissors ran out.")
        }
    }

    func testBalanceFiredRocksMatchTheInitialObjectSizeAndSpeed() {
        var generator = SeededGenerator(state: 17)
        let level = LevelLibrary.modeLevel(for: .balance, using: &generator)
        XCTAssertTrue(level.initialObjects.allSatisfy { $0.radius == level.launchedRockRadius })
        XCTAssertLessThan(level.launchSpeed, 80)
        XCTAssertTrue(level.initialObjects.allSatisfy { abs($0.velocity.length - level.launchSpeed) < 0.001 })
        let scene = GameScene(size: CGSize(width: 320, height: 568))
        scene.mode = .balance
        scene.canLaunchRock = { true }
        scene.load(level: level)
        scene.launchRock(toward: CGPoint(x: 160, y: 400))
        let objects = scene.children.compactMap { $0 as? SKSpriteNode }.filter { ["paper", "scissors", "rock"].contains($0.name ?? "") }
        XCTAssertEqual(objects.count, level.initialObjects.count + 1)
        XCTAssertTrue(objects.allSatisfy { $0.size == objects[0].size })
        for object in objects {
            let vx = object.userData?["vx"] as! CGFloat
            let vy = object.userData?["vy"] as! CGFloat
            XCTAssertEqual(hypot(vx, vy), level.launchSpeed, accuracy: 0.001)
        }
    }

    func testBetRecordCountsCompletedRoundsOncePersistsAndCanBeResetIndependently() {
        withModel { model, defaults in
            model.highestUnlockedLevel = 40
            model.balanceBestTime = 12
            XCTAssertEqual(model.betRecordLabel, "0/0 · 0%")
            for winner in [ObjectType.rock, .paper, .rock, .scissors, .paper] {
                model.startBetGame()
                model.chooseBet(.rock)
                for _ in 0..<3 { model.advanceCountdown() }
                model.resolveBet(winner: winner)
                model.resolveBet(winner: winner) // A duplicate callback must not count twice.
            }
            XCTAssertEqual(model.betWins, 2)
            XCTAssertEqual(model.betRounds, 5)
            XCTAssertEqual(model.betRecordLabel, "2/5 · 40%")
            let reopened = GameViewModel(defaults: defaults)
            XCTAssertEqual(reopened.betRecordLabel, "2/5 · 40%")
            model.startBetGame()
            model.chooseBet(.paper)
            model.goToMenu()
            XCTAssertEqual(model.betRounds, 5) // Abandoned rounds are excluded.
            model.resetBettingRecord()
            XCTAssertEqual(model.betRecordLabel, "0/0 · 0%")
            XCTAssertEqual(GameViewModel(defaults: defaults).betRecordLabel, "0/0 · 0%")
            XCTAssertEqual(model.highestUnlockedLevel, 40)
            XCTAssertEqual(model.balanceBestTime, 12)
        }
    }

    func testBetChoiceLocksUntilCountdownFinishesAndDoesNotUnlockCampaign() {
        withModel { model, _ in
            model.startBetGame()
            XCTAssertEqual(model.phase, .betting)
            XCTAssertFalse(model.canFire)
            model.resolveBet(winner: .rock)
            XCTAssertEqual(model.phase, .betting)
            model.chooseBet(.paper)
            model.chooseBet(.scissors)
            XCTAssertEqual(model.betChoice, .paper)
            XCTAssertEqual(model.countdown, 3)
            model.advanceCountdown()
            XCTAssertEqual(model.countdown, 2)
            model.advanceCountdown()
            XCTAssertEqual(model.countdown, 1)
            XCTAssertEqual(model.phase, .countdown)
            model.advanceCountdown()
            XCTAssertEqual(model.phase, .playing)
            XCTAssertFalse(model.canFire)
            model.resolveBet(winner: .paper)
            XCTAssertEqual(model.phase, .won)
            XCTAssertEqual(model.highestUnlockedLevel, 1)
            model.restartLevel()
            XCTAssertNil(model.betChoice)
            XCTAssertEqual(model.phase, .betting)
            model.chooseBet(.rock)
            for _ in 0..<3 { model.advanceCountdown() }
            model.resolveBet(winner: .scissors)
            XCTAssertEqual(model.phase, .lost)
            model.goToMenu()
            model.advanceCountdown()
            XCTAssertEqual(model.phase, .menu)
        }
    }

    func testModeLayoutsAreVariedAndSeparatedOnCompactArenas() {
        var generator = SeededGenerator(state: 782)
        for mode in [GameMode.balance, .bet] {
            var counts = Set<Int>()
            for _ in 0..<100 {
                let level = LevelLibrary.modeLevel(for: mode, using: &generator)
                XCTAssertTrue((mode == .bet ? 6...11 : 6...12).contains(level.initialObjects.count))
                XCTAssertTrue(level.initialObjects.allSatisfy { $0.radius == 18 })
                XCTAssertEqual(level.launchedRockRadius, 18)
                let expectedSpeed: CGFloat = mode == .balance ? 70 : 130
                for object in level.initialObjects {
                    XCTAssertEqual(object.velocity.length, expectedSpeed, accuracy: 0.001)
                }
                XCTAssertTrue(level.initialObjects.contains { $0.type == .paper })
                XCTAssertTrue(level.initialObjects.contains { $0.type == .scissors })
                XCTAssertTrue(level.initialObjects.contains { $0.type == .rock })
                counts.insert(level.initialObjects.count)
                assertClearLayout(level, size: CGSize(width: 320, height: 252))
            }
            XCTAssertGreaterThan(counts.count, 3)
        }
    }

    func testBalanceTimerExcludesPausedTimeAndEndsWhenEitherPopulationDisappears() {
        let scene = GameScene(size: CGSize(width: 320, height: 568))
        scene.mode = .balance
        var time: TimeInterval = 0
        var ended = false
        scene.onBalanceTick = { time = $0 }
        scene.onBalanceEnd = { _, missing in
            ended = true
            XCTAssertEqual(missing, [.scissors])
        }
        scene.load(level: LevelDefinition(levelNumber: 0, startingAmmo: 0, launchSpeed: 100, launchedRockRadius: 20, initialObjects: [
            InitialObjectDefinition(type: .paper, xPercent: 0.3, yPercent: 0.5, angleDegrees: 0, speed: 0, radius: 20),
            InitialObjectDefinition(type: .scissors, xPercent: 0.7, yPercent: 0.5, angleDegrees: 0, speed: 0, radius: 20)
        ]))
        for frame in 0...60 { scene.update(Double(frame) / 60) }
        XCTAssertEqual(time, 1, accuracy: 0.001)
        scene.isGameplayPaused = true
        scene.update(100)
        scene.isGameplayPaused = false
        scene.update(101)
        XCTAssertEqual(time, 1, accuracy: 0.001)
        XCTAssertFalse(ended)
        scene.children.first { $0.name == "scissors" }?.name = "rock"
        scene.update(101 + 1.0 / 60)
        XCTAssertTrue(ended)
    }

    func testFirstBetPresentationAndLaterResizesKeepObjectsInsideVisibleBoundaries() {
        var generator = SeededGenerator(state: 186)
        let scene = GameScene(size: CGSize(width: 390, height: 844))
        scene.mode = .bet
        scene.isGameplayPaused = true
        let level = LevelLibrary.modeLevel(for: .bet, using: &generator)
        scene.load(level: level)
        // Reproduce a first presentation that changes size after loading while frozen.
        for size in [CGSize(width: 320, height: 400), CGSize(width: 390, height: 600), CGSize(width: 320, height: 252)] {
            scene.size = size
            let objects = scene.children.compactMap { $0 as? SKSpriteNode }.filter { $0.name != nil }
            XCTAssertEqual(objects.count, level.initialObjects.count)
            for node in objects {
                XCTAssertGreaterThanOrEqual(node.frame.minX, 24 - 0.001)
                XCTAssertLessThanOrEqual(node.frame.maxX, size.width - 24 + 0.001)
                XCTAssertGreaterThanOrEqual(node.frame.minY, 48 - 0.001)
                XCTAssertLessThanOrEqual(node.frame.maxY, size.height - 24 + 0.001)
            }
            let edges = scene.children.compactMap { $0 as? SKShapeNode }.filter { $0.zPosition == 5 }
            XCTAssertEqual(edges.count, 4)
            let tops = edges.compactMap { $0.path?.boundingBoxOfPath.maxY }
            XCTAssertEqual(tops.max()!, size.height - 24, accuracy: 0.001)
            let positions = objects.map(\.position)
            scene.update(100)
            XCTAssertEqual(objects.map(\.position), positions)
        }
        scene.isGameplayPaused = false
        for frame in 0..<180 { scene.update(101 + Double(frame) / 60) }
        for node in scene.children.compactMap({ $0 as? SKSpriteNode }).filter({ $0.name != nil }) {
            XCTAssertLessThanOrEqual(node.frame.maxY, scene.size.height - 24 + 0.001)
        }
    }

    func testPausedBetArenaIsFrozenAndEveryUniformTypeCanWinWithoutShots() {
        for type in [ObjectType.rock, .paper, .scissors] {
            let scene = GameScene(size: CGSize(width: 320, height: 568))
            scene.mode = .bet
            scene.isGameplayPaused = true
            var winner: ObjectType?
            scene.onWin = { winner = $0 }
            scene.canLaunchRock = { true }
            scene.load(level: LevelDefinition(levelNumber: 0, startingAmmo: 8, launchSpeed: 100, launchedRockRadius: 20, initialObjects: [
                InitialObjectDefinition(type: type, xPercent: 0.3, yPercent: 0.5, angleDegrees: 0, speed: 100, radius: 20)
            ]))
            let object = scene.children.first { $0.name == type.assetName }!
            let position = object.position
            scene.update(10)
            scene.launchRock(toward: CGPoint(x: 160, y: 400))
            XCTAssertEqual(object.position, position)
            XCTAssertNil(winner)
            scene.isGameplayPaused = false
            scene.update(11)
            XCTAssertEqual(winner, type)
        }
    }

    func testRockMenuReturnsToOptionsAndOtherModesReturnToAllModes() {
        withModel { model, _ in
            model.startGame(at: 0)
            model.goToMenu()
            XCTAssertTrue(model.showingRockOptions)
            model.startRandomGame()
            model.goToMenu()
            XCTAssertTrue(model.showingRockOptions)
            model.startBalanceGame()
            model.goToMenu()
            XCTAssertFalse(model.showingRockOptions)
            model.startBetGame()
            model.goToMenu()
            XCTAssertFalse(model.showingRockOptions)
        }
    }

    func testLessonFiveAllowsAllScissorsAfterAShotAndOnReplay() {
        let scene = GameScene(size: CGSize(width: 320, height: 400))
        var ammo = 4
        var lost = false
        scene.canLaunchRock = { ammo > 0 }
        scene.didUseAmmo = { ammo -= 1 }
        scene.onLose = { _ in lost = true }
        let level = LevelDefinition(levelNumber: 5, startingAmmo: 4, launchSpeed: 120, launchedRockRadius: 22,
                                    initialObjects: LevelLibrary.level1.initialObjects)
        for _ in 0..<2 {
            scene.load(level: level)
            scene.launchRock(toward: CGPoint(x: 160, y: 300))
            // Reproduce a delivery shot becoming scissors before the next shot.
            for node in scene.children where node.name == "rock" { node.name = "scissors" }
            for frame in 0..<60 { scene.update(Double(frame) / 60) }
            XCTAssertFalse(lost)
        }
        ammo = 0
        scene.update(2)
        XCTAssertTrue(lost)
    }

    func testBetPreviewLoopsSlowlyWithoutResolvingAndResetsForCountdown() {
        let scene = GameScene(size: CGSize(width: 320, height: 400))
        scene.mode = .bet
        scene.isGameplayPaused = true
        scene.isBetPreviewing = true
        var won = false
        scene.onWin = { _ in won = true }
        let level = LevelDefinition(levelNumber: 0, startingAmmo: 0, launchSpeed: 100, launchedRockRadius: 18,
                                    initialObjects: [InitialObjectDefinition(type: .paper, xPercent: 0.2, yPercent: 0.5,
                                                                            angleDegrees: 0, speed: 100, radius: 18)])
        scene.load(level: level)
        let start = scene.children.first { $0.name == "paper" }!.position
        scene.update(0)
        scene.update(1.0 / 60)
        XCTAssertEqual(scene.children.first { $0.name == "paper" }!.position.x - start.x, 100.0 / 60 * 0.2, accuracy: 0.001)
        var resets = 0
        for frame in 2..<400 {
            scene.update(Double(frame) / 60)
            if scene.children.first(where: { $0.name == "paper" })!.position == start { resets += 1 }
        }
        XCTAssertGreaterThanOrEqual(resets, 2)
        XCTAssertFalse(won)
        scene.isBetPreviewing = false
        XCTAssertEqual(scene.children.first { $0.name == "paper" }!.position, start)
        scene.update(20) // Countdown/background remains frozen.
        XCTAssertEqual(scene.children.first { $0.name == "paper" }!.position, start)
        XCTAssertFalse(won)
        scene.isGameplayPaused = false
        scene.update(21)
        XCTAssertTrue(won)
    }

    func testScarceAmmoGiantPairAndFinalInstructions() {
        XCTAssertTrue(LevelLibrary.allLevels[75...].allSatisfy { (1...3).contains($0.startingAmmo) })
        let pair = LevelLibrary.level75
        XCTAssertEqual(pair.startingAmmo, 4)
        XCTAssertEqual(pair.initialObjects.count, 2)
        XCTAssertTrue(pair.initialObjects.allSatisfy { $0.velocity.length == 0 && $0.radius > pair.launchedRockRadius * 2 && $0.yPercent >= 0.75 })
        XCTAssertEqual(Set(pair.initialObjects.map(\.type)), Set([.paper, .scissors]))
        XCTAssertTrue(LevelLibrary.level96.introMessage!.contains("final five"))
        XCTAssertNil(LevelLibrary.level99.introMessage)
        XCTAssertEqual(LevelLibrary.level100.introMessage, "Final level.")
    }

    func testLevel83ProjectilePassesThroughTheMiddleSlot() {
        for height in [CGFloat(400), 568, 600] {
            let scene = GameScene(size: CGSize(width: 320, height: height))
            let authored = LevelLibrary.level83
            let level = LevelDefinition(levelNumber: 83, startingAmmo: authored.startingAmmo,
                                        launchSpeed: authored.launchSpeed, launchedRockRadius: authored.launchedRockRadius,
                                        initialObjects: [
                                            InitialObjectDefinition(type: .paper, xPercent: 0.1, yPercent: 0.9, angleDegrees: 0, speed: 0, radius: 14),
                                            InitialObjectDefinition(type: .scissors, xPercent: 0.9, yPercent: 0.9, angleDegrees: 0, speed: 0, radius: 14)
                                        ], walls: authored.walls)
            scene.load(level: level)
            scene.launchRock(toward: CGPoint(x: 160, y: height))
            let shot = scene.children.compactMap { $0 as? SKSpriteNode }.last { $0.name != nil }!
            for frame in 0..<Int(height * 0.2) { scene.update(Double(frame) / 60) }
            XCTAssertEqual(shot.position.x, 160, accuracy: 0.001)
            XCTAssertGreaterThan(shot.position.y - shot.size.height / 2, 48 + (height - 72) * 0.75)
        }
    }

    func testEveryCampaignLevelHasARecordedWinningSequence() {
        // Generated from level-audit.csv. Replay against the real SpriteKit scene,
        // including fully stationary puzzles solved by rock -> paper -> scissors.
        let cases = campaignWinningSequences.split(separator: "\n")
        XCTAssertEqual(cases.count, 400)
        for line in cases {
            autoreleasepool {
                let fields = line.split(separator: ",", omittingEmptySubsequences: false)
                let number = Int(fields[0])!
                let width = CGFloat(Double(fields[1])!), height = CGFloat(Double(fields[2])!)
                let level = LevelLibrary.allLevels[number - 1]
                let scene = GameScene(size: CGSize(width: width, height: height))
                var ammo = level.startingAmmo
                var won = false, lost = false
                scene.canLaunchRock = { ammo > 0 }
                scene.didUseAmmo = { ammo -= 1 }
                scene.onWin = { _ in won = true }
                scene.onLose = { _ in lost = true }
                scene.load(level: level)
                let shots = fields[3].split(separator: ";").map { $0.split(separator: ":") }
                var nextShot = 0
                for frame in 0..<7200 {
                    if nextShot < shots.count, Int(shots[nextShot][0]) == frame {
                        let shot = shots[nextShot]
                        scene.launchRock(toward: CGPoint(x: width * CGFloat(Double(shot[1])!), y: height * CGFloat(Double(shot[2])!)))
                        nextShot += 1
                    }
                    scene.update(Double(frame) / 60)
                    if won || lost { break }
                }
                XCTAssertTrue(won, "Level \(number), \(width)x\(height)")
                XCTAssertFalse(lost)
                XCTAssertGreaterThanOrEqual(ammo, 0)
            }
        }
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

// BEGIN GENERATED WINNING SEQUENCES
private let campaignWinningSequences = """
1,320,400,30:0.87786045425500192:0.85953441682089915;42:0.21737458030695259:0.89942430927916406;54:0.29942762198660861:0.53794843569756556;66:0.41481216259802639:0.70184762426822833;78:0.83100969525555679:0.80778655100690444;90:0.3580878699474474:0.61472889771944184;102:0.45702419929098886:0.43774633214968955;114:0.52615456948541439:0.84837721353449869;
1,320,568,30:0.87786045425500192:0.85953441682089915;42:0.21737458030695259:0.89942430927916406;54:0.29942762198660861:0.53794843569756556;66:0.41481216259802639:0.70184762426822822;78:0.83100969525555679:0.80778655100690444;90:0.3580878699474474:0.61472889771944184;102:0.45702419929098886:0.43774633214968961;114:0.52615456948541439:0.84837721353449869;
1,390,600,30:0.87786045425500181:0.85953441682089915;42:0.21737458030695256:0.89942430927916406;54:0.29942762198660861:0.53794843569756556;66:0.41481216259802639:0.70184762426822822;78:0.83100969525555679:0.80778655100690444;90:0.3580878699474474:0.61472889771944184;102:0.45702419929098892:0.43774633214968955;114:0.52615456948541439:0.84837721353449869;
1,768,900,30:0.87786045425500181:0.85953441682089915;42:0.21737458030695256:0.89942430927916406;54:0.29942762198660861:0.53794843569756556;66:0.41481216259802639:0.70184762426822822;78:0.8310096952555569:0.80778655100690444;90:0.3580878699474474:0.61472889771944184;102:0.45702419929098892:0.43774633214968955;114:0.52615456948541439:0.84837721353449869;
2,320,400,30:0.26066238199625069:0.85892451815669313;42:0.8402752643399275:0.59084945778855902;54:0.36360769164736373:0.39265600535976719;66:0.65113564391516443:0.37197032640026007;78:0.4887336953235179:0.67964263841512063;90:0.74185230888241471:0.7098155970958725;102:0.49890648741793842:0.65207818744428148;114:0.66701321553908621:0.4550988489927727;
2,320,568,30:0.26066238199625069:0.85892451815669313;42:0.8402752643399275:0.59084945778855902;54:0.36360769164736373:0.39265600535976719;66:0.65113564391516443:0.37197032640026007;78:0.4887336953235179:0.67964263841512063;90:0.74185230888241471:0.7098155970958725;102:0.49890648741793842:0.65207818744428148;114:0.66701321553908621:0.4550988489927727;
2,390,600,30:0.26066238199625069:0.85892451815669313;42:0.8402752643399275:0.59084945778855902;54:0.36360769164736373:0.39265600535976719;66:0.65113564391516443:0.37197032640026007;78:0.4887336953235179:0.67964263841512063;90:0.74185230888241482:0.7098155970958725;102:0.49890648741793836:0.65207818744428148;114:0.66701321553908621:0.4550988489927727;
2,768,900,30:0.26066238199625069:0.85892451815669313;42:0.8402752643399275:0.59084945778855902;54:0.36360769164736367:0.39265600535976719;66:0.65113564391516443:0.37197032640026007;78:0.4887336953235179:0.67964263841512063;90:0.74185230888241482:0.7098155970958725;102:0.49890648741793836:0.65207818744428148;114:0.66701321553908632:0.4550988489927727;
3,320,400,30:0.17375090914280303:0.80396942548101979;42:0.21220972029051924:0.64158679547405262;54:0.4521670746241323:0.31124880629074198;66:0.15087936056206114:0.44873298106816262;78:0.19109913664849359:0.71689419435907287;90:0.23048131204738889:0.57190337979097383;102:0.28383852953402078:0.51234304377974293;114:0.49440330016285972:0.84798087173945225;
3,320,568,30:0.17375090914280303:0.80396942548101968;42:0.21220972029051924:0.64158679547405251;54:0.4521670746241323:0.31124880629074198;66:0.15087936056206114:0.44873298106816262;78:0.19109913664849359:0.71689419435907287;90:0.23048131204738889:0.57190337979097383;102:0.28383852953402078:0.51234304377974293;114:0.49440330016285972:0.84798087173945214;
3,390,600,30:0.173750909142803:0.80396942548101968;42:0.21220972029051921:0.64158679547405251;54:0.4521670746241323:0.31124880629074198;66:0.15087936056206114:0.44873298106816262;78:0.19109913664849359:0.71689419435907287;90:0.23048131204738886:0.57190337979097383;102:0.28383852953402078:0.51234304377974293;114:0.49440330016285966:0.84798087173945214;
3,768,900,30:0.17375090914280303:0.80396942548101968;42:0.21220972029051921:0.64158679547405251;54:0.45216707462413225:0.31124880629074198;66:0.15087936056206114:0.44873298106816262;78:0.19109913664849362:0.71689419435907287;90:0.23048131204738886:0.57190337979097383;102:0.28383852953402078:0.51234304377974293;114:0.49440330016285966:0.84798087173945214;
4,320,400,103:0.80447230574091511:0.40361719506986887;115:0.77027191827521668:0.66542135896833843;127:0.57414271645487136:0.38487850374766941;139:0.29062450447631272:0.71905214362864811;151:0.80641568004904918:0.67977785977089655;163:0.12392095404498535:0.64341389511679548;175:0.39473721962791747:0.66247916235356596;187:0.41774230854691013:0.78716865017972892;199:0.58551926083090466:0.45988426996207388;211:0.60937484006247522:0.7866372628542575;
4,320,568,103:0.80447230574091511:0.40361719506986887;115:0.77027191827521668:0.66542135896833843;127:0.57414271645487136:0.38487850374766941;139:0.29062450447631272:0.71905214362864811;151:0.80641568004904918:0.67977785977089655;163:0.12392095404498535:0.64341389511679559;175:0.39473721962791747:0.66247916235356596;187:0.41774230854691013:0.78716865017972892;199:0.58551926083090466:0.45988426996207388;211:0.60937484006247522:0.7866372628542575;
4,390,600,135:0.80447230574091499:0.40361719506986887;147:0.77027191827521668:0.66542135896833843;159:0.57414271645487136:0.38487850374766941;171:0.29062450447631272:0.71905214362864811;183:0.80641568004904929:0.67977785977089655;195:0.12392095404498535:0.64341389511679559;207:0.39473721962791747:0.66247916235356596;219:0.41774230854691008:0.78716865017972892;231:0.58551926083090466:0.45988426996207388;243:0.60937484006247522:0.7866372628542575;
4,768,900,308:0.80447230574091499:0.40361719506986887;320:0.77027191827521657:0.66542135896833843;332:0.57414271645487136:0.38487850374766941;344:0.29062450447631272:0.71905214362864811;356:0.80641568004904929:0.67977785977089655;368:0.12392095404498533:0.64341389511679559;380:0.39473721962791747:0.66247916235356596;392:0.41774230854691008:0.78716865017972892;404:0.58551926083090466:0.45988426996207388;416:0.60937484006247522:0.7866372628542575;
5,320,400,1:0.21051247326536537:0.82674184347913782;133:0.51799321869338844:0.59528159782008794;265:0.67622203497587385:0.30874845040018939;397:0.19095590665386086:0.79593255141567287;529:0.75345448604061926:0.83544661153259181;661:0.84809025956454354:0.63680227193477523;793:0.18881700806547241:0.89759334859276374;925:0.48282530942430563:0.71094936386745733;
5,320,568,0:0.16193689180740967:0.79879670411405135;108:0.39644004052437531:0.88766699869911347;216:0.18826398601084771:0.53804196397937987;324:0.3891449126466387:0.59198279909581197;432:0.87302390852607048:0.78496901186011558;540:0.6135887483370871:0.791683677733658;648:0.30433070957087793:0.7586235614248984;
5,390,600,1:0.51799321869338844:0.59528159782008794;133:0.67622203497587385:0.30874845040018939;265:0.19095590665386089:0.79593255141567276;397:0.75345448604061926:0.83544661153259181;529:0.84809025956454354:0.63680227193477523;661:0.18881700806547241:0.89759334859276385;793:0.48282530942430557:0.71094936386745733;925:0.76096520003207979:0.66967489935171531;1057:0.54802250407110642:0.52089731971421227;1189:0.64510770902998005:0.78970060895878902;
5,768,900,9:0.24614071150753367:0.61705564559650261;141:0.20297301065513318:0.7221699492531134;273:0.71622674352630467:0.81542647705771554;405:0.65368675564465251:0.84060966400224424;537:0.70121498785858349:0.75574620735989062;669:0.17844905646797007:0.35947709939422512;801:0.33124496786438773:0.39148378348470003;933:0.20353797478222402:0.58747354610604707;1065:0.36583484874949307:0.71830370066706206;1197:0.44361967566374022:0.8078223350310112;
6,320,400,6:0.82471025025061784:0.73931226200058253;66:0.30531619098487256:0.70779863382910269;126:0.16527996229537842:0.81377290572564309;186:0.49331062596785158:0.61955681926811002;246:0.23525852760860042:0.7827492650325294;306:0.58649485917167099:0.44953614949268311;366:0.42074948086955616:0.63604559693454354;
6,320,568,0:0.8400818180662053:0.42564381943065388;108:0.16883350169848049:0.52206564238877451;216:0.86862190153492125:0.35968301318516749;324:0.58243994892636808:0.61823788058275464;432:0.48695285790947029:0.79512557144591389;540:0.69380985494074121:0.53398534693790811;
6,390,600,5:0.16527996229537842:0.81377290572564309;41:0.49331062596785152:0.61955681926811002;77:0.23525852760860044:0.7827492650325294;113:0.58649485917167099:0.44953614949268311;149:0.4207494808695561:0.63604559693454354;185:0.54243315623179389:0.63128600171045735;221:0.47139425930399464:0.70239370814197044;257:0.79159601056856355:0.58782259144552396;293:0.43623572833603064:0.45083290894647715;
6,768,900,0:0.84008181806620519:0.42564381943065388;108:0.16883350169848046:0.52206564238877451;216:0.86862190153492114:0.35968301318516749;324:0.58243994892636808:0.61823788058275464;432:0.48695285790947035:0.79512557144591389;540:0.69380985494074121:0.53398534693790811;
7,320,400,0:0.29277769697317724:0.4913833366865179;108:0.86344940112279522:0.57335094470392889;216:0.3540897030903194:0.45832250447084599;
7,320,568,0:0.29277769697317724:0.4913833366865179;108:0.86344940112279522:0.57335094470392889;216:0.3540897030903194:0.45832250447084599;
7,390,600,0:0.29277769697317724:0.49138333668651785;108:0.86344940112279511:0.57335094470392889;216:0.3540897030903194:0.45832250447084599;324:0.18592501078286475:0.55162332645692636;432:0.13209187296312619:0.61665887476409076;540:0.78028910663822082:0.4985035489970453;648:0.41863615519588704:0.70459825569753576;
7,768,900,0:0.29277769697317724:0.4913833366865179;108:0.86344940112279522:0.57335094470392889;216:0.3540897030903194:0.45832250447084599;324:0.1859250107828648:0.55162332645692636;432:0.13209187296312619:0.61665887476409076;540:0.78028910663822082:0.49850354899704535;648:0.41863615519588704:0.70459825569753576;756:0.63096112362551282:0.7164189483378447;864:0.38293943450836765:0.8577169139569798;972:0.31956366932664915:0.75045763627042505;
8,320,400,1:0.7022078263403746:0.54115506830658089;133:0.78278732667612672:0.8558630366080987;265:0.23135875837459946:0.72091674919380611;397:0.42603480204434147:0.79095958676827716;529:0.13617380606731361:0.51168719661786566;661:0.48641429798204855:0.82488953629143369;793:0.16089619971198688:0.46033628264704729;925:0.34202827430563382:0.70591206690057229;
8,320,568,1:0.78278732667612672:0.85586303660809881;133:0.23135875837459946:0.72091674919380611;265:0.42603480204434147:0.79095958676827716;397:0.13617380606731361:0.51168719661786566;529:0.48641429798204855:0.82488953629143369;661:0.16089619971198688:0.46033628264704735;793:0.34202827430563382:0.70591206690057229;925:0.34846969672878514:0.40962167922250892;
8,390,600,2:0.45457358865391384:0.6185938366537127;158:0.83835497547387205:0.6081766649935596;314:0.63191416469927664:0.37302456325638333;470:0.37280508537353862:0.46467283433559603;626:0.55346210903709958:0.69607242389081425;782:0.33438136909005489:0.38795213242802157;938:0.20649585047007582:0.69916895086925646;1094:0.16845375449601618:0.58756670122569044;
8,768,900,19:0.33453248739940156:0.30594783241043677;199:0.58128493293313654:0.34850625609698155;379:0.7869028091168313:0.77759469042226415;559:0.64756956784738318:0.63586019156592832;739:0.77760285118607586:0.53471595719872411;919:0.70658952823920573:0.33676378577818628;1099:0.86601285192845623:0.59737739345797758;1279:0.77928150392926121:0.43178394135196829;1459:0.1275287037623847:0.71189218941189569;1639:0.26370510444719486:0.50895573877486933;
9,320,400,4:0.27919479065892538:0.85513407106429784;16:0.86526401846153733:0.70177836611664968;28:0.56213105636294181:0.77659046503809281;40:0.15549202622118655:0.64815612804493083;52:0.17662857803135307:0.39604202184782378;64:0.45051543477550354:0.65625851091411169;76:0.22652020284050617:0.83935379270960875;88:0.86382683829905249:0.85784273564638913;100:0.41851365523474116:0.4736036699316738;112:0.36073189230243485:0.89213662790685722;
9,320,568,0:0.3969903798792242:0.59947821947306501;108:0.1257327561212675:0.48973458718515417;216:0.13012472828570856:0.82633272542877467;324:0.2245203828807143:0.383167968119695;432:0.42087324783762109:0.59679270852527089;540:0.35993873915792213:0.52437070862556234;648:0.67834011542674444:0.88074244699050874;756:0.65317682136113786:0.38125508724331292;864:0.22336530440544836:0.87048429511490721;972:0.54032232212283571:0.86598414378740274;
9,390,600,3:0.78129044139017789:0.51254785522321278;183:0.14643444020507831:0.76752675626428435;363:0.48228813943713955:0.34273181855998003;543:0.80648245954073339:0.78254522111261715;723:0.12346852296510058:0.43060655320679475;903:0.67446945577361295:0.49185316717452549;1083:0.53714016615479121:0.32206327289575332;1263:0.74109628389974902:0.6107682241214093;
9,768,900,4:0.53714016615479121:0.32206327289575332;16:0.74109628389974913:0.6107682241214093;28:0.5148306128559863:0.80181103510557183;40:0.12619023342050981:0.50223814487877028;52:0.55674037185460845:0.38095664664491313;64:0.23155905444873481:0.33261807420814382;76:0.54314911377869557:0.87775894810521549;88:0.66456507241058838:0.64094915182682621;100:0.71882254372797816:0.89514932866803987;112:0.15011829030934659:0.46886256927940512;
10,320,400,1:0.56332452401958066:0.31510304024789437;133:0.65899808781000968:0.45933967667080422;265:0.32033816428122208:0.39022672037896788;397:0.63970200439935399:0.78996110180673096;529:0.37541440323996372:0.83448991819920848;
10,320,568,2:0.74782251033368363:0.36324109753137646;158:0.33551827735023176:0.33933796074890599;314:0.16289758432058193:0.7592734904868117;470:0.12895890482980049:0.66716600221418498;626:0.37223051443010874:0.63578902017128225;782:0.37497973285353486:0.54670953019066248;938:0.17841018090178912:0.81182579647219022;
10,390,600,1:0.65899808781000968:0.45933967667080422;133:0.32033816428122208:0.39022672037896788;265:0.63970200439935399:0.78996110180673096;397:0.37541440323996367:0.83448991819920848;529:0.27057257918119243:0.31836998932238564;661:0.78698735350475968:0.73646130654381714;793:0.5310695077799048:0.37887488981446843;
10,768,900,1:0.32033816428122208:0.39022672037896788;133:0.63970200439935399:0.78996110180673096;265:0.37541440323996372:0.83448991819920848;397:0.27057257918119243:0.31836998932238564;529:0.7869873535047599:0.73646130654381714;661:0.5310695077799048:0.37887488981446843;793:0.43438720721107299:0.767237287500245;925:0.56376503910025089:0.40957886409118777;
11,320,400,0:0.17191320464410936:0.69883219083111858;108:0.26752787260153477:0.85576977609539417;216:0.19993311715297279:0.43542763336823698;
11,320,568,12:0.79663309246172331:0.40426488545571221;24:0.83623610824117733:0.80508035912559084;36:0.23716034225609556:0.63416280206042186;48:0.73423916702631531:0.74300937171335879;60:0.36417999963697356:0.84718470190638873;72:0.44639421310250665:0.8716336664455544;84:0.43475624956725073:0.74601872470692188;96:0.34813753735575925:0.45029782708459709;
11,390,600,0:0.17191320464410936:0.69883219083111858;108:0.26752787260153477:0.85576977609539429;216:0.19993311715297279:0.43542763336823698;324:0.80121896941440962:0.79570881093210133;432:0.1905374918216311:0.83382491439359185;540:0.66245906967548018:0.6107391180156827;648:0.71689542487248936:0.65259951015801465;
11,768,900,0:0.17191320464410934:0.69883219083111847;108:0.26752787260153477:0.85576977609539417;216:0.19993311715297279:0.43542763336823698;324:0.80121896941440951:0.79570881093210133;432:0.19053749182163107:0.83382491439359185;540:0.66245906967548018:0.6107391180156827;648:0.71689542487248958:0.65259951015801465;
12,320,400,0:0.45912852648579605:0.8240322944345021;108:0.18569004933352568:0.73416108240379108;216:0.38636348739524301:0.32037850123626371;
12,320,568,0:0.45912852648579605:0.82403229443450221;108:0.18569004933352568:0.73416108240379108;216:0.38636348739524301:0.32037850123626371;324:0.34453199133382723:0.34951464585495479;432:0.67172516378743607:0.52370067678446075;540:0.6337581627480009:0.89018829342994144;648:0.48596295870784922:0.84752330088793326;756:0.26430601935873671:0.38878432384522993;
12,390,600,3:0.24491969985281886:0.81973594147631479;183:0.14844580242743999:0.43058498371085963;363:0.8697864713228034:0.40370531239784047;543:0.21241888759268482:0.62727816176950135;723:0.44051056779666026:0.66495483309747305;
12,768,900,0:0.45912852648579605:0.82403229443450221;108:0.1856900493335257:0.73416108240379108;216:0.38636348739524301:0.32037850123626371;324:0.34453199133382723:0.34951464585495484;432:0.67172516378743607:0.52370067678446075;540:0.6337581627480009:0.89018829342994144;648:0.48596295870784928:0.84752330088793326;756:0.26430601935873671:0.38878432384522993;
13,320,400,6:0.49764508413729941:0.7286220709465564;66:0.27685487539196035:0.89567431953993437;126:0.25506693317176676:0.8975157698169498;186:0.52555164746488936:0.35450864642423841;246:0.3293835530949385:0.41157242549668122;306:0.46223512679296047:0.5544334794029574;366:0.12221210029677068:0.60231415115169984;426:0.47149581104817023:0.77545416253321209;
13,320,568,10:0.40765509870241184:0.31284200007016266;166:0.86383171334449282:0.75506137734317003;322:0.14370124614194482:0.65535535359011643;478:0.56318496381154071:0.79827273138283261;634:0.68029915134680186:0.84594768559098599;
13,390,600,8:0.86383171334449294:0.75506137734317003;116:0.14370124614194482:0.65535535359011643;224:0.56318496381154071:0.79827273138283261;332:0.68029915134680186:0.84594768559098599;440:0.71681510879721277:0.53791492123495033;548:0.37205756609411184:0.56125319052769251;656:0.31747583898593079:0.84887150461798511;764:0.27943453684672925:0.48757179046702748;
13,768,900,21:0.37944777974988142:0.72988939236222006;57:0.16134667673570641:0.39743166260342438;93:0.87940859562412987:0.5252737468544737;129:0.26603189875947791:0.67557730767084534;165:0.67969440493582323:0.45356105583300421;201:0.16103273757346148:0.85816733535180156;237:0.87268231681066499:0.86715576927594462;273:0.84957659955605302:0.40739818710451564;
14,320,400,0:0.82063901321743538:0.69545093496886523;108:0.39837462555186937:0.3894030659470773;216:0.27297717157644202:0.43319643409330444;324:0.36276341707212123:0.51847186442254356;432:0.52964962791879477:0.70885484668723142;
14,320,568,1:0.8544085741996662:0.39085336905054846;133:0.28640937041295594:0.47670394404000016;265:0.38245056936255278:0.89480103003432654;397:0.29220440889053012:0.88553626580580214;529:0.20497707002367349:0.40380245378847857;
14,390,600,3:0.39550507948539476:0.32391865379898133;183:0.87706864552574659:0.70810455917364046;363:0.67885967703042727:0.69672576945207021;543:0.36861176834413872:0.73827965435716492;723:0.25966151378427305:0.57140614654111044;
14,768,900,16:0.6931552534153439:0.38724250917084524;124:0.85097931309002028:0.80091282271026132;232:0.47389656782124079:0.57128283061990182;340:0.50751568319013274:0.43685354156248873;448:0.59133917696220306:0.68395982344546746;556:0.59033736714371177:0.88212680239057928;664:0.462796440189223:0.70818045422806541;772:0.41338484926944763:0.68237189146896837;
15,320,400,0:0.73832114278457628:0.65481299830305806;108:0.20434960485466663:0.79116706634334344;216:0.82424854537688774:0.31497182117728517;324:0.74494655710470359:0.73195506073131322;
15,320,568,1:0.28120273045378819:0.82345766698707346;133:0.14469660444590232:0.60121033470111152;265:0.53867090177384869:0.89066688449108722;397:0.44101691964393963:0.80012645635901269;529:0.6564966514723154:0.76478746338468595;661:0.20861530322347793:0.51819850358183928;793:0.74580682874631432:0.45549263815015373;925:0.18642495484510152:0.87780007870962939;
15,390,600,2:0.74580682874631432:0.45549263815015373;158:0.18642495484510155:0.87780007870962951;314:0.32798980970573233:0.43681042170315587;470:0.48301810070015011:0.50771698273696375;626:0.40145465991170659:0.73698896233062472;782:0.38639168958813858:0.65595459498526687;938:0.74402537600739782:0.81433300120257712;
15,768,900,0:0.73832114278457628:0.65481299830305795;108:0.20434960485466661:0.79116706634334355;216:0.82424854537688785:0.31497182117728517;324:0.7449465571047037:0.73195506073131333;432:0.28120273045378819:0.82345766698707346;540:0.14469660444590232:0.60121033470111152;648:0.53867090177384869:0.89066688449108722;756:0.44101691964393958:0.80012645635901269;
16,320,400,9:0.22817277513771578:0.51608998560181951;141:0.75167379615943164:0.53778594330924401;273:0.72785286397708304:0.34356179152101696;405:0.68098600098561701:0.38297658525503714;537:0.53179665397879705:0.40520797930707175;669:0.13502684656170694:0.45928495274776454;
16,320,568,0:0.36825868053587651:0.3334122516480037;108:0.35454875748104719:0.38351674634669003;216:0.65539274531280478:0.39234315905111111;324:0.61690534061832158:0.81949386217124731;432:0.7618480249432491:0.71131298406156862;540:0.24997699580816501:0.65659738659085598;648:0.54859039626764294:0.73616469388247263;756:0.38756096724192934:0.72659465469794626;
16,390,600,8:0.13502684656170694:0.45928495274776454;116:0.50521091403098961:0.67188857085560072;224:0.7687178011336977:0.84992460202675324;332:0.80127657254818085:0.33917147765359967;440:0.85023496239531782:0.81266085276552968;548:0.42957268081887512:0.40029731028018428;656:0.47537208127245889:0.3904874579949838;764:0.25596441122472346:0.72151432206481547;
16,768,900,5:0.25470079147670904:0.51356054327731659;41:0.68008697981863209:0.5499970598715237;77:0.31513674685801751:0.5438719303916284;113:0.66970832889468268:0.48108660494441069;149:0.75993762598052372:0.40460845163097925;185:0.17857135436199467:0.37451382360817304;221:0.63453599153353812:0.83382159067776107;257:0.22596304420659305:0.67134016653607032;
17,320,400,2:0.14607802705296127:0.42930793257578598;158:0.49055245336119724:0.46362351425724363;314:0.21048820884417069:0.47978044845129086;470:0.40716908827598247:0.3006743395165058;626:0.48300017397531103:0.61480277942887174;
17,320,568,0:0.25815110661646945:0.8065403053346909;108:0.79553726969881811:0.78409279618429484;216:0.43176967229650104:0.36179631310370752;324:0.28682075932727102:0.67785456798629873;432:0.77354230228571408:0.32476353836587818;540:0.68435032807260732:0.64225041555148243;648:0.14607802705296127:0.42930793257578603;
17,390,600,1:0.21048820884417066:0.47978044845129081;133:0.40716908827598247:0.3006743395165058;265:0.48300017397531109:0.61480277942887174;397:0.15530747531470751:0.49505371243535079;529:0.42749607847026738:0.47805391044503598;661:0.62550150869290555:0.61057211277846823;
17,768,900,2:0.69638342622334781:0.405909627949677;158:0.50949423421897655:0.77621198983369821;314:0.58634813969760979:0.33803338158163332;470:0.39072820231649069:0.62493123451605781;626:0.73173238609785674:0.43385030498520549;782:0.85231580189852918:0.7898933120381062;938:0.36904287035714911:0.57592399498466107;1094:0.70002309645763583:0.33003489565931332;
18,320,400,2:0.36574244407078871:0.63282636588168972;158:0.57168525004747617:0.47316755368664959;314:0.60301635366976691:0.42213120660247144;470:0.33687291946310954:0.67328503325511135;626:0.41821109020872094:0.63303202506953693;782:0.80835475269978363:0.61259347121497509;938:0.8334484726750222:0.74229291320974666;1094:0.32118561798474754:0.55473380740025857;
18,320,568,3:0.76304842519328409:0.62787134933675026;183:0.39451420697847511:0.77939851105096891;363:0.83819104962582591:0.63644863506404725;543:0.7312217561447143:0.74889692122664231;723:0.24268866319427565:0.8204031745477447;903:0.47735364475435133:0.87582145231950115;1083:0.49976857372800926:0.75177883393287459;1263:0.54184286020649897:0.33685993932545194;
18,390,600,8:0.8539136354448098:0.45507464706013345;116:0.38614449712327403:0.55181788212049454;224:0.62849969531670791:0.46715620420287962;332:0.52880450649629129:0.35177747039287105;440:0.77302547167586688:0.42011660397828782;548:0.57007997905108909:0.841255807771909;656:0.40222329966114012:0.85982410072683424;764:0.72186696357377877:0.45350575847124741;
18,768,900,4:0.69849521843184403:0.8505888144492435;16:0.26889919217838837:0.71528908027256533;28:0.49020803287569187:0.30921042296390022;40:0.47111499527034773:0.60767866638983181;52:0.28589681618118451:0.69793359666393306;64:0.56978588565292698:0.60124492120961193;76:0.74480256778078724:0.42643433264356534;88:0.3046861706842886:0.88207613124454665;
19,320,400,2:0.25795360952944613:0.61386466804263096;158:0.60840271468354035:0.63561863684274622;314:0.58443013356784168:0.72226630616114018;470:0.22898025011354503:0.88472310481262229;626:0.37270404853020966:0.84645326725442271;
19,320,568,1:0.77900865321876533:0.58177302217101945;133:0.25795360952944613:0.61386466804263096;265:0.60840271468354035:0.63561863684274622;397:0.58443013356784168:0.72226630616114018;529:0.22898025011354503:0.88472310481262229;661:0.37270404853020966:0.84645326725442271;793:0.58443677587853538:0.76742025376894163;925:0.7342825490444056:0.73501523272458347;
19,390,600,2:0.37270404853020961:0.84645326725442271;158:0.58443677587853538:0.76742025376894163;314:0.7342825490444056:0.73501523272458347;470:0.18306667910414923:0.83611212310667504;626:0.40685908074103333:0.49551342132118709;782:0.38051139745206308:0.50058691786394016;938:0.27520373788369445:0.42018207009570674;1094:0.33119922151639292:0.53894656320240397;
19,768,900,7:0.77040936202270116:0.76949025018222628;91:0.80455021054915077:0.50158906817177351;175:0.8227527341141232:0.35173516679770439;259:0.58716903181370217:0.35640395276481152;343:0.87336121290297075:0.39822159693701636;427:0.24606085044970064:0.71033173212211564;511:0.77479467691601178:0.60242643410707286;595:0.60979460998069124:0.38423350839386677;
20,320,400,0:0.79443289571604214:0.87264736442329083;108:0.84373124181236214:0.67289334230346198;216:0.60667020472401667:0.87027099021129639;324:0.63137789913634712:0.32470399739944994;432:0.75959634537343934:0.7899325785032264;540:0.71470867347134293:0.74116040115038939;648:0.4828146523132647:0.81972139112423092;756:0.35979840291412224:0.84392036973079643;
20,320,568,0:0.79443289571604214:0.87264736442329083;108:0.84373124181236214:0.67289334230346198;216:0.60667020472401667:0.87027099021129639;324:0.63137789913634712:0.32470399739944994;432:0.75959634537343934:0.78993257850322629;540:0.71470867347134293:0.74116040115038939;648:0.4828146523132647:0.81972139112423092;756:0.35979840291412224:0.84392036973079643;
20,390,600,1:0.12104193911158648:0.64529399141919996;133:0.48063853233629045:0.46323075735775843;265:0.32398302457569994:0.89226863364918774;397:0.82658432845652152:0.41095365735405781;529:0.46461743950503681:0.5684056983551542;661:0.31226031129242671:0.82451805367686282;793:0.33953488454930247:0.49167596928280866;925:0.55771306494165962:0.78482189415732195;
20,768,900,5:0.37485512458512887:0.72057145402665379;41:0.60180456863917697:0.52913639186302552;77:0.8032616744897082:0.54008391523978161;113:0.39402677944856085:0.79471394865930589;149:0.15642857843016753:0.72973270340057772;185:0.19689861115580687:0.87975863796236475;221:0.26932350404578642:0.78594057955676466;257:0.34461999688388339:0.63163083404411102;
21,320,400,0:0.72744662133907689:0.70790530503109694;108:0.14747223702909759:0.87095938814174612;216:0.65023146936588483:0.39408856421487032;324:0.76310271827264842:0.50420271451546483;432:0.74650786769440558:0.40480845853457104;
21,320,568,0:0.72744662133907689:0.70790530503109694;108:0.14747223702909759:0.87095938814174612;216:0.65023146936588483:0.39408856421487032;324:0.76310271827264842:0.50420271451546483;432:0.74650786769440558:0.40480845853457104;540:0.47179972711318963:0.35913881746131054;648:0.70634748561802851:0.52517088635519027;756:0.44355436568542067:0.88020740033085909;
21,390,600,1:0.74650786769440558:0.40480845853457104;133:0.47179972711318963:0.35913881746131054;265:0.70634748561802851:0.52517088635519027;397:0.44355436568542067:0.88020740033085909;529:0.33435169839691309:0.64929549344402993;661:0.49960249994347572:0.47463856447268038;793:0.55311890493860139:0.82545755590033165;925:0.82411301944537774:0.87417182850475927;
21,768,900,2:0.42513349035142917:0.78262427754943276;158:0.53109207824987825:0.75450730985868963;314:0.4227264816512965:0.7808794426174166;470:0.76493537044787485:0.34937935992881042;626:0.8363497569165147:0.61401001593242688;782:0.58736148456477566:0.75637152347718861;938:0.28384718886640359:0.83571833178727406;1094:0.70312744296843233:0.55399352426532045;
22,320,400,1:0.47268084298994106:0.78132664083670134;133:0.23677372342161845:0.36678541296551054;265:0.18761709816251693:0.82148657214060905;397:0.45597584783651979:0.37735498356718672;529:0.37962339894537661:0.54407610212794955;661:0.12020199409068395:0.8284828611599625;793:0.83878497495867188:0.86103151175494563;925:0.16246377562504716:0.35781324193094011;
22,320,568,0:0.6534918637570063:0.73830398625903959;108:0.60448415422802992:0.76802050785988318;216:0.76349882866490704:0.83598610968406262;324:0.29832461561206847:0.30683795167473721;432:0.47268084298994106:0.78132664083670134;540:0.23677372342161845:0.36678541296551054;648:0.18761709816251693:0.82148657214060905;756:0.45597584783651979:0.37735498356718672;
22,390,600,9:0.21685265830273562:0.69218830394466913;141:0.17983811535136343:0.57131967501102421;273:0.39512506480224335:0.8771603117073693;405:0.24361094928415347:0.71451178537641913;537:0.23490370103404629:0.48499942396506684;669:0.68166886479354061:0.40779186180343596;801:0.14594106640271229:0.78783949562582301;933:0.77429699095188753:0.55728987716241862;
22,768,900,11:0.87658694443281104:0.48442477555087171;191:0.87621309951121729:0.32000221469973633;371:0.77393582502522851:0.789361500215505;551:0.84720908958710706:0.60771306043196216;731:0.65554280711078483:0.80583217386125772;911:0.22601724711859805:0.40894009247516;1091:0.55692236580485055:0.60841793195021121;1271:0.57695254329152168:0.45232430894165432;
23,320,400,0:0.62851381089378755:0.41099309166152437;
23,320,568,9:0.71177502285548955:0.88259091240525844;141:0.43353821184302277:0.77748800808069074;273:0.47622029110268665:0.5657793050812181;405:0.40677266703370724:0.79396717546993822;
23,390,600,1:0.12006315141743051:0.88557290415750956;133:0.43853213244305972:0.70893445824902879;265:0.69199850800500051:0.64731538841478642;397:0.42015514539182319:0.58774436134210806;529:0.41711466491806187:0.70029719489992359;661:0.69465673844422293:0.8002087614499771;793:0.2508599279532317:0.42729205332810533;925:0.78478303744467282:0.55963775669408344;
23,768,900,0:0.62851381089378755:0.41099309166152437;108:0.71407642430200935:0.64434503055397363;216:0.45585440104082098:0.41039708927546936;
24,320,400,180:0.3401679517553805:0.33041949584177088;240:0.87971747266552691:0.51542715815208595;300:0.49319213194111622:0.56187343934050638;360:0.70736707760854767:0.67769829316344632;420:0.47962030990661059:0.62735215421078205;480:0.44791823062418495:0.57791070200683392;
24,320,568,180:0.48027890958760544:0.67123315864936639;312:0.32871737848589522:0.63597882642186887;444:0.13543405141765127:0.69873023732096162;576:0.42569348847943711:0.84074703006541474;708:0.68151854643736209:0.46486737899211611;
24,390,600,180:0.28614636569170682:0.37396679269471123;312:0.39002255143332942:0.67065779199715592;444:0.36239204535556452:0.68116890476412228;576:0.37021700892689052:0.6395405887787079;708:0.83057424628091558:0.79091177518360489;840:0.6004346282921309:0.75316086601782706;972:0.52391013536947539:0.73503273336501396;1104:0.3378719796895715:0.71875382145151701;
24,768,900,180:0.48828450560350273:0.62102251898894023;312:0.84649199541945608:0.57298439097033538;444:0.38408743495133529:0.63746042712209916;576:0.50934949911192273:0.50783520839366669;708:0.38208047539403783:0.86774124678600106;840:0.81941808531904681:0.87205807887607611;972:0.83049395536704262:0.36536540578506183;1104:0.26307779683018667:0.51699878230791807;
25,320,400,180:0.19510641522051708:0.40849473204266901;312:0.23446972427713594:0.45550705903918143;444:0.5918909808342756:0.4051144477125645;576:0.32638184821762478:0.7567529620649871;708:0.83934489548806979:0.31123794491119317;840:0.52427417580498004:0.54408389976044813;
25,320,568,180:0.43077919416052451:0.65586028334347712;264:0.46341830235391646:0.544881320782302;348:0.13689272219000417:0.53984607808504514;432:0.52163163744410768:0.30799082855113857;516:0.46846020535136096:0.32875771929015457;600:0.28029028055258964:0.80651205355871758;684:0.62317817971208866:0.69039134666049051;768:0.77189311016730766:0.31181349026764799;
25,390,600,180:0.40706314331401244:0.57307079330924371;360:0.16777417943445491:0.85046165834610976;540:0.43746637922162263:0.73755725333101552;720:0.64102372415512854:0.3651083832053702;900:0.34627677286830277:0.82707487431445781;1080:0.72258368614055923:0.52591255927875014;1260:0.82873695569377026:0.57681102069566914;1440:0.67062194762353733:0.87157989935545965;
25,768,900,180:0.40094623252062161:0.36029098640610663;240:0.4597813147610485:0.63514955087993052;300:0.18862803400580699:0.36000424602407682;360:0.66596358706384351:0.33820817801848707;420:0.2054320493552709:0.5633319967052226;480:0.47833450739359673:0.66059775493894413;540:0.48752714073868103:0.70532503574149263;600:0.29584008830019598:0.52953674276420704;
26,320,400,180:0.3764777338909065:0.86550213074583726;312:0.70512646680089264:0.32659228442646165;
26,320,568,180:0.7714070143624705:0.7294352437116427;360:0.4332134668568185:0.68917152558499417;540:0.49263516630901993:0.73080509698139262;720:0.48839272818091783:0.61563211916287763;900:0.76865830508702659:0.3993570562864277;
26,390,600,180:0.66196453958610768:0.47694989524586939;288:0.54509823710282945:0.35960413112154521;396:0.20245930657294278:0.43566739738750099;504:0.69059639401846185:0.7889078540023684;612:0.58587453880387652:0.53232959856208673;
26,768,900,180:0.73253136349735659:0.44488726812107549;360:0.55999340375528861:0.47005230756699024;540:0.85739171064703668:0.38087958811685863;720:0.32947548159238349:0.86154145985968311;900:0.59735826815150395:0.78250144950873357;1080:0.60041827379574686:0.51919248416382024;
27,320,400,180:0.48540914461099272:0.84895227399858408;288:0.4756478306462294:0.53075280536916147;396:0.34332380889248326:0.80458159488338832;504:0.78769780216711283:0.66693995760889468;
27,320,568,180:0.48540914461099272:0.84895227399858419;288:0.4756478306462294:0.53075280536916147;396:0.34332380889248326:0.80458159488338832;504:0.78769780216711283:0.66693995760889468;
27,390,600,180:0.78769780216711283:0.66693995760889468;312:0.42652559112845667:0.67918381756122359;444:0.38488074439437336:0.7907706258620153;576:0.1237281654331459:0.51420739817481642;
27,768,900,180:0.43549785686508385:0.81120795618110575;240:0.58034363927599197:0.80524648771272322;300:0.76846921250723599:0.65978109552111419;360:0.16893416682362003:0.34520263696620146;420:0.446675142709066:0.71374410519416576;480:0.69802456305045191:0.85871099007329232;
28,320,400,180:0.6085124713609511:0.62118098495988272;336:0.24282827641361421:0.63431766845900606;492:0.84005637006696987:0.81859197194169764;648:0.6586880044990342:0.5429294929228341;804:0.28608238109188971:0.55561801409305955;
28,320,568,180:0.24982555278438387:0.4728237064408008;288:0.24482793422764515:0.53824082641828697;396:0.35847379281041081:0.31285592049979505;
28,390,600,180:0.24982555278438387:0.47282370644080068;288:0.24482793422764515:0.53824082641828697;396:0.35847379281041081:0.31285592049979505;504:0.49031890369459213:0.86078907375040181;612:0.74662307035319564:0.64545234460163114;720:0.79677759896648426:0.81566414264554088;
28,768,900,180:0.24982555278438387:0.47282370644080074;288:0.24482793422764515:0.53824082641828697;396:0.35847379281041086:0.31285592049979505;504:0.49031890369459213:0.86078907375040181;612:0.74662307035319564:0.64545234460163114;720:0.79677759896648415:0.81566414264554088;
29,320,400,180:0.21925488545184715:0.40400852869082826;360:0.38813591397469088:0.60065855026380188;540:0.23382439517046111:0.31506098852342668;720:0.17217346090290478:0.8971327577742465;
29,320,568,180:0.21925488545184715:0.40400852869082826;312:0.38813591397469088:0.60065855026380188;444:0.23382439517046111:0.31506098852342668;576:0.17217346090290478:0.8971327577742465;708:0.35880233810262263:0.6896170663846406;840:0.31450209839270638:0.58286714278025697;
29,390,600,180:0.72840228938880791:0.50789945087650401;288:0.8572648524622607:0.59416957186952746;396:0.3733035381194359:0.49857597922100172;504:0.76950318343756796:0.79899415869948986;612:0.63009072810035016:0.80488401433450307;720:0.21925488545184713:0.40400852869082826;
29,768,900,180:0.66824458298468825:0.53482064716460753;336:0.40348414089476997:0.70622778867363634;492:0.30276725085734868:0.31001046021999618;648:0.72243208352897093:0.80420959829010297;804:0.38229458565911489:0.7641713881387544;960:0.16519702233917738:0.68582248003180923;
30,320,400,1:0.86047179844086386:0.34355033274276958;133:0.5218075672885697:0.4388649051202978;265:0.34144680920727227:0.59900468755432312;397:0.16564686828729164:0.81906334346704934;
30,320,568,0:0.81690326522326762:0.43095414080388122;108:0.43107751474341294:0.68583710819906329;216:0.65687494444930505:0.66004248908907104;324:0.82481908706802209:0.71799057003600397;432:0.13793511195227681:0.5641341354800421;540:0.25453281246673737:0.44949059326352592;
30,390,600,1:0.86047179844086386:0.34355033274276953;133:0.5218075672885697:0.4388649051202978;265:0.34144680920727227:0.59900468755432312;397:0.16564686828729164:0.81906334346704934;529:0.86389667986848306:0.31487283512041242;661:0.25439975227302447:0.49413211243662014;
30,768,900,9:0.73884484857530019:0.37113107263951273;141:0.51263833440221152:0.49027241244596131;273:0.63681154908609772:0.31557029524916269;405:0.78189958238777946:0.62843800282738305;537:0.81116214956976951:0.64963361441171974;669:0.17267913667758616:0.39542851988864314;
31,320,400,0:0.14203361625256969:0.49339984044778701;108:0.58469121280718539:0.68785400795566898;
31,320,568,2:0.52533856027514825:0.4404908125511357;158:0.72020292840550948:0.53755012768359978;314:0.14250751057140135:0.84417059635386882;470:0.78084369100166284:0.64045256761493241;626:0.39455530854052606:0.59961897787413587;
31,390,600,13:0.79629614618710876:0.80901751008185196;49:0.46407908259575242:0.59566877624606684;85:0.36646696720475269:0.66698920063869671;121:0.25332021062710997:0.32468102320545122;157:0.70736601577476765:0.42351212220672807;193:0.43581858390480482:0.85255721368539539;
31,768,900,2:0.51460050980238037:0.57451456090579245;158:0.15183667980482252:0.67115094446591472;314:0.52533856027514825:0.4404908125511357;470:0.72020292840550948:0.53755012768359978;626:0.14250751057140135:0.84417059635386871;782:0.78084369100166284:0.64045256761493241;
32,320,400,1:0.67612222987224091:0.5121606713835436;133:0.46652853489779539:0.47115440507351714;265:0.70214600649264713:0.79623545458492173;
32,320,568,0:0.16533894838130936:0.55262279077983156;108:0.37109492097559804:0.75239745061225105;216:0.67612222987224091:0.5121606713835436;324:0.46652853489779539:0.47115440507351714;
32,390,600,0:0.16533894838130936:0.55262279077983156;108:0.37109492097559804:0.75239745061225105;216:0.67612222987224091:0.5121606713835436;
32,768,900,9:0.50872787055364643:0.51689831574369127;141:0.68698676381005752:0.5894042593738138;273:0.55072540979925821:0.88555744199509423;405:0.49101026484258564:0.45266489216853717;537:0.86354276645225347:0.39481278750348836;669:0.61376740554685649:0.30419826301566294;
33,320,400,1:0.28831995777166924:0.87778220931907169;133:0.47212698684550441:0.36429088409311239;265:0.68678250854005174:0.87849141354437454;397:0.19458272763278273:0.40664069980765644;529:0.39628003925660837:0.79849934682035228;661:0.70823479420222957:0.42453148917962352;
33,320,568,1:0.28831995777166924:0.87778220931907169;133:0.47212698684550441:0.36429088409311239;265:0.68678250854005174:0.87849141354437443;397:0.19458272763278273:0.40664069980765649;529:0.39628003925660837:0.79849934682035228;661:0.70823479420222957:0.42453148917962352;
33,390,600,3:0.63352122572272529:0.61453293058995295;183:0.15393297838722972:0.58679229473867878;363:0.19844948537240154:0.37442463238245727;543:0.80548678541192342:0.3093085542564199;723:0.24358945502795915:0.74024164797842695;903:0.17774482770355077:0.52210631361674165;
33,768,900,3:0.15393297838722972:0.58679229473867878;183:0.19844948537240156:0.37442463238245727;363:0.80548678541192353:0.3093085542564199;543:0.24358945502795912:0.74024164797842695;723:0.1777448277035508:0.52210631361674165;903:0.20758025416150097:0.38641805840631621;
34,320,400,0:0.26878052963626264:0.55402534293664152;108:0.43769159869068652:0.56865771314588742;216:0.19716460303649236:0.75667465239802723;324:0.37805647699260075:0.54500407035272846;
34,320,568,1:0.73526596824274715:0.75072446317619046;133:0.68817393418638961:0.80928090968846433;265:0.78537132128624243:0.5325808418368505;397:0.4168635770525026:0.86108410654028567;529:0.72026363221148015:0.55342705848205043;661:0.42071630181156366:0.54471085641602635;
34,390,600,0:0.26878052963626264:0.55402534293664152;108:0.43769159869068647:0.56865771314588742;216:0.19716460303649236:0.75667465239802723;324:0.3780564769926007:0.54500407035272846;432:0.73526596824274715:0.75072446317619046;540:0.68817393418638961:0.80928090968846433;
34,768,900,2:0.37358137324988078:0.5491239904964681;158:0.44498295687028938:0.89885173655317963;314:0.65487006280038584:0.30671272009940825;470:0.53233723557031531:0.42299091227521735;626:0.77388029962144023:0.82625877640882472;782:0.79714488980327791:0.45721167213148639;
35,320,400,0:0.46184425389117606:0.70591405806713969;108:0.3070412123985426:0.31687537733615717;216:0.64902362651682888:0.61006674325717802;324:0.57969024393616531:0.46936471638411115;432:0.78022727207244669:0.89692732780412365;540:0.71346258453221656:0.41477279342419493;
35,320,568,8:0.14456567244326113:0.57363120872121609;116:0.30378609554629554:0.37257538338492802;224:0.68636219192845582:0.47593744564222223;332:0.29979982828711954:0.6199863259150773;440:0.65319148260302617:0.62576295501104318;548:0.63693396562185534:0.31679436893116136;
35,390,600,8:0.63693396562185534:0.31679436893116136;116:0.80861431761893343:0.55394802504348417;224:0.26888327968159575:0.88268011091026688;332:0.67288449555894758:0.86777871307999477;440:0.3050542382897094:0.76295898219993952;548:0.57563962254860024:0.72338903815771793;
35,768,900,23:0.50811000099082926:0.34495853075661792;107:0.73627011760272276:0.79023735027432807;191:0.67281746057182323:0.56389692880447706;275:0.65026519208027833:0.54213654784707532;359:0.42511834441720953:0.70057644296557509;443:0.77557814974094186:0.6716908402256867;
36,320,400,1:0.4911797851654196:0.54683693190000271;133:0.73205340085519:0.84632481770113488;265:0.69044205156152516:0.32843170011010742;
36,320,568,1:0.69044205156152516:0.32843170011010742;133:0.56980506470848313:0.75858694285112538;265:0.47332205589309917:0.77696325005996503;397:0.61269073861925916:0.63888536617746716;529:0.49788422147372857:0.77990782399374226;661:0.20671158895587927:0.66116037706989883;
36,390,600,0:0.18660563785435291:0.73010371894598203;108:0.74681670814837731:0.8178260984099246;216:0.18933515025619255:0.85289352625094561;324:0.4911797851654196:0.54683693190000271;432:0.73205340085519:0.84632481770113488;540:0.69044205156152516:0.32843170011010742;
36,768,900,1:0.56980506470848313:0.75858694285112549;133:0.47332205589309922:0.77696325005996503;265:0.61269073861925916:0.63888536617746716;397:0.49788422147372863:0.77990782399374226;529:0.20671158895587927:0.66116037706989894;661:0.30335833962771008:0.654950407210519;
37,320,400,180:0.22581179383160022:0.61445134814792746;288:0.69480617629981689:0.48580335899003246;396:0.77221582774800812:0.34016373162403107;504:0.59474094757777929:0.67785339985212434;
37,320,568,180:0.39685983562157306:0.66144856838093724;360:0.57953056498734845:0.62392105108291185;540:0.62137209732457821:0.58075188317837201;720:0.58050142193686161:0.6489026579818028;900:0.58571933104608243:0.51866293441442524;1080:0.50105344818683151:0.50740186876961424;
37,390,600,180:0.22581179383160022:0.61445134814792746;288:0.69480617629981689:0.48580335899003246;396:0.77221582774800812:0.34016373162403107;504:0.59474094757777929:0.67785339985212434;612:0.21797673373816165:0.48350622329210274;
37,768,900,180:0.22581179383160022:0.61445134814792746;288:0.69480617629981689:0.48580335899003246;396:0.77221582774800812:0.34016373162403107;504:0.59474094757777929:0.67785339985212434;612:0.21797673373816165:0.48350622329210274;720:0.55608125750963955:0.64707655356648375;
38,320,400,0:0.80172745369664111:0.84789926389135051;108:0.80133951870668485:0.54136429601854053;216:0.80831486857532564:0.61484724068166141;324:0.24195674421081703:0.38240631409744563;432:0.75001652986668688:0.78265072271338765;
38,320,568,129:0.80172745369664111:0.84789926389135051;141:0.80133951870668485:0.54136429601854053;153:0.80831486857532564:0.61484724068166141;165:0.24195674421081703:0.38240631409744563;177:0.75001652986668688:0.78265072271338765;189:0.7333250343365425:0.68665884026863155;
38,390,600,142:0.80172745369664122:0.84789926389135051;154:0.80133951870668474:0.54136429601854053;166:0.80831486857532564:0.61484724068166141;178:0.24195674421081703:0.38240631409744563;190:0.75001652986668699:0.78265072271338765;202:0.7333250343365425:0.68665884026863155;
38,768,900,0:0.80172745369664111:0.84789926389135051;108:0.80133951870668485:0.54136429601854053;216:0.80831486857532564:0.61484724068166141;324:0.24195674421081703:0.38240631409744563;432:0.75001652986668688:0.78265072271338765;540:0.73332503433654261:0.68665884026863155;
39,320,400,180:0.47703939614325874:0.89439884411378268;336:0.37501837259801502:0.44858192600490432;
39,320,568,180:0.38191164150771567:0.52438866313345778;336:0.39050371024063479:0.7108479145719302;492:0.34019109099098105:0.85073574518619077;648:0.20118976846043082:0.44598136431946978;804:0.76784191001414059:0.38920418515488625;
39,390,600,180:0.12430673559560342:0.78598495434940308;288:0.39883610548067505:0.79719130328698773;396:0.57827040872944557:0.54603661161738182;504:0.29322633385485281:0.71515630969844457;612:0.30803647711893117:0.85722268655789058;720:0.52234379302239564:0.43993809981426807;
39,768,900,180:0.22617854796087841:0.63290135256495283;336:0.58724159447188973:0.51454337978523301;492:0.39552725633716107:0.40246466043038298;648:0.85542405552242806:0.84773012201491627;804:0.82084248594584508:0.55289283033292924;960:0.16206949721033154:0.85063409017156921;
40,320,400,180:0.75798587274579965:0.30626113022972967;240:0.73289938313431624:0.3628294555666321;300:0.62344551855185948:0.60951582536995974;360:0.18383361379466812:0.72295868299932353;420:0.68002459788995673:0.34729773216491594;480:0.77407903460204397:0.30590401646002052;
40,320,568,180:0.609446240148936:0.36730244081309521;288:0.65582303217595594:0.38702769595486652;396:0.56552229476679727:0.38044789107105398;504:0.25029718048872041:0.8472209868427103;612:0.19752291396035565:0.60004058638861046;
40,390,600,180:0.3113569292666451:0.72610426166654163;216:0.16517809438236467:0.64331274836816055;252:0.73369265765447655:0.59357090217700059;288:0.30429384128524434:0.59008923024684368;324:0.12030067563606628:0.60288096539436253;360:0.68799578045733156:0.45784729014754116;
40,768,900,180:0.51821723820304344:0.80583500982273604;312:0.43180638739341309:0.46893528905352277;444:0.29791344907622003:0.5410349868569897;576:0.84309447685767147:0.81804137906789665;708:0.73835592468148759:0.55438416989551598;840:0.61690041968887521:0.64420193025597572;
41,320,400,180:0.23807310074436955:0.66034034542415332;312:0.82251226143177658:0.77271864753270503;444:0.70051138084035069:0.72178439996231103;
41,320,568,180:0.63723527220792653:0.49258403359624964;288:0.23807310074436955:0.66034034542415321;396:0.82251226143177658:0.77271864753270503;504:0.70051138084035069:0.72178439996231103;612:0.75379373255587656:0.78118673550227369;
41,390,600,180:0.63723527220792653:0.49258403359624964;288:0.23807310074436952:0.66034034542415321;396:0.82251226143177658:0.77271864753270503;
41,768,900,180:0.64962739835995587:0.82423597671796256;312:0.51006074099002596:0.44350249409715464;444:0.14800165440323454:0.37964393440373384;576:0.42077081439234659:0.73438448497069242;708:0.50506736302335087:0.71023759731023428;840:0.55161025363964411:0.55359401126307084;
42,320,400,180:0.72537266805876299:0.4100608727360211;288:0.7125651581856226:0.65811009694803391;396:0.45883289573680941:0.35998495232630445;504:0.46902915476917839:0.50022516691119079;
42,320,568,180:0.72537266805876299:0.4100608727360211;288:0.7125651581856226:0.65811009694803391;396:0.45883289573680941:0.35998495232630445;504:0.46902915476917839:0.50022516691119079;612:0.22857877895628276:0.69053308405560521;720:0.16287279811120689:0.73319926298734406;
42,390,600,180:0.83330006292850167:0.3004672588611495;192:0.87408078883266704:0.67048890444218245;204:0.58485640347730927:0.30423978518574818;216:0.1375274457056723:0.61486479709268016;228:0.42389434313052526:0.32799940097231794;240:0.86005419707438679:0.4396628042263484;
42,768,900,180:0.42310657705214866:0.78985912779380207;288:0.72674229292865389:0.39043052617953655;396:0.50623107392429212:0.71748768601378221;504:0.77235268867364837:0.49557534394658531;612:0.28738319670663892:0.72668972066835325;720:0.73522079918281891:0.50919959217680089;
43,320,400,2:0.73638765788837934:0.34484480957395452;158:0.15424017614364358:0.66727928824832139;
43,320,568,0:0.49761458339342884:0.3617488572759181;108:0.23306727484366324:0.40327953816027234;216:0.73638765788837934:0.34484480957395452;
43,390,600,0:0.49761458339342884:0.3617488572759181;108:0.23306727484366324:0.40327953816027234;216:0.73638765788837934:0.34484480957395452;324:0.15424017614364358:0.66727928824832128;
43,768,900,10:0.23323213669677512:0.57459800229791724;166:0.44443971987077074:0.68330670005571004;322:0.15476069923716634:0.44514132605931345;478:0.76322345557766214:0.58863702213004487;634:0.60674614017958639:0.59234746536256133;790:0.55753171469472207:0.55138303749742579;
44,320,400,180:0.81680021478504083:0.42487138114545703;336:0.59995596924098205:0.77917479487926999;492:0.52480132165481685:0.40487609106769745;648:0.25486908593345503:0.74025297285394809;804:0.42387927348654408:0.60723500105764128;
44,320,568,180:0.8320720983761426:0.44958483629551949;240:0.4924319036173988:0.58891190705144303;300:0.67616778329172422:0.84015043231390729;360:0.17965524126062979:0.7549003183577716;420:0.61747831020091093:0.78400672884478939;480:0.64331191344095806:0.64696924578284976;
44,390,600,180:0.77846336137469252:0.81982468958752008;240:0.4770550220126854:0.71464678213095645;300:0.8274814217603581:0.47701678686879573;360:0.7593080388001916:0.36335889040105762;420:0.63083234924555154:0.71577090967723644;480:0.54816743197356121:0.81237472388169385;
44,768,900,180:0.68923619993384067:0.78195201380179502;264:0.17897687287392883:0.8043271639174181;348:0.29321739350576809:0.37627714302204052;432:0.70095052065253849:0.6635770778869412;516:0.26888835604822925:0.66428860608926887;600:0.6920926470644968:0.81399903440821242;
45,320,400,180:0.57819325081533834:0.33351619446261327;288:0.66630055921639575:0.5281435158103237;396:0.28139179373016654:0.5792220009376271;504:0.14154965636969258:0.85187483043579315;
45,320,568,180:0.35144769382468632:0.70288780283409324;288:0.43930526035230144:0.87435145970582351;396:0.8151268269535612:0.58852438225496662;504:0.66695460040049548:0.51922034767875325;612:0.16350057069401314:0.43121097715954182;
45,390,600,180:0.71893489249442755:0.54197321298214118;360:0.86321420988458297:0.43773855856714655;540:0.54596421407442319:0.87365048312349658;720:0.2971798508679217:0.82013263924384017;900:0.41272815578418837:0.78373346134697663;1080:0.55225227756245165:0.54326479821140983;
45,768,900,180:0.2971798508679217:0.82013263924384017;360:0.41272815578418837:0.78373346134697663;540:0.55225227756245165:0.54326479821140983;720:0.2233792311669264:0.31209113231650554;900:0.25696810740780685:0.79574387667987545;1080:0.72001566549850005:0.88723736933273245;
46,320,400,0:0.31611558480088425:0.7105303808070953;108:0.81717832071456886:0.4229604290460342;216:0.87216160649385732:0.73128990469554944;324:0.18653207695870141:0.53643730139930734;432:0.15804522788470354:0.4376690763684461;
46,320,568,1:0.18653207695870141:0.53643730139930734;133:0.15804522788470354:0.4376690763684461;265:0.25865503525967481:0.76900282084265359;397:0.34046929953713573:0.33670745525682116;
46,390,600,1:0.18653207695870139:0.53643730139930734;133:0.15804522788470354:0.4376690763684461;265:0.25865503525967481:0.76900282084265359;397:0.34046929953713573:0.33670745525682116;529:0.81156158201838402:0.85070958086154413;
46,768,900,4:0.1908121637668577:0.74373679816365001;16:0.70516580790377192:0.73047225322886344;28:0.51480281675446271:0.37033090432021765;40:0.72635799791871147:0.56392703580601977;52:0.46669301749229969:0.85813246078614003;
47,320,400,7:0.23543238967343666:0.36465104875002224;91:0.17985261497055999:0.56017014481623106;175:0.38382096812842209:0.52118334474706851;
47,320,568,1:0.29526032331785734:0.68063822704087695;133:0.51064654385544228:0.53975623660124994;265:0.38937283746782497:0.75756659227895118;397:0.1592276802302921:0.74005647399307339;529:0.70509687248174457:0.47284308433307243;
47,390,600,8:0.58068043704686123:0.51404009772493131;116:0.73866386858625921:0.34245024306029676;224:0.62879972948951202:0.58195323705211921;332:0.13032023854017316:0.42591836320472187;440:0.2962753802688029:0.46203189518468063;
47,768,900,2:0.73249768153888939:0.8539452453787133;158:0.39745340809410462:0.60796282156443748;314:0.69706346898599547:0.3773453411221443;470:0.5364504385786828:0.82678143981870766;626:0.48595469589102863:0.84579236989528095;
48,320,400,17:0.19100362129284132:0.41067990120602771;149:0.29419360188488386:0.40873400753821598;281:0.22847223275745671:0.83026503150715536;413:0.43928789224317788:0.32159655416694283;
48,320,568,17:0.18289551801637011:0.43187787858692217;149:0.19100362129284132:0.41067990120602771;281:0.29419360188488386:0.40873400753821598;413:0.22847223275745671:0.83026503150715536;545:0.43928789224317788:0.32159655416694288;
48,390,600,0:0.37114547343535176:0.36576822528117237;108:0.85845482450056043:0.72378110484640357;216:0.43999469167654542:0.59147463865268779;324:0.15995844785231242:0.43086880338457312;432:0.40715936766860022:0.34600494271031496;
48,768,900,5:0.75650180435567582:0.71006865676242492;41:0.54345474330392451:0.59519722709015932;77:0.73564345237141582:0.60573945253797512;113:0.15146050359030855:0.74739036758211896;149:0.4422401996407091:0.389336828009615;
49,320,400,0:0.48004024234338039:0.75685951559530507;108:0.26760394138843163:0.75757783235399101;216:0.36247350435687464:0.32165978502950876;324:0.68220225543149149:0.40991301111091261;432:0.75665007386938976:0.84939335364330049;
49,320,568,0:0.48004024234338039:0.75685951559530507;108:0.26760394138843163:0.75757783235399101;216:0.36247350435687464:0.32165978502950882;324:0.68220225543149149:0.40991301111091261;
49,390,600,3:0.15510853480319947:0.83761659391355425;183:0.27562998990321874:0.89312527392673791;363:0.24119104300652838:0.78011674969045375;543:0.85295319752592624:0.66230242307389897;723:0.63684890766855162:0.30445689315737395;
49,768,900,0:0.48004024234338033:0.75685951559530507;108:0.26760394138843163:0.75757783235399101;216:0.3624735043568747:0.32165978502950882;324:0.6822022554314916:0.40991301111091261;432:0.75665007386938976:0.84939335364330049;
50,320,400,3:0.22243924106084073:0.65683395634662789;183:0.86344413270022602:0.35316750425463517;363:0.34339509416627134:0.44342638550698155;543:0.51262485450094775:0.32758262099999003;723:0.32114063015037114:0.70282002604442018;
50,320,568,0:0.21817268290927103:0.34462596511860605;108:0.58355298398857935:0.31286173850246657;216:0.23567254358128631:0.87282367693212448;324:0.73155874056514125:0.44653805421272674;432:0.36714995216066204:0.56358303329581516;
50,390,600,2:0.71984534223225427:0.51865160290954215;158:0.20620655661106127:0.40007512307325932;314:0.13386980456019204:0.77314168839514141;
50,768,900,3:0.16008340450769559:0.76390366331405368;183:0.27290078124889233:0.31049496873213178;363:0.36166052099033497:0.70464618989356143;543:0.33026891880650922:0.42363697895546198;723:0.79308085497819392:0.73886117672855578;
51,320,400,3:0.30315548436011608:0.71350514051519842;183:0.18924573986242565:0.8485271293793768;363:0.32839412837266613:0.89068632800215819;543:0.22400986636124326:0.43282981231629336;723:0.23834421316818871:0.72952677512670183;
51,320,568,1:0.24462823037349174:0.6907389203391292;133:0.52836817182868878:0.37087354747343315;265:0.58446122879902562:0.39648105931203703;397:0.26608614584568346:0.40300464596956059;529:0.67561589538550748:0.58026223574675728;
51,390,600,0:0.36860419340281642:0.60552087575821845;108:0.8364692703403791:0.62866915170718252;216:0.84883128256909579:0.60784019165895942;324:0.74790527624074121:0.62508753189649058;432:0.72076563387373349:0.80278296384324266;
51,768,900,12:0.18477376801825943:0.88065444205207943;24:0.60349634453252143:0.40904503540932741;36:0.76148171371979911:0.7328027369977903;48:0.30323529394525323:0.39864079450284967;60:0.6268028526921865:0.51780659007109942;
52,320,400,0:0.74576438340953632:0.38775208178341175;108:0.43972011184324178:0.79670684220526666;216:0.60276215464684557:0.58400157256333118;324:0.7553023971526317:0.31947934235827818;432:0.17442280511956809:0.43042935210109612;
52,320,568,0:0.74576438340953632:0.38775208178341175;108:0.43972011184324178:0.79670684220526666;216:0.60276215464684557:0.58400157256333118;324:0.7553023971526317:0.31947934235827818;432:0.17442280511956809:0.43042935210109612;
52,390,600,2:0.63770110729364138:0.63742217865236395;158:0.44880110338491319:0.59349495616021275;314:0.85589755757807939:0.56311784707818768;470:0.66035192849882884:0.79858980869992924;626:0.55853441462797715:0.83797963402163322;
52,768,900,5:0.66373363353017611:0.48943951393560342;41:0.15455881335741842:0.533200886179789;77:0.34995260873917244:0.60299204795543848;113:0.53239977462399168:0.50285517141580138;149:0.17169685098466422:0.81746608008551291;
53,320,400,1:0.79302725015725084:0.47670325575302969;133:0.1271875332845846:0.61580908681186286;265:0.8724694141564957:0.33971031339234664;397:0.86449565330569056:0.74648494806615817;529:0.49739583413802946:0.89045895654508167;
53,320,568,18:0.12063341201294728:0.70456445649946842;174:0.49393494619658468:0.66619190263047223;330:0.37864011086830496:0.58715837935765103;486:0.75485231490801208:0.77310374492136602;642:0.62416192252574254:0.59460257532936189;
53,390,600,1:0.79302725015725084:0.47670325575302969;133:0.1271875332845846:0.61580908681186286;265:0.8724694141564957:0.33971031339234664;397:0.86449565330569067:0.74648494806615817;529:0.49739583413802946:0.89045895654508167;
53,768,900,10:0.42617370263204907:0.55102569444295835;166:0.40281724344786624:0.54448990984106349;322:0.85469364293553463:0.83477678740878658;478:0.8472396030656576:0.87874398495911232;634:0.70281404691724214:0.49198604075825403;
54,320,400,0:0.267389326458643:0.30151001429603053;108:0.87354567220912005:0.44176816537766006;216:0.2849428397711693:0.44569666483005543;324:0.45767995450856391:0.59892929635345638;
54,320,568,3:0.53139287103217214:0.72567701164692089;183:0.24218571101349856:0.62215371471735514;363:0.32231960784378993:0.87955964110500995;543:0.8693813445652967:0.7087673967896575;
54,390,600,0:0.267389326458643:0.30151001429603053;108:0.87354567220911994:0.44176816537766012;216:0.2849428397711693:0.44569666483005543;324:0.45767995450856391:0.59892929635345638;432:0.4094656300894749:0.50625428567123465;
54,768,900,1:0.1466212764516443:0.43324303865499714;133:0.81083727090249758:0.74306940488989071;265:0.40027140884397311:0.87144614033302381;397:0.25327412665986787:0.30341880092208567;529:0.64867413089316461:0.65691095106261188;
55,320,400,180:0.3084457783419019:0.89009542091412319;312:0.6697750348699405:0.61654939520436491;444:0.35685735553866227:0.4307818894331949;576:0.64045876869055074:0.48588990104857271;708:0.46987996169344654:0.53328780342485516;
55,320,568,180:0.35685735553866227:0.4307818894331949;312:0.64045876869055074:0.48588990104857266;444:0.46987996169344654:0.53328780342485516;576:0.20691690492605455:0.33783270003529897;708:0.52473941885452224:0.39108995914905131;
55,390,600,180:0.46987996169344659:0.53328780342485516;312:0.20691690492605455:0.33783270003529897;444:0.52473941885452224:0.39108995914905131;
55,768,900,180:0.78343151860675675:0.34363725388505362;240:0.84744338638220729:0.57229470008097327;300:0.78410482168729034:0.63497114088251805;360:0.1871716992498772:0.41477925267907145;420:0.21827600661159349:0.72581809586103974;
56,320,400,0:0.34842988660139584:0.36885783877907508;108:0.14568648750094187:0.62194995892869853;216:0.16992776376837704:0.72737317033728166;324:0.40328144846645592:0.66058518393083587;432:0.64326477688834938:0.58722089348172135;
56,320,568,10:0.12778014889462516:0.65988337840179367;166:0.20124033915122236:0.45440120760674541;322:0.71249822718625022:0.77348499095661416;478:0.22019481419923387:0.42612187050377764;634:0.74129460476149389:0.6704962742848708;
56,390,600,0:0.19291457174997445:0.79909103219398459;108:0.43388030407764322:0.65970334608988701;216:0.25813040651133734:0.46119032224826972;324:0.84815287768569902:0.35771646082288744;432:0.54902720320661302:0.78591944748419218;
56,768,900,17:0.3484298866013959:0.36885783877907508;149:0.14568648750094187:0.62194995892869853;281:0.16992776376837704:0.72737317033728166;413:0.40328144846645592:0.66058518393083587;545:0.64326477688834938:0.58722089348172135;
57,320,400,0:0.5850753638489139:0.69471765471116786;108:0.85750581487836475:0.72146625709404932;216:0.73273135555678204:0.86228005795903462;324:0.4899368808356569:0.57072042872917206;432:0.61893080077990636:0.50044664760465085;
57,320,568,4:0.54987120773445652:0.84374667542944182;16:0.75536721494598946:0.48413087263166066;28:0.46359951111439096:0.58533437480181782;40:0.19847357628122808:0.38172266458315607;52:0.65023510960631037:0.63717304857522838;
57,390,600,10:0.39699360461809963:0.68394084236134733;166:0.5834828651325249:0.82278895267712326;322:0.55934059975217143:0.77806764126030603;478:0.57194589362296655:0.60848715732530012;634:0.87124219450188423:0.36924977388284175;
57,768,900,20:0.798223708477933:0.60613220908166332;32:0.6396893924935031:0.65661270889938417;44:0.33721772967422514:0.86213492453600526;56:0.53966807969969499:0.47228576605877454;68:0.53270411976275089:0.42598263946266662;
58,320,400,0:0.75340023136639045:0.83481774685688404;108:0.85150023483135873:0.87903839183165067;216:0.5286608600417475:0.4239117674468505;324:0.76968753121669675:0.50980824814758396;432:0.28398250562605709:0.53818286996830733;
58,320,568,3:0.26241213361276067:0.352090616640373;183:0.80261191858745828:0.5808583328206558;363:0.38417747529205265:0.74325812040096106;543:0.57708864713838603:0.82084030763809057;723:0.42845875118492038:0.60562704071002749;
58,390,600,11:0.67006779190890009:0.45631452586592219;191:0.77460724735310182:0.71898470048780982;371:0.13611108556974089:0.63968618214292328;551:0.74586147095771027:0.5508835522132105;731:0.29337279219929052:0.5900854905109858;
58,768,900,23:0.34073812993844066:0.40769929520358589;107:0.6768138989017104:0.4475662380678822;191:0.55190430142143465:0.47917598216475987;275:0.27011873115632762:0.59442589579614102;359:0.46506402447748857:0.37755500595519964;
59,320,400,2:0.84790226763460219:0.47055258118898075;158:0.29399746810779243:0.38789687056599292;314:0.84444573997341854:0.67878127756880213;470:0.12114746758545472:0.42266093639537777;626:0.20124082284446537:0.86281849447354153;
59,320,568,3:0.35044216165812186:0.65185725728788013;231:0.84976744330578935:0.55993564914075411;459:0.18798671943994988:0.74423006358404686;1006:0.82857407740630973:0.71070075218364503;
59,390,600,19:0.17261514794864538:0.64697896138792299;199:0.8074801489897514:0.44089508072539263;379:0.37135245441790937:0.43872113381670108;559:0.87937290153331438:0.66722370409288256;739:0.71668887973219642:0.58017332302708946;
59,768,900,2:0.30599041854844322:0.4635132608362289;158:0.21210834523416089:0.47882486748692943;314:0.59020563272978144:0.30923901059443942;470:0.63792716068786315:0.33042217765025;626:0.54297083963846782:0.85803633059969941;
60,320,400,2:0.26358232968902018:0.32584614076939206;158:0.37185256268400346:0.86901588053015;314:0.50190120617000256:0.54819872487528709;470:0.22684275249994584:0.6057638094070168;626:0.16387745980701732:0.8700775634480542;
60,320,568,3:0.30050503899712699:0.7412144824805742;183:0.39709006350272757:0.3258938478097172;363:0.27608226337258013:0.76179468280695173;543:0.44552641816944816:0.60135170259139437;723:0.7958619365316556:0.66998005614532397;
60,390,600,16:0.42914973333976164:0.79521340733917845;124:0.17271225226009601:0.70011950289157787;232:0.21823446706952024:0.71359727427494601;340:0.51278674217286557:0.89367126364505567;448:0.42695303937180668:0.79915909113257033;
60,768,900,1:0.25927489654305969:0.61730460979153046;133:0.86086981034288679:0.5420104896639184;265:0.45557787269818845:0.84799865044192368;397:0.26358232968902018:0.325846140769392;529:0.37185256268400346:0.86901588053015;
61,320,400,2:0.47565572401305334:0.85991832162359616;158:0.27587959259444816:0.83245982096814575;314:0.16036057374197885:0.65062884238357588;470:0.52395199882821142:0.55735509882900036;626:0.59147747008764939:0.46912133871789491;
61,320,568,2:0.52395199882821142:0.55735509882900036;158:0.59147747008764939:0.46912133871789491;314:0.84621083937146369:0.36079980652593541;470:0.70762038216483425:0.79484630758499808;626:0.77558773345178145:0.50306924465588221;
61,390,600,3:0.77558773345178145:0.50306924465588221;183:0.24352507488229536:0.72201821790887322;363:0.18011271774440779:0.73296743457134139;543:0.62700946141534875:0.4415632954062183;723:0.14699392287213026:0.80755837842892531;
61,768,900,0:0.77544787263185644:0.34150915371924861;108:0.5321732662121692:0.59489738282275639;216:0.54126163219412415:0.44239183436197393;324:0.64124486042698148:0.86266179806032839;432:0.47565572401305339:0.85991832162359616;
62,320,400,0:0.53214871831835564:0.58012960685730552;108:0.46329130143928915:0.7254746213664397;216:0.79367474190887899:0.46969527042810016;324:0.52884675798298053:0.5295157773273319;
62,320,568,0:0.53214871831835564:0.58012960685730552;108:0.46329130143928915:0.7254746213664397;216:0.79367474190887899:0.46969527042810016;324:0.52884675798298053:0.5295157773273319;432:0.14050929201361956:0.31624098149409391;
62,390,600,0:0.53214871831835564:0.58012960685730552;108:0.46329130143928915:0.7254746213664397;216:0.79367474190887899:0.46969527042810011;324:0.52884675798298053:0.5295157773273319;432:0.14050929201361956:0.31624098149409391;
62,768,900,0:0.53214871831835564:0.58012960685730552;108:0.46329130143928915:0.7254746213664397;216:0.79367474190887899:0.46969527042810011;324:0.52884675798298053:0.5295157773273319;432:0.14050929201361956:0.31624098149409391;
63,320,400,1:0.18722371408432426:0.57092672853523907;133:0.80110420389747539:0.61943694777071212;265:0.82971547927130662:0.46488956438198381;397:0.7801389553101673:0.31306766113340001;
63,320,568,0:0.48937945520994142:0.31075189738481973;108:0.17446965546267487:0.79309433705997723;216:0.68782187882724899:0.77132974059786785;324:0.6856967478326117:0.74495462452197814;432:0.80487075874039038:0.40912895392055465;
63,390,600,0:0.48937945520994142:0.31075189738481973;108:0.17446965546267487:0.79309433705997723;216:0.68782187882724899:0.77132974059786785;324:0.6856967478326117:0.74495462452197814;432:0.80487075874039027:0.40912895392055465;
63,768,900,4:0.3381746010349016:0.77718927216285771;16:0.1959420974859252:0.89826090936738234;28:0.75487840494810066:0.83863106187466663;40:0.42846106510697352:0.81538991686911255;52:0.70659016530937946:0.77459001889433021;
64,320,400,180:0.21603706754799398:0.88043029389823557;336:0.8372344092517745:0.87646859575185121;492:0.73260872839418179:0.68997867465503626;
64,320,568,180:0.21603706754799398:0.88043029389823557;336:0.8372344092517745:0.87646859575185121;492:0.73260872839418179:0.68997867465503626;
64,390,600,180:0.84490293252893045:0.63935834456441343;312:0.21603706754799398:0.88043029389823557;444:0.83723440925177428:0.87646859575185132;576:0.73260872839418179:0.68997867465503626;708:0.35085573783390589:0.79907235452881675;
64,768,900,180:0.84490293252893034:0.63935834456441343;312:0.21603706754799398:0.88043029389823557;444:0.83723440925177439:0.8764685957518511;576:0.73260872839418179:0.68997867465503615;708:0.35085573783390589:0.79907235452881675;
65,320,400,0:0.78059509444194153:0.69879459701917168;108:0.40568770477972349:0.55197743882974293;216:0.55347579620558907:0.68519752288650948;324:0.20921146214275582:0.8723372151290314;432:0.46770378810145424:0.76193371735082094;
65,320,568,2:0.58588823135861356:0.69069527265535491;158:0.44704638218679615:0.71039766195698761;314:0.66180790522199195:0.8499790855367797;470:0.81308974018002933:0.61559269844188114;626:0.48448992338142249:0.7032760719926201;
65,390,600,1:0.14436244809414028:0.68655451310412707;133:0.77658384263095925:0.4773481845708743;265:0.23878572212679314:0.40520727997827372;397:0.40873994065481645:0.66277561828007092;529:0.58588823135861356:0.69069527265535491;
65,768,900,1:0.14436244809414028:0.68655451310412707;133:0.77658384263095925:0.47734818457087436;265:0.23878572212679317:0.40520727997827372;397:0.40873994065481645:0.66277561828007092;529:0.58588823135861356:0.69069527265535491;
66,320,400,5:0.4572838333981582:0.69411084149470359;41:0.61133368397855059:0.58961079505108316;77:0.30125658112947862:0.51316972059396326;113:0.87497854620170545:0.67764490745565975;149:0.56941991437397677:0.47735523424944598;
66,320,568,1:0.8418993424196719:0.40897411073897294;133:0.12573673735169:0.70767051816933779;265:0.22679077102482639:0.63460447641496009;397:0.36262640382791095:0.33697965173488659;529:0.29191489321069897:0.46674574793830831;
66,390,600,2:0.15422483901227796:0.62509576650708576;158:0.67140370243359826:0.42657141399746556;314:0.49746849169292112:0.76120763919815682;470:0.33842444330635024:0.33043452474702534;626:0.50217715541451824:0.35237428398154585;
66,768,900,0:0.26850577703613288:0.46305657147434998;108:0.30915085134926273:0.49616859033877614;216:0.80766431522271176:0.85297979599580298;324:0.8418993424196719:0.40897411073897294;432:0.12573673735169:0.70767051816933779;
67,320,400,4:0.23364787610982879:0.61792788873171567;16:0.56052353404992195:0.89821649170717965;28:0.69514906774170337:0.48445012117891312;40:0.27918091268075795:0.80502090767197143;52:0.6556720437558422:0.58441467345063702;
67,320,568,1:0.26146450792071319:0.58039025109147691;133:0.23364787610982879:0.61792788873171567;265:0.56052353404992195:0.89821649170717954;397:0.69514906774170337:0.48445012117891312;529:0.27918091268075795:0.80502090767197143;
67,390,600,2:0.56052353404992195:0.89821649170717954;158:0.69514906774170337:0.48445012117891312;314:0.27918091268075795:0.80502090767197143;470:0.6556720437558422:0.58441467345063702;626:0.60602575102407363:0.7044750352198712;
67,768,900,13:0.223993093058349:0.63552001258536261;49:0.42026103329760739:0.63483103898419713;85:0.54641174175674223:0.55560433117724295;121:0.67037559529263591:0.48104206369300484;157:0.25381141506216598:0.89754063998018196;
68,320,400,3:0.79391644430103003:0.69281047018112929;183:0.27042869962014893:0.50718744618586131;363:0.55353467811460888:0.5513463628333467;
68,320,568,3:0.55353467811460888:0.5513463628333467;183:0.87588116049830167:0.79948141686971042;
68,390,600,9:0.86691491419841749:0.30161513787910527;141:0.85511305719267827:0.85491738895549796;273:0.37824720275333884:0.72221635116049243;405:0.39258963107234673:0.49415468948890329;537:0.78816706818342686:0.60235016947103359;
68,768,900,12:0.34119194143293607:0.36899622521931474;24:0.66332583058093708:0.84642800047687383;36:0.26803118590881542:0.86227745863440153;48:0.4530454551819833:0.32309554058005202;60:0.4976016210348016:0.8072690847152626;
69,320,400,2:0.26913334644819753:0.84480965686743337;158:0.62061248889266918:0.36059176232598167;314:0.73972422027897811:0.66455918278280901;
69,320,568,0:0.4251998212060773:0.65749434546694174;108:0.2429292311859764:0.81619427899682084;216:0.22872050454528656:0.46879337596524356;324:0.6248537209815771:0.45001707841527561;432:0.59624593714990237:0.35627329214911391;
69,390,600,3:0.47524655622488798:0.58483798279795285;183:0.16631583848281323:0.63401893745336957;363:0.40661335890587152:0.30071627381405636;543:0.54862857788069475:0.31834403388961213;
69,768,900,10:0.35597267029847157:0.69337112871112128;166:0.22223884068984134:0.82640546100087375;322:0.75319150462497297:0.3357416575689498;478:0.49250678137062437:0.54023426373587236;634:0.7953904184242887:0.5097238231363006;
70,320,400,180:0.22392644511807988:0.31887095714525016;312:0.87782556516717936:0.8494268511175791;444:0.79433897421864297:0.45598636241291551;576:0.34242114277756186:0.71930059986453543;708:0.5666032281233595:0.54836146611928505;
70,320,568,180:0.30089369191950216:0.33330673269397898;360:0.5020266596352928:0.33829106238598938;540:0.14675165665003689:0.69574177878839893;
70,390,600,180:0.52393894373658334:0.39385329372855055;336:0.40188324370263506:0.69700653027391013;492:0.51250187227052713:0.71108057641294531;648:0.43805304747041346:0.69461098422193146;804:0.30068099453890906:0.36947021972399452;
70,768,900,180:0.6190667947152797:0.66499783126749235;360:0.14032210802918826:0.5751916177378622;540:0.28395992667276193:0.74230176605489429;720:0.3779529462215992:0.53308889365573986;900:0.29260816420379254:0.39962746608524474;
71,320,400,2:0.62998935465679984:0.49372236147999216;158:0.18467699983937558:0.50649668002104786;314:0.87424498748796753:0.69972438955971428;
71,320,568,3:0.75569371604667224:0.34331889388989051;183:0.28179712415405128:0.81892929086332433;363:0.68348348942975501:0.631877376971828;543:0.86068062671864565:0.36435355235261691;723:0.67545879015227184:0.48375995279108314;
71,390,600,2:0.39730023136058951:0.72487182472184253;158:0.62998935465679984:0.49372236147999216;314:0.18467699983937558:0.50649668002104786;470:0.87424498748796742:0.69972438955971428;626:0.75569371604667235:0.34331889388989051;
71,768,900,8:0.56046232733674972:0.86801769708175425;116:0.42683049368856746:0.40416354069046379;224:0.76158124360873891:0.83354344921401835;332:0.22410302810482066:0.37344887689225559;440:0.52161967154398414:0.53327008305499457;
72,320,400,0:0.87810933689612924:0.54732156843193935;108:0.17408541325632751:0.68900516545900881;216:0.13557359044290779:0.68558053191581481;
72,320,568,1:0.17408541325632751:0.68900516545900892;133:0.13557359044290779:0.68558053191581481;
72,390,600,1:0.65130222430649021:0.53261877013556791;133:0.33862719096158572:0.31324616552993695;265:0.47761277927717843:0.42940928637528686;397:0.72222339079800535:0.71314814599912202;529:0.16692009268999597:0.4018359558602469;
72,768,900,8:0.60824983423779622:0.41201550190803538;116:0.40756872826714358:0.87622975988047402;224:0.32880258118416383:0.58779656153649773;332:0.60565476326800016:0.71210433273078411;440:0.52353320125709779:0.85191450148787418;
73,320,400,2:0.45763549027012151:0.43455434877560561;158:0.25338087227626177:0.77727688943571027;314:0.20989315216842055:0.45073740604008927;470:0.4072189599708359:0.63807225299988601;626:0.65179676929043262:0.69391271025000567;
73,320,568,1:0.77829325545239836:0.58683448539656968;133:0.7529686437051738:0.87423745076786186;265:0.56839826689732798:0.59476540795482702;397:0.78169981390784737:0.49306734556877801;529:0.70186628004559337:0.36350198345100465;
73,390,600,16:0.65612555405382389:0.66756865318115433;124:0.16409069059941078:0.4050486369868852;232:0.36770431615985372:0.57313607662865584;340:0.443188047583571:0.31382114703893799;448:0.85266566513997866:0.62373978902199223;
73,768,900,13:0.66190447831978971:0.80921017838652975;49:0.35391808940183761:0.66872773329718038;85:0.78817010618713168:0.65389167792786351;121:0.558642950993125:0.72173581032243361;157:0.27383825938814643:0.50206740720793519;
74,320,400,0:0.43965320532062879:0.85893776851490333;108:0.20343795266328574:0.63094398775050675;216:0.64371956053868262:0.80894333568546406;324:0.49260415589954015:0.36328204246163298;432:0.33460307786706212:0.8727268649888551;
74,320,568,0:0.43965320532062879:0.85893776851490333;108:0.20343795266328574:0.63094398775050675;216:0.64371956053868262:0.80894333568546406;324:0.49260415589954015:0.36328204246163298;432:0.33460307786706212:0.8727268649888551;
74,390,600,0:0.43965320532062879:0.85893776851490333;108:0.20343795266328574:0.63094398775050675;216:0.64371956053868262:0.80894333568546406;324:0.49260415589954015:0.36328204246163298;432:0.33460307786706212:0.8727268649888551;
74,768,900,14:0.35103638497799694:0.89145118634275211;74:0.77157204798827106:0.46455792078277602;134:0.71841342275678632:0.53837430392111085;194:0.15301013188607898:0.87098019748881994;254:0.82864944873854862:0.87253491491944346;
75,320,400,8:0.1403562446589959:0.57658904777664077;116:0.33829920930287938:0.57574839588674143;224:0.49240226527124975:0.72566612910358375;332:0.87363311587832515:0.48649678640386873;
75,320,568,3:0.16134115470674287:0.61606271629225207;183:0.58594331709961112:0.6109564735561317;363:0.68105908186826758:0.66714040348352699;543:0.52245542228604069:0.50501396659610343;
75,390,600,10:0.12697130922793665:0.81556449086834104;166:0.18168243214636293:0.48355320298120508;322:0.64146203384647005:0.49862469085166006;478:0.35760133115022336:0.73271378252792074;
75,768,900,4:0.41174693975667082:0.45860244211055451;16:0.26969688458262375:0.48067623614667632;28:0.35580961797705041:0.84399340088951846;40:0.35053552859173243:0.43730818065491328;
76,320,400,180:0.25464215816546676:0.4548069353109751;360:0.61196858483159544:0.87073002465426641;
76,320,568,180:0.51367465819144398:0.31555114399906997;288:0.66114058290012456:0.51554908666671906;396:0.77108099409468434:0.64110785456779085;
76,390,600,180:0.51367465819144398:0.31555114399906997;288:0.66114058290012456:0.51554908666671906;396:0.77108099409468445:0.64110785456779085;
76,768,900,180:0.51367465819144398:0.31555114399906997;288:0.66114058290012456:0.51554908666671906;396:0.77108099409468434:0.64110785456779085;
77,320,400,3:0.66825491389843572:0.88042914810790918;183:0.16634502171917209:0.73258748875315249;363:0.36165077258915646:0.81611341807251248;
77,320,568,5:0.62979157438862599:0.50712227538832833;41:0.19394374770750444:0.60809624523244232;77:0.12663510608666168:0.41782958090803379;
77,390,600,0:0.14459811477421849:0.51202611317516245;108:0.15044876528271039:0.78483022290365501;216:0.37927483734357237:0.83338925099764039;
77,768,900,2:0.69386979301364082:0.85407595870855468;158:0.66825491389843572:0.88042914810790918;314:0.16634502171917209:0.73258748875315249;
78,320,400,14:0.53566307887928954:0.63625823828517936;74:0.32239336162313975:0.77754292998122265;
78,320,568,3:0.6341615275390069:0.58577244108273951;183:0.74621117262023151:0.8443128201641259;
78,390,600,0:0.79437309953305335:0.64401455493843596;108:0.57340232626698184:0.49536045013928437;
78,768,900,4:0.46221587209555476:0.83111504719688123;16:0.61869257061535776:0.42308811879154917;
79,320,400,180:0.13970836213120486:0.34808202482213912;336:0.87865981246831737:0.45929132399444184;492:0.80787096506052836:0.57374713432442614;
79,320,568,180:0.80787096506052836:0.57374713432442614;360:0.87681348941895099:0.31444361920211428;540:0.79516441724685261:0.45257783129644902;
79,390,600,180:0.13970836213120486:0.34808202482213912;336:0.87865981246831737:0.45929132399444178;492:0.80787096506052825:0.57374713432442614;
79,768,900,180:0.42356142536283187:0.57693855512906789;288:0.73848965184311266:0.56051403546927192;396:0.78440089528062662:0.4101394715702204;
80,320,400,6:0.80705978593186811:0.73423610204494016;66:0.14167122615152761:0.3238711509341291;
80,320,568,17:0.82283758724385991:0.49493958254492187;149:0.72733758602069098:0.39424468597542039;
80,390,600,20:0.70939454228482934:0.39618922814667118;32:0.42486698078726393:0.83605756781944152;
80,768,900,15:0.16949285881012455:0.76974015158981701;99:0.8029751152178165:0.50045101489760346;
81,320,400,4:0.83257542379147631:0.75206066028596008;16:0.63365591994660997:0.57661121659670489;28:0.28308017064344582:0.31974808083692569;
81,320,568,0:0.48448322379731545:0.79235414317914032;108:0.62554854425349293:0.84005141061458066;216:0.21334074578165851:0.31482693418760149;
81,390,600,0:0.48448322379731534:0.79235414317914032;108:0.62554854425349293:0.84005141061458066;216:0.21334074578165849:0.31482693418760149;
81,768,900,2:0.27642278220130145:0.89775892713564875;158:0.546507507866826:0.57434092888771648;314:0.19275618073294706:0.76809475805362637;
82,320,400,0:0.18689045290676215:0.53946052579757253;108:0.71328963744318186:0.76545174565790797;
82,320,568,2:0.68349515368112412:0.68202116309675154;158:0.54771595517811622:0.66298755322485048;
82,390,600,4:0.38936239142666929:0.35612032826125717;16:0.26977289122827974:0.33341463581977893;
82,768,900,5:0.77933910810913931:0.6576518004650298;41:0.33791615302166661:0.47189855803886072;
83,320,400,2:0.31192797319362497:0.51191553117259081;158:0.21466859598551205:0.52920138888911217;314:0.62181383166353732:0.44551372222893271;
83,320,568,0:0.54989970141913558:0.8006463702326343;108:0.809208657858979:0.46423984818772368;216:0.17943629023358193:0.53142983229225749;
83,390,600,2:0.16661721804443419:0.40435524066421025;158:0.22402162580945609:0.34703779096686338;314:0.5237888244551876:0.37985812484908815;
83,768,900,16:0.32632563396735603:0.81606625305623526;124:0.71549026271471339:0.61846488636308694;232:0.23011059009013213:0.79485999487215131;
84,320,400,3:0.16834233873871229:0.7565792508838779;183:0.1326824723778687:0.42322703961314817;
84,320,568,1:0.67233485636126333:0.4652411981668213;133:0.20345418109836239:0.85772593523259011;
84,390,600,2:0.44397275416421528:0.50839410607334057;158:0.35912579248717558:0.40272914504800034;
84,768,900,16:0.83955636377140019:0.3489474964127266;124:0.76128997736916337:0.6442657034817233;
85,320,400,0:0.80402383785496556:0.61932874086903689;108:0.15691782829041268:0.74799579358479917;
85,320,568,0:0.80402383785496556:0.61932874086903689;108:0.15691782829041268:0.74799579358479917;
85,390,600,0:0.80402383785496556:0.61932874086903689;108:0.15691782829041268:0.74799579358479917;
85,768,900,0:0.80402383785496545:0.61932874086903689;108:0.15691782829041268:0.74799579358479917;
86,320,400,3:0.16126693849293411:0.46016632991542705;183:0.6806006084155346:0.7300197247726854;363:0.25225123813807082:0.45895965793350951;
86,320,568,0:0.87473399195679968:0.84691883719625327;108:0.2057327425004925:0.73685274511872689;216:0.71545282282234268:0.55108722657860465;
86,390,600,2:0.56340247837078539:0.68760476211632249;158:0.25639319722143722:0.44350973592007886;314:0.16126693849293411:0.46016632991542705;
86,768,900,0:0.87473399195679968:0.84691883719625327;108:0.20573274250049253:0.73685274511872689;216:0.71545282282234268:0.55108722657860465;
87,320,400,0:0.81140134993446078:0.46401903256143923;108:0.56575408105223113:0.63873865126136209;216:0.59401310607394353:0.85738480848287812;
87,320,568,2:0.23274507362838195:0.44492400861752146;158:0.28212762268851754:0.65875362429235751;314:0.68126814969878613:0.48794529506942669;
87,390,600,0:0.81140134993446067:0.46401903256143923;108:0.56575408105223113:0.63873865126136209;216:0.59401310607394353:0.85738480848287812;
87,768,900,1:0.15735346842931217:0.73902299823972672;133:0.45602125207509836:0.46618422171339002;265:0.27237083973056031:0.60707275136381877;
88,320,400,17:0.65604504371320382:0.50483189837634557;149:0.21664875516484011:0.82148019895793345;281:0.6016733211836367:0.74068214879679817;
88,320,568,2:0.62711298797008141:0.47788780525096702;158:0.26732586324426161:0.88853983071774745;314:0.12894834039583192:0.38883878314699494;
88,390,600,1:0.76714282063422201:0.8810193257251967;133:0.24879976942509355:0.6725254423623217;265:0.26241592547526615:0.47870018268142162;
88,768,900,3:0.55533263053789239:0.34293514119186724;183:0.71277529103299342:0.72739028632350711;363:0.25086223322222195:0.50836151889982151;
89,320,400,0:0.41475140872871685:0.70688593721798687;108:0.33785618355408231:0.68088046527890322;216:0.3084201482005372:0.49825721844322834;
89,320,568,2:0.43948735753239576:0.37616394777492734;158:0.86577634378276613:0.43344456656915609;314:0.71186638567265259:0.55883928804728566;
89,390,600,9:0.21061189903073704:0.75682418774100624;141:0.37548082633948632:0.8357017747023836;273:0.21140738132576642:0.57470913423636172;
89,768,900,0:0.4147514087287168:0.70688593721798676;108:0.33785618355408231:0.68088046527890334;216:0.3084201482005372:0.49825721844322829;
90,320,400,180:0.74263201156545455:0.3953165038243428;288:0.3554870092098073:0.54590528834208341;396:0.61047167265355107:0.77311069522067566;
90,320,568,180:0.61047167265355107:0.77311069522067566;312:0.41933393552291182:0.54229961568181284;444:0.61952914293647499:0.3757790400137016;
90,390,600,180:0.49180342001327843:0.33376286597086369;288:0.63576386780541638:0.30804957459914262;396:0.7740546022340995:0.42218151716108732;
90,768,900,180:0.74263201156545444:0.3953165038243428;288:0.3554870092098073:0.54590528834208341;396:0.61047167265355107:0.77311069522067566;
91,320,400,1:0.36381810482027843:0.74991274278213038;133:0.33777715404517283:0.53675672932910756;
91,320,568,0:0.87299590809102234:0.58684847908965598;108:0.55332554014058311:0.85763633001036954;216:0.46836658601955045:0.62332193656711221;
91,390,600,1:0.46836658601955045:0.62332193656711221;133:0.36381810482027843:0.74991274278213038;265:0.33777715404517289:0.53675672932910756;
91,768,900,4:0.74049720761958204:0.74428556922674538;16:0.55057045920651537:0.72568542584568474;28:0.17263492044205819:0.50279000891390835;
92,320,400,18:0.23122319626729015:0.46760524336408144;174:0.15544551122625649:0.899843124445451;330:0.43684464308077287:0.6922092962887253;
92,320,568,6:0.16914700553727685:0.33257520435580484;66:0.24687330331429491:0.44909189358373747;126:0.24291858510929537:0.48666340244861805;
92,390,600,9:0.29950890254415158:0.60001853397109173;141:0.39169684562937795:0.49994636702790007;273:0.25189054171202563:0.33501725191080023;
92,768,900,22:0.34450370481228826:0.86563995072311806;82:0.25958977964840502:0.58773228571294012;142:0.28561164711130427:0.79066774710558252;
93,320,400,180:0.56027036142089148:0.82415959583467502;288:0.28911575608735512:0.36301668374268387;396:0.22202907950787304:0.61247201105481497;
93,320,568,180:0.56027036142089148:0.82415959583467502;288:0.28911575608735512:0.36301668374268387;396:0.22202907950787304:0.61247201105481497;
93,390,600,180:0.20754137363273795:0.56241403321050809;312:0.61709256408020785:0.40814274359664487;444:0.43255356800254774:0.831360025994901;
93,768,900,180:0.45934540750209535:0.84472402031917593;240:0.4497274987072894:0.30069363121186715;300:0.39991892170653603:0.80765737203279231;
94,320,400,0:0.71671989712555262:0.65128345716845526;108:0.53281174960646194:0.53298105114466976;216:0.28934467003275227:0.36942034900083276;
94,320,568,4:0.76373218565835199:0.54650763489013165;16:0.82952873742416533:0.87696924899736572;28:0.81678099800631832:0.85725475662980855;
94,390,600,1:0.40054726155219816:0.75829779134775777;133:0.47217139788448481:0.79192138595899753;265:0.78900927966571111:0.75760806370158207;
94,768,900,5:0.54330286013936879:0.53746733377796529;41:0.55446170870103817:0.52382738281134711;77:0.41465828024276036:0.50450556419932424;
95,320,400,0:0.31635630145061078:0.66993571978863609;108:0.29486465796680034:0.48382521784663096;216:0.71757538721083369:0.68679661911951317;
95,320,568,7:0.38637146953045864:0.32354007039361915;91:0.21200185461045037:0.42451798685621356;175:0.39581713202778551:0.44821258370795247;
95,390,600,1:0.46832294830829385:0.68943287764891337;133:0.53465008930643521:0.5752857109496472;265:0.30861918671670346:0.69584170951859436;
95,768,900,12:0.48322231657479975:0.86939026094624405;24:0.40395769235039269:0.7028832262346898;36:0.22560404634756206:0.35340049002114604;
96,320,400,3:0.52936984170015089:0.46040291024509428;183:0.79342141338335603:0.30167379640963421;363:0.72918306516660369:0.67068897455767273;
96,320,568,2:0.62538504154142649:0.49321730387916507;158:0.52936984170015089:0.46040291024509433;314:0.79342141338335603:0.30167379640963421;
96,390,600,2:0.62538504154142649:0.49321730387916507;158:0.52936984170015089:0.46040291024509428;314:0.79342141338335603:0.30167379640963421;
96,768,900,13:0.22689937960797787:0.68491670121104664;49:0.34119055133166309:0.82387862443339921;85:0.40613934464516116:0.60149573580063587;
97,320,400,0:0.74451787748282716:0.70294528137476675;108:0.21454395962409603:0.57826225877989745;216:0.30132174337891038:0.37125217872191363;
97,320,568,0:0.74451787748282716:0.70294528137476675;108:0.21454395962409603:0.57826225877989745;216:0.30132174337891038:0.37125217872191363;
97,390,600,3:0.29669119845971348:0.40343834980876075;183:0.68281971555757881:0.46966310675703854;363:0.20013528421007309:0.43549447263826502;
97,768,900,0:0.74451787748282727:0.70294528137476664;108:0.21454395962409603:0.57826225877989734;216:0.30132174337891038:0.37125217872191363;
98,320,400,180:0.37891761822051023:0.73066224885098308;312:0.31179103058216151:0.82012651242537671;
98,320,568,180:0.36670641224750389:0.30022479587707512;288:0.22779221803623489:0.76392383940246644;396:0.42853868450466182:0.34965112238920903;
98,390,600,180:0.36670641224750389:0.30022479587707512;288:0.22779221803623489:0.76392383940246644;396:0.42853868450466182:0.34965112238920903;
98,768,900,180:0.74128744751437248:0.37323246609032895;360:0.80332139946560555:0.67958067324438387;540:0.26445711399037874:0.61390195074863563;
99,320,400,11:0.71664455355234236:0.71634841047302633;191:0.58667814230144244:0.65617209176905589;371:0.1774544664917023:0.8083710162507145;
99,320,568,3:0.64704205896499245:0.49614211080781773;183:0.43116491444429428:0.7404835311539022;363:0.65854148254313616:0.46922310895512009;
99,390,600,0:0.66913015043151836:0.79916884868704874;108:0.67788758106235791:0.72060543057016746;216:0.26691795925938477:0.88640883894156897;
99,768,900,5:0.50770293385353482:0.87517777850606315;41:0.75909537168481966:0.42518595249745111;77:0.78549757998025449:0.59445013144595915;
100,320,400,10:0.59483242961440586:0.38730450456572202;166:0.55336408439230922:0.33906749895673322;322:0.35819355697342098:0.43023945556151683;
100,320,568,1:0.27968188005261341:0.57164394149917919;133:0.78130840259229228:0.33820862391615658;265:0.59447703601732038:0.61400864937471256;
100,390,600,0:0.63007828431506363:0.54722783816210496;108:0.52005067323395826:0.38916290553912186;216:0.23910042371684367:0.41188030985019669;
100,768,900,18:0.45423243787655143:0.63626679645385975;174:0.74122799985520904:0.35340377797755568;330:0.6531306723276753:0.53134327497615708;
"""
