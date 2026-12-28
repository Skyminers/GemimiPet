import AppKit
import SwiftUI

/// First-launch guide: what to react to, the keyboard permission, and a few switches.
/// The current step is saved, because granting Input Monitoring restarts the app halfway through.
struct OnboardingView: View {
    enum Step: Int {
        case mode = 0, keyboard, finish
    }

    struct Actions {
        var requestKeyboard: () -> Void = {}
        var relaunch: () -> Void = {}
        var isPluginReady: () -> Bool = { false }
        var installPlugin: () -> Bool = { false }
        var finish: () -> Void = {}
    }

    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var state: GameState
    /// After an update only the permission page is shown again.
    var permissionOnly = false
    let actions: Actions

    @State private var askedForKeyboard = false
    @State private var pluginReady = false
    @State private var launchAtLogin = LaunchAtLoginManager.isEnabled

    static let size = CGSize(width: 400, height: 452)

    private var step: Step {
        permissionOnly ? .keyboard : Step(rawValue: state.save.onboardingStep ?? 0) ?? .mode
    }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.bottom, 16)
            Group {
                switch step {
                case .mode: modePage
                case .keyboard: keyboardPage
                case .finish: finishPage
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            footer
        }
        .padding(.horizontal, 26)
        .padding(.top, 22)
        .padding(.bottom, 20)
        .frame(width: Self.size.width, height: Self.size.height)
        .tint(SakugaPalette.violet)
        .background(SakugaPalette.panelTint(for: colorScheme))
        .foregroundStyle(SakugaPalette.textPrimary(for: colorScheme))
        .onAppear { pluginReady = actions.isPluginReady() }
    }

    // MARK: - Pages

    private var header: some View {
        let text: (sprite: SpriteName, title: String, detail: String)
        switch step {
        case .mode: text = (.happy, "你好，我是 Gemimi", "我会待在屏幕角落。想让我回应什么？")
        case .keyboard where permissionOnly: text = (.gentle, "更新好啦，还差一步", "新版本需要重新获得键盘感应的授权。")
        case .keyboard: text = (.gentle, "开启键盘感应", "你敲键盘时，我就能跟着一起敲。")
        case .finish: text = (.wink, "准备好了", "以后都可以点菜单栏的 ✦ 调整，左右键各有选项。")
        }
        return VStack(spacing: 4) {
            if let image = SpriteCatalog.image(for: text.sprite) {
                Image(nsImage: image).resizable().scaledToFit().frame(height: 112)
            }
            Text(text.title).font(.system(size: 19, weight: .bold, design: .rounded))
            Text(text.detail)
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
        }
    }

    private var modePage: some View {
        VStack(spacing: 8) {
            modeRow(.both, icon: "bolt.horizontal.fill", title: "键盘和 Antigravity", detail: "两样都回应，打字时优先跟着你的手")
            modeRow(.antigravityOnly, icon: "sparkles", title: "只看 Antigravity", detail: "守着任务进度，不需要键盘权限")
            modeRow(.keyboardOnly, icon: "keyboard", title: "只陪我打字", detail: "不显示 Antigravity 的动作和提醒")
        }
    }

    private func modeRow(_ mode: CompanionInputMode, icon: String, title: String, detail: String) -> some View {
        let selected = state.save.inputMode == mode
        return Button { state.setInputMode(mode) } label: {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(SakugaPalette.accent(for: colorScheme))
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .semibold, design: .rounded))
                    Text(detail)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
                }
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(selected ? SakugaPalette.accent(for: colorScheme) : SakugaPalette.textSecondary(for: colorScheme).opacity(0.5))
            }
            .padding(.horizontal, 13)
            .frame(height: 52)
            .background(SakugaCardSurface())
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(SakugaPalette.accent(for: colorScheme).opacity(selected ? 0.75 : 0), lineWidth: 1.4)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var keyboardPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            if state.hasInputPermission {
                Label("键盘感应已开启，敲几下试试", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.green)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            } else {
                instruction(1, "点下面的按钮，打开「输入监控」设置")
                instruction(2, "在列表里打开 Gemimi 的开关")
                instruction(3, "按系统提示重新打开；没有提示就点「重启生效」")
                HStack(spacing: 8) {
                    Button("打开系统设置") {
                        askedForKeyboard = true
                        actions.requestKeyboard()
                    }
                    .keyboardShortcut(.defaultAction)
                    Button("重启生效", action: actions.relaunch).disabled(!askedForKeyboard)
                }
                .controlSize(.large)
                .frame(maxWidth: .infinity)
            }
            Text("只感知按下的位置和节奏，不记录、保存或上传内容。")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
                .frame(maxWidth: .infinity)
        }
        .padding(14)
        .background(SakugaCardSurface())
    }

    private func instruction(_ number: Int, _ text: String) -> some View {
        HStack(spacing: 9) {
            Text("\(number)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(SakugaPalette.accent(for: colorScheme))
                .frame(width: 20, height: 20)
                .background(Circle().fill(SakugaPalette.violet.opacity(0.13)))
            Text(text).font(.system(size: 12.5, design: .rounded))
        }
    }

    private var finishPage: some View {
        VStack(spacing: 10) {
            VStack(spacing: 0) {
                if state.save.inputMode.allowsAntigravity {
                    row("Antigravity", detail: pluginReady ? "已自动接入，无需重启" : "插件没有装上") {
                        if pluginReady {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            Button("重试") { pluginReady = actions.installPlugin() }
                        }
                    }
                    Divider()
                    toggle("系统通知", detail: "等你确认满 1 分钟，或任务中断时提醒", isOn: Binding(
                        get: { state.save.attentionNotificationsEnabled },
                        set: { _ in state.toggleAttentionNotifications() }
                    ))
                    Divider()
                }
                if LaunchAtLoginManager.isSupportedAppBundle {
                    toggle("开机时启动", detail: nil, isOn: Binding(
                        get: { launchAtLogin },
                        set: {
                            LaunchAtLoginManager.setEnabled($0)
                            launchAtLogin = LaunchAtLoginManager.isEnabled
                        }
                    ))
                    Divider()
                }
                toggle("自动检查更新", detail: "每天向 GitHub 查一次版本号，不附带使用数据", isOn: Binding(
                    get: { state.save.automaticUpdateChecks },
                    set: { _ in state.toggleAutomaticUpdateChecks() }
                ))
            }
            .padding(.horizontal, 13)
            .background(SakugaCardSurface())
            Text("按住我可以拖动位置，右键有更多选项。")
                .font(.system(size: 11.5, design: .rounded))
                .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
        }
    }

    private func toggle(_ title: String, detail: String?, isOn: Binding<Bool>) -> some View {
        row(title, detail: detail) {
            Toggle(title, isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }

    private func row(_ title: String, detail: String?, @ViewBuilder trailing: () -> some View) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5, weight: .semibold, design: .rounded))
                if let detail {
                    Text(detail)
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .frame(height: 43)
    }

    // MARK: - Navigation

    private var footer: some View {
        HStack {
            if step != .mode, !permissionOnly {
                Button("上一步") { go(to: previous) }.buttonStyle(.plain)
                    .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
            }
            Spacer()
            // While the permission is missing, "open settings" is the main button and leaving is the quiet one.
            let isLeaving = step == .keyboard && !state.hasInputPermission
            Button(forwardTitle(isLeaving: isLeaving)) {
                if permissionOnly || step == .finish { actions.finish() } else { go(to: next) }
            }
            .keyboardShortcut(isLeaving ? nil : .defaultAction)
        }
        .controlSize(.large)
        .font(.system(size: 13, design: .rounded))
    }

    private func forwardTitle(isLeaving: Bool) -> String {
        if permissionOnly { return isLeaving ? "以后再说" : "完成" }
        if isLeaving { return "先跳过" }
        return step == .finish ? "开始" : "下一步"
    }

    private var next: Step {
        step == .mode && state.save.inputMode.allowsUserKeyboard ? .keyboard : .finish
    }

    private var previous: Step {
        step == .finish && state.save.inputMode.allowsUserKeyboard ? .keyboard : .mode
    }

    private func go(to step: Step) {
        state.setOnboardingStep(step.rawValue)
        pluginReady = actions.isPluginReady()
    }
}

@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var onFinish: (() -> Void)?

    func show(state: GameState, permissionOnly: Bool = false, actions: OnboardingView.Actions, onFinish: @escaping () -> Void) {
        window?.close()
        self.onFinish = onFinish
        var actions = actions
        actions.finish = { [weak self] in self?.window?.close() }
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: OnboardingView.size),
            styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false
        )
        window.title = "欢迎使用 Gemimi"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: OnboardingView(state: state, permissionOnly: permissionOnly, actions: actions))
        window.setContentSize(OnboardingView.size)
        window.delegate = self
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Closing the window counts as finishing: the guide never comes back uninvited.
    func windowWillClose(_ notification: Notification) {
        window = nil
        let finish = onFinish
        onFinish = nil
        finish?()
    }
}
