import SwiftUI
import XCTest
@testable import GemimiPet

@MainActor
final class UpdaterAndOnboardingTests: XCTestCase {
    private var tempDir: URL!
    private var defaults: UserDefaults!
    private var suite = ""

    override func setUp() async throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("gemimi_update_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        suite = "gemimi.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: tempDir)
    }

    nonisolated private static func feed(
        tag: String, asset: String = "GemimiPet-macOS-universal.zip", digest: String? = "sha256:AB12",
        base: String = AppUpdater.downloadPrefix
    ) -> Data {
        let digestField = digest.map { "\"\($0)\"" } ?? "null"
        return Data("""
        {"tag_name":"\(tag)","html_url":"https://github.com/Skyminers/GemimiPet/releases/tag/\(tag)","assets":[
          {"name":"SHA256SUMS.txt","size":1,"digest":null,"browser_download_url":"\(base)\(tag)/SHA256SUMS.txt"},
          {"name":"\(asset)","size":42,"digest":\(digestField),"browser_download_url":"\(base)\(tag)/\(asset)"}]}
        """.utf8)
    }

    // MARK: - Finding a release

    func testVersionOrdering() {
        XCTAssertTrue(AppUpdater.isVersion("1.6.1", newerThan: "1.6.0"))
        XCTAssertTrue(AppUpdater.isVersion("1.10.0", newerThan: "1.9.9"))
        XCTAssertTrue(AppUpdater.isVersion("2.0", newerThan: "1.9.9"))
        XCTAssertFalse(AppUpdater.isVersion("1.6", newerThan: "1.6.0"))
        XCTAssertFalse(AppUpdater.isVersion("1.5.2", newerThan: "1.6.0"))
        XCTAssertFalse(AppUpdater.isVersion("1.7.0-beta", newerThan: "1.6.0"))
    }

    func testOnlyOffersNewerVerifiableReleasesFromThisRepository() throws {
        let release = try XCTUnwrap(try AppUpdater.newerRelease(in: Self.feed(tag: "v1.7.0"), than: "1.6.0"))
        XCTAssertEqual(release.version, "1.7.0")
        XCTAssertEqual(release.sha256, "ab12")
        XCTAssertNil(try AppUpdater.newerRelease(in: Self.feed(tag: "v1.6.0"), than: "1.6.0"))
        XCTAssertNil(try AppUpdater.newerRelease(in: Self.feed(tag: "v1.7.0", asset: "other.zip"), than: "1.6.0"), "archive still uploading")
        XCTAssertNil(try AppUpdater.newerRelease(in: Self.feed(tag: "v1.7.0", digest: nil), than: "1.6.0"))
        XCTAssertNil(try AppUpdater.newerRelease(in: Self.feed(tag: "v1.7.0", base: "https://example.com/"), than: "1.6.0"))
        XCTAssertThrowsError(try AppUpdater.newerRelease(in: Data("{}".utf8), than: "1.6.0"))
    }

    func testAutomaticCheckRunsDailyAndAnnouncesEachVersionOnce() async {
        let requests = Counter()
        let updater = AppUpdater(currentVersion: "1.6.0", defaults: defaults) { _ in
            requests.increment()
            return Self.feed(tag: requests.value == 1 ? "v1.6.0" : "v1.7.0")
        }
        var allowed = false, canAnnounce = false, announced: [String] = []
        updater.isAutomaticCheckAllowed = { allowed }
        updater.onNewVersion = { release in
            if canAnnounce { announced.append(release.version) }
            return canAnnounce
        }
        let start = Date()
        await updater.automaticCheck(now: start)
        XCTAssertEqual(requests.value, 0, "switched off means no request at all")

        allowed = true
        await updater.automaticCheck(now: start)
        await updater.automaticCheck(now: start.addingTimeInterval(3600))
        XCTAssertEqual(requests.value, 1)

        await updater.automaticCheck(now: start.addingTimeInterval(25 * 3600))
        XCTAssertEqual(requests.value, 2)
        XCTAssertEqual(updater.phase.shortTitle, "更新 1.7.0")
        XCTAssertEqual(announced, [], "held back while quiet")

        canAnnounce = true
        await updater.automaticCheck(now: start.addingTimeInterval(26 * 3600))
        await updater.automaticCheck(now: start.addingTimeInterval(27 * 3600))
        XCTAssertEqual(announced, ["1.7.0"])
    }

    func testFailedCheckIsRetriedAndLeavesNoOffer() async {
        let requests = Counter()
        let updater = AppUpdater(currentVersion: "1.6.0", defaults: defaults) { _ in
            requests.increment()
            throw URLError(.notConnectedToInternet)
        }
        updater.isAutomaticCheckAllowed = { true }
        await updater.automaticCheck()
        await updater.automaticCheck()
        XCTAssertEqual(requests.value, 2)
        XCTAssertEqual(updater.phase, .idle)
    }

    // MARK: - Installing

    private func makeApp(_ name: String, version: String, bundleID: String = AppUpdater.bundleID) throws -> URL {
        let app = tempDir.appendingPathComponent("\(name)/GemimiPet.app", isDirectory: true)
        let macOS = app.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: "/usr/bin/true", toPath: macOS.appendingPathComponent("GemimiPet").path)
        let info: NSDictionary = [
            "CFBundleIdentifier": bundleID, "CFBundleShortVersionString": version,
            "CFBundleExecutable": "GemimiPet", "CFBundlePackageType": "APPL"
        ]
        try info.write(to: app.appendingPathComponent("Contents/Info.plist"))
        try run("/usr/bin/codesign", ["--force", "--sign", "-", app.path])
        return app
    }

    private func zip(_ app: URL) throws -> URL {
        let archive = tempDir.appendingPathComponent("\(UUID().uuidString).zip")
        try run("/usr/bin/ditto", ["-c", "-k", "--keepParent", app.path, archive.path])
        return archive
    }

    private func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, tool)
    }

    private func version(of app: URL) -> String? {
        NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
    }

    func testUnpackRejectsAnythingButTheAnnouncedIntactApp() throws {
        let good = try zip(try makeApp("good", version: "1.7.0"))
        XCTAssertEqual(version(of: try AppUpdater.unpack(good, version: "1.7.0", into: tempDir.appendingPathComponent("o1"))), "1.7.0")
        XCTAssertThrowsError(try AppUpdater.unpack(good, version: "1.8.0", into: tempDir.appendingPathComponent("o2")))

        let stranger = try zip(try makeApp("stranger", version: "1.7.0", bundleID: "com.example.other"))
        XCTAssertThrowsError(try AppUpdater.unpack(stranger, version: "1.7.0", into: tempDir.appendingPathComponent("o3")))

        let tampered = try makeApp("tampered", version: "1.7.0")
        try Data("x".utf8).write(to: tampered.appendingPathComponent("Contents/extra"))
        XCTAssertThrowsError(try AppUpdater.unpack(try zip(tampered), version: "1.7.0", into: tempDir.appendingPathComponent("o4")))
    }

    func testSwapReplacesTheAppAndRestoresItOnFailure() throws {
        let app = try makeApp("installed", version: "1.6.0")
        let work = tempDir.appendingPathComponent("work", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        XCTAssertThrowsError(try AppUpdater.swap(app, with: tempDir.appendingPathComponent("missing.app"), workDir: work))
        XCTAssertEqual(version(of: app), "1.6.0")

        try AppUpdater.swap(app, with: try makeApp("fresh", version: "1.7.0"), workDir: work)
        XCTAssertEqual(version(of: app), "1.7.0")
        XCTAssertEqual(version(of: work.appendingPathComponent("previous.app")), "1.6.0")
    }

    func testRelaunchHelperWaitsForExitThenOpensAndCleansUp() async throws {
        let work = tempDir.appendingPathComponent("work 目录", isDirectory: true)
        let marker = tempDir.appendingPathComponent("opened app", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let old = Process()
        old.executableURL = URL(fileURLWithPath: "/bin/sleep")
        old.arguments = ["1"]
        try old.run()
        // `mkdir` stands in for `open`, so nothing is launched.
        try AppUpdater.relaunchAfterExit(app: marker, cleaning: work, pid: old.processIdentifier, opener: "/bin/mkdir")
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path), "must wait for the old process")
        for _ in 0..<50 where FileManager.default.fileExists(atPath: work.path) { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: work.path))
    }

    func testDiskImageAndTranslocatedCopiesAreNotReplaced() throws {
        XCTAssertTrue(AppUpdater.canReplace(try makeApp("here", version: "1")))
        XCTAssertFalse(AppUpdater.canReplace(URL(fileURLWithPath: "/private/var/folders/x/AppTranslocation/y/d/GemimiPet.app")))
        XCTAssertFalse(AppUpdater.canReplace(URL(fileURLWithPath: "/System/Applications/Calculator.app")))
    }

    /// Talks to GitHub, so it only runs on request: `GEMIMI_LIVE_UPDATE=1 swift test --filter testLive`.
    func testLiveReleaseDownloadsVerifiesAndSwaps() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GEMIMI_LIVE_UPDATE"] == "1")
        let updater = AppUpdater(currentVersion: "1.0.0", defaults: defaults)
        let found = try await updater.check()
        let release = try XCTUnwrap(found)
        let app = try makeApp("installed", version: "1.0.0")
        let work = tempDir.appendingPathComponent("work", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let ticks = Counter()
        let archive = try await AppUpdater.download(release, into: work) { _ in ticks.increment() }
        XCTAssertGreaterThan(ticks.value, 1, "progress should be reported")
        try AppUpdater.swap(app, with: try AppUpdater.unpack(archive, version: release.version, into: work), workDir: work)
        XCTAssertEqual(version(of: app), release.version)
    }

    // MARK: - Guide

    func testGuideShowsOnlyForNewUsersAndResumesAfterRestart() throws {
        let file = tempDir.appendingPathComponent("save.json")
        let fresh = GameState(saveFileURL: file)
        XCTAssertEqual(fresh.save.onboardingStep, 0)
        fresh.setOnboardingStep(OnboardingView.Step.keyboard.rawValue)
        XCTAssertEqual(GameState(saveFileURL: file).save.onboardingStep, 1, "granting the permission restarts the app")
        fresh.setOnboardingStep(nil)
        XCTAssertNil(GameState(saveFileURL: file).save.onboardingStep)

        try Data(#"{"totalKeystrokes":5}"#.utf8).write(to: file)
        let existing = GameState(saveFileURL: file)
        XCTAssertNil(existing.save.onboardingStep)
        XCTAssertFalse(existing.save.updateCheckDisclosed)
        XCTAssertTrue(existing.save.automaticUpdateChecks)
    }

    func testGuidePagesRender() throws {
        let state = GameState(saveFileURL: nil, loadExisting: false)
        for (index, scheme) in [ColorScheme.light, .dark, .light].enumerated() {
            state.save.onboardingStep = index
            let host = NSHostingView(rootView: OnboardingView(
                state: state, actions: .init(isPluginReady: { true })
            ).background(scheme == .dark ? Color.black : .white).environment(\.colorScheme, scheme))
            host.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            host.frame = CGRect(origin: .zero, size: OnboardingView.size)
            let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            XCTAssertEqual(host.fittingSize, OnboardingView.size)
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            if let folder = ProcessInfo.processInfo.environment["GEMIMI_SNAPSHOTS"] {
                try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(folder)/guide\(index).png"))
            }
        }
    }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int { lock.withLock { count } }
    func increment() { lock.withLock { count += 1 } }
}
