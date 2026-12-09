import AppKit
import Combine
import SwiftUI

@MainActor
public final class GemimiAppDelegate: NSObject, NSApplicationDelegate {
    private var state: GameState!
    private var brain: GardenerBrain!
    private var typingMonitor: GlobalTypingMonitor!
    private var agyBridge: AntigravityBridgeService!
    private var gitPulseMonitor: GitWorkspacePulseMonitor!
    private var soundSynth: CuteSoundSynthesizer!
    private var mediaGrooveDetector: SystemMediaGrooveDetector!
    private var islandController: DesktopIslandController!

    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var cancellables = Set<AnyCancellable>()

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        installStandardEditMenu()

        let gameState = GameState()
        let soundEngine = CuteSoundSynthesizer()
        let gardenerBrain = GardenerBrain(state: gameState)
        let keyMonitor = GlobalTypingMonitor()
        let bridgeService = AntigravityBridgeService(state: gameState, brain: gardenerBrain)
        let gitMonitor = GitWorkspacePulseMonitor()
        let grooveDetector = SystemMediaGrooveDetector()

        self.state = gameState
        self.soundSynth = soundEngine
        self.brain = gardenerBrain
        self.typingMonitor = keyMonitor
        self.agyBridge = bridgeService
        self.gitPulseMonitor = gitMonitor
        self.mediaGrooveDetector = grooveDetector

        // Ensure global Antigravity plugin (`~/.gemini/config/plugins/gemimi-pet/`) is auto-installed & up-to-date on ANY Mac!
        _ = AntigravityBridgeService.ensureGlobalPluginUpToDate()

        gameState.onSoundEvent = { [weak self] effect in
            guard let self else { return }
            self.soundSynth.play(
                effect,
                muted: self.state.save.soundMuted,
                typingSoundEnabled: self.state.save.typingSoundEnabled,
                typingTheme: self.state.save.typingSoundTheme,
                keyPitchHint: self.state.lastKeyPitchHint
            )
        }

        grooveDetector.selfLastPlaybackProvider = { [weak self] in
            self?.soundSynth.lastSelfPlaybackAt ?? 0
        }
        grooveDetector.onGrooveChanged = { [weak self] active in
            guard let self else { return }
            self.state.isGroovingToMusic = active
            self.state.live2dBridge.setMusicGrooveActive(active)
        }

        gitMonitor.onRepoTrackingChanged = { [weak self] tracked in
            self?.state.isGitRepoTracked = tracked
        }
        gitMonitor.onCommitDetected = { [weak self] summary in
            self?.brain.triggerGitCommitCelebration(summary: summary)
        }
        gameState.onActiveWorkspacePathChanged = { [weak self] path in
            self?.gitPulseMonitor.attachToWorkspace(path: path)
        }
        gitMonitor.attachToWorkspace(path: FileManager.default.currentDirectoryPath)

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
            } else {
                self.brain.stopAIChoreographyLoop()
                self.agyBridge.stop()
            }
            if mode.allowsUserKeyboard {
                self.typingMonitor.start()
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
            keyMonitor.start()
        }
        if gameState.save.inputMode.allowsAntigravity {
            bridgeService.start()
        }

        gameState.say("本喵在桌角安静陪你敲代码、守望 Antigravity 进度喵✦", mood: .happy, duration: 4.0)
    }

    public func applicationWillTerminate(_ notification: Notification) {
        gitPulseMonitor?.stop()
        mediaGrooveDetector?.stop()
        agyBridge?.stop()
        typingMonitor?.stop()
        brain?.stop()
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
            button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "星芒哈基米")
            button.imagePosition = .imageLeading
            button.title = ""
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        Publishers.CombineLatest3(state.$activeSessions, state.$focusEndAt, state.$activeWellnessAlert)
            .sink { [weak self] sessions, focusEnd, alert in
                guard let self else { return }
                if let alert {
                    self.statusItem.button?.title = alert.menuBarLabel
                } else if let end = focusEnd, end > Date() {
                    let mins = max(1, Int(ceil(end.timeIntervalSinceNow / 60.0)))
                    self.statusItem.button?.title = " 🍅\(mins)m"
                } else if !sessions.isEmpty {
                    self.statusItem.button?.title = sessions.count > 1 ? " AI×\(sessions.count)" : " AI"
                } else {
                    self.statusItem.button?.title = ""
                }
            }
            .store(in: &cancellables)

        let dashboardView = NestDashboardView(
            state: state,
            typingMonitor: typingMonitor,
            onResetPosition: { [weak self] in
                self?.islandController.resetPositionToCorner()
            },
            onQuitApp: { [weak self] in
                self?.quitCleanly()
            }
        )
        popover.contentSize = NSSize(width: NestDashboardView.panelWidth, height: NestDashboardView.panelHeight)
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: dashboardView)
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
            let opacityMenuItem = NSMenuItem(
                title: "透明度（\(state.save.widgetOpacityPercent)%）",
                action: nil,
                keyEquivalent: ""
            )
            let opacitySubmenu = NSMenu()
            for pct in [100, 85, 70, 50, 35] {
                let opt = NSMenuItem(
                    title: "\(pct)%",
                    action: #selector(selectOpacityPresetFromMenu(_:)),
                    keyEquivalent: ""
                )
                opt.tag = pct
                opt.state = (state.save.widgetOpacityPercent == pct) ? .on : .off
                opacitySubmenu.addItem(opt)
            }
            opacityMenuItem.submenu = opacitySubmenu
            menu.addItem(opacityMenuItem)

            let clickItem = NSMenuItem(
                title: state.save.clickThroughLocked ? "关闭鼠标穿透" : "开启鼠标穿透",
                action: #selector(toggleClickThrough),
                keyEquivalent: ""
            )
            menu.addItem(clickItem)
            menu.addItem(.separator())
            menu.addItem(withTitle: "退出哈基米", action: #selector(quitAction), keyEquivalent: "q")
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
            popover.show(relativeTo: anchorRect, of: contentView, preferredEdge: .maxY)
            popover.contentViewController?.view.window?.makeKey()
        } else {
            openPopoverFromMenuBar()
        }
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

    @objc private func quitAction() {
        quitCleanly()
    }

    private func installStandardEditMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "退出哈基米", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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
