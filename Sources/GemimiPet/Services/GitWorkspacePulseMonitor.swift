import Foundation

/// Lightweight, zero-network local Git `.git/logs/HEAD` watcher.
/// Detects fresh `git commit` / `git merge` events in real time without spawning `git` polling subprocesses.
@MainActor
public final class GitWorkspacePulseMonitor {
    public private(set) var trackedLogsHeadURL: URL?
    private var fileDescriptor: Int32 = -1
    private var fileSource: DispatchSourceFileSystemObject?
    private var fallbackTimer: Timer?
    private var readOffset: UInt64 = 0

    public var onCommitDetected: ((String) -> Void)?
    public var onRepoTrackingChanged: ((Bool) -> Void)?

    public init() {}

    public func attachToWorkspace(path: String) {
        guard let logsURL = Self.resolveGitLogsHeadURL(forWorkspacePath: path) else {
            if trackedLogsHeadURL != nil {
                stop()
                onRepoTrackingChanged?(false)
            }
            return
        }
        if trackedLogsHeadURL?.standardizedFileURL == logsURL.standardizedFileURL, fileDescriptor >= 0 {
            return
        }

        stop()
        trackedLogsHeadURL = logsURL
        onRepoTrackingChanged?(true)

        // Seek straight to current EOF so historical reflog entries never replay on attach!
        if let attrs = try? FileManager.default.attributesOfItem(atPath: logsURL.path),
           let size = attrs[.size] as? NSNumber {
            readOffset = size.uint64Value
        } else {
            readOffset = 0
        }

        openDescriptorAndWatch(logsURL)
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.drainNewReflogLines()
            }
        }
    }

    public func stop() {
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        fileSource?.cancel()
        fileSource = nil
        fileDescriptor = -1
        trackedLogsHeadURL = nil
    }

    private func openDescriptorAndWatch(_ url: URL) {
        fileSource?.cancel()
        fileSource = nil
        fileDescriptor = open(url.path, O_RDONLY | O_EVTONLY)
        guard fileDescriptor >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .extend, .rename, .delete],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let flags = source.data
                self.drainNewReflogLines()
                if flags.contains(.rename) || flags.contains(.delete) {
                    if let currentURL = self.trackedLogsHeadURL {
                        self.openDescriptorAndWatch(currentURL)
                    }
                }
            }
        }
        source.setCancelHandler { [fd = fileDescriptor] in
            if fd >= 0 {
                close(fd)
            }
        }
        source.resume()
        fileSource = source
    }

    public func drainNewReflogLines() {
        guard let url = trackedLogsHeadURL,
              FileManager.default.fileExists(atPath: url.path),
              let handle = try? FileHandle(forReadingFrom: url) else {
            return
        }
        defer { try? handle.close() }

        let endOffset = (try? handle.seekToEnd()) ?? 0
        if endOffset < readOffset {
            readOffset = 0
        }
        guard endOffset > readOffset else { return }

        try? handle.seek(toOffset: readOffset)
        guard let chunk = try? handle.readToEnd(), !chunk.isEmpty,
              let lastNL = chunk.lastIndex(of: UInt8(ascii: "\n")) else {
            return
        }

        let completeSlice = chunk[chunk.startIndex...lastNL]
        readOffset += UInt64(completeSlice.count)

        guard let text = String(data: Data(completeSlice), encoding: .utf8) else { return }
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            if let commitSummary = Self.parseReflogCommitLine(String(line)) {
                onCommitDetected?(commitSummary)
            }
        }
    }

    /// Walks upward from `workspacePath` to locate `.git/logs/HEAD` (supporting both standard `.git/` directories and Git worktrees).
    nonisolated public static func resolveGitLogsHeadURL(forWorkspacePath workspacePath: String) -> URL? {
        var current = URL(fileURLWithPath: workspacePath).standardizedFileURL
        let fm = FileManager.default

        for _ in 0..<12 {
            let dotGit = current.appendingPathComponent(".git")
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: dotGit.path, isDirectory: &isDir) {
                if isDir.boolValue {
                    let logsHead = dotGit.appendingPathComponent("logs/HEAD")
                    if fm.fileExists(atPath: logsHead.path) {
                        return logsHead
                    }
                    return nil
                } else if let text = try? String(contentsOf: dotGit, encoding: .utf8) {
                    // Worktree `.git` file format: `gitdir: /path/to/.git/worktrees/branch`
                    for rawLine in text.split(whereSeparator: \.isNewline) {
                        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
                        if trimmed.hasPrefix("gitdir:") {
                            let gitDirRaw = trimmed.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
                            let resolvedGitDir = URL(fileURLWithPath: gitDirRaw, relativeTo: current).standardizedFileURL
                            let logsHead = resolvedGitDir.appendingPathComponent("logs/HEAD")
                            if fm.fileExists(atPath: logsHead.path) {
                                return logsHead
                            }
                        }
                    }
                    return nil
                }
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            current = parent
        }
        return nil
    }

    /// Extracts concise commit subject if the reflog line represents a local `commit` or `merge` (ignoring `checkout`, `reset`, `pull`, `clone`).
    nonisolated public static func parseReflogCommitLine(_ line: String) -> String? {
        guard let tabIdx = line.firstIndex(of: "\t") else { return nil }
        let actionPart = line[line.index(after: tabIdx)...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !actionPart.isEmpty else { return nil }

        let rawSubject: String
        if actionPart.hasPrefix("commit:") {
            rawSubject = String(actionPart.dropFirst("commit:".count))
        } else if actionPart.hasPrefix("commit (initial):") {
            rawSubject = String(actionPart.dropFirst("commit (initial):".count))
        } else if actionPart.hasPrefix("commit (amend):") {
            rawSubject = String(actionPart.dropFirst("commit (amend):".count))
        } else if actionPart.hasPrefix("commit (merge):") {
            rawSubject = String(actionPart.dropFirst("commit (merge):".count))
        } else if actionPart.hasPrefix("merge ") {
            if let colon = actionPart.firstIndex(of: ":") {
                rawSubject = String(actionPart[..<colon])
            } else {
                rawSubject = actionPart
            }
        } else {
            return nil
        }

        let cleaned = rawSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = cleaned.isEmpty ? "代码新星轨" : cleaned
        if fallback.count > 22 {
            return String(fallback.prefix(22)) + "…"
        }
        return fallback
    }
}
