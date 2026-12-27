import Foundation
import SQLite3

// MARK: - Antigravity Hook Payload & Live Companion State

public enum AntigravityActivityPhase: Equatable {
    case idle
    case thinking(workspace: String?)
    case editingCode(fileName: String?)
    case runningCommand
    case researching(label: String)
    case backgroundTask(label: String)
    case awaitingUser(prompt: String?)
}

public struct AntigravityHookPayload: Decodable {
    public struct ToolCallInfo: Decodable {
        public var id: String?
        public var name: String?
        public var args: [String: AnyDecodableValue]?
    }

    public var hookEventName: String?
    public var conversationId: String?
    public var rootConversationId: String?
    public var artifactDirectoryPath: String?
    public var workspacePaths: [String]?
    public var cwd: String?
    public var modelName: String?
    public var lastUserInput: String?
    public var toolCall: ToolCallInfo?
    public var error: String?
    public var terminationReason: String?
    public var fullyIdle: Bool?
    /// Index of the model call within the current turn (`0` = the user just sent something).
    public var invocationNum: Int?
}

public enum AnyDecodableValue: Decodable, Equatable {
    case string(String)
    case bool(Bool)
    case number(Double)
    case array([AnyDecodableValue])
    case object([String: AnyDecodableValue])
    case other

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            self = .string(str)
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? container.decode(Double.self) {
            self = .number(n)
        } else if let arr = try? container.decode([AnyDecodableValue].self) {
            self = .array(arr)
        } else if let dict = try? container.decode([String: AnyDecodableValue].self) {
            self = .object(dict)
        } else {
            self = .other
        }
    }

    public var stringValue: String? {
        if case let .string(s) = self { return s }
        return nil
    }

    public var boolValue: Bool? {
        if case let .bool(b) = self { return b }
        return nil
    }

    public var numberValue: Double? {
        if case let .number(n) = self { return n }
        return nil
    }

    public var arrayValue: [AnyDecodableValue]? {
        if case let .array(a) = self { return a }
        return nil
    }

    public var objectValue: [String: AnyDecodableValue]? {
        if case let .object(d) = self { return d }
        return nil
    }
}

// MARK: - Antigravity Local Bridge & Global Plugin Installer

@MainActor
public final class AntigravityBridgeService {
    nonisolated public static let pluginDirectoryName = "gemimi-pet"
    nonisolated public static let currentPluginVersion = "1.6.0"

    private weak var state: GameState?
    private weak var brain: GardenerBrain?

    private let appSupportDir: URL
    public let eventsFileURL: URL
    public let listeningFlagURL: URL
    public let antigravityHomeURL: URL?

    private var fileSource: DispatchSourceFileSystemObject?
    private var pollTimer: Timer?
    private var reconcileTimer: Timer?
    private var readOffset: UInt64 = 0
    private var lastReconcileSignature: String = ""
    private var lastReconcileRunAt: Date = .distantPast
    private var reconciledSessionIDs: Set<String> = []
    private var lastHookEventBySession: [String: Date] = [:]
    private var lastBroadcastBoardSeqBySession: [String: Int] = [:]
    private var lastRoutineBoardBubbleAtBySession: [String: Date] = [:]
    private var lastSwarmWorkingCountBySession: [String: Int] = [:]
    private var workerJustSpokeUntil: [String: Date] = [:]
    private var watchedInode: ino_t = 0
    /// Which conversation (root or child) asked the question a session is currently waiting on.
    private var awaitingSourceBySession: [String: String] = [:]
    /// Sessions whose `Stop` hook just arrived; the SQLite summary can lag behind and still say RUNNING.
    private var recentlyStoppedAt: [String: Date] = [:]
    /// Plans/documents written with `RequestFeedback` this turn; the session waits on the user once the turn stops.
    private var pendingReviewBySession: [String: String] = [:]
    nonisolated static let awaitingUserTTL: TimeInterval = 30 * 60

    /// Fired when a session starts needing the user, and again (`nil`) once it no longer does.
    public var onAttentionChanged: ((_ sessionID: String, _ workspace: String?, _ event: AttentionEvent?) -> Void)?

    public init(
        state: GameState,
        brain: GardenerBrain,
        baseDirectoryURL: URL? = nil,
        antigravityHomeURL: URL? = nil
    ) {
        self.state = state
        self.brain = brain
        let resolvedSupportDir: URL
        if let baseDirectoryURL {
            resolvedSupportDir = baseDirectoryURL
            // Isolated test/custom directory -> only enable live local Antigravity DB discovery when explicitly provided
            self.antigravityHomeURL = antigravityHomeURL
        } else {
            resolvedSupportDir = AntigravityBridgeService.defaultSupportDirectoryURL()
                ?? FileManager.default.temporaryDirectory.appendingPathComponent("GemimiPetBridge", isDirectory: true)
            self.antigravityHomeURL = antigravityHomeURL ?? AntigravityBridgeService.defaultAntigravityHomeURL()
        }
        try? FileManager.default.createDirectory(at: resolvedSupportDir, withIntermediateDirectories: true)
        self.appSupportDir = resolvedSupportDir
        self.eventsFileURL = resolvedSupportDir.appendingPathComponent("agy_events.jsonl")
        self.listeningFlagURL = resolvedSupportDir.appendingPathComponent("agy_listening.flag")
    }

    nonisolated public static func defaultAntigravityHomeURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/antigravity", isDirectory: true)
    }

    nonisolated public static func defaultSupportDirectoryURL() -> URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = appSupport.appendingPathComponent("GemimiPet", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    nonisolated public static func globalPluginDirectoryURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/config/plugins/\(pluginDirectoryName)", isDirectory: true)
    }

    nonisolated public static func isGlobalPluginInstalled() -> Bool {
        let root = globalPluginDirectoryURL()
        let pluginJSON = root.appendingPathComponent("plugin.json")
        let hooksJSON = root.appendingPathComponent("hooks.json")
        let hookScript = root.appendingPathComponent("hooks/notify_pet.sh")
        return FileManager.default.fileExists(atPath: pluginJSON.path)
            && FileManager.default.fileExists(atPath: hooksJSON.path)
            && FileManager.default.fileExists(atPath: hookScript.path)
    }

    /// Every file of the bundled plugin, keyed by path relative to the plugin root.
    nonisolated static func bundledPluginFiles() -> [(path: String, contents: String)] {
        let logoSVG = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 128 128" width="128" height="128">
          <defs>
            <linearGradient id="bgGrad" x1="0%" y1="0%" x2="100%" y2="100%">
              <stop offset="0%" stop-color="#6B52E8"/>
              <stop offset="100%" stop-color="#36226A"/>
            </linearGradient>
            <linearGradient id="starGrad" x1="0%" y1="0%" x2="100%" y2="100%">
              <stop offset="0%" stop-color="#63F2FF"/>
              <stop offset="55%" stop-color="#C98BFF"/>
              <stop offset="100%" stop-color="#FFE07D"/>
            </linearGradient>
          </defs>
          <rect x="14" y="14" width="100" height="100" rx="26" fill="url(#bgGrad)"/>
          <path d="M36 44 L44 26 L56 40 Z" fill="#C98BFF"/>
          <path d="M92 44 L84 26 L72 40 Z" fill="#C98BFF"/>
          <path d="M64 30 Q68 58 96 64 Q68 70 64 98 Q60 70 32 64 Q60 58 64 30 Z" fill="url(#starGrad)"/>
          <circle cx="90" cy="38" r="5" fill="#FFE07D"/>
        </svg>
        """

        let pluginJSON = """
        {
          "name": "gemimi-pet",
          "displayName": "Gemimi · Antigravity Bridge",
          "version": "\(currentPluginVersion)",
          "description": "连接 Gemimi 桌面伴侣与 Antigravity：实时同步 AI 思考、3D 全息查阅、改写代码与终端动作，并在后台任务完工或报错时通过星光与气泡提醒。",
          "logo": "assets/logo.svg",
          "repository": "https://github.com/Skyminers/GemimiPet",
          "suggestedPrompts": [
            "帮我运行全量单元测试并汇报结果",
            "重构当前模块并保持所有测试通过",
            "检查当前仓库状态并总结最近的改动"
          ]
        }
        """

        let hooksJSON = """
        {
          "gemimi-pet-companion": {
            "SessionStart": [
              {
                "type": "command",
                "command": "/bin/sh ./hooks/notify_pet.sh session_start",
                "timeout": 5
              }
            ],
            "PreInvocation": [
              {
                "type": "command",
                "command": "/bin/sh ./hooks/notify_pet.sh pre_invocation",
                "timeout": 5
              }
            ],
            "PreToolUse": [
              {
                "matcher": "ask_question",
                "hooks": [
                  {
                    "type": "command",
                    "command": "/bin/sh ./hooks/notify_pet.sh pre_question",
                    "timeout": 5
                  }
                ]
              }
            ],
            "PostToolUse": [
              {
                "matcher": "",
                "hooks": [
                  {
                    "type": "command",
                    "command": "/bin/sh ./hooks/notify_pet.sh post_tool",
                    "timeout": 5
                  }
                ]
              }
            ],
            "Stop": [
              {
                "type": "command",
                "command": "/bin/sh ./hooks/notify_pet.sh stop",
                "timeout": 5
              }
            ]
          }
        }
        """

        let script = """
        #!/bin/sh
        # Ultra-fast (< 2ms) passive bridge from Antigravity lifecycle hooks to GemimiPet.
        PATH="/usr/bin:/bin:$PATH"
        MODE="${1:-other}"
        DIR="$HOME/Library/Application Support/GemimiPet"
        FLAG="$DIR/agy_listening.flag"
        OUT="$DIR/agy_events.jsonl"

        # `dd` buffers the whole event into ONE append so parallel sessions never interleave half-written JSON lines.
        if [ -f "$FLAG" ]; then
          if [ ! -f "$OUT" ] || [ "$(wc -c < "$OUT" 2>/dev/null || echo 0)" -lt 262144 ]; then
            { LC_ALL=C tr -d '\\r\\n'; printf '\\n'; } 2>/dev/null | dd ibs=65536 obs=1048576 2>/dev/null >> "$OUT" || true
          else
            cat >/dev/null 2>&1 || true
          fi
        else
          cat >/dev/null 2>&1 || true
        fi

        if [ "$MODE" = "stop" ]; then
          printf '{"decision":"stop"}\\n'
        else
          printf '{}\\n'
        fi
        """

        let readme = """
        # Gemimi · Antigravity Bridge

        Connects Antigravity agent lifecycle events (`SessionStart`, `PreInvocation`, `PostToolUse`, `Stop`) to the local **Gemimi** (GemimiPet) macOS desktop companion via a zero-network local pipe (`~/Library/Application Support/GemimiPet/agy_events.jsonl`).
        """

        return [
            ("assets/logo.svg", logoSVG),
            ("plugin.json", pluginJSON),
            ("hooks.json", hooksJSON),
            ("hooks/notify_pet.sh", script),
            ("README.md", readme)
        ]
    }

    /// Automatically installs or upgrades `~/.gemini/config/plugins/gemimi-pet/` on launch so ANY Mac connects to Antigravity out-of-the-box!
    /// Compares actual contents (not just the version), so hook fixes ship even without a version bump.
    @discardableResult
    nonisolated public static func ensureGlobalPluginUpToDate() -> Bool {
        let root = globalPluginDirectoryURL()
        let isCurrent = bundledPluginFiles().allSatisfy { file in
            (try? String(contentsOf: root.appendingPathComponent(file.path), encoding: .utf8)) == file.contents
        }
        let scriptPath = root.appendingPathComponent("hooks/notify_pet.sh").path
        if isCurrent, FileManager.default.isExecutableFile(atPath: scriptPath) {
            return true
        }
        return installOrUpdateGlobalPlugin()
    }

    /// Installs or refreshes the lightweight `gemimi-pet` plugin into `~/.gemini/config/plugins/gemimi-pet/`
    /// without touching `~/.gemini/config/config.json`.
    @discardableResult
    nonisolated public static func installOrUpdateGlobalPlugin() -> Bool {
        let root = globalPluginDirectoryURL()
        do {
            for file in bundledPluginFiles() {
                let url = root.appendingPathComponent(file.path)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try file.contents.write(to: url, atomically: true, encoding: .utf8)
            }
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: root.appendingPathComponent("hooks/notify_pet.sh").path
            )
            return true
        } catch {
            return false
        }
    }

    // MARK: - Lifecycle

    public func start() {
        stop()
        try? FileManager.default.createDirectory(at: appSupportDir, withIntermediateDirectories: true)
        try? "1".write(to: listeningFlagURL, atomically: true, encoding: .utf8)
        // Start fresh on launch so stale historical events never replay
        try? Data().write(to: eventsFileURL, options: .atomic)
        readOffset = 0

        armEventFileWatcher()

        let pollInterval: TimeInterval = (fileSource != nil) ? 1.8 : 0.65
        let timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.drainPendingEvents()
            }
        }
        timer.tolerance = 0.35
        pollTimer = timer

        if antigravityHomeURL != nil {
            reconcileFromAntigravityStore(force: true)
            let rTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.reconcileFromAntigravityStore(force: false)
                }
            }
            rTimer.tolerance = 0.5
            reconcileTimer = rTimer
        }
    }

    /// Watches the events file for appends. The watch is bound to the inode, so it must be re-armed if the file is ever replaced.
    private func armEventFileWatcher() {
        fileSource?.cancel()
        fileSource = nil
        watchedInode = 0

        let fd = open(eventsFileURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        var st = stat()
        if fstat(fd, &st) == 0 {
            watchedInode = st.st_ino
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.drainPendingEvents()
            }
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        fileSource = source
    }

    /// Empties the events file in place: an atomic rewrite would swap the inode and silently kill the watcher.
    /// Skipped when a hook appended after `expectedSize` was read, so no event is lost.
    private func compactEventsFile(expectedSize: UInt64) {
        let fd = open(eventsFileURL.path, O_WRONLY)
        guard fd >= 0 else { return }
        defer { close(fd) }
        var st = stat()
        guard fstat(fd, &st) == 0, UInt64(max(0, st.st_size)) == expectedSize else { return }
        if ftruncate(fd, 0) == 0 {
            readOffset = 0
        }
    }

    public func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        reconcileTimer?.invalidate()
        reconcileTimer = nil
        fileSource?.cancel()
        fileSource = nil
        watchedInode = 0
        awaitingSourceBySession.removeAll()
        recentlyStoppedAt.removeAll()
        pendingReviewBySession.removeAll()
        reconciledSessionIDs.removeAll()
        lastHookEventBySession.removeAll()
        lastBroadcastBoardSeqBySession.removeAll()
        lastRoutineBoardBubbleAtBySession.removeAll()
        lastSwarmWorkingCountBySession.removeAll()
        workerJustSpokeUntil.removeAll()
        lastReconcileSignature = ""
        try? FileManager.default.removeItem(at: listeningFlagURL)
        try? FileManager.default.removeItem(at: eventsFileURL)
    }

    // MARK: - Event Draining & Processing

    public func drainPendingEvents() {
        var st = stat()
        guard stat(eventsFileURL.path, &st) == 0 else { return }
        if fileSource != nil && st.st_ino != watchedInode {
            // File was deleted/replaced by someone else -> it's a brand-new stream.
            armEventFileWatcher()
            readOffset = 0
        }
        let statSize = UInt64(max(0, st.st_size))
        if statSize < readOffset {
            readOffset = 0
        }
        guard statSize > readOffset,
              let handle = try? FileHandle(forReadingFrom: eventsFileURL) else { return }
        defer { try? handle.close() }

        let endOffset = (try? handle.seekToEnd()) ?? 0
        if endOffset < readOffset {
            readOffset = 0
        }
        guard endOffset > readOffset else { return }

        try? handle.seek(toOffset: readOffset)
        guard let chunk = try? handle.readToEnd(), !chunk.isEmpty else { return }

        // Only advance up to the last complete newline so partial concurrent writes aren't split
        guard let lastNewlineIndex = chunk.lastIndex(of: UInt8(ascii: "\n")) else { return }
        let completeSlice = chunk[chunk.startIndex...lastNewlineIndex]
        readOffset += UInt64(completeSlice.count)

        // Decode line by line so one malformed event can't take the rest of the batch down with it
        for line in completeSlice.split(separator: UInt8(ascii: "\n")) {
            if let payload = try? JSONDecoder().decode(AntigravityHookPayload.self, from: Data(line)) {
                processPayload(payload)
            }
        }

        // Immediately compact once caught up past 16 KB so zero session data lingers on disk
        if readOffset > 16_384 && readOffset == endOffset {
            compactEventsFile(expectedSize: endOffset)
        }
    }

    public func processPayload(_ payload: AntigravityHookPayload) {
        guard let state, state.save.inputMode.allowsAntigravity else { return }

        let now = Date()
        let rawCID = payload.conversationId ?? "default"
        let rootCID = (payload.rootConversationId?.isEmpty == false) ? payload.rootConversationId! : rawCID
        let isChildConversation = (rootCID != rawCID)
        let sessionID = rootCID
        let eventName = payload.hookEventName ?? ""
        lastHookEventBySession[sessionID] = now

        if isChildConversation {
            if eventName == "Stop" {
                // A subagent finishing is NOT the root task finishing: just recall its own wisp.
                state.removeSubagentActivity(sessionID: sessionID, id: "sub:\(sessionID):\(rawCID)")
                return
            }
            if state.activeSessions[sessionID]?.isAwaitingUser == true,
               awaitingSourceBySession[sessionID] != rawCID {
                // Background subagents must not wipe the root session's pending question.
                return
            }
        }
        let wasAwaiting = (state.activeSessions[sessionID]?.isAwaitingUser == true)
        if wasAwaiting, eventName == "PostToolUse", payload.toolCall?.name != "ask_question" {
            // Another tool from the same batch finished while the question is still open.
            return
        }
        recentlyStoppedAt.removeValue(forKey: sessionID)
        defer {
            let current = state.activeSessions[sessionID]
            if let current, current.isAwaitingUser, !wasAwaiting {
                onAttentionChanged?(sessionID, current.workspace, .awaitingUser(prompt: current.focusDetail))
            } else if wasAwaiting && current?.isAwaitingUser != true {
                onAttentionChanged?(sessionID, current?.workspace, nil)
            }
            if current?.isAwaitingUser == true {
                if awaitingSourceBySession[sessionID] == nil {
                    awaitingSourceBySession[sessionID] = rawCID
                }
            } else {
                awaitingSourceBySession.removeValue(forKey: sessionID)
            }
        }

        let rawWorkspacePath = Self.extractWorkspacePath(from: payload)
        state.updateActiveWorkspacePath(rawWorkspacePath)
        let workspaceName = rawWorkspacePath.map { URL(fileURLWithPath: $0).lastPathComponent }
        let detectedMode = isChildConversation ? nil : Self.detectWorkMode(fromUserInput: payload.lastUserInput)
        let workGoal = isChildConversation ? nil : Self.summarizeGoalText(payload.lastUserInput, maxLength: 24)
        let priorMode = state.activeSessions[sessionID]?.workMode ?? .normal
        let hasSwarmFiles = Self.hasSwarmDirectory(artifactDirectoryPath: payload.artifactDirectoryPath, antigravityHome: antigravityHomeURL, sessionID: sessionID)
        let resolvedMode: AntigravityWorkMode = detectedMode ?? (hasSwarmFiles ? .swarm : priorMode)

        switch eventName {
        case "SessionStart":
            let wasIdle = (state.agyActivity == .idle)
            state.upsertAntigravitySession(
                id: sessionID,
                workspace: workspaceName,
                phase: .thinking(workspace: workspaceName),
                workMode: resolvedMode,
                workGoal: workGoal,
                isAwaitingUser: false,
                ttl: 90
            )
            state.triggerSpringImpulse(scaleX: 1.04, scaleY: 0.96)
            if !isChildConversation {
                triggerModeEntryCueIfNeeded(mode: resolvedMode, priorMode: .normal, workspace: workspaceName, isSessionStart: true)
            }
            brain?.syncAIChoreographyLoop(initialDelay: wasIdle ? 0.35 : nil)

        case "PreToolUse":
            // `ask_question` blocks until answered, so "waiting for you" must be raised before it runs, not after.
            guard payload.toolCall?.name == "ask_question" else { return }
            let firstQ = Self.extractFirstQuestion(from: payload.toolCall?.args)
            enterAwaitingUser(
                sessionID: sessionID, workspace: workspaceName, prompt: firstQ ?? "等待你选择方案",
                workMode: resolvedMode, workGoal: workGoal, bubble: "Antigravity 正在等你拍板确认喵✦"
            )

        case "PreInvocation":
            if payload.invocationNum == 0 && !isChildConversation {
                pendingReviewBySession.removeValue(forKey: sessionID)
            }
            let wasIdle = (state.agyActivity == .idle)
            let modeChanged = (detectedMode != nil && detectedMode != priorMode)
            state.upsertAntigravitySession(
                id: sessionID,
                workspace: workspaceName,
                phase: .thinking(workspace: workspaceName),
                workMode: resolvedMode,
                workGoal: workGoal,
                isAwaitingUser: false,
                clearError: true,
                ttl: 120
            )
            if modeChanged {
                triggerModeEntryCueIfNeeded(mode: resolvedMode, priorMode: priorMode, workspace: workspaceName, isSessionStart: false)
            } else if wasIdle {
                state.triggerSpringImpulse(scaleX: 1.02, scaleY: 0.98)
            }
            brain?.syncAIChoreographyLoop(initialDelay: wasIdle ? 0.25 : nil)

        case "PostToolUse":
            let toolName = payload.toolCall?.name ?? ""
            let rawErr = (payload.error ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            if toolName == "ask_question" {
                // Answered (or dismissed): back to work.
                state.upsertAntigravitySession(
                    id: sessionID,
                    workspace: workspaceName,
                    phase: .thinking(workspace: workspaceName),
                    workMode: resolvedMode,
                    workGoal: workGoal,
                    isAwaitingUser: false,
                    ttl: 120
                )
                brain?.syncAIChoreographyLoop()
                return
            }

            if !rawErr.isEmpty {
                let shortTool = Self.friendlyToolLabel(toolName)
                state.upsertAntigravitySession(
                    id: sessionID,
                    workspace: workspaceName,
                    phase: .runningCommand,
                    workMode: resolvedMode,
                    workGoal: workGoal,
                    isAwaitingUser: false,
                    errorSummary: "\(shortTool)报错",
                    errorAlertTTL: 14.0,
                    ttl: 90
                )
                state.live2dBridge.triggerHoloAlertGlitch(duration: 2.2)
                state.live2dBridge.playSignatureMotion(.holoGlitchStartle)
                // Peripheral ear-posture cue: instant 3D airplane ears + startled gasp on tool error!
                state.live2dBridge.flashEarPosture(.airplaneBack, duration: 3.4, flickAfter: true)
                let wsTag = workspaceName.map { "[\($0)] " } ?? ""
                state.say("\(wsTag)呜…刚执行的「\(shortTool)」报错啦，留意一下喵！", mood: .cpuOverheat, duration: 4.2)
                brain?.syncAIChoreographyLoop()
                return
            }

            if toolName == "update_focus" {
                let focusText = Self.summarizeGoalText(payload.toolCall?.args?["focus"]?.stringValue, maxLength: 26)
                let currentPhase = state.activeSessions[sessionID]?.phase ?? .thinking(workspace: workspaceName)
                state.upsertAntigravitySession(
                    id: sessionID,
                    workspace: workspaceName,
                    phase: currentPhase,
                    workMode: resolvedMode,
                    workGoal: workGoal,
                    focusDetail: focusText,
                    ttl: 120
                )
            } else if toolName == "update_steps" {
                let progress = Self.parseStepProgress(from: payload.toolCall?.args)
                let currentPhase = state.activeSessions[sessionID]?.phase ?? .thinking(workspace: workspaceName)
                state.upsertAntigravitySession(
                    id: sessionID,
                    workspace: workspaceName,
                    phase: currentPhase,
                    workMode: resolvedMode,
                    workGoal: workGoal,
                    stepProgress: progress,
                    ttl: 120
                )
            } else if toolName.contains("edit_file") || toolName.contains("write_file") {
                let targetPath = payload.toolCall?.args?["Path"]?.stringValue
                    ?? payload.toolCall?.args?["TargetFile"]?.stringValue
                let fileName = targetPath.map { URL(fileURLWithPath: $0).lastPathComponent }
                let requestFeedback = payload.toolCall?.args?["ArtifactMetadata"]?.objectValue?["RequestFeedback"]?.boolValue == true
                let isPlanDoc = (fileName?.lowercased().contains("implementation_plan") == true)
                let effectiveMode: AntigravityWorkMode = (resolvedMode == .normal && isPlanDoc) ? .plan : resolvedMode

                if requestFeedback {
                    // The agent usually wraps up with one more reply; `Stop` is when it's really the user's turn.
                    pendingReviewBySession[sessionID] = isPlanDoc ? "等你确认实施计划" : "等你查阅反馈"
                }
                state.upsertAntigravitySession(
                    id: sessionID,
                    workspace: workspaceName,
                    phase: .editingCode(fileName: fileName),
                    workMode: effectiveMode,
                    workGoal: workGoal,
                    isAwaitingUser: false,
                    ttl: 120
                )
                brain?.triggerAntigravityPulse(isCodeEdit: true)
            } else if toolName.contains("run_command") {
                let args = payload.toolCall?.args
                let isDaemon = args?["IsDaemon"]?.boolValue == true
                let waitMs = args?["WaitMsBeforeAsync"]?.numberValue
                let hasNotifyTimeout = args?["NotificationTimeoutSeconds"]?.numberValue != nil
                let isExplicitBackground = isDaemon || hasNotifyTimeout || (waitMs != nil && waitMs! <= 1000)
                let cmdSummary = Self.summarizeGoalText(args?["toolSummary"]?.stringValue, maxLength: 20)

                if isExplicitBackground {
                    let summary = cmdSummary ?? (isDaemon ? "常驻后台服务" : "后台终端任务")
                    brain?.triggerBackgroundTaskLaunch(
                        sessionID: sessionID,
                        workspace: workspaceName,
                        label: summary,
                        workMode: resolvedMode,
                        workGoal: workGoal
                    )
                } else {
                    state.upsertAntigravitySession(
                        id: sessionID,
                        workspace: workspaceName,
                        phase: .runningCommand,
                        workMode: resolvedMode,
                        workGoal: workGoal,
                        focusDetail: cmdSummary,
                        isAwaitingUser: false,
                        ttl: 120
                    )
                    state.live2dBridge.flashEarPosture(.listeningForward, duration: 3.8, flickAfter: false)
                    brain?.triggerAntigravityPulse(isCodeEdit: false)
                }
            } else if toolName == "schedule" {
                let isCron = (payload.toolCall?.args?["CronExpression"]?.stringValue?.isEmpty == false)
                let schedGoal = Self.summarizeGoalText(payload.toolCall?.args?["Prompt"]?.stringValue, maxLength: 24)
                let label = isCron ? "定时巡航任务" : "后台定时守望"
                let effectiveMode: AntigravityWorkMode = (resolvedMode == .normal) ? .goal : resolvedMode
                brain?.triggerBackgroundTaskLaunch(
                    sessionID: sessionID,
                    workspace: workspaceName,
                    label: label,
                    workMode: effectiveMode,
                    workGoal: workGoal ?? schedGoal
                )
            } else if toolName == "invoke_subagent" {
                let subType = (payload.toolCall?.args?["TypeName"]?.stringValue ?? "").lowercased()
                let role = Self.summarizeGoalText(payload.toolCall?.args?["Role"]?.stringValue, maxLength: 16) ?? "子星灵"
                let subGoal = Self.summarizeGoalText(payload.toolCall?.args?["Prompt"]?.stringValue, maxLength: 22)
                let wispKind = Self.resolveWispKind(forSubagentType: subType)
                let wispID = "sub:\(sessionID):\(payload.toolCall?.id ?? UUID().uuidString)"
                let effectiveMode: AntigravityWorkMode = (resolvedMode == .normal && subType.contains("browser")) ? .browser : resolvedMode
                state.upsertAntigravitySession(
                    id: sessionID,
                    workspace: workspaceName,
                    phase: .researching(label: "分身 \(role)"),
                    workMode: effectiveMode,
                    workGoal: workGoal,
                    isAwaitingUser: false,
                    ttl: 120
                )
                state.registerSubagentActivity(
                    sessionID: sessionID,
                    id: wispID,
                    role: role,
                    goal: subGoal,
                    kind: wispKind,
                    ttl: 95
                )
                state.live2dBridge.flashExpression(.gentleSmile, duration: 2.0)
                brain?.triggerAntigravityPulse(isCodeEdit: false)
            } else if toolName == "swarm" || toolName == "swarm_wait" || toolName == "read_board" || toolName == "post_message" {
                if toolName == "swarm" {
                    handleSwarmToolCall(
                        args: payload.toolCall?.args,
                        sessionID: sessionID,
                        workspace: workspaceName,
                        workGoal: workGoal
                    )
                } else {
                    let swarmInfo = Self.readSwarmMembersInfo(
                        artifactDirectoryPath: payload.artifactDirectoryPath,
                        antigravityHome: antigravityHomeURL,
                        sessionID: sessionID
                    )
                    let workerCount = swarmInfo?.aliveWorkers.count ?? (state.activeSessions[sessionID]?.subagents.count ?? 0)
                    let phaseLabel: String
                    if toolName == "swarm_wait" {
                        phaseLabel = workerCount > 0 ? "蜂群 · \(workerCount) 节点" : "蜂群协同巡航"
                    } else if toolName == "post_message" {
                        phaseLabel = workerCount > 0 ? "蜂群调度 · \(workerCount) 节点" : "蜂群消息同步"
                    } else {
                        phaseLabel = workerCount > 0 ? "蜂群看板 · \(workerCount) 节点" : "查阅蜂群看板"
                    }
                    state.upsertAntigravitySession(
                        id: sessionID,
                        workspace: workspaceName,
                        phase: (toolName == "swarm_wait") ? .backgroundTask(label: phaseLabel) : .researching(label: phaseLabel),
                        workMode: .swarm,
                        workGoal: workGoal,
                        swarmTitle: swarmInfo?.title,
                        isAwaitingUser: false,
                        ttl: (toolName == "swarm_wait") ? 360 : 180
                    )
                    if let swarmInfo, !swarmInfo.aliveWorkers.isEmpty {
                        let workers = swarmInfo.aliveWorkers.map { w in
                            GameState.ReconciledWorkerSpec(
                                id: "swarm:\(sessionID):\(w.name)",
                                role: w.name,
                                goal: w.phaseLabel,
                                kind: Self.stableFamiliarKind(forWorkerName: w.name),
                                status: (w.phase.uppercased() == "WAITING") ? .waiting : .working
                            )
                        }
                        state.syncReconciledSubagents(
                            sessionID: sessionID,
                            workers: workers,
                            totalAliveCount: swarmInfo.aliveWorkers.count,
                            ttl: 360
                        )
                    }
                    if priorMode != .swarm {
                        triggerModeEntryCueIfNeeded(mode: .swarm, priorMode: priorMode, workspace: workspaceName, isSessionStart: false)
                    } else {
                        brain?.triggerAntigravityPulse(isCodeEdit: false)
                    }
                }
            } else if toolName == "run_workflow" {
                let wfDesc = Self.summarizeGoalText(
                    payload.toolCall?.args?["Description"]?.stringValue,
                    maxLength: 22
                ) ?? "后台工作流"
                let effectiveMode: AntigravityWorkMode = (resolvedMode == .normal) ? .swarm : resolvedMode
                brain?.triggerBackgroundTaskLaunch(
                    sessionID: sessionID,
                    workspace: workspaceName,
                    label: wfDesc,
                    workMode: effectiveMode,
                    workGoal: workGoal
                )
                state.registerSubagentActivity(
                    sessionID: sessionID,
                    id: "wf1:\(sessionID)",
                    role: "Workflow",
                    goal: wfDesc,
                    kind: .researchCyan,
                    ttl: 120
                )
                state.spawnSubagentWisp(id: "wf2:\(sessionID)", parentSessionID: sessionID, kind: .swarmGold, ttl: 120)
            } else {
                let detail = Self.describeResearchAction(toolName: toolName, args: payload.toolCall?.args)
                state.upsertAntigravitySession(
                    id: sessionID,
                    workspace: workspaceName,
                    phase: .researching(label: detail),
                    workMode: resolvedMode,
                    workGoal: workGoal,
                    isAwaitingUser: false,
                    ttl: 120
                )
                brain?.triggerAntigravityPulse(isCodeEdit: false)
            }

        case "Stop":
            let reason = payload.terminationReason ?? "NO_TOOL_CALL"
            let rawErr = (payload.error ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let isErrorStop = (reason == "ERROR" || reason == "MAX_TOKEN_BUDGET_EXCEEDED" || reason == "MAX_INVOCATIONS" || !rawErr.isEmpty)

            let pendingReview = isErrorStop || reason == "USER_CANCELED" ? nil : pendingReviewBySession[sessionID]
            pendingReviewBySession.removeValue(forKey: sessionID)
            if let pendingReview {
                enterAwaitingUser(
                    sessionID: sessionID, workspace: workspaceName, prompt: pendingReview,
                    workMode: resolvedMode, workGoal: workGoal, bubble: "方案写好啦，正等你确认喵✦"
                )
                return
            }

            // When Antigravity yields control while a background command/workflow/subagent is still running (`fullyIdle == false`),
            // keep a calm background sentinel watch active and trigger the launch animation instead of going blank!
            if !isErrorStop && reason != "USER_CANCELED" && payload.fullyIdle == false {
                let existing = state.activeSessions[sessionID]
                let alreadyWatchingBg: Bool
                if case .backgroundTask = existing?.phase {
                    alreadyWatchingBg = true
                } else if case .awaitingUser = existing?.phase {
                    alreadyWatchingBg = true
                } else {
                    alreadyWatchingBg = false
                }
                if !alreadyWatchingBg {
                    let bgLabel = (existing?.workMode == .swarm) ? "蜂群协同中" : "后台任务巡航"
                    brain?.triggerBackgroundTaskLaunch(
                        sessionID: sessionID,
                        workspace: workspaceName ?? existing?.workspace,
                        label: bgLabel,
                        workMode: existing?.workMode ?? resolvedMode
                    )
                }
                return
            }

            let wasFocused = (state.focusedSession?.id == sessionID)
            let removed = state.removeAntigravitySession(id: sessionID)
            recentlyStoppedAt[sessionID] = now
            let resolvedWorkspace = workspaceName ?? removed?.workspace
            let remainingCount = state.activeSessionCount

            if remainingCount == 0 {
                brain?.stopAIChoreographyLoop()
            }

            let tag = resolvedWorkspace.map { "\($0) · " } ?? ""
            if isErrorStop {
                onAttentionChanged?(sessionID, resolvedWorkspace, .failed)
                state.live2dBridge.triggerHoloAlertGlitch(duration: 2.4)
                state.live2dBridge.playSignatureMotion(.holoGlitchStartle)
                state.live2dBridge.flashEarPosture(.airplaneBack, duration: 3.8, flickAfter: true)
                state.say("\(tag)Antigravity 遇到异常中断，快去看看吧", mood: .cpuOverheat, duration: 5.2)
            } else if reason == "USER_CANCELED" {
                if remainingCount == 0 || wasFocused {
                    state.say("\(tag)收到，已暂停当前任务喵~", mood: .idle, duration: 2.6)
                }
            } else {
                state.rolloverDailyPulseIfNeeded()
                state.save.dailyPulse.aiTasksCompleted += 1
                state.lastCompletedWorkspace = resolvedWorkspace
                state.persistSave()

                state.live2dBridge.triggerHoloSuccessSweep(duration: 1.65)
                state.live2dBridge.triggerEarFlutter(.both)
                brain?.triggerAntigravityCompletionCelebration(resumeOtherSessions: remainingCount > 0)
                if remainingCount > 0 {
                    let wsLabel = resolvedWorkspace ?? "另一会话"
                    state.say("✦ \(wsLabel) 已完工，还有 \(remainingCount) 个会话运行中喵~", mood: .proud, expression: .gentleSmile, duration: 4.0)
                } else {
                    state.say("\(tag)Antigravity 完工啦，快回来看看结果喵~", mood: .proud, expression: .gentleSmile, duration: 5.0)
                }
            }

        default:
            break
        }
    }

    private func enterAwaitingUser(
        sessionID: String,
        workspace: String?,
        prompt: String,
        workMode: AntigravityWorkMode,
        workGoal: String?,
        bubble: String
    ) {
        guard let state else { return }
        state.upsertAntigravitySession(
            id: sessionID,
            workspace: workspace,
            phase: .awaitingUser(prompt: prompt),
            workMode: workMode,
            workGoal: workGoal,
            focusDetail: prompt,
            isAwaitingUser: true,
            ttl: Self.awaitingUserTTL
        )
        state.live2dBridge.flashEarPosture(.listeningForward, duration: 4.5, flickAfter: false)
        let tag = (workspace ?? state.activeSessions[sessionID]?.workspace).map { "[\($0)] " } ?? ""
        state.say("\(tag)\(bubble)", mood: .happy, expression: .gentleSmile, duration: 4.2)
        brain?.syncAIChoreographyLoop()
    }

    private func triggerModeEntryCueIfNeeded(
        mode: AntigravityWorkMode,
        priorMode: AntigravityWorkMode,
        workspace: String?,
        isSessionStart: Bool
    ) {
        guard let state else { return }
        let tag = workspace.map { "[\($0)] " } ?? ""
        switch mode {
        case .swarm where priorMode != .swarm:
            state.live2dBridge.playSignatureMotion(.swarmFormationCommand)
            state.live2dBridge.flashEarPosture(.listeningForward, duration: 3.8, flickAfter: false)
            state.say("✦ \(tag)蜂群编队集结完毕，星灵全员协同中喵~", mood: .happy, expression: .gentleSmile, duration: 3.6)
        case .boost where priorMode != .boost:
            state.live2dBridge.playSignatureMotion(.boostOverdriveEngage)
            state.live2dBridge.triggerEarFlutter(.both)
            state.live2dBridge.flashEarPosture(.listeningForward, duration: 3.6, flickAfter: false)
            brain?.emitModeActivationBurst(colorIndexA: 2, colorIndexB: 3)
            state.say("⚡ \(tag)极速超频模式开启，全速深度运转中喵✦", mood: .happy, expression: .gentleSmile, duration: 3.6)
        case .plan where priorMode != .plan:
            state.live2dBridge.flashEarPosture(.listeningForward, duration: 3.2, flickAfter: false)
            state.say("✦ \(tag)星图规划模式展开，仔细推演每一步喵~", mood: .happy, expression: .curiousPonder, duration: 3.2)
        case .goal where priorMode != .goal:
            state.live2dBridge.playSignatureMotion(.backgroundTaskLaunch)
            state.say("✦ \(tag)长程守望星灯点亮，全程陪跑盯紧喵~", mood: .happy, duration: 3.4)
        case .browser where priorMode != .browser:
            state.say("✦ \(tag)浏览器巡航启动，一起盯紧页面动态喵~", mood: .happy, expression: .curiousFocus, duration: 3.0)
        default:
            if isSessionStart {
                state.say("\(tag)Antigravity 新会话连上啦，一起开工喵✦", mood: .happy, duration: 3.0)
            }
        }
    }

    private func handleSwarmToolCall(
        args: [String: AnyDecodableValue]?,
        sessionID: String,
        workspace: String?,
        workGoal: String?
    ) {
        guard let state else { return }
        let action = (args?["action"]?.stringValue ?? "add").lowercased()
        let priorMode = state.activeSessions[sessionID]?.workMode ?? .normal
        let swarmPalette: [SubagentWispKind] = [.swarmGold, .researchCyan, .creativePink, .generalViolet, .browserAmber]

        switch action {
        case "title":
            let title = Self.summarizeGoalText(args?["title"]?.stringValue, maxLength: 22)
            let curPhase = state.activeSessions[sessionID]?.phase ?? .researching(label: "蜂群编排中")
            state.upsertAntigravitySession(
                id: sessionID,
                workspace: workspace,
                phase: curPhase,
                workMode: .swarm,
                workGoal: workGoal,
                swarmTitle: title,
                isAwaitingUser: false,
                ttl: 180
            )
            if priorMode != .swarm {
                triggerModeEntryCueIfNeeded(mode: .swarm, priorMode: priorMode, workspace: workspace, isSessionStart: false)
            }

        case "kill":
            let workerName = args?["name"]?.stringValue ?? ""
            if !workerName.isEmpty {
                state.removeSubagentActivity(sessionID: sessionID, matchingRolePrefix: workerName)
            }
            let remaining = state.activeSessions[sessionID]?.subagents.count ?? 0
            let label = remaining > 0 ? "蜂群 · \(remaining) 节点" : "蜂群收队中"
            state.upsertAntigravitySession(
                id: sessionID,
                workspace: workspace,
                phase: .researching(label: label),
                workMode: .swarm,
                workGoal: workGoal,
                ttl: 150
            )

        case "add":
            let baseName = Self.summarizeGoalText(args?["name"]?.stringValue, maxLength: 14) ?? "worker"
            let brief = Self.summarizeGoalText(args?["brief"]?.stringValue, maxLength: 22)
            let taskItems = args?["tasks"]?.arrayValue?.compactMap(\.stringValue) ?? []
            let countParam = Int(args?["n"]?.numberValue ?? 1)
            let workerCount = min(6, max(1, taskItems.isEmpty ? countParam : taskItems.count))

            let existingCount = state.activeSessions[sessionID]?.subagents.count ?? 0
            let phaseLabel = "蜂群 · \(min(6, existingCount + workerCount)) 节点"
            state.upsertAntigravitySession(
                id: sessionID,
                workspace: workspace,
                phase: .backgroundTask(label: phaseLabel),
                workMode: .swarm,
                workGoal: workGoal,
                focusDetail: brief,
                isAwaitingUser: false,
                ttl: 240
            )

            for i in 0..<workerCount {
                let roleName = (workerCount > 1) ? "\(baseName)-\(i + 1)" : baseName
                let workerGoal = (i < taskItems.count)
                    ? (Self.summarizeGoalText(taskItems[i], maxLength: 20) ?? brief)
                    : brief
                let kind = swarmPalette[(existingCount + i) % swarmPalette.count]
                state.registerSubagentActivity(
                    sessionID: sessionID,
                    id: "swarm:\(sessionID):\(roleName)",
                    role: roleName,
                    goal: workerGoal,
                    kind: kind,
                    ttl: 240
                )
            }

            brain?.triggerSwarmFormationLaunch(
                sessionID: sessionID,
                workspace: workspace,
                workerCount: state.activeSessions[sessionID]?.subagents.count ?? workerCount,
                newlyEnteredSwarm: priorMode != .swarm
            )

        default:
            let count = state.activeSessions[sessionID]?.subagents.count ?? 0
            let label = count > 0 ? "蜂群 · \(count) 节点" : "巡检蜂群状态"
            state.upsertAntigravitySession(
                id: sessionID,
                workspace: workspace,
                phase: .researching(label: label),
                workMode: .swarm,
                workGoal: workGoal,
                ttl: 150
            )
            brain?.triggerAntigravityPulse(isCodeEdit: false)
        }
    }

    /// Detects Antigravity operational mode from slash commands (`/swarm`, `/boost`, `/plan`, `/goal`, `/browser`, `/teamwork`, `/grill-me`).
    public static func detectWorkMode(fromUserInput raw: String?) -> AntigravityWorkMode? {
        guard let raw, !raw.isEmpty else { return nil }
        let lowered = raw.lowercased()
        let patterns: [(String, AntigravityWorkMode)] = [
            (#"(?:^|\s)/swarm(?:\s|$|[，。,:：!?！？])"#, .swarm),
            (#"(?:^|\s)/teamwork(?:\s|$|[，。,:：!?！？])"#, .swarm),
            (#"(?:^|\s)/boost(?:\s|$|[，。,:：!?！？])"#, .boost),
            (#"(?:^|\s)/plan(?:\s|$|[，。,:：!?！？])"#, .plan),
            (#"(?:^|\s)/grill-me(?:\s|$|[，。,:：!?！？])"#, .plan),
            (#"(?:^|\s)/goal(?:\s|$|[，。,:：!?！？])"#, .goal),
            (#"(?:^|\s)/browser(?:\s|$|[，。,:：!?！？])"#, .browser)
        ]
        for (pattern, mode) in patterns {
            if lowered.range(of: pattern, options: .regularExpression) != nil {
                return mode
            }
        }
        return nil
    }

    public static func parseStepProgress(from args: [String: AnyDecodableValue]?) -> AntigravityStepProgress? {
        guard let steps = args?["steps"]?.arrayValue, !steps.isEmpty else { return nil }
        var completed = 0
        var activeTitle: String?
        for item in steps {
            guard let dict = item.objectValue else { continue }
            let status = (dict["status"]?.stringValue ?? "").lowercased()
            let title = summarizeGoalText(dict["title"]?.stringValue, maxLength: 22)
            if status == "done" {
                completed += 1
            } else if status == "in_progress" && activeTitle == nil {
                activeTitle = title
            }
        }
        return AntigravityStepProgress(completed: completed, total: steps.count, currentTitle: activeTitle)
    }

    public static func extractFirstQuestion(from args: [String: AnyDecodableValue]?) -> String? {
        guard let questions = args?["questions"]?.arrayValue,
              let first = questions.first?.objectValue,
              let q = first["question"]?.stringValue else {
            return nil
        }
        return summarizeGoalText(q, maxLength: 22)
    }

    private static func extractWorkspacePath(from payload: AntigravityHookPayload) -> String? {
        if let first = payload.workspacePaths?.first, !first.isEmpty {
            return first
        }
        if let cwd = payload.cwd, !cwd.isEmpty {
            return cwd
        }
        return nil
    }

    public static func resolveWispKind(forSubagentType subType: String) -> SubagentWispKind {
        if subType.contains("research") {
            return .researchCyan
        }
        if subType.contains("browser") {
            return .browserAmber
        }
        if subType.contains("image") || subType.contains("artist") {
            return .creativePink
        }
        return .generalViolet
    }

    /// Cleans user prompts, `update_focus` phrases, and subagent briefs into a concise single-line telemetry summary (in-memory only).
    public static func summarizeGoalText(_ raw: String?, maxLength: Int = 24) -> String? {
        guard var text = raw, !text.isEmpty else { return nil }
        // Strip `@[Quote]` or `@[...]` mention tags
        if let mentionRegex = try? NSRegularExpression(pattern: "@\\[[^\\]]+\\]") {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = mentionRegex.stringByReplacingMatches(in: text, range: range, withTemplate: "")
        }
        // Prefer the first substantial line if multi-line
        let rawLines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !rawLines.isEmpty else { return nil }

        var chosen = rawLines[0]
        if chosen.count < 6 && rawLines.count > 1 {
            chosen = rawLines.prefix(2).joined(separator: " ")
        }

        // Strip leading slash-command tokens (`/swarm`, `/boost`, `/plan`, `/goal`, `/browser`, `/teamwork`, `/grill-me`)
        if let slashRegex = try? NSRegularExpression(pattern: #"(?i)^/(?:swarm|boost|plan|goal|browser|teamwork|grill-me)\b\s*"#) {
            let range = NSRange(chosen.startIndex..<chosen.endIndex, in: chosen)
            chosen = slashRegex.stringByReplacingMatches(in: chosen, range: range, withTemplate: "")
        }

        // Strip leading markdown heading/bullet punctuation & inline backticks
        while let first = chosen.first, "#-*>•· ".contains(first) {
            chosen.removeFirst()
        }
        chosen = chosen.replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "\t", with: " ")
        while chosen.contains("  ") {
            chosen = chosen.replacingOccurrences(of: "  ", with: " ")
        }
        chosen = chosen.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !chosen.isEmpty else { return nil }

        if chosen.count > maxLength {
            return String(chosen.prefix(maxLength)) + "…"
        }
        return chosen
    }

    public static func friendlyToolLabel(_ toolName: String) -> String {
        switch toolName {
        case "edit_file", "write_file": return "改写代码"
        case "run_command": return "终端命令"
        case "read_file", "view_file", "view_file_outline", "view_code_item": return "查阅文件"
        case "grep_search", "codebase_search": return "检索代码"
        case "find_by_name", "list_dir": return "浏览目录"
        case "invoke_subagent": return "协同子Agent"
        case "run_workflow": return "编排工作流"
        case "search_web": return "检索资料"
        default:
            return toolName.isEmpty ? "分析上下文" : toolName.replacingOccurrences(of: "_", with: " ")
        }
    }

    public static func describeResearchAction(
        toolName: String,
        args: [String: AnyDecodableValue]?
    ) -> String {
        if toolName.contains("read_file") || toolName.contains("view_file") {
            if let path = args?["Path"]?.stringValue ?? args?["AbsolutePath"]?.stringValue, !path.isEmpty {
                return "查阅 \(URL(fileURLWithPath: path).lastPathComponent)"
            }
            return "查阅文件"
        }
        if toolName.contains("grep_search") || toolName.contains("codebase_search") {
            if let q = args?["Query"]?.stringValue, !q.isEmpty {
                let shortQ = q.count > 14 ? String(q.prefix(14)) + "…" : q
                return "检索 \(shortQ)"
            }
            return "检索代码"
        }
        if toolName.contains("find_by_name") || toolName.contains("list_dir") {
            return "扫描目录结构"
        }
        if toolName.contains("search_web") {
            return "检索外部资料"
        }
        return friendlyToolLabel(toolName)
    }

    // MARK: - Read-Only Antigravity Local Store & Live Swarm Reconciler

    public struct SwarmMemberSummary: Equatable {
        public let name: String
        public let conversationID: String
        public let role: String
        public let phase: String
        public let killed: Bool

        public var phaseLabel: String {
            switch phase.uppercased() {
            case "RUNNING", "WORKING": return "运行中"
            case "WAITING": return "待命中"
            default: return "协同中"
            }
        }
    }

    public struct SwarmMembersSnapshot: Equatable {
        public let title: String?
        public let aliveWorkers: [SwarmMemberSummary]
    }

    private struct LocalSummaryRow {
        let id: String
        let status: String
        let notFullyIdle: Bool
        let killed: Bool
        let nestingDepth: Int
        let parentID: String
        let agentName: String
        let lastModified: Date?
        let workspaceName: String?
        let title: String?

        var isRunning: Bool {
            status == "CASCADE_RUN_STATUS_RUNNING"
        }
    }

    public struct SwarmPlanSnapshot: Equatable {
        public let goalTitle: String?
        public let goalLine: String?
        public let threads: [SwarmThreadSummary]
        public let tasks: [String: String]
    }

    public struct SwarmBoardRawRecord {
        public let entry: SwarmBoardEntry
        public let rawText: String
    }

    nonisolated public static func stableFamiliarKind(forWorkerName name: String) -> SubagentWispKind {
        let palette: [SubagentWispKind] = [.swarmGold, .researchCyan, .creativePink, .generalViolet, .browserAmber]
        var hash: UInt64 = 5381
        for byte in name.lowercased().utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return palette[Int(hash % UInt64(palette.count))]
    }

    private static func resolveSwarmDirectoryURL(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String
    ) -> URL? {
        if let art = artifactDirectoryPath, !art.isEmpty {
            let dir = URL(fileURLWithPath: art, isDirectory: true)
                .appendingPathComponent(".system_generated/swarm", isDirectory: true)
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("members.json").path) {
                return dir
            }
        }
        if let home = antigravityHome, !sessionID.isEmpty, sessionID != "default" {
            let dir = home
                .appendingPathComponent("brain", isDirectory: true)
                .appendingPathComponent(sessionID, isDirectory: true)
                .appendingPathComponent(".system_generated/swarm", isDirectory: true)
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("members.json").path) {
                return dir
            }
        }
        return nil
    }

    public static func hasSwarmDirectory(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String
    ) -> Bool {
        resolveSwarmDirectoryURL(
            artifactDirectoryPath: artifactDirectoryPath,
            antigravityHome: antigravityHome,
            sessionID: sessionID
        ) != nil
    }

    private static func resolveSwarmMembersURL(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String
    ) -> URL? {
        resolveSwarmDirectoryURL(
            artifactDirectoryPath: artifactDirectoryPath,
            antigravityHome: antigravityHome,
            sessionID: sessionID
        )?.appendingPathComponent("members.json")
    }

    public static func readSwarmMembersInfo(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String
    ) -> SwarmMembersSnapshot? {
        guard let url = resolveSwarmMembersURL(
            artifactDirectoryPath: artifactDirectoryPath,
            antigravityHome: antigravityHome,
            sessionID: sessionID
        ),
              let data = try? Data(contentsOf: url),
              let rootObj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let title = summarizeGoalText(rootObj["title"] as? String, maxLength: 24)
        var aliveWorkers: [SwarmMemberSummary] = []
        if let membersDict = rootObj["members"] as? [String: [String: Any]] {
            for (name, info) in membersDict {
                let role = (info["role"] as? String) ?? "worker"
                let killed = (info["killed"] as? Bool) ?? false
                if role.lowercased() == "coordinator" || killed { continue }
                let cid = (info["conversation_id"] as? String) ?? ""
                let phase = (info["phase"] as? String) ?? "RUNNING"
                aliveWorkers.append(SwarmMemberSummary(
                    name: name,
                    conversationID: cid,
                    role: role,
                    phase: phase,
                    killed: killed
                ))
            }
        }
        aliveWorkers.sort { $0.name.lowercased() < $1.name.lowercased() }
        return SwarmMembersSnapshot(title: title, aliveWorkers: aliveWorkers)
    }

    public static func readSwarmPlanInfo(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String
    ) -> SwarmPlanSnapshot? {
        guard let dir = resolveSwarmDirectoryURL(
            artifactDirectoryPath: artifactDirectoryPath,
            antigravityHome: antigravityHome,
            sessionID: sessionID
        ) else { return nil }
        let planURL = dir.appendingPathComponent("plan.json")
        guard let data = try? Data(contentsOf: planURL),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        var goalTitle: String?
        var goalLine: String?
        if let goalObj = obj["goal"] as? [String: Any] {
            goalTitle = summarizeGoalText(goalObj["title"] as? String, maxLength: 36)
            goalLine = summarizeGoalText(goalObj["line"] as? String, maxLength: 56)
        }

        var threads: [SwarmThreadSummary] = []
        if let rawThreads = obj["threads"] as? [[String: Any]] {
            for th in rawThreads.prefix(6) {
                let id = (th["id"] as? String) ?? UUID().uuidString
                guard let title = summarizeGoalText(th["title"] as? String, maxLength: 34) else { continue }
                let goal = summarizeGoalText(th["goal"] as? String, maxLength: 44)
                let taskIDs = (th["tasks"] as? [String]) ?? []
                threads.append(SwarmThreadSummary(id: id, title: title, goal: goal, taskIDs: taskIDs))
            }
        }

        var tasks: [String: String] = [:]
        if let rawTasks = obj["tasks"] as? [String: Any] {
            for (k, v) in rawTasks {
                if let s = v as? String, let clean = summarizeGoalText(s, maxLength: 42) {
                    tasks[k] = clean
                } else if let dict = v as? [String: Any],
                          let s = (dict["title"] as? String) ?? (dict["goal"] as? String) ?? (dict["summary"] as? String),
                          let clean = summarizeGoalText(s, maxLength: 42) {
                    tasks[k] = clean
                }
            }
        }

        return SwarmPlanSnapshot(goalTitle: goalTitle, goalLine: goalLine, threads: threads, tasks: tasks)
    }

    nonisolated public static func classifyBoardEvent(rawText: String) -> SwarmBoardEventKind {
        func matches(_ pattern: String, in text: String) -> Bool {
            text.range(of: pattern, options: .regularExpression) != nil
        }
        // Drop explicitly negated phrases first ("0 failed", "无报错", "未通过") so they don't count as the thing they deny.
        let text = rawText.uppercased()
            .replacingOccurrences(
                of: #"(?<![A-Z0-9.])(?:0|NO|ZERO)\s+(?:TESTS?\s+)?(?:FAILED|FAILURES?|CRASH(?:ES)?|ERRORS?)(?![A-Z])"#,
                with: " ", options: .regularExpression
            )
            .replacingOccurrences(
                of: #"(?<![A-Z])NOT\s+(?:YET\s+)?(?:PASSED|VERIFIED|CERTIFIED|SUBMITTED)|(?:无|没有|(?<![0-9.])0\s*个?)\s*(?:报错|失败|崩溃|阻塞)|(?:未|不|没)(?:有)?(?:认证)?(?:通过|达标|完工|突破)"#,
                with: " ", options: .regularExpression
            )

        // ASCII markers need a word start, or "OOM" fires on "ROOM" and "WIN" on "WINDOW".
        let urgent = #"(?<![A-Z])(?:URGENT|ABORT|REVERT|CRITICAL|CRASH|FATAL|BLOCKED|REBOOT|FAILED|OOM(?![A-Z]))|ERROR:|紧急|报错|失败|阻塞|崩溃|回滚|停止"#
        if matches(urgent, in: text) {
            return .urgent
        }
        let breakthrough = #"(?<![A-Z])(?:CERTIFIED|RANK[- ]1(?![0-9])|BREAKTHROUGH|SUBMITTED|NEW BEST|PASSED|VERIFIED|WINS?(?![A-Z]))|\[DONE\]|突破|通过|完工|达标|第一(?![步个次轮版批阶])"#
        if matches(breakthrough, in: text) {
            return .breakthrough
        }
        return .handoff
    }

    nonisolated public static func cleanBoardDigest(_ rawText: String, maxLength: Int = 46) -> String {
        // Take first non-empty line, strip leading `@mentions`, markdown bold/backticks/brackets noise, then clamp cleanly.
        let firstLine = rawText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first(where: { !$0.isEmpty }) ?? rawText

        var tokens = firstLine.split(whereSeparator: \.isWhitespace).map(String.init)
        while let first = tokens.first, first.hasPrefix("@") {
            tokens.removeFirst()
        }
        var joined = tokens.isEmpty ? firstLine : tokens.joined(separator: " ")
        joined = joined
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "### ", with: "")
            .replacingOccurrences(of: "## ", with: "")
            .replacingOccurrences(of: "# ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if joined.count > maxLength {
            return String(joined.prefix(maxLength - 1)) + "…"
        }
        return joined
    }

    /// Reads the tail of `.system_generated/swarm/board.jsonl` in O(1) time (last 24KB) and returns up to `limit` newest entries (newest first).
    public static func readSwarmBoardEntries(
        artifactDirectoryPath: String?,
        antigravityHome: URL?,
        sessionID: String,
        limit: Int = 6
    ) -> [SwarmBoardRawRecord] {
        guard let dir = resolveSwarmDirectoryURL(
            artifactDirectoryPath: artifactDirectoryPath,
            antigravityHome: antigravityHome,
            sessionID: sessionID
        ) else { return [] }
        let boardURL = dir.appendingPathComponent("board.jsonl")
        guard let handle = try? FileHandle(forReadingFrom: boardURL) else { return [] }
        defer { try? handle.close() }

        let fileSize = (try? handle.seekToEnd()) ?? 0
        guard fileSize > 0 else { return [] }
        let tailBytes: UInt64 = 24_576
        let startOffset = fileSize > tailBytes ? (fileSize - tailBytes) : 0
        try? handle.seek(toOffset: startOffset)
        guard let data = try? handle.readToEnd() else { return [] }

        // Split raw bytes: the tail offset can land inside a multi-byte (e.g. Chinese) character, which fails whole-buffer UTF-8 decoding
        var lines = data.split(separator: UInt8(ascii: "\n"))
        if startOffset > 0 && !lines.isEmpty {
            // Drop partial first line when seeking mid-file
            lines.removeFirst()
        }

        var records: [SwarmBoardRawRecord] = []
        for rawLine in lines.reversed() {
            guard let obj = try? JSONSerialization.jsonObject(with: Data(rawLine)) as? [String: Any],
                  let seq = obj["seq"] as? Int,
                  let agent = obj["agent"] as? String,
                  let body = obj["text"] as? String else {
                continue
            }
            let kind = classifyBoardEvent(rawText: body)
            let summary = cleanBoardDigest(body, maxLength: 46)
            let ts = (obj["time"] as? String).flatMap { parseLocalBoardTimestamp($0) }
            records.append(SwarmBoardRawRecord(
                entry: SwarmBoardEntry(
                    seq: seq,
                    agent: agent,
                    summary: summary,
                    kind: kind,
                    timestamp: ts
                ),
                rawText: body
            ))
            if records.count >= limit { break }
        }
        return records
    }

    private static func matchPlanTask(forWorker workerName: String, plan: SwarmPlanSnapshot?) -> String? {
        guard let plan, !plan.tasks.isEmpty else { return nil }
        let lower = workerName.lowercased()
        if let exact = plan.tasks[workerName] { return exact }
        if let ciExact = plan.tasks.first(where: { $0.key.lowercased() == lower })?.value {
            return ciExact
        }
        // Match leading prefix token before `-` (e.g. `fft-v9-crusher` -> `fft-v6`, `kda-v13-megakda` -> `kda`, `sfa-v7` -> `sfa`)
        let prefix = lower.split(separator: "-").first.map(String.init) ?? lower
        guard prefix.count >= 2 else { return nil }
        if let match = plan.tasks.first(where: {
            let tk = $0.key.lowercased()
            return tk.hasPrefix(prefix + "-") || tk == prefix || $0.value.lowercased().contains(prefix)
        })?.value {
            return match
        }
        if let threadMatch = plan.threads.first(where: {
            $0.title.lowercased().contains(prefix) || $0.tasksMatch(prefix: prefix)
        }) {
            return threadMatch.title
        }
        return nil
    }

    /// Reconciles live Antigravity root sessions, child subagents, and native `/swarm` worker teams directly from
    /// Antigravity's read-only local SQLite summary store (`conversation_summaries.db`) and `.system_generated/swarm/{members.json, plan.json, board.jsonl}`.
    /// This guarantees Gemimi immediately sees already-running Swarms, real worker busy/waiting states, and live board milestones!
    public func reconcileFromAntigravityStore(force: Bool = false, now: Date = Date()) {
        guard let state, state.save.inputMode.allowsAntigravity, let home = antigravityHomeURL else { return }

        let dbURL = home.appendingPathComponent("conversation_summaries.db")
        let walURL = home.appendingPathComponent("conversation_summaries.db-wal")
        var dbSt = stat()
        guard stat(dbURL.path, &dbSt) == 0 else { return }
        var walSt = stat()
        let hasWal = (stat(walURL.path, &walSt) == 0)

        var sigParts = ["\(dbSt.st_mtimespec.tv_sec):\(dbSt.st_size)|\(hasWal ? "\(walSt.st_mtimespec.tv_sec):\(walSt.st_size)" : "0")"]
        // Include lightweight O(1) `stat()` checks of active swarm `board.jsonl` / `plan.json` / `members.json` so board posts trigger immediate updates!
        for sid in reconciledSessionIDs.sorted() {
            if let sDir = Self.resolveSwarmDirectoryURL(artifactDirectoryPath: nil, antigravityHome: home, sessionID: sid) {
                for fn in ["board.jsonl", "members.json", "plan.json"] {
                    var fSt = stat()
                    if stat(sDir.appendingPathComponent(fn).path, &fSt) == 0 {
                        sigParts.append("\(sid):\(fn):\(fSt.st_mtimespec.tv_sec):\(fSt.st_size)")
                    }
                }
            }
        }
        let sig = sigParts.joined(separator: ";")

        if !force && sig == lastReconcileSignature && now.timeIntervalSince(lastReconcileRunAt) < 16.0 {
            return
        }
        lastReconcileSignature = sig
        lastReconcileRunAt = now

        let activeRows = Self.queryActiveSummaryRows(dbURL: dbURL)

        var rootRowsByID: [String: LocalSummaryRow] = [:]
        var childrenByParent: [String: [LocalSummaryRow]] = [:]
        var missingParentIDs: Set<String> = []

        for row in activeRows {
            if row.nestingDepth == 0 && row.parentID.isEmpty {
                rootRowsByID[row.id] = row
            } else if !row.parentID.isEmpty {
                childrenByParent[row.parentID, default: []].append(row)
                if rootRowsByID[row.parentID] == nil {
                    missingParentIDs.insert(row.parentID)
                }
            }
        }

        // Fetch parent root rows for any live child worker whose coordinator is currently parked
        for pid in missingParentIDs where rootRowsByID[pid] == nil {
            if let parentRow = Self.querySingleSummaryRow(dbURL: dbURL, conversationID: pid), !parentRow.killed {
                rootRowsByID[pid] = parentRow
            }
        }

        var liveRootIDs: Set<String> = []

        for (rootID, rootRow) in rootRowsByID {
            let children = childrenByParent[rootID] ?? []
            let swarmInfo = Self.readSwarmMembersInfo(
                artifactDirectoryPath: nil,
                antigravityHome: home,
                sessionID: rootID
            )

            let rootAge = rootRow.lastModified.map { now.timeIntervalSince($0) } ?? 99999
            let hasLiveChild = children.contains { ($0.isRunning || $0.notFullyIdle) && (($0.lastModified.map { now.timeIntervalSince($0) } ?? 99999) < 3600) }
            let isLiveRoot = (rootRow.isRunning && rootAge < 2400)
                || (rootRow.notFullyIdle && (rootAge < 1800 || hasLiveChild))
                || hasLiveChild
            guard isLiveRoot else { continue }

            let existing = state.activeSessions[rootID]
            if existing == nil, let stoppedAt = recentlyStoppedAt[rootID] {
                // `Stop` already retired this session; don't resurrect it from a summary row that hasn't caught up yet.
                let rowIsStale = (rootRow.lastModified ?? .distantPast) <= stoppedAt.addingTimeInterval(2.0)
                if rowIsStale && now.timeIntervalSince(stoppedAt) < 30.0 { continue }
            }
            liveRootIDs.insert(rootID)
            // A pending question stays on screen until a hook event resolves it, however long the user takes.
            let isAwaiting = (existing?.isAwaitingUser == true)
            let wasAlreadyActive = (existing != nil)
            let hadRecentHook = lastHookEventBySession[rootID].map { now.timeIntervalSince($0) < 22.0 } ?? false

            if let swarmInfo, (!swarmInfo.aliveWorkers.isEmpty || !children.isEmpty) {
                // Native Antigravity Swarm detected! Read `plan.json`, tail `board.jsonl`, and query TRUE DB state for ALL alive workers!
                let planInfo = Self.readSwarmPlanInfo(artifactDirectoryPath: nil, antigravityHome: home, sessionID: rootID)
                let boardRecords = Self.readSwarmBoardEntries(artifactDirectoryPath: nil, antigravityHome: home, sessionID: rootID, limit: 6)
                let boardEntries = boardRecords.map(\.entry)

                // Query DB rows for every alive worker (including parked IDLE workers so we NEVER fake "运行中"!)
                let aliveCIDs = swarmInfo.aliveWorkers.map(\.conversationID).filter { !$0.isEmpty }
                let allWorkerRows = Self.querySummaryRows(dbURL: dbURL, conversationIDs: aliveCIDs)
                var childByID = Dictionary(children.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                for r in allWorkerRows {
                    childByID[r.id] = r
                }

                // Detect live new `board.jsonl` messages (seed on first attach so old history never spams!)
                var newlyArrivedBoard: [SwarmBoardRawRecord] = []
                if let newestSeq = boardEntries.first?.seq {
                    if let prevSeq = lastBroadcastBoardSeqBySession[rootID] {
                        if newestSeq > prevSeq {
                            newlyArrivedBoard = boardRecords.filter { $0.entry.seq > prevSeq }
                            lastBroadcastBoardSeqBySession[rootID] = newestSeq
                            for rec in newlyArrivedBoard {
                                workerJustSpokeUntil["\(rootID):\(rec.entry.agent.lowercased())"] = now.addingTimeInterval(12.0)
                            }
                        }
                    } else {
                        lastBroadcastBoardSeqBySession[rootID] = newestSeq
                    }
                }

                // Identify any worker flagged by a fresh urgent board alert within the last 10 minutes
                var urgentFlaggedWorkers: Set<String> = []
                if let latestRec = boardRecords.first,
                   latestRec.entry.kind == .urgent,
                   (latestRec.entry.timestamp.map { now.timeIntervalSince($0) < 600 } ?? true) {
                    let rawLower = latestRec.rawText.lowercased()
                    urgentFlaggedWorkers.insert(latestRec.entry.agent.lowercased())
                    for m in swarmInfo.aliveWorkers {
                        if rawLower.contains("@\(m.name.lowercased())") || rawLower.contains("@all") {
                            urgentFlaggedWorkers.insert(m.name.lowercased())
                        }
                    }
                }

                var latestBoardByAgent: [String: SwarmBoardEntry] = [:]
                for entry in boardEntries {
                    let key = entry.agent.lowercased()
                    if latestBoardByAgent[key] == nil {
                        latestBoardByAgent[key] = entry
                    }
                }

                var workingCount = 0
                var alertCount = 0
                var workerSpecs: [(priority: Int, spec: GameState.ReconciledWorkerSpec)] = []

                for member in swarmInfo.aliveWorkers {
                    let lowerName = member.name.lowercased()
                    let dbRow = childByID[member.conversationID]
                    let isRunning = (dbRow?.isRunning == true)
                    let isBg = !isRunning && (dbRow?.notFullyIdle == true)
                    let dbAge = dbRow?.lastModified.map { now.timeIntervalSince($0) }
                    let boardEntry = latestBoardByAgent[lowerName]
                    let lastActive: Date? = [dbRow?.lastModified, boardEntry?.timestamp].compactMap { $0 }.max()

                    let workerStatus: SwarmWorkerStatus
                    if urgentFlaggedWorkers.contains(lowerName) {
                        workerStatus = .alert
                    } else if isRunning {
                        workerStatus = (dbAge ?? 0) > 900 ? .stalled : .working
                    } else if isBg {
                        workerStatus = (dbAge ?? 0) > 1200 ? .stalled : .background
                    } else {
                        workerStatus = .waiting
                    }

                    if workerStatus == .working || workerStatus == .background {
                        workingCount += 1
                    }
                    if workerStatus == .alert || workerStatus == .stalled {
                        alertCount += 1
                    }

                    // Rich real task/activity goal: recent board post (< 25m) > plan.json task match > clean status label
                    let resolvedTask: String
                    if let be = boardEntry, (be.timestamp.map { now.timeIntervalSince($0) < 1500 } ?? true) {
                        resolvedTask = be.summary
                    } else if let planTask = Self.matchPlanTask(forWorker: member.name, plan: planInfo) {
                        resolvedTask = planTask
                    } else {
                        resolvedTask = workerStatus.shortLabel
                    }

                    let spokeKey = "\(rootID):\(lowerName)"
                    let spokeUntil: Date? = workerJustSpokeUntil[spokeKey].flatMap { $0 > now ? $0 : nil }
                    let spec = GameState.ReconciledWorkerSpec(
                        id: "swarm:\(rootID):\(member.name)",
                        role: member.name,
                        goal: resolvedTask,
                        kind: Self.stableFamiliarKind(forWorkerName: member.name),
                        status: workerStatus,
                        lastActiveAt: lastActive,
                        justSpokeUntil: spokeUntil
                    )
                    workerSpecs.append((priority: workerStatus.sortPriority, spec: spec))
                }

                workerSpecs.sort { lhs, rhs in
                    if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
                    return lhs.spec.role.lowercased() < rhs.spec.role.lowercased()
                }

                let totalAlive = max(swarmInfo.aliveWorkers.count, children.count)
                let phaseLabel: String
                if alertCount > 0 {
                    phaseLabel = "蜂群 · 告警 \(alertCount)"
                } else if workingCount > 0 {
                    phaseLabel = "蜂群 · \(workingCount)/\(totalAlive) 运行"
                } else if totalAlive > 0 {
                    phaseLabel = "蜂群 · \(totalAlive) 待命"
                } else {
                    phaseLabel = "蜂群协同中"
                }

                let targetPhase: AntigravityActivityPhase = (hadRecentHook || isAwaiting)
                    ? (existing?.phase ?? .backgroundTask(label: phaseLabel))
                    : .backgroundTask(label: phaseLabel)
                let resolvedGoalLine = planInfo?.goalLine ?? planInfo?.goalTitle
                let resolvedThreads = planInfo?.threads ?? []

                let shouldUpsert = existing == nil
                    || existing?.workMode != .swarm
                    || existing?.phase != targetPhase
                    || (swarmInfo.title != nil && existing?.swarmTitle != swarmInfo.title)
                    || existing?.swarmGoalLine != resolvedGoalLine
                    || existing?.swarmThreads != resolvedThreads
                    || existing?.swarmBoardRecent != boardEntries
                    || existing?.swarmTotalAliveCount != totalAlive
                    || (existing?.expiresAt.timeIntervalSince(now) ?? 0) < 22.0

                if shouldUpsert {
                    let wasSwarm = (existing?.workMode == .swarm)
                    state.upsertAntigravitySession(
                        id: rootID,
                        workspace: rootRow.workspaceName,
                        phase: targetPhase,
                        workMode: .swarm,
                        workGoal: existing?.workGoal ?? Self.summarizeGoalText(rootRow.title, maxLength: 24),
                        swarmTitle: swarmInfo.title,
                        swarmGoalLine: resolvedGoalLine,
                        swarmThreads: resolvedThreads,
                        swarmBoardRecent: boardEntries,
                        swarmTotalAliveCount: totalAlive,
                        isAwaitingUser: isAwaiting,
                        ttl: 55,
                        now: now
                    )
                    if !wasSwarm {
                        state.live2dBridge.playSignatureMotion(.swarmFormationCommand)
                        state.live2dBridge.flashEarPosture(.listeningForward, duration: 3.4, flickAfter: false)
                    }
                }

                let specsForSync = workerSpecs.map(\.spec)
                if !specsForSync.isEmpty {
                    state.syncReconciledSubagents(
                        sessionID: rootID,
                        workers: specsForSync,
                        totalAliveCount: totalAlive,
                        ttl: 55,
                        now: now
                    )
                }

                // Event-driven high-signal board broadcasts (NEVER spam routine chatter!)
                let emittedBoardBroadcast = emitLiveSwarmBoardBroadcastIfNeeded(
                    sessionID: rootID,
                    newRecords: newlyArrivedBoard,
                    now: now
                )
                let prevWorking = lastSwarmWorkingCountBySession[rootID]
                lastSwarmWorkingCountBySession[rootID] = workingCount
                if !emittedBoardBroadcast,
                   let prevWorking, prevWorking > 0, workingCount == 0, totalAlive > 0 {
                    state.live2dBridge.triggerEarFlutter(.right)
                    state.say("✦ 蜂群 \(totalAlive) 位星灵已全员待命，等你指示下一步喵~", mood: .happy, expression: .gentleSmile, duration: 4.2)
                }

                if !wasAlreadyActive {
                    brain?.syncAIChoreographyLoop(initialDelay: 0.35)
                }
            } else {
                // Regular active session (or non-swarm session with active subagent like browser/research/image-generator)
                let targetPhase: AntigravityActivityPhase
                if hadRecentHook || isAwaiting, let existing {
                    targetPhase = existing.phase
                } else if rootRow.isRunning {
                    targetPhase = .thinking(workspace: rootRow.workspaceName)
                } else {
                    targetPhase = .backgroundTask(label: "后台巡航")
                }

                let inferredMode: AntigravityWorkMode
                if let existingMode = existing?.workMode, existingMode != .normal {
                    inferredMode = existingMode
                } else if children.contains(where: { $0.agentName.lowercased().contains("browser") }) {
                    inferredMode = .browser
                } else {
                    inferredMode = .normal
                }

                let shouldUpsert = existing == nil
                    || (!hadRecentHook && existing?.phase != targetPhase)
                    || existing?.workMode != inferredMode
                    || (existing?.expiresAt.timeIntervalSince(now) ?? 0) < 22.0

                if shouldUpsert {
                    state.upsertAntigravitySession(
                        id: rootID,
                        workspace: rootRow.workspaceName,
                        phase: targetPhase,
                        workMode: inferredMode,
                        workGoal: existing?.workGoal ?? Self.summarizeGoalText(rootRow.title, maxLength: 24),
                        isAwaitingUser: isAwaiting,
                        ttl: 55,
                        now: now
                    )
                }

                if !children.isEmpty {
                    let subWorkers = children.map { child in
                        let roleName = child.agentName.isEmpty ? "子星灵" : child.agentName
                        return GameState.ReconciledWorkerSpec(
                            id: "sub:\(rootID):\(child.id)",
                            role: roleName,
                            goal: child.isRunning ? "运行中" : "后台任务",
                            kind: Self.resolveWispKind(forSubagentType: roleName.lowercased()),
                            status: child.isRunning ? .working : .background,
                            lastActiveAt: child.lastModified
                        )
                    }
                    state.syncReconciledSubagents(
                        sessionID: rootID,
                        workers: subWorkers,
                        totalAliveCount: subWorkers.count,
                        ttl: 55,
                        now: now
                    )
                }
                if !wasAlreadyActive {
                    brain?.syncAIChoreographyLoop(initialDelay: 0.35)
                }
            }
        }

        // Cleanly retire any DB-reconciled session that has finished in Antigravity (and had no fresh hook event)
        let disappeared = reconciledSessionIDs.subtracting(liveRootIDs)
        for finishedID in disappeared {
            let recentHook = lastHookEventBySession[finishedID].map { now.timeIntervalSince($0) < 10.0 } ?? false
            if !recentHook, let snap = state.activeSessions[finishedID], !snap.isAwaitingUser {
                _ = state.removeAntigravitySession(id: finishedID)
                lastBroadcastBoardSeqBySession.removeValue(forKey: finishedID)
                lastRoutineBoardBubbleAtBySession.removeValue(forKey: finishedID)
                lastSwarmWorkingCountBySession.removeValue(forKey: finishedID)
            }
        }
        reconciledSessionIDs = liveRootIDs
        recentlyStoppedAt = recentlyStoppedAt.filter { now.timeIntervalSince($0.value) < 30.0 }

        if state.activeSessionCount == 0 {
            brain?.stopAIChoreographyLoop()
        }
    }

    @discardableResult
    private func emitLiveSwarmBoardBroadcastIfNeeded(
        sessionID: String,
        newRecords: [SwarmBoardRawRecord],
        now: Date
    ) -> Bool {
        guard let state, !newRecords.isEmpty else { return false }
        // Prioritize highest-signal event: `.urgent` > `.breakthrough` > `.handoff`
        let chosen: SwarmBoardEntry
        if let urgent = newRecords.first(where: { $0.entry.kind == .urgent })?.entry {
            chosen = urgent
        } else if let win = newRecords.first(where: { $0.entry.kind == .breakthrough })?.entry {
            chosen = win
        } else {
            chosen = newRecords[0].entry
        }

        switch chosen.kind {
        case .urgent:
            state.live2dBridge.triggerHoloAlertGlitch(duration: 2.2)
            state.live2dBridge.flashEarPosture(.airplaneBack, duration: 3.6, flickAfter: true)
            state.live2dBridge.playSignatureMotion(.holoGlitchStartle)
            state.say("⚠️ \(chosen.agent): \(chosen.summary)", mood: .cpuOverheat, duration: 5.5)
            lastRoutineBoardBubbleAtBySession[sessionID] = now
            return true
        case .breakthrough:
            state.live2dBridge.triggerHoloSuccessSweep(duration: 1.8)
            state.live2dBridge.triggerEarFlutter(.both)
            state.say("✨ \(chosen.agent): \(chosen.summary)", mood: .proud, duration: 5.0)
            lastRoutineBoardBubbleAtBySession[sessionID] = now
            return true
        case .handoff:
            let lastRoutine = lastRoutineBoardBubbleAtBySession[sessionID] ?? .distantPast
            guard now.timeIntervalSince(lastRoutine) >= 18.0 else { return false }
            lastRoutineBoardBubbleAtBySession[sessionID] = now
            state.live2dBridge.triggerEarFlutter(.left)
            state.say("💬 \(chosen.agent): \(chosen.summary)", mood: .happy, expression: .curiousFocus, duration: 3.8)
            return true
        }
    }

    private static func queryActiveSummaryRows(dbURL: URL) -> [LocalSummaryRow] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let db else {
            if let db { sqlite3_close(db) }
            return []
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 40)

        let sql = """
            SELECT conversation_id, status, not_fully_idle, killed, nesting_depth,
                   parent_conversation_id, agent_name, last_modified_time, workspace_uris, title
            FROM conversation_summaries
            WHERE killed = 0 AND (status = 'CASCADE_RUN_STATUS_RUNNING' OR not_fully_idle = 1)
            ORDER BY last_modified_time DESC
            LIMIT 40
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }

        var rows: [LocalSummaryRow] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let row = decodeSummaryRow(stmt) {
                rows.append(row)
            }
        }
        return rows
    }

    private static func querySummaryRows(dbURL: URL, conversationIDs: [String]) -> [LocalSummaryRow] {
        let unique = Array(Set(conversationIDs)).prefix(24)
        guard !unique.isEmpty else { return [] }
        var db: OpaquePointer?
        guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let db else {
            if let db { sqlite3_close(db) }
            return []
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 40)

        let placeholders = unique.enumerated().map { "?\($0.offset + 1)" }.joined(separator: ",")
        let sql = """
            SELECT conversation_id, status, not_fully_idle, killed, nesting_depth,
                   parent_conversation_id, agent_name, last_modified_time, workspace_uris, title
            FROM conversation_summaries
            WHERE conversation_id IN (\(placeholders))
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }

        for (idx, cid) in unique.enumerated() {
            sqlite3_bind_text(stmt, Int32(idx + 1), cid, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
        var rows: [LocalSummaryRow] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let row = decodeSummaryRow(stmt) {
                rows.append(row)
            }
        }
        return rows
    }

    private static func querySingleSummaryRow(dbURL: URL, conversationID: String) -> LocalSummaryRow? {
        querySummaryRows(dbURL: dbURL, conversationIDs: [conversationID]).first
    }

    private static func decodeSummaryRow(_ stmt: OpaquePointer) -> LocalSummaryRow? {
        func colStr(_ idx: Int32) -> String {
            guard let ptr = sqlite3_column_text(stmt, idx) else { return "" }
            return String(cString: ptr)
        }
        let cid = colStr(0)
        guard !cid.isEmpty else { return nil }
        let status = colStr(1)
        let nfi = sqlite3_column_int(stmt, 2) != 0
        let killed = sqlite3_column_int(stmt, 3) != 0
        let depth = Int(sqlite3_column_int(stmt, 4))
        let parentID = colStr(5)
        let agentName = colStr(6)
        let modStr = colStr(7)
        let wsURIsRaw = colStr(8)
        let titleRaw = colStr(9)

        let workspaceName = extractWorkspaceName(fromWorkspaceURIsJSON: wsURIsRaw)
        let lastMod = parseSQLiteTimestamp(modStr)
        return LocalSummaryRow(
            id: cid,
            status: status,
            notFullyIdle: nfi,
            killed: killed,
            nestingDepth: depth,
            parentID: parentID,
            agentName: agentName,
            lastModified: lastMod,
            workspaceName: workspaceName,
            title: titleRaw.isEmpty ? nil : titleRaw
        )
    }

    private static func extractWorkspaceName(fromWorkspaceURIsJSON raw: String) -> String? {
        guard !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let uris = try? JSONDecoder().decode([String].self, from: data),
              let first = uris.first, !first.isEmpty else {
            return nil
        }
        if let url = URL(string: first), !url.lastPathComponent.isEmpty {
            return url.lastPathComponent
        }
        return URL(fileURLWithPath: first).lastPathComponent
    }

    private static let sqliteSpaceFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return fmt
    }()

    private static let sqliteISOFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(secondsFromGMT: 0)
        fmt.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return fmt
    }()

    private static let localBoardFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = .current
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return fmt
    }()

    private static func parseSQLiteTimestamp(_ raw: String) -> Date? {
        guard raw.count >= 19 else { return nil }
        let core = String(raw.prefix(19))
        return core.contains("T")
            ? sqliteISOFormatter.date(from: core)
            : sqliteSpaceFormatter.date(from: core)
    }

    private static func parseLocalBoardTimestamp(_ raw: String) -> Date? {
        guard raw.count >= 19 else { return nil }
        let core = String(raw.prefix(19))
        return localBoardFormatter.date(from: core) ?? parseSQLiteTimestamp(raw)
    }
}

private extension SwarmThreadSummary {
    func tasksMatch(prefix: String) -> Bool {
        taskIDs.contains { $0.lowercased().hasPrefix(prefix) }
    }
}
