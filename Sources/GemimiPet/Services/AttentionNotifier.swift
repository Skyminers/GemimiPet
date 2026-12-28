import AppKit
import UserNotifications

/// A moment where an Antigravity session can't move on without the user.
public enum AttentionEvent: Equatable {
    case awaitingUser(prompt: String?)
    case failed
    /// Foreground work that has gone silent.
    case stalled(minutes: Int)
    /// The same terminal command keeps failing.
    case repeatedFailure(count: Int)
}

/// Posts a macOS notification when a session needs the user; clicking it brings Antigravity to the front.
/// Permission is requested at the end of the first-launch guide, or else on the first event that needs it.
@MainActor
public final class AttentionNotifier: NSObject, UNUserNotificationCenterDelegate {
    private let state: GameState
    /// `UNUserNotificationCenter` traps outside a real app bundle (`swift test` / `swift run`).
    private let center: UNUserNotificationCenter?

    public init(state: GameState) {
        self.state = state
        self.center = Bundle.main.bundlePath.hasSuffix(".app") ? UNUserNotificationCenter.current() : nil
        super.init()
        center?.delegate = self
    }

    /// Stays quiet when switched off or when the user is already looking at Antigravity.
    nonisolated static func shouldNotify(enabled: Bool, frontmostBundleID: String?) -> Bool {
        enabled && !isAntigravity(frontmostBundleID)
    }

    nonisolated static func isAntigravity(_ bundleID: String?) -> Bool {
        (bundleID ?? "").lowercased().contains("antigravity")
    }

    nonisolated static func message(for event: AttentionEvent, workspace: String?) -> (title: String, body: String) {
        let place = workspace ?? "Antigravity"
        switch event {
        case let .awaitingUser(prompt): return ("\(place) 等你确认", prompt ?? "点击回到 Antigravity")
        case .failed: return ("\(place) 异常中断", "点击回到 Antigravity 查看")
        case let .stalled(minutes): return ("\(place) 可能卡住了", "已经 \(minutes) 分钟没有新进展")
        case let .repeatedFailure(count): return ("\(place) 可能卡住了", "同一命令已失败 \(count) 次")
        }
    }

    public func post(_ event: AttentionEvent, sessionID: String, workspace: String?) {
        guard let center, Self.shouldNotify(
            enabled: state.save.attentionNotificationsEnabled,
            frontmostBundleID: NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        ) else { return }
        let text = Self.message(for: event, workspace: workspace)
        let content = UNMutableNotificationContent()
        content.title = text.title
        content.body = text.body
        content.sound = .default
        content.userInfo = ["sessionID": sessionID]
        // One slot per session: a newer event replaces the older banner.
        let request = UNNotificationRequest(identifier: sessionID, content: content, trigger: nil)
        Task {
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            try? await center.add(request)
        }
    }

    /// Asks up front during the first-launch guide, while the user is looking.
    public func requestPermission() {
        guard let center else { return }
        Task { _ = try? await center.requestAuthorization(options: [.alert, .sound]) }
    }

    public func clear(sessionID: String) {
        center?.removeDeliveredNotifications(withIdentifiers: [sessionID])
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let sessionID = response.notification.request.content.userInfo["sessionID"] as? String
        await MainActor.run {
            if let sessionID {
                state.selectSessionInCarousel(id: sessionID)
            }
            DropPayloadAnalyzer.activateAntigravityApp()
        }
    }
}
