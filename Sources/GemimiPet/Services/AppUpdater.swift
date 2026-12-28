import AppKit
import CryptoKit
import Foundation
import Security

/// A published version that can replace the running one.
public struct AppRelease: Equatable, Sendable {
    public let version: String
    public let archiveURL: URL
    public let sha256: String
    public let byteCount: Int
    public let pageURL: URL
}

public enum UpdateError: Error, Equatable {
    case badResponse
    case checksumMismatch
    case invalidBundle
    case notReplaceable

    var message: String {
        switch self {
        case .badResponse: return "没能从 GitHub 取到更新"
        case .checksumMismatch: return "下载的文件不完整，已丢弃"
        case .invalidBundle: return "更新包没有通过校验，已丢弃"
        case .notReplaceable: return "当前位置无法自动替换，请把 Gemimi 放进「应用程序」或手动下载"
        }
    }
}

/// Looks for a newer GitHub release once a day and, only after the user agrees, swaps the app and relaunches.
/// The version query is the app's only network request; it carries no usage data.
@MainActor
public final class AppUpdater: ObservableObject {
    public enum Phase: Equatable {
        case idle
        case checking
        case available(AppRelease)
        case downloading(AppRelease, progress: Double)
        case installing(AppRelease)

        /// Label for the panel; nil when there is nothing to offer.
        var shortTitle: String? {
            switch self {
            case .idle, .checking: return nil
            case let .available(release): return "更新 \(release.version)"
            case let .downloading(_, progress): return "下载 \(Int(progress * 100))%"
            case .installing: return "安装中"
            }
        }
    }

    nonisolated static let latestReleaseURL = URL(string: "https://api.github.com/repos/Skyminers/GemimiPet/releases/latest")!
    nonisolated static let downloadPrefix = "https://github.com/Skyminers/GemimiPet/releases/download/"
    nonisolated static let releasesPage = URL(string: "https://github.com/Skyminers/GemimiPet/releases/latest")!
    nonisolated static let bundleID = "com.skyminer.GemimiPet"
    nonisolated static let checkInterval: TimeInterval = 24 * 3600

    @Published public private(set) var phase: Phase = .idle

    /// Called once per new version found by an automatic check. Return false to be asked again later.
    public var onNewVersion: ((AppRelease) -> Bool)?
    public var isAutomaticCheckAllowed: () -> Bool = { false }
    /// The new version is in place and a helper is waiting for this process to exit.
    public var onReadyToRelaunch: (() -> Void)?

    public let currentVersion: String
    private let defaults: UserDefaults
    private let fetch: @Sendable (URL) async throws -> Data
    private var timer: Timer?

    private let lastCheckKey = "GemimiPet.LastUpdateCheck"
    private let announcedKey = "GemimiPet.AnnouncedUpdate"
    private static let updatedFromKey = "GemimiPet.UpdatedFrom"

    public init(
        currentVersion: String? = nil,
        defaults: UserDefaults = .standard,
        fetch: (@Sendable (URL) async throws -> Data)? = nil
    ) {
        self.currentVersion = currentVersion
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        self.defaults = defaults
        self.fetch = fetch ?? Self.fetchFromNetwork
    }

    // MARK: - Checking

    public func start() {
        guard timer == nil, Bundle.main.bundlePath.hasSuffix(".app") else { return }
        // Hourly rather than daily: a timer doesn't advance while the Mac sleeps.
        let timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.automaticCheck() }
        }
        timer.tolerance = 300
        self.timer = timer
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            await self?.automaticCheck()
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    func automaticCheck(now: Date = Date()) async {
        guard isAutomaticCheckAllowed() else { return }
        if phase == .idle {
            let last = defaults.object(forKey: lastCheckKey) as? Date ?? .distantPast
            // `abs` recovers from a clock that was once set far ahead.
            guard abs(now.timeIntervalSince(last)) >= Self.checkInterval else { return }
            // Offline: stay silent and try again on the next tick.
            guard (try? await check(now: now)) != nil else { return }
        }
        if case let .available(release) = phase,
           defaults.string(forKey: announcedKey) != release.version,
           onNewVersion?(release) == true {
            defaults.set(release.version, forKey: announcedKey)
        }
    }

    /// Returns the newer release, or nil when this is the latest.
    @discardableResult
    public func check(now: Date = Date()) async throws -> AppRelease? {
        switch phase {
        case .idle: break
        case let .available(release), let .downloading(release, _), let .installing(release): return release
        case .checking: return nil
        }
        phase = .checking
        do {
            let release = try Self.newerRelease(in: try await fetch(Self.latestReleaseURL), than: currentVersion)
            defaults.set(now, forKey: lastCheckKey)
            phase = release.map(Phase.available) ?? .idle
            return release
        } catch {
            phase = .idle
            throw error
        }
    }

    nonisolated static func newerRelease(in data: Data, than current: String) throws -> AppRelease? {
        struct Payload: Decodable {
            struct Asset: Decodable {
                let name: String
                let size: Int
                let digest: String?
                let browser_download_url: String
            }
            let tag_name: String
            let html_url: URL
            let assets: [Asset]
        }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data) else { throw UpdateError.badResponse }
        let version = payload.tag_name.hasPrefix("v") ? String(payload.tag_name.dropFirst()) : payload.tag_name
        guard isVersion(version, newerThan: current) else { return nil }
        // The archive may still be uploading right after a release is created: treat that as "nothing yet".
        guard let asset = payload.assets.first(where: { $0.name.hasSuffix("-macOS-universal.zip") }),
              asset.browser_download_url.hasPrefix(downloadPrefix),
              let url = URL(string: asset.browser_download_url),
              let digest = asset.digest, digest.hasPrefix("sha256:") else { return nil }
        return AppRelease(
            version: version, archiveURL: url, sha256: String(digest.dropFirst(7)).lowercased(),
            byteCount: asset.size, pageURL: payload.html_url
        )
    }

    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        func parts(_ version: String) -> [Int]? {
            let numbers = version.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
            return numbers.contains(nil) ? nil : numbers.compactMap { $0 }
        }
        guard var a = parts(candidate), var b = parts(current) else { return false }
        while a.count < b.count { a.append(0) }
        while b.count < a.count { b.append(0) }
        return b.lexicographicallyPrecedes(a)
    }

    // MARK: - Installing

    /// Downloads, verifies and swaps the app in. The running copy is untouched unless every check passes.
    public func install() async throws {
        guard case let .available(release) = phase else { return }
        let app = Bundle.main.bundleURL
        do {
            guard Self.canReplace(app) else { throw UpdateError.notReplaceable }
            phase = .downloading(release, progress: 0)
            let workDir = try FileManager.default.url(
                for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true
            )
            do {
                let archive = try await Self.download(release, into: workDir) { [weak self] progress in
                    Task { @MainActor [weak self] in
                        guard let self, case .downloading = self.phase else { return }
                        self.phase = .downloading(release, progress: progress)
                    }
                }
                phase = .installing(release)
                try await Task.detached {
                    let fresh = try Self.unpack(archive, version: release.version, into: workDir)
                    try Self.swap(app, with: fresh, workDir: workDir)
                }.value
            } catch {
                try? FileManager.default.removeItem(at: workDir)
                throw error
            }
            defaults.set(currentVersion, forKey: Self.updatedFromKey)
            try Self.relaunchAfterExit(app: app, cleaning: workDir)
            onReadyToRelaunch?()
        } catch {
            phase = .available(release)
            throw error
        }
    }

    /// The version this launch was updated from, reported once.
    public static func takeUpdatedFrom(defaults: UserDefaults = .standard) -> String? {
        defer { defaults.removeObject(forKey: updatedFromKey) }
        return defaults.string(forKey: updatedFromKey)
    }

    /// False for a copy running off the disk image or from a translocated, read-only path.
    nonisolated static func canReplace(_ app: URL) -> Bool {
        app.pathExtension == "app"
            && !app.path.contains("/AppTranslocation/")
            && FileManager.default.isWritableFile(atPath: app.path)
            && FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
    }

    nonisolated static func download(
        _ release: AppRelease, into directory: URL, onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (file, response) = try await session.download(from: release.archiveURL, delegate: DownloadProgress(onProgress))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.badResponse }
        let archive = directory.appendingPathComponent("update.zip")
        try FileManager.default.moveItem(at: file, to: archive)
        guard try sha256(of: archive) == release.sha256 else { throw UpdateError.checksumMismatch }
        return archive
    }

    nonisolated static func sha256(of file: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: file, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
    }

    /// Unzips and accepts only an intact, signed Gemimi of exactly the announced version.
    nonisolated static func unpack(_ archive: URL, version: String, into directory: URL) throws -> URL {
        let output = directory.appendingPathComponent("unpacked", isDirectory: true)
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", archive.path, output.path]
        ditto.standardError = FileHandle.nullDevice
        try ditto.run()
        ditto.waitUntilExit()
        let app = output.appendingPathComponent("GemimiPet.app", isDirectory: true)
        guard ditto.terminationStatus == 0,
              let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              info["CFBundleIdentifier"] as? String == bundleID,
              info["CFBundleShortVersionString"] as? String == version,
              isIntact(app) else { throw UpdateError.invalidBundle }
        return app
    }

    nonisolated static func isIntact(_ app: URL) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        return SecStaticCodeCheckValidity(code, flags, nil) == errSecSuccess
    }

    /// The old copy moves into `workDir` and stays there until this process has exited, since it is still running from it.
    nonisolated static func swap(_ app: URL, with fresh: URL, workDir: URL) throws {
        let files = FileManager.default
        let previous = workDir.appendingPathComponent("previous.app", isDirectory: true)
        try files.moveItem(at: app, to: previous)
        do {
            try files.moveItem(at: fresh, to: app)
        } catch {
            try files.moveItem(at: previous, to: app)
            throw error
        }
    }

    nonisolated static func relaunchAfterExit(
        app: URL, cleaning workDir: URL, pid: Int32 = ProcessInfo.processInfo.processIdentifier, opener: String = "/usr/bin/open"
    ) throws {
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/usr/bin/nohup")
        helper.arguments = [
            "/bin/sh", "-c",
            #"n=0; while kill -0 "$1" 2>/dev/null && [ $n -lt 150 ]; do sleep 0.1; n=$((n+1)); done; "$4" "$2"; rm -rf "$3""#,
            "--", String(pid), app.path, workDir.path, opener
        ]
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        try helper.run()
    }

    nonisolated private static let fetchFromNetwork: @Sendable (URL) async throws -> Data = { url in
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.badResponse }
        return data
    }
}

private final class DownloadProgress: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Double) -> Void
    private var observation: NSKeyValueObservation?
    private var lastPercent = 0

    init(_ onProgress: @escaping @Sendable (Double) -> Void) { self.onProgress = onProgress }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        observation = task.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
            guard let self else { return }
            let percent = Int(progress.fractionCompleted * 100)
            guard percent > self.lastPercent else { return }
            self.lastPercent = percent
            self.onProgress(progress.fractionCompleted)
        }
    }
}
