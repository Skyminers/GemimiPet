import AppKit
import Combine
import SwiftUI

public final class NonActivatingIslandPanel: NSPanel {
    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
}

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Zero-reentrancy AppKit `NSDraggingDestination` container hosting `TypingSpritePetView`.
/// Captures `draggingPasteboard` synchronously in `performDragOperation` while deferring UI mutations to the next main-loop turn
/// so macOS `HIServices/CoreDrag` IPC never experiences reentrant layout abort.
public final class IslandDragDestinationView: NSView {
    public var isClickThroughEnabled: Bool = false
    public var activeWorkspaceProvider: (() -> String?)?
    public var onDropTargetChanged: ((Bool) -> Void)?
    public var onOfferExtracted: ((StardustDropOffer) -> Void)?

    private var isCurrentlyTargeted: Bool = false

    public static let supportedDraggedTypes: [NSPasteboard.PasteboardType] = [
        .fileURL,
        .URL,
        .string,
        .png,
        .tiff,
        .rtf,
        .html,
        NSPasteboard.PasteboardType("public.utf8-plain-text"),
        NSPasteboard.PasteboardType("public.plain-text"),
        NSPasteboard.PasteboardType("public.text"),
        NSPasteboard.PasteboardType("public.data"),
        NSPasteboard.PasteboardType("NSFilenamesPboardType")
    ]

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes(Self.supportedDraggedTypes)
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes(Self.supportedDraggedTypes)
    }

    public override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard !isClickThroughEnabled else { return [] }
        if !isCurrentlyTargeted {
            isCurrentlyTargeted = true
            DispatchQueue.main.async { [weak self] in
                self?.onDropTargetChanged?(true)
            }
        }
        return .copy
    }

    public override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        isClickThroughEnabled ? [] : .copy
    }

    public override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        clearTargetFlagAsync()
    }

    public override func draggingEnded(_ sender: any NSDraggingInfo) {
        clearTargetFlagAsync()
    }

    public override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        !isClickThroughEnabled
    }

    public override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard !isClickThroughEnabled else { return false }
        isCurrentlyTargeted = false
        let ws = activeWorkspaceProvider?()
        let offer = DropPayloadAnalyzer.extractAndAnalyze(
            from: sender.draggingPasteboard,
            workspacePath: ws
        )
        DispatchQueue.main.async { [weak self] in
            self?.onDropTargetChanged?(false)
            if let offer {
                self?.onOfferExtracted?(offer)
            }
        }
        return offer != nil
    }

    private func clearTargetFlagAsync() {
        if isCurrentlyTargeted {
            isCurrentlyTargeted = false
            DispatchQueue.main.async { [weak self] in
                self?.onDropTargetChanged?(false)
            }
        }
    }
}

@MainActor
public final class DesktopIslandController {
    public let panel: NonActivatingIslandPanel
    public let dragContainerView: IslandDragDestinationView
    private let state: GameState
    private var cancellables = Set<AnyCancellable>()
    private var dragMouseStart: NSPoint?
    private var dragPanelStart: NSPoint?
    private var lastAppliedClickThrough: Bool?
    private var lastAppliedAlpha: CGFloat = -1
    private var lastAppliedScalePercent: Int = -1
    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?

    private let savedOriginXKey = "GemimiPet.CompactOriginX"
    private let savedOriginYKey = "GemimiPet.CompactOriginY"

    deinit {
        if let globalFlagsMonitor {
            NSEvent.removeMonitor(globalFlagsMonitor)
        }
        if let localFlagsMonitor {
            NSEvent.removeMonitor(localFlagsMonitor)
        }
    }

    public init(
        state: GameState,
        brain: GardenerBrain,
        typingMonitor: GlobalTypingMonitor,
        onOpenPopover: @escaping () -> Void,
        onQuitApp: @escaping () -> Void
    ) {
        self.state = state
        let initSize = TypingSpritePetView.widgetSize(forScalePercent: state.save.widgetScalePercent)
        let width = initSize.width
        let height = initSize.height
        self.lastAppliedScalePercent = state.save.widgetScalePercent

        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 60, width: 1440, height: 900)
        // Default neatly tucked in bottom-right corner above Dock (classic 打字精灵 spot!)
        let defaultX = screenFrame.maxX - width - 28
        let defaultY = screenFrame.minY + 12

        let startX = UserDefaults.standard.object(forKey: savedOriginXKey) as? CGFloat ?? defaultX
        let startY = UserDefaults.standard.object(forKey: savedOriginYKey) as? CGFloat ?? defaultY

        let initialRect = Self.clampedFrame(
            NSRect(x: startX, y: startY, width: width, height: height)
        )

        let panel = NonActivatingIslandPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isMovableByWindowBackground = false
        self.panel = panel

        let container = IslandDragDestinationView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor
        self.dragContainerView = container

        let rootView = TypingSpritePetView(
            state: state,
            brain: brain,
            typingMonitor: typingMonitor,
            onOpenPopover: onOpenPopover,
            onQuitApp: onQuitApp,
            onBeginDragWindow: { [weak self] in self?.beginDragIfNeeded() },
            onUpdateDragWindow: { [weak self] in self?.updateDrag() },
            onEndDragWindow: { [weak self] in self?.endDrag() }
        )
        let hosting = FirstMouseHostingView(rootView: rootView)
        hosting.frame = NSRect(x: 0, y: 0, width: width, height: height)
        hosting.autoresizingMask = [.width, .height]
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.unregisterDraggedTypes()

        container.activeWorkspaceProvider = { [weak state] in state?.activeWorkspacePath }
        container.onDropTargetChanged = { [weak state] targeted in
            state?.setDropTargeted(targeted)
        }
        container.onOfferExtracted = { [weak state] offer in
            state?.presentDropOffer(offer)
        }
        container.addSubview(hosting)
        panel.contentView = container

        state.$save
            .sink { [weak self] save in
                self?.syncPanelScaleInteractionAndOpacity(for: save)
            }
            .store(in: &cancellables)

        state.$isOptionPeekActive
            .removeDuplicates()
            .sink { [weak self] _ in
                guard let self else { return }
                self.syncPanelScaleInteractionAndOpacity(for: self.state.save)
            }
            .store(in: &cancellables)

        installOptionPeekModifierMonitors()
        installMultiDisplayChangeObserver()
    }

    private func installOptionPeekModifierMonitors() {
        let evaluateFlags: (NSEvent.ModifierFlags) -> Void = { [weak self] rawFlags in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.state.save.clickThroughLocked else {
                    if self.state.isOptionPeekActive {
                        self.state.isOptionPeekActive = false
                    }
                    return
                }
                let mods = rawFlags.intersection(.deviceIndependentFlagsMask)
                // Holding `Option` (⌥) without Command/Control temporarily unlocks mouse interaction!
                let shouldPeek = mods.contains(.option) && !mods.contains(.command) && !mods.contains(.control)
                if self.state.isOptionPeekActive != shouldPeek {
                    self.state.isOptionPeekActive = shouldPeek
                }
            }
        }

        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { event in
            evaluateFlags(event.modifierFlags)
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { event in
            evaluateFlags(event.modifierFlags)
            return event
        }
    }

    private func installMultiDisplayChangeObserver() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.clampPanelOntoAvailableScreens()
            }
        }
    }

    /// Ensures Hakimi never gets stranded off-screen when an external display is unplugged or resolution changes.
    public func clampPanelOntoAvailableScreens() {
        let current = panel.frame
        let clamped = Self.clampedFrame(current)
        if abs(clamped.origin.x - current.origin.x) > 0.5 || abs(clamped.origin.y - current.origin.y) > 0.5 {
            panel.setFrame(clamped, display: true, animate: false)
            saveOrigin(clamped.origin)
        }
    }

    private func syncPanelScaleInteractionAndOpacity(for save: SavePayload) {
        // 1. Dynamic Widget Scale (`70% ~ 135%`), anchored cleanly to bottom-right corner so Hakimi scales in place!
        if lastAppliedScalePercent != save.widgetScalePercent {
            lastAppliedScalePercent = save.widgetScalePercent
            let newSize = TypingSpritePetView.widgetSize(forScalePercent: save.widgetScalePercent)
            let oldFrame = panel.frame
            let anchoredOrigin = NSPoint(
                x: oldFrame.maxX - newSize.width,
                y: oldFrame.minY
            )
            let resized = Self.clampedFrame(NSRect(origin: anchoredOrigin, size: newSize))
            panel.setFrame(resized, display: true, animate: false)
            dragContainerView.frame = NSRect(origin: .zero, size: newSize)
            saveOrigin(resized.origin)
        }

        // 2. Click-Through & `Option` (⌥) Temporary Peek-to-Pet Override
        if !save.clickThroughLocked && state.isOptionPeekActive {
            state.isOptionPeekActive = false
        }
        let effectiveLocked = save.clickThroughLocked && !state.isOptionPeekActive
        let activePercent = effectiveLocked ? save.clickThroughOpacityPercent : save.widgetOpacityPercent
        let clampedPercent = min(max(activePercent, 25), 100)
        let targetAlpha = CGFloat(clampedPercent) / 100.0

        let isInitialSync = (lastAppliedClickThrough == nil)
        let modeChanged = (lastAppliedClickThrough != effectiveLocked)
        let alphaChanged = abs(lastAppliedAlpha - targetAlpha) >= 0.001

        guard isInitialSync || modeChanged || alphaChanged else { return }

        lastAppliedClickThrough = effectiveLocked
        lastAppliedAlpha = targetAlpha

        panel.ignoresMouseEvents = effectiveLocked
        dragContainerView.isClickThroughEnabled = effectiveLocked

        if !isInitialSync && modeChanged {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                self.panel.animator().alphaValue = targetAlpha
            }
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0
                self.panel.animator().alphaValue = targetAlpha
            }
            panel.alphaValue = targetAlpha
        }
    }

    public func show() {
        panel.orderFrontRegardless()
    }

    public func resetPositionToCorner() {
        let size = TypingSpritePetView.widgetSize(forScalePercent: state.save.widgetScalePercent)
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 60, width: 1440, height: 900)
        let newRect = NSRect(
            x: screenFrame.maxX - size.width - 28,
            y: screenFrame.minY + 12,
            width: size.width,
            height: size.height
        )
        panel.setFrame(newRect, display: true, animate: true)
        saveOrigin(newRect.origin)
    }

    private func beginDragIfNeeded() {
        guard dragMouseStart == nil else { return }
        dragMouseStart = NSEvent.mouseLocation
        dragPanelStart = panel.frame.origin
    }

    private func updateDrag() {
        guard let mouseStart = dragMouseStart, let panelStart = dragPanelStart else { return }
        let cur = NSEvent.mouseLocation
        var frame = panel.frame
        frame.origin.x = panelStart.x + (cur.x - mouseStart.x)
        frame.origin.y = panelStart.y + (cur.y - mouseStart.y)
        let clamped = Self.clampedFrame(frame)
        panel.setFrameOrigin(clamped.origin)
    }

    private func endDrag() {
        if dragMouseStart != nil {
            saveOrigin(panel.frame.origin)
        }
        dragMouseStart = nil
        dragPanelStart = nil
    }

    private func saveOrigin(_ origin: NSPoint) {
        UserDefaults.standard.set(origin.x, forKey: savedOriginXKey)
        UserDefaults.standard.set(origin.y, forKey: savedOriginYKey)
    }

    private static func clampedFrame(_ rect: NSRect) -> NSRect {
        let targetScreen = NSScreen.screens.first(where: { $0.frame.intersects(rect) }) ?? NSScreen.main
        guard let visible = targetScreen?.visibleFrame else { return rect }
        var out = rect
        out.origin.x = min(max(out.origin.x, visible.minX + 4), visible.maxX - out.width - 4)
        out.origin.y = min(max(out.origin.y, visible.minY + 4), visible.maxY - out.height - 4)
        return out
    }
}
