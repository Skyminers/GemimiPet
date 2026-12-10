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

    private let savedOriginXKey = "GemimiPet.CompactOriginX"
    private let savedOriginYKey = "GemimiPet.CompactOriginY"

    public init(
        state: GameState,
        brain: GardenerBrain,
        typingMonitor: GlobalTypingMonitor,
        onOpenPopover: @escaping () -> Void,
        onQuitApp: @escaping () -> Void
    ) {
        self.state = state
        let width = TypingSpritePetView.widgetWidth
        let height = TypingSpritePetView.widgetHeight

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
                self?.syncPanelInteractionAndOpacity(for: save)
            }
            .store(in: &cancellables)
    }

    private func syncPanelInteractionAndOpacity(for save: SavePayload) {
        let locked = save.clickThroughLocked
        let activePercent = locked ? save.clickThroughOpacityPercent : save.widgetOpacityPercent
        let clampedPercent = min(max(activePercent, 25), 100)
        let targetAlpha = CGFloat(clampedPercent) / 100.0

        let isInitialSync = (lastAppliedClickThrough == nil)
        let modeChanged = (lastAppliedClickThrough != locked)
        let alphaChanged = abs(lastAppliedAlpha - targetAlpha) >= 0.001

        guard isInitialSync || modeChanged || alphaChanged else { return }

        lastAppliedClickThrough = locked
        lastAppliedAlpha = targetAlpha

        panel.ignoresMouseEvents = locked
        dragContainerView.isClickThroughEnabled = locked

        if !isInitialSync && modeChanged {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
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
        let width = TypingSpritePetView.widgetWidth
        let height = TypingSpritePetView.widgetHeight
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 60, width: 1440, height: 900)
        let newRect = NSRect(
            x: screenFrame.maxX - width - 28,
            y: screenFrame.minY + 12,
            width: width,
            height: height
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
