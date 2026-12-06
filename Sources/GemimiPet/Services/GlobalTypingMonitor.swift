import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import IOKit.hid

/// Instantaneous visual mapping of a physical keypress onto Hakimi's hands and isometric mini-keyboard.
/// Never stores or logs what key was typed — purely drives hand selection & starlight position.
public struct KeyZoneImpact: Equatable {
    public enum SpecialKind: Equatable {
        case normal
        case spacebar
        case enterKey
    }

    public let hand: TapHand?      // `.left`, `.right`, or `nil` (spacebar alternates)
    public let keySpot: CGPoint    // Normalized (0...1, 0...1) point on the sprite's mini-keyboard
    public let kind: SpecialKind

    public init(hand: TapHand?, keySpot: CGPoint, kind: SpecialKind = .normal) {
        self.hand = hand
        self.keySpot = keySpot
        self.kind = kind
    }

    /// Maps normalized keyboard grid `(col: 0...1, row: 0...1)` onto Hakimi's 180°-facing isometric keyboard!
    /// - `col = 0` is Hakimi's right side (viewer-left), `col = 1` is Hakimi's left side (viewer-right).
    /// - `row = 0` is the number/Esc row (viewer-bottom front edge), `row = 1` is the Spacebar row closest to Hakimi!
    public static func isometricPoint(col: CGFloat, row: CGFloat) -> CGPoint {
        let c = min(max(col, 0), 1)
        let r = min(max(row, 0), 1)
        // Row 0 (furthest from Hakimi / viewer-front edge): (0.425, 0.862) -> (0.805, 0.782)
        let farX = 0.425 + (0.805 - 0.425) * c
        let farY = 0.862 + (0.782 - 0.862) * c
        // Row 1 (Spacebar row closest to Hakimi / viewer-back edge): (0.345, 0.804) -> (0.742, 0.736)
        let nearX = 0.345 + (0.742 - 0.345) * c
        let nearY = 0.804 + (0.736 - 0.804) * c
        return CGPoint(
            x: farX + (nearX - farX) * r,
            y: farY + (nearY - farY) * r
        )
    }

    /// Exact center of the illustrated long golden Spacebar `(0.588, 0.764)` and golden Enter key `(0.408, 0.830)`.
    public static let spacebarCenter = CGPoint(x: 0.588, y: 0.764)
    public static let enterKeyCenter = CGPoint(x: 0.408, y: 0.830)

    /// Maps USB HID Usage ID (`kHIDPage_KeyboardOrKeypad = 0x07`) to Hakimi's anatomical left/right hand!
    public static func fromHIDUsage(_ usage: UInt32) -> KeyZoneImpact {
        switch usage {
        case 0x2C: // Spacebar (long golden bar right in front of Hakimi!)
            return KeyZoneImpact(hand: nil, keySpot: spacebarCenter, kind: .spacebar)

        case 0x28, 0x58: // Return / Enter (golden key on Hakimi's right = viewer's left)
            return KeyZoneImpact(hand: .left, keySpot: enterKeyCenter, kind: .enterKey)

        // User's Left-Outer -> Hakimi's Left Hand (viewer-right `.right`)
        case 0x29, 0x35, 0x1E, 0x2B, 0x14, 0x39, 0x04, 0x1D, 0xE0, 0xE1, 0xE2, 0xE3:
            let row: CGFloat = (usage >= 0xE0) ? 0.90 : 0.45
            return KeyZoneImpact(hand: .right, keySpot: isometricPoint(col: 0.92, row: row))

        // User's Left-Mid -> Hakimi's Left Hand (viewer-right `.right`)
        case 0x1F, 0x20, 0x1A, 0x08, 0x16, 0x07, 0x1B, 0x06, 0x3A, 0x3B, 0x3C:
            return KeyZoneImpact(hand: .right, keySpot: isometricPoint(col: 0.78, row: 0.48))

        // User's Left-Inner -> Hakimi's Left Hand (viewer-right `.right`)
        case 0x21, 0x22, 0x15, 0x17, 0x09, 0x0A, 0x19, 0x05, 0x3D, 0x3E:
            return KeyZoneImpact(hand: .right, keySpot: isometricPoint(col: 0.63, row: 0.50))

        // User's Right-Inner -> Hakimi's Right Hand (viewer-left `.left`)
        case 0x23, 0x24, 0x1C, 0x18, 0x0B, 0x0D, 0x11, 0x10, 0x3F, 0x40:
            return KeyZoneImpact(hand: .left, keySpot: isometricPoint(col: 0.39, row: 0.50))

        // User's Right-Mid -> Hakimi's Right Hand (viewer-left `.left`)
        case 0x25, 0x26, 0x0C, 0x12, 0x0E, 0x0F, 0x36, 0x37, 0x41, 0x42, 0x43:
            return KeyZoneImpact(hand: .left, keySpot: isometricPoint(col: 0.23, row: 0.48))

        // User's Backspace / Top-Right (`0, -, =, Backspace`) -> viewer-front-left (`row = 0.14`)
        case 0x27, 0x2D, 0x2E, 0x2A:
            return KeyZoneImpact(hand: .left, keySpot: isometricPoint(col: 0.08, row: 0.16))

        default:
            return KeyZoneImpact(hand: .left, keySpot: isometricPoint(col: 0.12, row: 0.56))
        }
    }

    /// Maps macOS virtual keyCode (`CGEvent` / `NSEvent`) to Hakimi's anatomical left/right hand.
    public static func fromMacKeyCode(_ keyCode: UInt16) -> KeyZoneImpact {
        switch Int(keyCode) {
        case kVK_Space:
            return KeyZoneImpact(hand: nil, keySpot: spacebarCenter, kind: .spacebar)
        case kVK_Return, kVK_ANSI_KeypadEnter:
            return KeyZoneImpact(hand: .left, keySpot: enterKeyCenter, kind: .enterKey)
        case kVK_Delete, kVK_ForwardDelete:
            return KeyZoneImpact(hand: .left, keySpot: isometricPoint(col: 0.08, row: 0.16))

        case kVK_Escape, kVK_ANSI_Grave, kVK_ANSI_1, kVK_Tab, kVK_ANSI_Q, kVK_CapsLock, kVK_ANSI_A, kVK_ANSI_Z:
            return KeyZoneImpact(hand: .right, keySpot: isometricPoint(col: 0.92, row: 0.45))
        case kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_W, kVK_ANSI_E, kVK_ANSI_S, kVK_ANSI_D, kVK_ANSI_X, kVK_ANSI_C:
            return KeyZoneImpact(hand: .right, keySpot: isometricPoint(col: 0.78, row: 0.48))
        case kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_R, kVK_ANSI_T, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_V, kVK_ANSI_B:
            return KeyZoneImpact(hand: .right, keySpot: isometricPoint(col: 0.63, row: 0.50))

        case kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_Y, kVK_ANSI_U, kVK_ANSI_H, kVK_ANSI_J, kVK_ANSI_N, kVK_ANSI_M:
            return KeyZoneImpact(hand: .left, keySpot: isometricPoint(col: 0.39, row: 0.50))
        case kVK_ANSI_8, kVK_ANSI_9, kVK_ANSI_I, kVK_ANSI_O, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_Comma, kVK_ANSI_Period:
            return KeyZoneImpact(hand: .left, keySpot: isometricPoint(col: 0.23, row: 0.48))
        default:
            return KeyZoneImpact(hand: .left, keySpot: isometricPoint(col: 0.12, row: 0.56))
        }
    }
}

@MainActor
public final class GlobalTypingMonitor {
    private enum ActiveBackend {
        case none
        case iohid
        case eventTap
    }

    private var activeBackend: ActiveBackend = .none
    private var hidManager: IOHIDManager?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var localMonitor: Any?
    private var pollTimer: Timer?
    private var lastReportedReady: Bool?

    public var onKeyImpact: ((KeyZoneImpact) -> Void)?
    public var onPermissionChanged: ((Bool) -> Void)?

    public init() {}

    public var isKeyboardAccessGranted: Bool {
        activeBackend != .none
    }

    public var isAccessibilityTrusted: Bool {
        isKeyboardAccessGranted
    }

    public func start() {
        stop()

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard !event.isARepeat else { return event }
            let impact = KeyZoneImpact.fromMacKeyCode(event.keyCode)
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.activeBackend == .none {
                    self.onKeyImpact?(impact)
                }
            }
            return event
        }

        _ = tryActivateGlobalBackend()

        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollBackendHealth()
            }
        }
    }

    public func stop() {
        teardownGlobalBackend()
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        pollTimer?.invalidate()
        pollTimer = nil
    }

    @discardableResult
    private func tryActivateGlobalBackend() -> Bool {
        if activeBackend != .none {
            notifyReady(true)
            return true
        }

        if CGPreflightListenEventAccess(), startIOHIDKeyboardListener() {
            activeBackend = .iohid
            notifyReady(true)
            return true
        }
        if startIOHIDKeyboardListener() {
            activeBackend = .iohid
            notifyReady(true)
            return true
        }
        if AXIsProcessTrusted(), startCGEventTapListener() {
            activeBackend = .eventTap
            notifyReady(true)
            return true
        }

        notifyReady(false)
        return false
    }

    private func pollBackendHealth() {
        if activeBackend == .none {
            _ = tryActivateGlobalBackend()
        } else if activeBackend == .eventTap && !AXIsProcessTrusted() {
            teardownGlobalBackend()
            _ = tryActivateGlobalBackend()
        }
    }

    private func notifyReady(_ ready: Bool) {
        if lastReportedReady != ready {
            lastReportedReady = ready
            onPermissionChanged?(ready)
        }
    }

    private func startIOHIDKeyboardListener() -> Bool {
        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [[String: Any]] = [
            [
                kIOHIDDeviceUsagePageKey as String: kHIDPage_GenericDesktop,
                kIOHIDDeviceUsageKey as String: kHIDUsage_GD_Keyboard
            ],
            [
                kIOHIDDeviceUsagePageKey as String: kHIDPage_GenericDesktop,
                kIOHIDDeviceUsageKey as String: kHIDUsage_GD_Keypad
            ]
        ]
        IOHIDManagerSetDeviceMatchingMultiple(mgr, matching as CFArray)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterInputValueCallback(
            mgr,
            { context, _, _, value in
                guard let context else { return }
                let elem = IOHIDValueGetElement(value)
                let usagePage = IOHIDElementGetUsagePage(elem)
                let usage = IOHIDElementGetUsage(elem)
                guard usagePage == kHIDPage_KeyboardOrKeypad,
                      usage >= 0x04 && usage <= 0xE7,
                      IOHIDValueGetIntegerValue(value) == 1 else {
                    return
                }
                let impact = KeyZoneImpact.fromHIDUsage(usage)
                let monitor = Unmanaged<GlobalTypingMonitor>.fromOpaque(context).takeUnretainedValue()
                DispatchQueue.main.async {
                    monitor.onKeyImpact?(impact)
                }
            },
            refcon
        )

        IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        let status = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        if status == kIOReturnSuccess {
            self.hidManager = mgr
            return true
        } else {
            IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            return false
        }
    }

    private func startCGEventTapListener() -> Bool {
        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo -> Unmanaged<CGEvent>? in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<GlobalTypingMonitor>.fromOpaque(userInfo).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    DispatchQueue.main.async {
                        if let port = monitor.eventTap {
                            CGEvent.tapEnable(tap: port, enable: true)
                        }
                    }
                    return Unmanaged.passUnretained(event)
                }
                if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                    let code = UInt16(clamping: event.getIntegerValueField(.keyboardEventKeycode))
                    let impact = KeyZoneImpact.fromMacKeyCode(code)
                    DispatchQueue.main.async {
                        monitor.onKeyImpact?(impact)
                    }
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: refcon
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.eventTap = tap
        self.runLoopSource = source
        return true
    }

    private func teardownGlobalBackend() {
        if let mgr = hidManager {
            IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            hidManager = nil
        }
        if let src = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        activeBackend = .none
    }

    public func requestSystemPermissionPrompt() {
        _ = CGRequestListenEventAccess()
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
        _ = tryActivateGlobalBackend()
    }

    public func openSystemInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    public func openSystemAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    public func relaunchSelf() {
        let bundlePath = Bundle.main.bundlePath
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/nohup")
        task.arguments = ["/bin/zsh", "-c", "sleep 0.4 && /usr/bin/open \"\(bundlePath)\""]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
        NSApp.terminate(nil)
    }
}
