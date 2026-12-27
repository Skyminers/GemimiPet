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

/// Detects repeated clicks, hover sweeps, or petting strokes over Gemimi while click-through is locked,
/// probabilistically triggering a gentle reminder to hold `Option` or disable click-through in the menu.
public struct ClickThroughHintTracker {
    public var clickTimestamps: [TimeInterval] = []
    public var hoverEntryTimestamps: [TimeInterval] = []
    public var strokeTimestamps: [TimeInterval] = []
    public var isInsideCharacter: Bool = false
    public var lastInsideX: CGFloat?
    public var lastHorizontalDirection: CGFloat = 0
    public var lastMoveSampleTime: TimeInterval = -1
    public var lastHintTriggeredAt: TimeInterval = -.infinity
    public var nextEligibleCheckAt: TimeInterval = -.infinity

    public let hintCooldown: TimeInterval
    public let missRetryBackoff: TimeInterval
    public let clickProbability: Double
    public let hoverProbability: Double

    public init(
        hintCooldown: TimeInterval = 45.0,
        missRetryBackoff: TimeInterval = 8.0,
        clickProbability: Double = 0.72,
        hoverProbability: Double = 0.55
    ) {
        self.hintCooldown = hintCooldown
        self.missRetryBackoff = missRetryBackoff
        self.clickProbability = clickProbability
        self.hoverProbability = hoverProbability
    }

    public mutating func resetTransientGestures() {
        clickTimestamps.removeAll()
        hoverEntryTimestamps.removeAll()
        strokeTimestamps.removeAll()
        isInsideCharacter = false
        lastInsideX = nil
        lastHorizontalDirection = 0
    }

    /// Records a mouse click in screen coordinates. Returns `true` when >=3 clicks within 3.5s pass the probability & cooldown gate.
    public mutating func recordClick(
        at screenPoint: NSPoint,
        characterRect: CGRect,
        now: TimeInterval,
        canShowHint: Bool = true,
        roll: () -> Double = { Double.random(in: 0..<1) }
    ) -> Bool {
        guard characterRect.contains(screenPoint) else { return false }
        clickTimestamps.append(now)
        clickTimestamps.removeAll { now - $0 > 3.5 }

        guard clickTimestamps.count >= 3 else { return false }
        return evaluateTrigger(probability: clickProbability, now: now, canShowHint: canShowHint, roll: roll)
    }

    /// Records a cursor movement in screen coordinates.
    /// Returns `true` when >=3 hover re-entries within 6s OR >=3 back-and-forth petting reversals within 4s pass the gate.
    public mutating func recordMouseMove(
        at screenPoint: NSPoint,
        characterRect: CGRect,
        now: TimeInterval,
        canShowHint: Bool = true,
        roll: () -> Double = { Double.random(in: 0..<1) }
    ) -> Bool {
        if lastMoveSampleTime >= 0 && (now - lastMoveSampleTime) < 0.055 {
            return false
        }
        lastMoveSampleTime = now

        let inside = characterRect.contains(screenPoint)
        var reachedThreshold = false

        if inside && !isInsideCharacter {
            hoverEntryTimestamps.append(now)
            hoverEntryTimestamps.removeAll { now - $0 > 6.0 }
            lastInsideX = screenPoint.x
            lastHorizontalDirection = 0
            if hoverEntryTimestamps.count >= 3 {
                reachedThreshold = true
            }
        } else if inside && isInsideCharacter {
            if let prevX = lastInsideX {
                let dx = screenPoint.x - prevX
                if abs(dx) >= 22 {
                    let dir: CGFloat = dx > 0 ? 1 : -1
                    if lastHorizontalDirection != 0 && dir != lastHorizontalDirection {
                        strokeTimestamps.append(now)
                        strokeTimestamps.removeAll { now - $0 > 4.0 }
                        if strokeTimestamps.count >= 3 {
                            reachedThreshold = true
                        }
                    }
                    lastHorizontalDirection = dir
                    lastInsideX = screenPoint.x
                }
            } else {
                lastInsideX = screenPoint.x
            }
        } else {
            lastInsideX = nil
            lastHorizontalDirection = 0
        }

        isInsideCharacter = inside
        guard reachedThreshold else { return false }
        return evaluateTrigger(probability: hoverProbability, now: now, canShowHint: canShowHint, roll: roll)
    }

    private mutating func evaluateTrigger(
        probability: Double,
        now: TimeInterval,
        canShowHint: Bool,
        roll: () -> Double
    ) -> Bool {
        guard canShowHint else { return false }
        guard (now - lastHintTriggeredAt) >= hintCooldown else { return false }
        guard now >= nextEligibleCheckAt else { return false }

        resetTransientGestures()
        if roll() < probability {
            lastHintTriggeredAt = now
            nextEligibleCheckAt = now + hintCooldown
            return true
        } else {
            nextEligibleCheckAt = now + missRetryBackoff
            return false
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
    private var clickThroughHintMonitor: Any?
    private var optionReleaseWatchdog: Timer?
    private var clickThroughHintTracker = ClickThroughHintTracker()
    private var screenChangeObserver: NSObjectProtocol?

    private let savedOriginXKey = "GemimiPet.CompactOriginX"
    private let savedOriginYKey = "GemimiPet.CompactOriginY"

    deinit {
        optionReleaseWatchdog?.invalidate()
        if let globalFlagsMonitor {
            NSEvent.removeMonitor(globalFlagsMonitor)
        }
        if let localFlagsMonitor {
            NSEvent.removeMonitor(localFlagsMonitor)
        }
        if let clickThroughHintMonitor {
            NSEvent.removeMonitor(clickThroughHintMonitor)
        }
        if let screenChangeObserver {
            NotificationCenter.default.removeObserver(screenChangeObserver)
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
                guard let self else { return }
                let effectivePeek = save.clickThroughLocked && self.state.isOptionPeekActive
                self.syncPanelScaleInteractionAndOpacity(for: save, optionPeekActive: effectivePeek)
                if !save.clickThroughLocked && self.state.isOptionPeekActive {
                    self.stopOptionReleaseWatchdog()
                    DispatchQueue.main.async { [weak self] in
                        self?.state.isOptionPeekActive = false
                    }
                }
            }
            .store(in: &cancellables)

        state.$isOptionPeekActive
            .removeDuplicates()
            .sink { [weak self] isOptionPeekActive in
                // IMPORTANT: `@Published` emits in `willSet` (BEFORE backing storage updates),
                // so we MUST use the emitted `isOptionPeekActive` value instead of reading `self.state.isOptionPeekActive`!
                guard let self else { return }
                if !isOptionPeekActive {
                    self.stopOptionReleaseWatchdog()
                }
                self.syncPanelScaleInteractionAndOpacity(for: self.state.save, optionPeekActive: isOptionPeekActive)
            }
            .store(in: &cancellables)

        installOptionPeekModifierMonitors()
        installMultiDisplayChangeObserver()
    }

    public static func shouldActivateOptionPeek(for rawFlags: NSEvent.ModifierFlags) -> Bool {
        let mods = rawFlags.intersection(.deviceIndependentFlagsMask)
        // Holding `Option` (⌥) without Command/Control temporarily unlocks mouse interaction!
        return mods.contains(.option) && !mods.contains(.command) && !mods.contains(.control)
    }

    public func handleOptionModifierFlags(_ rawFlags: NSEvent.ModifierFlags, armReleaseWatchdog: Bool = false) {
        guard state.save.clickThroughLocked else {
            stopOptionReleaseWatchdog()
            if state.isOptionPeekActive {
                state.isOptionPeekActive = false
            }
            return
        }
        let shouldPeek = Self.shouldActivateOptionPeek(for: rawFlags)
        if state.isOptionPeekActive != shouldPeek {
            state.isOptionPeekActive = shouldPeek
        }
        if shouldPeek && armReleaseWatchdog {
            armOptionReleaseWatchdogIfNeeded()
        } else if !shouldPeek {
            stopOptionReleaseWatchdog()
        }
    }

    private func installOptionPeekModifierMonitors() {
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = event.modifierFlags
            Task { @MainActor [weak self] in
                self?.handleOptionModifierFlags(flags, armReleaseWatchdog: true)
            }
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let flags = event.modifierFlags
            Task { @MainActor [weak self] in
                self?.handleOptionModifierFlags(flags, armReleaseWatchdog: true)
            }
            return event
        }
    }

    /// Lightweight guard that ONLY runs while `Option` is actively held (0 CPU when idle),
    /// ensuring click-through always restores even if a modal menu or Space switch swallows a key-up `.flagsChanged` event.
    private func armOptionReleaseWatchdogIfNeeded() {
        guard optionReleaseWatchdog == nil else { return }
        let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.state.save.clickThroughLocked, self.state.isOptionPeekActive else {
                    self.stopOptionReleaseWatchdog()
                    return
                }
                if !Self.shouldActivateOptionPeek(for: NSEvent.modifierFlags) {
                    self.stopOptionReleaseWatchdog()
                    self.state.isOptionPeekActive = false
                }
            }
        }
        timer.tolerance = 0.04
        RunLoop.main.add(timer, forMode: .common)
        optionReleaseWatchdog = timer
    }

    private func stopOptionReleaseWatchdog() {
        optionReleaseWatchdog?.invalidate()
        optionReleaseWatchdog = nil
    }

    /// Tight visible silhouette rect for Gemimi in screen coordinates (excludes empty top speech-bubble sky).
    public func characterScreenRect() -> CGRect {
        let s = TypingSpritePetView.spriteSize(forScalePercent: state.save.widgetScalePercent)
        let frame = panel.frame
        return CGRect(
            x: frame.midX - s * 0.36,
            y: frame.minY + s * 0.04,
            width: s * 0.72,
            height: s * 0.84
        )
    }

    private func setClickThroughHintMonitorActive(_ active: Bool) {
        if active {
            guard clickThroughHintMonitor == nil else { return }
            clickThroughHintTracker.resetTransientGestures()
            var lastMoveUptime: TimeInterval = 0
            clickThroughHintMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown]) { [weak self] event in
                let eventType = event.type
                let now = ProcessInfo.processInfo.systemUptime
                if eventType == .mouseMoved {
                    if now - lastMoveUptime < 0.065 { return }
                    lastMoveUptime = now
                }
                let screenPoint = NSEvent.mouseLocation
                Task { @MainActor [weak self] in
                    self?.handleClickThroughGlobalPointerEvent(type: eventType, screenPoint: screenPoint, now: now)
                }
            }
        } else {
            if let monitor = clickThroughHintMonitor {
                NSEvent.removeMonitor(monitor)
                clickThroughHintMonitor = nil
            }
            clickThroughHintTracker.resetTransientGestures()
        }
    }

    private func handleClickThroughGlobalPointerEvent(
        type: NSEvent.EventType,
        screenPoint: NSPoint,
        now: TimeInterval
    ) {
        guard state.save.clickThroughLocked, !state.isOptionPeekActive else { return }
        let charRect = characterScreenRect()
        let canShowHint = (state.speechBubble == nil && state.pendingDropOffer == nil)

        let triggered: Bool
        switch type {
        case .leftMouseDown:
            triggered = clickThroughHintTracker.recordClick(
                at: screenPoint,
                characterRect: charRect,
                now: now,
                canShowHint: canShowHint
            )
        case .mouseMoved:
            triggered = clickThroughHintTracker.recordMouseMove(
                at: screenPoint,
                characterRect: charRect,
                now: now,
                canShowHint: canShowHint
            )
        default:
            triggered = false
        }

        if triggered {
            presentClickThroughInteractionHint()
        }
    }

    private func presentClickThroughInteractionHint() {
        let duration: TimeInterval = 4.6
        let line = DialogueBank.randomClickThroughHint()
        state.say(line, mood: .happy, duration: duration)
        state.live2dBridge.flashExpression(.gentleSmile, duration: 3.4)
        state.live2dBridge.triggerEarFlutter(Bool.random() ? .left : .right)
    }

    private func installMultiDisplayChangeObserver() {
        screenChangeObserver = NotificationCenter.default.addObserver(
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

    private func syncPanelScaleInteractionAndOpacity(for save: SavePayload, optionPeekActive: Bool) {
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
        let effectiveLocked = save.clickThroughLocked && !optionPeekActive
        setClickThroughHintMonitorActive(effectiveLocked)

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

    /// Index of the screen showing most of `rect` (so dragging between displays hands over at the halfway point).
    static func bestScreenIndex(for rect: NSRect, screenFrames: [NSRect]) -> Int? {
        let areas = screenFrames.map { frame -> CGFloat in
            let overlap = frame.intersection(rect)
            return overlap.isNull ? 0 : overlap.width * overlap.height
        }
        guard let best = areas.max(), best > 0 else { return nil }
        return areas.firstIndex(of: best)
    }

    private static func clampedFrame(_ rect: NSRect) -> NSRect {
        let screens = NSScreen.screens
        let targetScreen = bestScreenIndex(for: rect, screenFrames: screens.map(\.frame)).map { screens[$0] } ?? NSScreen.main
        guard let visible = targetScreen?.visibleFrame else { return rect }
        var out = rect
        out.origin.x = min(max(out.origin.x, visible.minX + 4), visible.maxX - out.width - 4)
        out.origin.y = min(max(out.origin.y, visible.minY + 4), visible.maxY - out.height - 4)
        return out
    }
}
