import AppKit
import Combine
import SwiftUI

@MainActor
public final class GemimiAppDelegate: NSObject, NSApplicationDelegate {
    private var state: GameState!
    private var brain: GardenerBrain!
    private var typingMonitor: GlobalTypingMonitor!
    private var soundSynth: CuteSoundSynthesizer!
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

        self.state = gameState
        self.soundSynth = soundEngine
        self.brain = gardenerBrain
        self.typingMonitor = keyMonitor

        gameState.onSoundEvent = { [weak self] effect in
            guard let self else { return }
            self.soundSynth.play(
                effect,
                muted: self.state.save.soundMuted,
                typingSoundEnabled: self.state.save.typingSoundEnabled
            )
        }

        keyMonitor.onKeyImpact = { [weak self] impact in
            self?.brain.handleKeyImpact(impact)
        }
        keyMonitor.onPermissionChanged = { [weak self] trusted in
            self?.state.hasInputPermission = trusted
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
        keyMonitor.start()

        gameState.say("其实我什么都知道喵~ 敲敲键盘，星光就会飘进小花盆里哦！", mood: .happy, duration: 4.5)
    }

    public func applicationWillTerminate(_ notification: Notification) {
        typingMonitor?.stop()
        brain?.stop()
        state?.persistSave()
    }

    private func quitCleanly() {
        state?.persistSave()
        NSApp.terminate(nil)
    }

    // MARK: - Status Bar & Popover

    private func setupStatusBarAndPopover() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "哈基米")
            button.imagePosition = .imageLeading
            button.title = " \(state.save.starCoins)"
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
            button.target = self
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        state.$save
            .map { payload -> String in
                let ready = payload.activeOrders.filter { $0.canFulfill(using: payload.cropBarn) }.count
                return ready > 0 ? " \(payload.starCoins) · \(ready)单" : " \(payload.starCoins)"
            }
            .removeDuplicates()
            .sink { [weak self] statusTitle in
                self?.statusItem.button?.title = statusTitle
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
