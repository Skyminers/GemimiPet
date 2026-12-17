import Foundation

// MARK: - Antigravity Hook Payload & Live Companion State

public enum AntigravityActivityPhase: Equatable {
    case idle
    case thinking(workspace: String?)
    case editingCode(fileName: String?)
    case runningCommand
    case researching(label: String)
    case backgroundTask(label: String)
}

public struct AntigravityHookPayload: Decodable {
    public struct ToolCallInfo: Decodable {
        public var id: String?
        public var name: String?
        public var args: [String: AnyDecodableValue]?
    }

    public var hookEventName: String?
    public var conversationId: String?
    public var workspacePaths: [String]?
    public var cwd: String?
    public var modelName: String?
    public var lastUserInput: String?
    public var toolCall: ToolCallInfo?
    public var error: String?
    public var terminationReason: String?
    public var fullyIdle: Bool?
}

public enum AnyDecodableValue: Decodable, Equatable {
    case string(String)
    case bool(Bool)
    case number(Double)
    case other

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            self = .string(str)
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? container.decode(Double.self) {
            self = .number(n)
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
}

// MARK: - Antigravity Local Bridge & Global Plugin Installer

@MainActor
public final class AntigravityBridgeService {
    nonisolated public static let pluginDirectoryName = "gemimi-pet"
    nonisolated public static let currentPluginVersion = "1.5.2"

    private weak var state: GameState?
    private weak var brain: GardenerBrain?

    private let appSupportDir: URL
    public let eventsFileURL: URL
    public let listeningFlagURL: URL

    private var fileDescriptor: Int32 = -1
    private var fileSource: DispatchSourceFileSystemObject?
    private var pollTimer: Timer?
    private var readOffset: UInt64 = 0

    public init(
        state: GameState,
        brain: GardenerBrain,
        baseDirectoryURL: URL? = AntigravityBridgeService.defaultSupportDirectoryURL()
    ) {
        self.state = state
        self.brain = brain
        let dir = baseDirectoryURL ?? FileManager.default.temporaryDirectory.appendingPathComponent("GemimiPetBridge", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.appSupportDir = dir
        self.eventsFileURL = dir.appendingPathComponent("agy_events.jsonl")
        self.listeningFlagURL = dir.appendingPathComponent("agy_listening.flag")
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

    /// Automatically installs or upgrades `~/.gemini/config/plugins/gemimi-pet/` on launch so ANY Mac connects to Antigravity out-of-the-box!
    @discardableResult
    nonisolated public static func ensureGlobalPluginUpToDate() -> Bool {
        let root = globalPluginDirectoryURL()
        let pluginJSON = root.appendingPathComponent("plugin.json")
        let hookScript = root.appendingPathComponent("hooks/notify_pet.sh")
        if isGlobalPluginInstalled(),
           FileManager.default.isExecutableFile(atPath: hookScript.path),
           let text = try? String(contentsOf: pluginJSON, encoding: .utf8),
           text.contains("\"version\": \"\(currentPluginVersion)\"") {
            return true
        }
        return installOrUpdateGlobalPlugin()
    }

    /// Installs or refreshes the lightweight `gemimi-pet` plugin into `~/.gemini/config/plugins/gemimi-pet/`
    /// without touching `~/.gemini/config/config.json`.
    @discardableResult
    nonisolated public static func installOrUpdateGlobalPlugin() -> Bool {
        let pluginRoot = globalPluginDirectoryURL()
        let hooksDir = pluginRoot.appendingPathComponent("hooks", isDirectory: true)
        let assetsDir = pluginRoot.appendingPathComponent("assets", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: hooksDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: assetsDir, withIntermediateDirectories: true)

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
            try logoSVG.write(to: assetsDir.appendingPathComponent("logo.svg"), atomically: true, encoding: .utf8)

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
            try pluginJSON.write(to: pluginRoot.appendingPathComponent("plugin.json"), atomically: true, encoding: .utf8)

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
            try hooksJSON.write(to: pluginRoot.appendingPathComponent("hooks.json"), atomically: true, encoding: .utf8)

            let script = """
            #!/bin/sh
            # Ultra-fast (< 2ms) passive bridge from Antigravity lifecycle hooks to GemimiPet.
            PATH="/usr/bin:/bin:$PATH"
            MODE="${1:-other}"
            DIR="$HOME/Library/Application Support/GemimiPet"
            FLAG="$DIR/agy_listening.flag"
            OUT="$DIR/agy_events.jsonl"

            if [ -f "$FLAG" ]; then
              if [ ! -f "$OUT" ] || [ "$(wc -c < "$OUT" 2>/dev/null || echo 0)" -lt 262144 ]; then
                { tr -d '\\r\\n'; printf '\\n'; } >> "$OUT" 2>/dev/null || true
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
            let scriptURL = hooksDir.appendingPathComponent("notify_pet.sh")
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

            let readme = """
            # Gemimi · Antigravity Bridge

            Connects Antigravity agent lifecycle events (`SessionStart`, `PreInvocation`, `PostToolUse`, `Stop`) to the local **Gemimi** (GemimiPet) macOS desktop companion via a zero-network local pipe (`~/Library/Application Support/GemimiPet/agy_events.jsonl`).
            """
            try readme.write(to: pluginRoot.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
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

        fileDescriptor = open(eventsFileURL.path, O_RDONLY | O_EVTONLY)
        if fileDescriptor >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fileDescriptor,
                eventMask: [.write, .extend],
                queue: .main
            )
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    self?.drainPendingEvents()
                }
            }
            source.setCancelHandler { [fd = fileDescriptor] in
                if fd >= 0 {
                    close(fd)
                }
            }
            source.resume()
            self.fileSource = source
        }

        let pollInterval: TimeInterval = (fileSource != nil) ? 1.8 : 0.65
        let timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.drainPendingEvents()
            }
        }
        timer.tolerance = 0.35
        pollTimer = timer
    }

    public func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        fileSource?.cancel()
        fileSource = nil
        fileDescriptor = -1
        try? FileManager.default.removeItem(at: listeningFlagURL)
        try? FileManager.default.removeItem(at: eventsFileURL)
    }

    // MARK: - Event Draining & Processing

    public func drainPendingEvents() {
        var st = stat()
        guard stat(eventsFileURL.path, &st) == 0 else { return }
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

        if let text = String(data: Data(completeSlice), encoding: .utf8) {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
            for line in lines {
                if let lineData = line.data(using: .utf8),
                   let payload = try? JSONDecoder().decode(AntigravityHookPayload.self, from: lineData) {
                    processPayload(payload)
                }
            }
        }

        // Immediately compact once caught up past 16 KB so zero session data lingers on disk
        if readOffset > 16_384 && readOffset == endOffset {
            try? Data().write(to: eventsFileURL, options: .atomic)
            readOffset = 0
        }
    }

    public func processPayload(_ payload: AntigravityHookPayload) {
        guard let state, state.save.inputMode.allowsAntigravity else { return }

        let sessionID = payload.conversationId ?? "default"
        let rawWorkspacePath = Self.extractWorkspacePath(from: payload)
        state.updateActiveWorkspacePath(rawWorkspacePath)
        let workspaceName = rawWorkspacePath.map { URL(fileURLWithPath: $0).lastPathComponent }
        let workGoal = Self.summarizeGoalText(payload.lastUserInput, maxLength: 24)
        let eventName = payload.hookEventName ?? ""

        switch eventName {
        case "SessionStart":
            let wasIdle = (state.agyActivity == .idle)
            state.upsertAntigravitySession(
                id: sessionID,
                workspace: workspaceName,
                phase: .thinking(workspace: workspaceName),
                workGoal: workGoal,
                ttl: 60
            )
            state.triggerSpringImpulse(scaleX: 1.04, scaleY: 0.96)
            brain?.syncAIChoreographyLoop(initialDelay: wasIdle ? 0.35 : nil)
            let tag = workspaceName.map { "[\($0)] " } ?? ""
            state.say("\(tag)Antigravity 新会话连上啦，一起开工喵✦", mood: .happy, duration: 3.0)

        case "PreInvocation":
            let wasIdle = (state.agyActivity == .idle)
            state.upsertAntigravitySession(
                id: sessionID,
                workspace: workspaceName,
                phase: .thinking(workspace: workspaceName),
                workGoal: workGoal,
                ttl: 120
            )
            if wasIdle {
                state.triggerSpringImpulse(scaleX: 1.02, scaleY: 0.98)
            }
            brain?.syncAIChoreographyLoop(initialDelay: wasIdle ? 0.25 : nil)

        case "PostToolUse":
            let toolName = payload.toolCall?.name ?? ""
            let rawErr = (payload.error ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            if !rawErr.isEmpty {
                state.upsertAntigravitySession(
                    id: sessionID,
                    workspace: workspaceName,
                    phase: .runningCommand,
                    workGoal: workGoal,
                    ttl: 90
                )
                state.live2dBridge.triggerHoloAlertGlitch(duration: 2.2)
                state.live2dBridge.playSignatureMotion(.holoGlitchStartle)
                // Peripheral ear-posture cue (#8): instant 3D airplane ears + startled gasp on tool error!
                state.live2dBridge.flashEarPosture(.airplaneBack, duration: 3.4, flickAfter: true)
                state.live2dBridge.flashExpression(.softSurprised, duration: 1.1)
                let shortTool = Self.friendlyToolLabel(toolName)
                state.say("呜…刚执行的「\(shortTool)」报错啦，留意一下喵！", mood: .cpuOverheat, duration: 4.2)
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
                    workGoal: workGoal,
                    focusDetail: focusText,
                    ttl: 120
                )
            } else if toolName.contains("edit_file") || toolName.contains("write_file") {
                let targetPath = payload.toolCall?.args?["Path"]?.stringValue
                    ?? payload.toolCall?.args?["TargetFile"]?.stringValue
                let fileName = targetPath.map { URL(fileURLWithPath: $0).lastPathComponent }
                state.upsertAntigravitySession(
                    id: sessionID,
                    workspace: workspaceName,
                    phase: .editingCode(fileName: fileName),
                    workGoal: workGoal,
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
                        workGoal: workGoal
                    )
                } else {
                    state.upsertAntigravitySession(
                        id: sessionID,
                        workspace: workspaceName,
                        phase: .runningCommand,
                        workGoal: workGoal,
                        focusDetail: cmdSummary,
                        ttl: 120
                    )
                    // Peripheral ear-posture cue (#8): ears perk forward to listen attentively during terminal/test execution!
                    state.live2dBridge.flashEarPosture(.listeningForward, duration: 3.8, flickAfter: false)
                    brain?.triggerAntigravityPulse(isCodeEdit: false)
                }
            } else if toolName == "schedule" {
                let isCron = (payload.toolCall?.args?["CronExpression"]?.stringValue?.isEmpty == false)
                let schedGoal = Self.summarizeGoalText(payload.toolCall?.args?["Prompt"]?.stringValue, maxLength: 24)
                let label = isCron ? "定时巡航任务" : "后台定时守望"
                brain?.triggerBackgroundTaskLaunch(
                    sessionID: sessionID,
                    workspace: workspaceName,
                    label: label,
                    workGoal: workGoal ?? schedGoal
                )
            } else if toolName == "invoke_subagent" {
                let subType = (payload.toolCall?.args?["TypeName"]?.stringValue ?? "").lowercased()
                let role = Self.summarizeGoalText(payload.toolCall?.args?["Role"]?.stringValue, maxLength: 16) ?? "子星灵"
                let subGoal = Self.summarizeGoalText(payload.toolCall?.args?["Prompt"]?.stringValue, maxLength: 22)
                let wispKind = Self.resolveWispKind(forSubagentType: subType)
                let wispID = "sub:\(sessionID):\(payload.toolCall?.id ?? UUID().uuidString)"
                state.upsertAntigravitySession(
                    id: sessionID,
                    workspace: workspaceName,
                    phase: .researching(label: "分身 \(role)"),
                    workGoal: workGoal,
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
                state.live2dBridge.flashExpression(.starryAwe, duration: 2.0)
                brain?.triggerAntigravityPulse(isCodeEdit: false)
            } else if toolName == "run_workflow" || toolName == "swarm" {
                let wfDesc = Self.summarizeGoalText(
                    payload.toolCall?.args?["Description"]?.stringValue ?? payload.toolCall?.args?["brief"]?.stringValue,
                    maxLength: 22
                ) ?? "后台工作流"
                brain?.triggerBackgroundTaskLaunch(
                    sessionID: sessionID,
                    workspace: workspaceName,
                    label: wfDesc,
                    workGoal: workGoal
                )
                state.registerSubagentActivity(
                    sessionID: sessionID,
                    id: "wf1:\(sessionID)",
                    role: toolName == "swarm" ? "Swarm 协同" : "Workflow",
                    goal: wfDesc,
                    kind: .researchCyan,
                    ttl: 120
                )
                state.spawnSubagentWisp(id: "wf2:\(sessionID)", parentSessionID: sessionID, kind: .generalViolet, ttl: 120)
            } else {
                let detail = Self.describeResearchAction(toolName: toolName, args: payload.toolCall?.args)
                state.upsertAntigravitySession(
                    id: sessionID,
                    workspace: workspaceName,
                    phase: .researching(label: detail),
                    workGoal: workGoal,
                    ttl: 120
                )
                brain?.triggerAntigravityPulse(isCodeEdit: false)
            }

        case "Stop":
            let reason = payload.terminationReason ?? "NO_TOOL_CALL"
            let rawErr = (payload.error ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let isErrorStop = (reason == "ERROR" || reason == "MAX_TOKEN_BUDGET_EXCEEDED" || reason == "MAX_INVOCATIONS" || !rawErr.isEmpty)

            // When Antigravity yields control while a background command/workflow/subagent is still running (`fullyIdle == false`),
            // keep a calm background sentinel watch active and trigger the launch animation instead of going blank!
            if !isErrorStop && reason != "USER_CANCELED" && payload.fullyIdle == false {
                let existingPhase = state.activeSessions[sessionID]?.phase
                let alreadyWatchingBg: Bool
                if case .backgroundTask = existingPhase {
                    alreadyWatchingBg = true
                } else {
                    alreadyWatchingBg = false
                }
                if !alreadyWatchingBg {
                    brain?.triggerBackgroundTaskLaunch(
                        sessionID: sessionID,
                        workspace: workspaceName ?? state.activeSessions[sessionID]?.workspace,
                        label: "后台任务巡航"
                    )
                }
                return
            }

            let removed = state.removeAntigravitySession(id: sessionID)
            let resolvedWorkspace = workspaceName ?? removed?.workspace

            if state.activeSessionCount == 0 {
                brain?.stopAIChoreographyLoop()
            }

            let tag = resolvedWorkspace.map { "\($0) · " } ?? ""
            if isErrorStop {
                state.live2dBridge.triggerHoloAlertGlitch(duration: 2.4)
                state.live2dBridge.playSignatureMotion(.holoGlitchStartle)
                state.live2dBridge.flashEarPosture(.airplaneBack, duration: 3.8, flickAfter: true)
                state.live2dBridge.flashExpression(.softSurprised, duration: 1.2)
                state.say("\(tag)Antigravity 遇到异常中断，快去看看吧", mood: .cpuOverheat, duration: 5.2)
            } else if reason == "USER_CANCELED" {
                state.say("收到，已暂停当前任务喵~", mood: .idle, duration: 2.6)
            } else {
                state.rolloverDailyPulseIfNeeded()
                state.save.dailyPulse.aiTasksCompleted += 1
                state.lastCompletedWorkspace = resolvedWorkspace
                state.persistSave()

                state.live2dBridge.triggerHoloSuccessSweep(duration: 1.65)
                // Peripheral ear-posture cue (#8): crisp dual-ear `欻! duang~duang~` victory bounce!
                state.live2dBridge.triggerEarFlutter(.both)
                brain?.triggerAntigravityCompletionCelebration(resumeOtherSessions: state.activeSessionCount > 0)
                state.say("\(tag)Antigravity 完工啦，快回来看看结果喵~", mood: .proud, duration: 5.0)
            }

        default:
            break
        }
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
}
