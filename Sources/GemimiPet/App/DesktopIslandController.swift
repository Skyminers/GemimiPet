import AppKit
import Combine
import SwiftUI

public final class NonActivatingIslandPanel: NSPanel {
    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
}

@MainActor
public final class DesktopIslandController {
    public let panel: NonActivatingIslandPanel
    private let state: GameState
    private var cancellables = Set<AnyCancellable>()
    private var dragMouseStart: NSPoint?
    private var dragPanelStart: NSPoint?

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
        let hosting = NSHostingView(rootView: rootView)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hosting

        state.$save
            .map(\.clickThroughLocked)
            .removeDuplicates()
            .sink { [weak self] locked in
                self?.panel.ignoresMouseEvents = locked
            }
            .store(in: &cancellables)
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
