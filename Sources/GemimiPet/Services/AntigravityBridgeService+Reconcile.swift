import Foundation

/// Keeps sessions in step with Antigravity's own store when no hook fires.
extension AntigravityBridgeService {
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
            if let latest = ([rootRow.lastModified] + children.map(\.lastModified)).compactMap({ $0 }).max() {
                state.journal.noteProgress(sessionID: rootID, at: min(latest, now))
            }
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
                    state.announce("✦ 蜂群 \(totalAlive) 位星灵已全员待命，等你指示下一步喵~", mood: .happy, expression: .gentleSmile, duration: 4.2)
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
    func emitLiveSwarmBoardBroadcastIfNeeded(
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
            state.announce("⚠️ \(chosen.agent): \(chosen.summary)", mood: .cpuOverheat, duration: 5.5)
            lastRoutineBoardBubbleAtBySession[sessionID] = now
            return true
        case .breakthrough:
            state.live2dBridge.triggerHoloSuccessSweep(duration: 1.8)
            state.live2dBridge.triggerEarFlutter(.both)
            state.announce("✨ \(chosen.agent): \(chosen.summary)", mood: .proud, duration: 5.0)
            lastRoutineBoardBubbleAtBySession[sessionID] = now
            return true
        case .handoff:
            let lastRoutine = lastRoutineBoardBubbleAtBySession[sessionID] ?? .distantPast
            guard now.timeIntervalSince(lastRoutine) >= 18.0 else { return false }
            lastRoutineBoardBubbleAtBySession[sessionID] = now
            state.live2dBridge.triggerEarFlutter(.left)
            state.announce("💬 \(chosen.agent): \(chosen.summary)", mood: .happy, expression: .curiousFocus, duration: 3.8)
            return true
        }
    }
}
