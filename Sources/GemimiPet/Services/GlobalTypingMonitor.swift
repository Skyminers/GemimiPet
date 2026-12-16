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
    /// Calibrated directly against `hakimi_idle.png` (`640x640`) visible keycap bounds (`x <= 0.742` so it never overlaps the latte mug!):
    /// - `col = 0` is Hakimi's right side (viewer-left), `col = 1` is Hakimi's left side (viewer-right).
    /// - `row = 0` is the number/Esc row (viewer-bottom front edge), `row = 1` is the Spacebar row closest to Hakimi!
    public static func isometricPoint(col: CGFloat, row: CGFloat) -> CGPoint {
        let c = min(max(col, 0), 1)
        let r = min(max(row, 0), 1)
        // Row 0 (front-most row closest to viewer): (0.432, 0.858) -> (0.742, 0.800)
        let farX = 0.432 + (0.742 - 0.432) * c
        let farY = 0.858 + (0.800 - 0.858) * c
        // Row 1 (back-most Spacebar row closest to Hakimi): (0.348, 0.805) -> (0.728, 0.742)
        let nearX = 0.348 + (0.728 - 0.348) * c
        let nearY = 0.805 + (0.742 - 0.805) * c
        return CGPoint(
            x: farX + (nearX - farX) * r,
            y: farY + (nearY - farY) * r
        )
    }

    /// Exact pixel-calibrated top-surface centers of the golden Spacebar `(0.5905, 0.7745)` and Enter key `(0.404, 0.830)`.
    public static let spacebarCenter = CGPoint(x: 0.5905, y: 0.7745)
    public static let enterKeyCenter = CGPoint(x: 0.404, y: 0.830)

    /// Shared per-key `(col, row)` resolver so every physical key lights up its own distinct keycap & matches 1:1 across HID and CGEvent!
    private static func makeImpact(col: CGFloat, row: CGFloat) -> KeyZoneImpact {
        let hand: TapHand = col >= 0.50 ? .right : .left
        return KeyZoneImpact(hand: hand, keySpot: isometricPoint(col: col, row: row), kind: .normal)
    }

    /// Maps USB HID Usage ID (`kHIDPage_KeyboardOrKeypad = 0x07`) to its exact individual `(col, row)` keycap!
    public static func fromHIDUsage(_ usage: UInt32) -> KeyZoneImpact {
        switch usage {
        case 0x2C: // Spacebar
            return KeyZoneImpact(hand: nil, keySpot: spacebarCenter, kind: .spacebar)
        case 0x28, 0x58: // Return / Enter
            return KeyZoneImpact(hand: .left, keySpot: enterKeyCenter, kind: .enterKey)

        // --- Row 0 (`row = 0.10`): Esc, Grave & Number Row (1 ... 0, -, =, Backspace) ---
        case 0x29, 0x35: return makeImpact(col: 0.96, row: 0.10) // Esc, `~
        case 0x1E, 0x3A: return makeImpact(col: 0.89, row: 0.10) // 1, F1
        case 0x1F, 0x3B: return makeImpact(col: 0.82, row: 0.10) // 2, F2
        case 0x20, 0x3C: return makeImpact(col: 0.75, row: 0.10) // 3, F3
        case 0x21, 0x3D: return makeImpact(col: 0.67, row: 0.10) // 4, F4
        case 0x22, 0x3E: return makeImpact(col: 0.59, row: 0.10) // 5, F5
        case 0x23, 0x3F: return makeImpact(col: 0.46, row: 0.10) // 6, F6
        case 0x24, 0x40: return makeImpact(col: 0.39, row: 0.10) // 7, F7
        case 0x25, 0x41: return makeImpact(col: 0.31, row: 0.10) // 8, F8
        case 0x26, 0x42: return makeImpact(col: 0.24, row: 0.10) // 9, F9
        case 0x27, 0x43: return makeImpact(col: 0.17, row: 0.10) // 0, F10
        case 0x2D, 0x2E: return makeImpact(col: 0.11, row: 0.10) // -, =
        case 0x2A, 0x4C: return makeImpact(col: 0.05, row: 0.12) // Backspace / Forward Delete

        // --- Row 1 (`row = 0.34`): Tab & QWERTY Row ---
        case 0x2B: return makeImpact(col: 0.95, row: 0.34) // Tab
        case 0x14: return makeImpact(col: 0.88, row: 0.34) // Q
        case 0x1A: return makeImpact(col: 0.80, row: 0.34) // W
        case 0x08: return makeImpact(col: 0.73, row: 0.34) // E
        case 0x15: return makeImpact(col: 0.65, row: 0.34) // R
        case 0x17: return makeImpact(col: 0.57, row: 0.34) // T
        case 0x1C: return makeImpact(col: 0.45, row: 0.34) // Y
        case 0x18: return makeImpact(col: 0.38, row: 0.34) // U
        case 0x0C: return makeImpact(col: 0.30, row: 0.34) // I
        case 0x12: return makeImpact(col: 0.22, row: 0.34) // O
        case 0x13: return makeImpact(col: 0.15, row: 0.34) // P
        case 0x2F, 0x30, 0x31: return makeImpact(col: 0.08, row: 0.34) // [, ], \

        // --- Row 2 (`row = 0.56`): Caps & ASDF Home Row ---
        case 0x39: return makeImpact(col: 0.95, row: 0.56) // CapsLock
        case 0x04: return makeImpact(col: 0.87, row: 0.56) // A
        case 0x16: return makeImpact(col: 0.79, row: 0.56) // S
        case 0x07: return makeImpact(col: 0.71, row: 0.56) // D
        case 0x09: return makeImpact(col: 0.63, row: 0.56) // F
        case 0x0A: return makeImpact(col: 0.55, row: 0.56) // G
        case 0x0B: return makeImpact(col: 0.44, row: 0.56) // H
        case 0x0D: return makeImpact(col: 0.36, row: 0.56) // J
        case 0x0E: return makeImpact(col: 0.28, row: 0.56) // K
        case 0x0F: return makeImpact(col: 0.20, row: 0.56) // L
        case 0x33, 0x34: return makeImpact(col: 0.12, row: 0.56) // ;, '

        // --- Row 3 (`row = 0.77`): Shift & ZXCV Bottom Alpha Row ---
        case 0xE1: return makeImpact(col: 0.94, row: 0.77) // Left Shift
        case 0x1D: return makeImpact(col: 0.85, row: 0.77) // Z
        case 0x1B: return makeImpact(col: 0.77, row: 0.77) // X
        case 0x06: return makeImpact(col: 0.69, row: 0.77) // C
        case 0x19: return makeImpact(col: 0.61, row: 0.77) // V
        case 0x05: return makeImpact(col: 0.53, row: 0.77) // B
        case 0x11: return makeImpact(col: 0.43, row: 0.77) // N
        case 0x10: return makeImpact(col: 0.35, row: 0.77) // M
        case 0x36: return makeImpact(col: 0.27, row: 0.77) // ,
        case 0x37: return makeImpact(col: 0.19, row: 0.77) // .
        case 0x38, 0xE5: return makeImpact(col: 0.10, row: 0.77) // /, Right Shift

        // --- Row 4 (`row = 0.95`): Modifiers & Arrow Cluster ---
        case 0xE0, 0xE2, 0xE3: return makeImpact(col: 0.88, row: 0.95) // LCtrl, LOpt, LCmd
        case 0xE4, 0xE6, 0xE7: return makeImpact(col: 0.28, row: 0.95) // RCtrl, ROpt, RCmd
        case 0x4F, 0x50, 0x51, 0x52: return makeImpact(col: 0.10, row: 0.95) // Arrow keys

        default:
            return makeImpact(col: 0.14, row: 0.56)
        }
    }

    /// Maps macOS virtual keyCode (`CGEvent` / `NSEvent`) with 1:1 coordinate parity to `fromHIDUsage`.
    public static func fromMacKeyCode(_ keyCode: UInt16) -> KeyZoneImpact {
        switch Int(keyCode) {
        case kVK_Space:
            return KeyZoneImpact(hand: nil, keySpot: spacebarCenter, kind: .spacebar)
        case kVK_Return, kVK_ANSI_KeypadEnter:
            return KeyZoneImpact(hand: .left, keySpot: enterKeyCenter, kind: .enterKey)

        // Row 0
        case kVK_Escape, kVK_ANSI_Grave: return makeImpact(col: 0.96, row: 0.10)
        case kVK_ANSI_1, kVK_F1: return makeImpact(col: 0.89, row: 0.10)
        case kVK_ANSI_2, kVK_F2: return makeImpact(col: 0.82, row: 0.10)
        case kVK_ANSI_3, kVK_F3: return makeImpact(col: 0.75, row: 0.10)
        case kVK_ANSI_4, kVK_F4: return makeImpact(col: 0.67, row: 0.10)
        case kVK_ANSI_5, kVK_F5: return makeImpact(col: 0.59, row: 0.10)
        case kVK_ANSI_6, kVK_F6: return makeImpact(col: 0.46, row: 0.10)
        case kVK_ANSI_7, kVK_F7: return makeImpact(col: 0.39, row: 0.10)
        case kVK_ANSI_8, kVK_F8: return makeImpact(col: 0.31, row: 0.10)
        case kVK_ANSI_9, kVK_F9: return makeImpact(col: 0.24, row: 0.10)
        case kVK_ANSI_0, kVK_F10: return makeImpact(col: 0.17, row: 0.10)
        case kVK_ANSI_Minus, kVK_ANSI_Equal: return makeImpact(col: 0.11, row: 0.10)
        case kVK_Delete, kVK_ForwardDelete: return makeImpact(col: 0.05, row: 0.12)

        // Row 1
        case kVK_Tab: return makeImpact(col: 0.95, row: 0.34)
        case kVK_ANSI_Q: return makeImpact(col: 0.88, row: 0.34)
        case kVK_ANSI_W: return makeImpact(col: 0.80, row: 0.34)
        case kVK_ANSI_E: return makeImpact(col: 0.73, row: 0.34)
        case kVK_ANSI_R: return makeImpact(col: 0.65, row: 0.34)
        case kVK_ANSI_T: return makeImpact(col: 0.57, row: 0.34)
        case kVK_ANSI_Y: return makeImpact(col: 0.45, row: 0.34)
        case kVK_ANSI_U: return makeImpact(col: 0.38, row: 0.34)
        case kVK_ANSI_I: return makeImpact(col: 0.30, row: 0.34)
        case kVK_ANSI_O: return makeImpact(col: 0.22, row: 0.34)
        case kVK_ANSI_P: return makeImpact(col: 0.15, row: 0.34)
        case kVK_ANSI_LeftBracket, kVK_ANSI_RightBracket, kVK_ANSI_Backslash: return makeImpact(col: 0.08, row: 0.34)

        // Row 2
        case kVK_CapsLock: return makeImpact(col: 0.95, row: 0.56)
        case kVK_ANSI_A: return makeImpact(col: 0.87, row: 0.56)
        case kVK_ANSI_S: return makeImpact(col: 0.79, row: 0.56)
        case kVK_ANSI_D: return makeImpact(col: 0.71, row: 0.56)
        case kVK_ANSI_F: return makeImpact(col: 0.63, row: 0.56)
        case kVK_ANSI_G: return makeImpact(col: 0.55, row: 0.56)
        case kVK_ANSI_H: return makeImpact(col: 0.44, row: 0.56)
        case kVK_ANSI_J: return makeImpact(col: 0.36, row: 0.56)
        case kVK_ANSI_K: return makeImpact(col: 0.28, row: 0.56)
        case kVK_ANSI_L: return makeImpact(col: 0.20, row: 0.56)
        case kVK_ANSI_Semicolon, kVK_ANSI_Quote: return makeImpact(col: 0.12, row: 0.56)

        // Row 3
        case kVK_Shift: return makeImpact(col: 0.94, row: 0.77)
        case kVK_ANSI_Z: return makeImpact(col: 0.85, row: 0.77)
        case kVK_ANSI_X: return makeImpact(col: 0.77, row: 0.77)
        case kVK_ANSI_C: return makeImpact(col: 0.69, row: 0.77)
        case kVK_ANSI_V: return makeImpact(col: 0.61, row: 0.77)
        case kVK_ANSI_B: return makeImpact(col: 0.53, row: 0.77)
        case kVK_ANSI_N: return makeImpact(col: 0.43, row: 0.77)
        case kVK_ANSI_M: return makeImpact(col: 0.35, row: 0.77)
        case kVK_ANSI_Comma: return makeImpact(col: 0.27, row: 0.77)
        case kVK_ANSI_Period: return makeImpact(col: 0.19, row: 0.77)
        case kVK_ANSI_Slash, kVK_RightShift: return makeImpact(col: 0.10, row: 0.77)

        // Row 4
        case kVK_Control, kVK_Option, kVK_Command: return makeImpact(col: 0.88, row: 0.95)
        case kVK_RightControl, kVK_RightOption, kVK_RightCommand: return makeImpact(col: 0.28, row: 0.95)
        case kVK_LeftArrow, kVK_RightArrow, kVK_DownArrow, kVK_UpArrow: return makeImpact(col: 0.10, row: 0.95)

        default:
            return makeImpact(col: 0.14, row: 0.56)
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
    private var didResetStaleTCCInThisProcess: Bool = false
    private var lastHIDKeyTimestamp: CFAbsoluteTime = 0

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

        let interval: TimeInterval = (activeBackend != .none) ? 3.5 : 1.4
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollBackendHealth()
            }
        }
        timer.tolerance = 0.5
        pollTimer = timer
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

        if CGPreflightListenEventAccess() {
            let hidOK = startIOHIDKeyboardListener()
            // Also attach `.listenOnly` CGEventTap as deduplicated backup so Apple Universal Control & Remote Desktop keyboards work too!
            let tapOK = startCGEventTapListener()
            if hidOK || tapOK {
                activeBackend = hidOK ? .iohid : .eventTap
                notifyReady(true)
                return true
            }
        }
        if startIOHIDKeyboardListener() {
            _ = startCGEventTapListener()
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
        } else if activeBackend == .eventTap && !AXIsProcessTrusted() && !CGPreflightListenEventAccess() {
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
                    monitor.lastHIDKeyTimestamp = CFAbsoluteTimeGetCurrent()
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
                        // Skip duplicate if local physical IOHID already delivered this keystroke within 45ms;
                        // otherwise deliver seamlessly (covers Apple Universal Control, Continuity & Remote Desktop!).
                        if monitor.hidManager == nil || (CFAbsoluteTimeGetCurrent() - monitor.lastHIDKeyTimestamp) > 0.045 {
                            monitor.onKeyImpact?(impact)
                        }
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

    /// Clears stale ad-hoc `CDHash` TCC records from previous builds so macOS registers the current binary cleanly.
    private func resetStaleTCCEntriesIfNeeded() {
        guard !didResetStaleTCCInThisProcess,
              !isKeyboardAccessGranted,
              !CGPreflightListenEventAccess(),
              !AXIsProcessTrusted(),
              let bundleId = Bundle.main.bundleIdentifier,
              bundleId == "com.skyminer.GemimiPet" else {
            return
        }
        didResetStaleTCCInThisProcess = true
        for service in ["ListenEvent", "Accessibility"] {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            proc.arguments = ["reset", service, bundleId]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            try? proc.run()
            proc.waitUntilExit()
        }
    }

    public func requestSystemPermissionPrompt() {
        if tryActivateGlobalBackend() {
            return
        }
        resetStaleTCCEntriesIfNeeded()
        _ = CGRequestListenEventAccess()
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
        let homeAppsPath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/GemimiPet.app").path
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/nohup")
        task.arguments = [
            "/bin/zsh",
            "-c",
            "sleep 0.5 && if [ -d \"$1\" ]; then /usr/bin/open \"$1\"; elif [ -d \"/Applications/GemimiPet.app\" ]; then /usr/bin/open \"/Applications/GemimiPet.app\"; elif [ -d \"$2\" ]; then /usr/bin/open \"$2\"; fi",
            "--",
            bundlePath,
            homeAppsPath
        ]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
        NSApp.terminate(nil)
    }
}
