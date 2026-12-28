import Foundation

// MARK: - Antigravity Local Bridge & Global Plugin Installer

@MainActor
public final class AntigravityBridgeService {
    nonisolated public static let pluginDirectoryName = "gemimi-pet"
    nonisolated public static let currentPluginVersion = "1.6.0"

    weak var state: GameState?
    weak var brain: GardenerBrain?

    let appSupportDir: URL
    public let eventsFileURL: URL
    public let listeningFlagURL: URL
    public let antigravityHomeURL: URL?

    var fileSource: DispatchSourceFileSystemObject?
    var pollTimer: Timer?
    var reconcileTimer: Timer?
    var readOffset: UInt64 = 0
    var lastReconcileSignature: String = ""
    var lastReconcileRunAt: Date = .distantPast
    var reconciledSessionIDs: Set<String> = []
    var lastHookEventBySession: [String: Date] = [:]
    var lastBroadcastBoardSeqBySession: [String: Int] = [:]
    var lastRoutineBoardBubbleAtBySession: [String: Date] = [:]
    var lastSwarmWorkingCountBySession: [String: Int] = [:]
    var workerJustSpokeUntil: [String: Date] = [:]
    var watchedInode: ino_t = 0
    /// Which conversation (root or child) asked the question a session is currently waiting on.
    var awaitingSourceBySession: [String: String] = [:]
    /// Sessions whose `Stop` hook just arrived; the SQLite summary can lag behind and still say RUNNING.
    var recentlyStoppedAt: [String: Date] = [:]
    /// Plans/documents written with `RequestFeedback` this turn; the session waits on the user once the turn stops.
    var pendingReviewBySession: [String: String] = [:]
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
    func armEventFileWatcher() {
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
    func compactEventsFile(expectedSize: UInt64) {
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
        state.journal.noteProgress(sessionID: sessionID, at: now)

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
                state.journal.noteUserTurn(sessionID: sessionID)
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

            if toolName == "run_command", let command = payload.toolCall?.args?["CommandLine"]?.stringValue {
                state.journal.noteCommandResult(sessionID: sessionID, command: command, failed: !rawErr.isEmpty)
            }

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
                state.announce("\(wsTag)呜…刚执行的「\(shortTool)」报错啦，留意一下喵！", mood: .cpuOverheat, duration: 4.2)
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
            state.journal.close(
                sessionID: sessionID,
                workspace: workspaceName,
                outcome: isErrorStop ? .failed : (reason == "USER_CANCELED" ? .canceled : .completed),
                now: now
            )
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
                state.announce("\(tag)Antigravity 遇到异常中断，快去看看吧", mood: .cpuOverheat, duration: 5.2)
            } else if reason == "USER_CANCELED" {
                if remainingCount == 0 || wasFocused {
                    state.announce("\(tag)收到，已暂停当前任务喵~", mood: .idle, duration: 2.6)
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
                    state.announce("✦ \(wsLabel) 已完工，还有 \(remainingCount) 个会话运行中喵~", mood: .proud, expression: .gentleSmile, duration: 4.0)
                } else {
                    state.announce("\(tag)Antigravity 完工啦，快回来看看结果喵~", mood: .proud, expression: .gentleSmile, duration: 5.0)
                }
            }

        default:
            break
        }
    }

    func enterAwaitingUser(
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
        state.announce("\(tag)\(bubble)", mood: .happy, expression: .gentleSmile, duration: 4.2)
        brain?.syncAIChoreographyLoop()
    }

    func triggerModeEntryCueIfNeeded(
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
            state.announce("✦ \(tag)蜂群编队集结完毕，星灵全员协同中喵~", mood: .happy, expression: .gentleSmile, duration: 3.6)
        case .boost where priorMode != .boost:
            state.live2dBridge.playSignatureMotion(.boostOverdriveEngage)
            state.live2dBridge.triggerEarFlutter(.both)
            state.live2dBridge.flashEarPosture(.listeningForward, duration: 3.6, flickAfter: false)
            brain?.emitModeActivationBurst(colorIndexA: 2, colorIndexB: 3)
            state.announce("⚡ \(tag)极速超频模式开启，全速深度运转中喵✦", mood: .happy, expression: .gentleSmile, duration: 3.6)
        case .plan where priorMode != .plan:
            state.live2dBridge.flashEarPosture(.listeningForward, duration: 3.2, flickAfter: false)
            state.announce("✦ \(tag)星图规划模式展开，仔细推演每一步喵~", mood: .happy, expression: .curiousPonder, duration: 3.2)
        case .goal where priorMode != .goal:
            state.live2dBridge.playSignatureMotion(.backgroundTaskLaunch)
            state.announce("✦ \(tag)长程守望星灯点亮，全程陪跑盯紧喵~", mood: .happy, duration: 3.4)
        case .browser where priorMode != .browser:
            state.announce("✦ \(tag)浏览器巡航启动，一起盯紧页面动态喵~", mood: .happy, expression: .curiousFocus, duration: 3.0)
        default:
            if isSessionStart {
                state.announce("\(tag)Antigravity 新会话连上啦，一起开工喵✦", mood: .happy, duration: 3.0)
            }
        }
    }

    func handleSwarmToolCall(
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

}
