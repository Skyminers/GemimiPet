import AppKit
import Combine
import SwiftUI

@MainActor
public final class GemimiAppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var state: GameState!
    private var brain: GardenerBrain!
    private var typingMonitor: GlobalTypingMonitor!
    private var agyBridge: AntigravityBridgeService!
    private var mediaGrooveDetector: SystemMediaGrooveDetector!
    private var islandController: DesktopIslandController!
    private var attentionNotifier: AttentionNotifier!
    private var sessionWatch: SessionWatch!
    private let updater = AppUpdater()
    private let onboarding = OnboardingWindowController()

    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var cancellables = Set<AnyCancellable>()

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        installStandardEditMenu()

        let gameState = GameState()
        let gardenerBrain = GardenerBrain(state: gameState)
        let keyMonitor = GlobalTypingMonitor()
        let bridgeService = AntigravityBridgeService(state: gameState, brain: gardenerBrain)
        let grooveDetector = SystemMediaGrooveDetector()

        self.state = gameState
        self.brain = gardenerBrain
        self.typingMonitor = keyMonitor
        self.agyBridge = bridgeService
        self.mediaGrooveDetector = grooveDetector

        let notifier = AttentionNotifier(state: gameState)
        self.attentionNotifier = notifier
        let watch = SessionWatch(state: gameState)
        self.sessionWatch = watch
        watch.onNotify = { [weak notifier] event, sessionID, workspace in
            notifier?.post(event, sessionID: sessionID, workspace: workspace)
        }
        watch.onRecovered = { [weak notifier] sessionID in notifier?.clear(sessionID: sessionID) }
        bridgeService.onAttentionChanged = { [weak notifier, weak watch] sessionID, workspace, event in
            switch event {
            case .failed: watch?.sessionFailed(sessionID: sessionID, workspace: workspace)
            case nil: notifier?.clear(sessionID: sessionID)
            default: break // Waiting starts with her face; `SessionWatch` escalates if it goes unanswered.
            }
        }

        // Ensure global Antigravity plugin (`~/.gemini/config/plugins/gemimi-pet/`) is auto-installed & up-to-date on ANY Mac!
        _ = AntigravityBridgeService.ensureGlobalPluginUpToDate()

        grooveDetector.onGrooveChanged = { [weak self] active in
            guard let self else { return }
            self.state.isGroovingToMusic = active
            self.state.live2dBridge.setMusicGrooveActive(active)
        }

        keyMonitor.onKeyImpact = { [weak self] impact in
            self?.brain.handleUserKeyImpact(impact)
        }
        keyMonitor.onPermissionChanged = { [weak self] trusted in
            self?.state.hasInputPermission = trusted
        }
        gameState.onInputModeChanged = { [weak self] mode in
            guard let self else { return }
            if mode.allowsAntigravity {
                _ = AntigravityBridgeService.ensureGlobalPluginUpToDate()
                self.agyBridge.start()
                self.sessionWatch.start()
            } else {
                self.brain.stopAIChoreographyLoop()
                self.agyBridge.stop()
                self.sessionWatch.stop()
            }
            if mode.allowsUserKeyboard {
                self.startKeyboardIfReady()
            } else {
                self.typingMonitor.stop()
            }
        }

        setupStatusBarAndPopover()

        islandController = DesktopIslandController(
            state: gameState,
            brain: gardenerBrain,
            typingMonitor: keyMonitor,
            onOpenPopover: { [weak self] in
                self?.openPopoverNearPet()
            },
            onQuitApp: { [weak self] in
                self?.quitCleanly()
            }
        )
        islandController.show()

        gardenerBrain.start()
        grooveDetector.start()
        if gameState.save.inputMode.allowsUserKeyboard {
            startKeyboardIfReady()
        }
        if gameState.save.inputMode.allowsAntigravity {
            bridgeService.start()
            watch.start()
        }

        startUpdater()
        greet()
    }

    // MARK: - Guide & Greeting

    /// Listening triggers the system's permission dialog, so on a first launch the guide explains it before that happens.
    private func startKeyboardIfReady() {
        if state.save.onboardingStep == OnboardingView.Step.mode.rawValue, !CGPreflightListenEventAccess() { return }
        typingMonitor.start()
    }

    private func greet() {
        let updatedFrom = AppUpdater.takeUpdatedFrom()
        if state.save.onboardingStep != nil {
            showOnboarding()
        } else if let updatedFrom, updatedFrom != updater.currentVersion {
            state.say("更新到 \(updater.currentVersion) 啦喵✦", mood: .happy, duration: 5.0)
            Task { [weak self] in
                // The listener needs a moment to report whether the permission survived.
                try? await Task.sleep(for: .seconds(3))
                guard let self, self.state.save.inputMode.allowsUserKeyboard, !self.state.hasInputPermission else { return }
                self.showOnboarding(permissionOnly: true)
            }
        } else if !state.save.updateCheckDisclosed {
            state.say("以后我每天会去 GitHub 看一眼有没有新版本，不想要可以在菜单栏 ✦ 右键关掉喵", mood: .happy, duration: 10.0)
        } else {
            state.say("我在桌角乖乖陪你敲代码、守望 Antigravity 进度喵✦", mood: .happy, duration: 4.0)
        }
        state.save.updateCheckDisclosed = true
        state.persistSave()
    }

    private func showOnboarding(permissionOnly: Bool = false) {
        let actions = OnboardingView.Actions(
            requestKeyboard: { [weak self] in
                self?.typingMonitor.start()
                self?.typingMonitor.requestSystemPermissionPrompt()
                self?.typingMonitor.openSystemInputMonitoringSettings()
            },
            relaunch: { [weak self] in self?.typingMonitor.relaunchSelf() },
            isPluginReady: { AntigravityBridgeService.isGlobalPluginInstalled() },
            installPlugin: { AntigravityBridgeService.installOrUpdateGlobalPlugin() }
        )
        onboarding.show(state: state, permissionOnly: permissionOnly, actions: actions) { [weak self] in
            guard let self, !permissionOnly else { return }
            self.state.setOnboardingStep(nil)
            let mode = self.state.save.inputMode
            if mode.allowsUserKeyboard, CGPreflightListenEventAccess() { self.typingMonitor.start() }
            if mode.allowsAntigravity, self.state.save.attentionNotificationsEnabled { self.attentionNotifier.requestPermission() }
            self.state.say("以后请多关照喵✦", mood: .happy, duration: 4.0)
        }
    }

    @objc private func replayOnboarding() {
        state.setOnboardingStep(0)
        showOnboarding()
    }

    // MARK: - Updates

    private func startUpdater() {
        updater.isAutomaticCheckAllowed = { [weak self] in
            guard let save = self?.state.save else { return false }
            return save.automaticUpdateChecks && save.onboardingStep == nil
        }
        updater.onNewVersion = { [weak self] release in
            guard let self, !self.state.isQuiet else { return false }
            self.state.say("Gemimi \(release.version) 发布啦，点控制面板里的「更新」就能换上喵✦", mood: .happy, duration: 8.0)
            return true
        }
        updater.onReadyToRelaunch = { [weak self] in self?.quitCleanly() }
        updater.start()
    }

    @objc private func checkForUpdates() {
        Task { [weak self] in
            guard let self else { return }
            do {
                if try await self.updater.check() != nil {
                    self.offerUpdate()
                } else if self.updater.phase == .idle {
                    self.state.say("已经是最新版 \(self.updater.currentVersion) 啦喵", mood: .happy, duration: 4.0)
                }
            } catch {
                self.state.say("没能连上 GitHub，稍后再试试喵", duration: 4.0)
            }
        }
    }

    private func offerUpdate() {
        guard case let .available(release) = updater.phase else { return }
        popover.performClose(nil)
        let size = ByteCountFormatter.string(fromByteCount: Int64(release.byteCount), countStyle: .file)
        let alert = NSAlert()
        alert.messageText = "更新到 Gemimi \(release.version)？"
        alert.informativeText = "当前版本 \(updater.currentVersion)，下载 \(size)。装好后会自动重启，设置和今日记录都会保留。"
        alert.addButton(withTitle: "更新并重启")
        alert.addButton(withTitle: "以后再说")
        alert.addButton(withTitle: "查看更新内容")
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            Task { [weak self] in
                do { try await self?.updater.install() } catch { self?.reportUpdateFailure(error, page: release.pageURL) }
            }
        case .alertThirdButtonReturn:
            NSWorkspace.shared.open(release.pageURL)
        default:
            break
        }
    }

    private func reportUpdateFailure(_ error: Error, page: URL) {
        let alert = NSAlert()
        alert.messageText = "更新没有完成"
        alert.informativeText = "\((error as? UpdateError)?.message ?? error.localizedDescription)。当前版本没有改动。"
        alert.addButton(withTitle: "手动下载")
        alert.addButton(withTitle: "关闭")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(page) }
    }

    @objc private func toggleAutomaticUpdateChecks() {
        state.toggleAutomaticUpdateChecks()
    }

    public func applicationWillTerminate(_ notification: Notification) {
        updater.stop()
        mediaGrooveDetector?.stop()
        agyBridge?.stop()
        sessionWatch?.stop()
        typingMonitor?.stop()
        brain?.stop()
        state?.journal.closeAll()
        state?.persistSave()
    }

    private func quitCleanly() {
        agyBridge?.stop()
        state?.persistSave()
        NSApp.terminate(nil)
    }

    // MARK: - Status Bar & Popover

    private func setupStatusBarAndPopover() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Gemimi")
            button.imagePosition = .imageLeading
            button.title = ""
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        Publishers.CombineLatest3(state.$activeSessions, state.$activeWorkMode, state.$agyActivity)
            .sink { [weak self] sessions, mode, activity in
                guard let self else { return }
                guard !sessions.isEmpty else {
                    self.statusItem.button?.title = ""
                    return
                }
                let hasErr = sessions.values.contains(where: { $0.hasActiveError() || $0.hasUrgentSwarmBoard() })
                let isAwaiting: Bool
                if case .awaitingUser = activity {
                    isAwaiting = true
                } else {
                    isAwaiting = sessions.values.contains(where: { $0.isAwaitingUser })
                }
                let tag: String
                if hasErr {
                    tag = "告警"
                } else if isAwaiting {
                    tag = "待确认"
                } else if mode == .swarm,
                          let swarmSnap = sessions.values.first(where: { $0.workMode == .swarm }),
                          swarmSnap.swarmTotalAliveCount > 0 {
                    let active = swarmSnap.swarmWorkingCount
                    tag = active > 0 ? "蜂群 \(active)/\(swarmSnap.swarmTotalAliveCount)" : "蜂群"
                } else if let modeBadge = mode.shortBadge {
                    tag = modeBadge
                } else {
                    tag = "AI"
                }
                let suffix = (sessions.count > 1 && !tag.contains("/")) ? "×\(sessions.count)" : ""
                self.statusItem.button?.title = " \(tag)\(suffix)"
            }
            .store(in: &cancellables)

        popover.contentSize = NSSize(width: NestDashboardView.panelWidth, height: NestDashboardView.panelHeight)
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }

    /// The panel only exists while it is open: a hidden one keeps observing the state and redrawing its text.
    private func loadPanelIfNeeded() {
        guard popover.contentViewController == nil else { return }
        let dashboardView = NestDashboardView(
            state: state,
            typingMonitor: typingMonitor,
            updater: updater,
            onInstallUpdate: { [weak self] in self?.offerUpdate() },
            onResetPosition: { [weak self] in
                self?.islandController.resetPositionToCorner()
            },
            onQuitApp: { [weak self] in
                self?.quitCleanly()
            }
        )
        popover.contentViewController = NSHostingController(rootView: dashboardView)
    }

    public func popoverDidClose(_ notification: Notification) {
        guard !popover.isShown else { return }
        popover.contentViewController = nil
    }

    @objc private func handleStatusItemClick(_ sender: AnyObject?) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle: "打开面板", action: #selector(openPopoverFromMenuBar), keyEquivalent: "")
            menu.addItem(.separator())
            for mode in CompanionInputMode.allCases {
                let item = NSMenuItem(
                    title: "模式：\(mode.shortTitle)",
                    action: #selector(selectInputModeFromMenu(_:)),
                    keyEquivalent: ""
                )
                item.representedObject = mode.rawValue
                item.state = (state.save.inputMode == mode) ? .on : .off
                menu.addItem(item)
            }
            menu.addItem(.separator())
            let normalOpacityItem = NSMenuItem(
                title: "常规透明度（\(state.save.widgetOpacityPercent)%）\(state.save.clickThroughLocked ? "" : " · 当前")",
                action: nil,
                keyEquivalent: ""
            )
            let normalOpacitySubmenu = NSMenu()
            for pct in [100, 85, 70, 50, 35, 25] {
                let opt = NSMenuItem(
                    title: "\(pct)%",
                    action: #selector(selectOpacityPresetFromMenu(_:)),
                    keyEquivalent: ""
                )
                opt.tag = pct
                opt.state = (state.save.widgetOpacityPercent == pct) ? .on : .off
                normalOpacitySubmenu.addItem(opt)
            }
            normalOpacityItem.submenu = normalOpacitySubmenu
            menu.addItem(normalOpacityItem)

            let clickThroughOpacityItem = NSMenuItem(
                title: "穿透透明度（\(state.save.clickThroughOpacityPercent)%）\(state.save.clickThroughLocked ? " · 当前" : "")",
                action: nil,
                keyEquivalent: ""
            )
            let clickThroughOpacitySubmenu = NSMenu()
            for pct in [100, 85, 78, 60, 45, 30] {
                let opt = NSMenuItem(
                    title: "\(pct)%",
                    action: #selector(selectClickThroughOpacityPresetFromMenu(_:)),
                    keyEquivalent: ""
                )
                opt.tag = pct
                opt.state = (state.save.clickThroughOpacityPercent == pct) ? .on : .off
                clickThroughOpacitySubmenu.addItem(opt)
            }
            clickThroughOpacityItem.submenu = clickThroughOpacitySubmenu
            menu.addItem(clickThroughOpacityItem)

            let clickItem = NSMenuItem(
                title: state.save.clickThroughLocked ? "关闭鼠标穿透" : "开启鼠标穿透",
                action: #selector(toggleClickThrough),
                keyEquivalent: ""
            )
            menu.addItem(clickItem)
            let notifyItem = NSMenuItem(title: "待确认 / 中断时发系统通知", action: #selector(toggleAttentionNotifications), keyEquivalent: "")
            notifyItem.state = state.save.attentionNotificationsEnabled ? .on : .off
            menu.addItem(notifyItem)
            let quietItem = NSMenuItem(title: "全屏时保持安静，结束后汇总", action: #selector(toggleQuietInFullScreen), keyEquivalent: "")
            quietItem.state = state.save.quietInFullScreen ? .on : .off
            menu.addItem(quietItem)
            menu.addItem(.separator())
            menu.addItem(withTitle: updater.phase.shortTitle ?? "检查更新…", action: #selector(checkForUpdates), keyEquivalent: "")
            let autoUpdateItem = NSMenuItem(title: "自动检查更新", action: #selector(toggleAutomaticUpdateChecks), keyEquivalent: "")
            autoUpdateItem.state = state.save.automaticUpdateChecks ? .on : .off
            menu.addItem(autoUpdateItem)
            menu.addItem(withTitle: "重新查看引导", action: #selector(replayOnboarding), keyEquivalent: "")
            menu.addItem(.separator())
            menu.addItem(withTitle: "退出 Gemimi", action: #selector(quitAction), keyEquivalent: "q")
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
            return
        }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            openPopoverFromMenuBar()
        }
    }

    @objc private func openPopoverFromMenuBar() {
        guard let button = statusItem.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        loadPanelIfNeeded()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func openPopoverNearPet() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        if let contentView = islandController.panel.contentView {
            NSApp.activate(ignoringOtherApps: true)
            let anchorRect = NSRect(x: contentView.bounds.midX - 10, y: contentView.bounds.maxY - 24, width: 20, height: 20)
            loadPanelIfNeeded()
            popover.show(relativeTo: anchorRect, of: contentView, preferredEdge: .maxY)
            popover.contentViewController?.view.window?.makeKey()
        } else {
            openPopoverFromMenuBar()
        }
    }

    @objc private func toggleAttentionNotifications() {
        state.toggleAttentionNotifications()
    }

    @objc private func toggleQuietInFullScreen() {
        state.toggleQuietInFullScreen()
    }

    @objc private func toggleClickThrough() {
        state.save.clickThroughLocked.toggle()
        state.persistSave()
    }

    @objc private func selectInputModeFromMenu(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String,
           let mode = CompanionInputMode(rawValue: raw) {
            state.setInputMode(mode)
        }
    }

    @objc private func selectOpacityPresetFromMenu(_ sender: NSMenuItem) {
        state.setWidgetOpacityPercent(sender.tag)
    }

    @objc private func selectClickThroughOpacityPresetFromMenu(_ sender: NSMenuItem) {
        state.setClickThroughOpacityPercent(sender.tag)
    }

    @objc private func quitAction() {
        quitCleanly()
    }

    private func installStandardEditMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "退出 Gemimi", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
    }
}

@main
public struct GemimiPetLauncher {
    public static func main() {
        let app = NSApplication.shared
        let delegate = GemimiAppDelegate()
        app.delegate = delegate
        app.run()
    }
}
