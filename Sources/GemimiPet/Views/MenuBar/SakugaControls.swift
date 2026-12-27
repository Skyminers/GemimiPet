import SwiftUI

// MARK: - Stage Coordinate Reader

public struct SakugaFrameKey: PreferenceKey {
    public static var defaultValue: CGRect = .zero
    public static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

public extension View {
    func trackSakugaFrame(in space: String = "sakugaStage", onChange: @escaping (CGRect) -> Void) -> some View {
        background(
            GeometryReader { geo in
                Color.clear
                    .preference(key: SakugaFrameKey.self, value: geo.frame(in: .named(space)))
            }
        )
        .onPreferenceChange(SakugaFrameKey.self, perform: onChange)
    }
}

// MARK: - 1. Soft Tactile Spring Button (Hover Lift + Volume-Conserving Squash + Starlight Halo)

public enum SakugaButtonStyleKind {
    case primary
    case subtle
    case dangerIcon
}

public struct SakugaActionButton<Label: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    public let engine: SakugaFXEngine
    public let style: SakugaButtonStyleKind
    public let cornerRadius: CGFloat
    public let action: () -> Void
    @ViewBuilder public let label: (Bool) -> Label

    @State private var frame: CGRect = .zero
    @State private var isPressed: Bool = false
    @State private var isHovered: Bool = false
    @State private var scaleX: CGFloat = 1
    @State private var scaleY: CGFloat = 1

    @State private var squashSpring = SakugaSpring(1, k: 520, d: 17)
    @State private var popSpring = SakugaSpring(1, k: 360, d: 15)
    @State private var tickerID: UUID?

    public init(
        engine: SakugaFXEngine,
        style: SakugaButtonStyleKind = .primary,
        cornerRadius: CGFloat = PanelGrid.innerRadius,
        action: @escaping () -> Void,
        @ViewBuilder label: @escaping (Bool) -> Label
    ) {
        self.engine = engine
        self.style = style
        self.cornerRadius = cornerRadius
        self.action = action
        self.label = label
    }

    public var body: some View {
        let hoverBoost: CGFloat = (isHovered && !isPressed) ? 1.035 : 1.0
        label(isPressed)
            .foregroundStyle(foregroundColor)
            .background(backgroundView)
            .fixedSize(horizontal: true, vertical: true)
            .scaleEffect(x: scaleX * hoverBoost, y: scaleY * hoverBoost)
            .animation(.spring(response: 0.24, dampingFraction: 0.68), value: isHovered)
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .onHover { isHovered = $0 }
            .trackSakugaFrame { frame = $0 }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let inside = CGRect(origin: .zero, size: frame.size).insetBy(dx: -8, dy: -8).contains(value.location)
                        if !isPressed && inside {
                            isPressed = true
                            squashSpring.to = 0.87
                            startSpringTicker()
                        } else if isPressed && !inside {
                            isPressed = false
                            squashSpring.to = 1
                            startSpringTicker()
                        }
                    }
                    .onEnded { value in
                        let wasPressed = isPressed
                        isPressed = false
                        squashSpring.to = 1
                        startSpringTicker()
                        let inside = CGRect(origin: .zero, size: frame.size).insetBy(dx: -10, dy: -10).contains(value.location)
                        if wasPressed && inside {
                            fireTapFX()
                            action()
                        }
                    }
            )
            .onDisappear {
                if let id = tickerID { engine.removeTicker(id: id) }
            }
    }

    private var foregroundColor: Color {
        switch style {
        case .primary:
            return SakugaPalette.accent(for: colorScheme)
        case .subtle:
            return SakugaPalette.textPrimary(for: colorScheme)
        case .dangerIcon:
            return SakugaPalette.danger
        }
    }

    @ViewBuilder
    private var backgroundView: some View {
        switch style {
        case .primary:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(SakugaPalette.violet.opacity(isPressed ? 0.20 : (isHovered ? 0.14 : 0.085)))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(SakugaPalette.violet.opacity(isHovered ? 0.30 : 0.16), lineWidth: 0.75)
                )
        case .subtle:
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(SakugaPalette.trackBg(for: colorScheme).opacity(isHovered ? 1.55 : 1.0))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(SakugaPalette.cardStroke(for: colorScheme), lineWidth: 0.7)
                )
        case .dangerIcon:
            Circle()
                .fill(SakugaPalette.danger.opacity(isPressed ? 0.22 : (isHovered ? 0.15 : 0.085)))
        }
    }

    private func fireTapFX() {
        squashSpring.x = min(squashSpring.x, 0.85)
        popSpring.x = 1.09
        popSpring.to = 1
        startSpringTicker()

        guard frame != .zero else { return }
        let c = CGPoint(x: frame.midX, y: frame.midY)
        switch style {
        case .primary:
            engine.spawnHaloRipple(at: c, startRadius: 8, endRadius: 26, lineWidth: 1.9, life: 0.36, color: SakugaPalette.violet, layer: .back)
            engine.spawnStardustBurst(at: c, count: 6, speed: 50, dir: -.pi / 2, arc: .pi * 1.45, radius: 2.9, life: 0.44)
            engine.spawnStarlightGlint(at: CGPoint(x: frame.minX + 2, y: frame.minY - 3), radius: 6.8, life: 0.42, color: SakugaPalette.rose)
        case .subtle:
            engine.spawnAccentTicks(at: CGPoint(x: frame.maxX - 2, y: frame.minY), count: 3, radius: 4, length: 6.0, dir: -0.85, life: 0.28, color: SakugaPalette.violet)
        case .dangerIcon:
            engine.spawnHaloRipple(at: c, startRadius: 6, endRadius: 19, lineWidth: 1.7, life: 0.28, color: SakugaPalette.danger, layer: .back)
        }
    }

    private func startSpringTicker() {
        if let existing = tickerID { engine.removeTicker(id: existing) }
        tickerID = engine.registerTicker { dt in
            let y = squashSpring.step(dt)
            let p = popSpring.step(dt)
            scaleX = (1 + (1 - y) * 0.30) * p
            scaleY = y * p
            let settled = squashSpring.isSettled && popSpring.isSettled
            if settled {
                scaleX = 1; scaleY = 1
                tickerID = nil
            }
            return !settled
        }
    }
}

// MARK: - 2. Soft Native Click-Through Toggle Icon Button (Symbol Replace + Spring + Stardust)

public struct SakugaToggleIconButton: View {
    @Environment(\.colorScheme) private var colorScheme
    public let engine: SakugaFXEngine
    public let isActive: Bool
    public let activeIcon: String
    public let inactiveIcon: String
    public let action: () -> Void

    @State private var frame: CGRect = .zero
    @State private var isHovered: Bool = false
    @State private var scaleX: CGFloat = 1
    @State private var scaleY: CGFloat = 1
    @State private var spring = SakugaSpring(1, k: 500, d: 15)
    @State private var tickerID: UUID?

    public init(
        engine: SakugaFXEngine,
        isActive: Bool,
        activeIcon: String,
        inactiveIcon: String,
        action: @escaping () -> Void
    ) {
        self.engine = engine
        self.isActive = isActive
        self.activeIcon = activeIcon
        self.inactiveIcon = inactiveIcon
        self.action = action
    }

    public var body: some View {
        Button {
            action()
            triggerFlipFX(turningOn: !isActive)
        } label: {
            Image(systemName: isActive ? activeIcon : inactiveIcon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(isActive ? SakugaPalette.accent(for: colorScheme) : SakugaPalette.textPrimary(for: colorScheme).opacity(0.78))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 26, height: 26)
                .background(
                    Circle()
                        .fill(
                            isActive
                                ? SakugaPalette.violet.opacity(0.15)
                                : (isHovered ? SakugaPalette.trackBg(for: colorScheme) : Color.clear)
                        )
                )
                .scaleEffect(x: scaleX * (isHovered ? 1.06 : 1.0), y: scaleY * (isHovered ? 1.06 : 1.0))
                .animation(.spring(response: 0.24, dampingFraction: 0.68), value: isHovered)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .trackSakugaFrame { frame = $0 }
        .onDisappear {
            if let id = tickerID { engine.removeTicker(id: id) }
        }
    }

    private func triggerFlipFX(turningOn: Bool) {
        spring.x = 0.76
        spring.to = 1
        if let existing = tickerID { engine.removeTicker(id: existing) }
        tickerID = engine.registerTicker { dt in
            let y = spring.step(dt)
            scaleX = 1 + (1 - y) * 0.36
            scaleY = y
            if spring.isSettled {
                scaleX = 1; scaleY = 1
                tickerID = nil
                return false
            }
            return true
        }

        guard frame != .zero else { return }
        let c = CGPoint(x: frame.midX, y: frame.midY)
        engine.spawnHaloRipple(at: c, startRadius: 8, endRadius: 22, lineWidth: 1.7, life: 0.34, color: turningOn ? SakugaPalette.violet : SakugaPalette.lavender, layer: .back)
        if turningOn {
            engine.spawnStardustBurst(at: c, count: 5, speed: 40, radius: 2.7, life: 0.40, color: SakugaPalette.lavender, accentColor: SakugaPalette.rose)
            engine.spawnStarlightGlint(at: CGPoint(x: frame.maxX, y: frame.minY + 1), radius: 6.2, life: 0.44, color: SakugaPalette.violet)
        } else {
            engine.spawnSoftMist(at: c, count: 3, size: 5.0, vx: 0, vy: -9, life: 0.34)
        }
    }
}

// MARK: - 3. Silky Spring Segmented Bar (Elastic Overshoot + Velocity Stretch + 3-Ghost Trail)

public struct SakugaSegmentedOption: Identifiable, Equatable {
    public let id: String
    public let title: String
    public let icon: String

    public init(id: String, title: String, icon: String) {
        self.id = id
        self.title = title
        self.icon = icon
    }
}

public struct SakugaSegmentedBar: View {
    @Environment(\.colorScheme) private var colorScheme
    public let engine: SakugaFXEngine
    public let options: [SakugaSegmentedOption]
    public let selectedID: String
    public let onSelect: (String) -> Void

    @State private var thumbIndex: Int = 0
    @State private var hoveredID: String?
    @State private var tx = SakugaSpring(0, k: 420, d: 24)
    @State private var renderX: CGFloat = 0
    @State private var renderVel: CGFloat = 0
    @State private var tickerID: UUID?

    public init(
        engine: SakugaFXEngine,
        options: [SakugaSegmentedOption],
        selectedID: String,
        onSelect: @escaping (String) -> Void
    ) {
        self.engine = engine
        self.options = options
        self.selectedID = selectedID
        self.onSelect = onSelect
    }

    private var currentIndex: Int {
        options.firstIndex(where: { $0.id == selectedID }) ?? 0
    }

    public var body: some View {
        let pad: CGFloat = 3
        let height: CGFloat = 32
        let count = max(1, options.count)
        let stretchX = 1 + min(0.10, abs(renderVel) * 0.00016)
        let stretchY = 1 / sqrt(stretchX)

        GeometryReader { geo in
            let innerW = max(1, geo.size.width - pad * 2)
            let segW = innerW / CGFloat(count)

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(SakugaPalette.trackBg(for: colorScheme))

                // Floating elevated native pill with elastic overshoot & velocity stretch
                RoundedRectangle(cornerRadius: PanelGrid.innerRadius, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.14) : Color.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: PanelGrid.innerRadius, style: .continuous)
                            .strokeBorder(SakugaPalette.violet.opacity(colorScheme == .dark ? 0.24 : 0.10), lineWidth: 0.65)
                    )
                    .shadow(color: SakugaPalette.cardShadow(for: colorScheme), radius: 2.8, y: 1)
                    .frame(width: segW, height: height - pad * 2)
                    .scaleEffect(x: stretchX, y: stretchY)
                    .offset(x: pad + renderX)

                HStack(spacing: 0) {
                    ForEach(Array(options.enumerated()), id: \.element.id) { idx, opt in
                        let isSelected = (opt.id == selectedID)
                        let isHover = (hoveredID == opt.id && !isSelected)
                        Button {
                            guard idx != currentIndex else { return }
                            let prev = currentIndex
                            onSelect(opt.id)
                            runSoftSlide(from: prev, to: idx, segW: segW, pad: pad)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: opt.icon)
                                    .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                                Text(opt.title)
                                    .font(.system(size: 11.5, weight: isSelected ? .bold : .medium, design: .rounded))
                            }
                            .foregroundStyle(
                                isSelected
                                    ? SakugaPalette.accent(for: colorScheme)
                                    : (isHover ? SakugaPalette.textPrimary(for: colorScheme) : SakugaPalette.textSecondary(for: colorScheme))
                            )
                            .frame(width: segW, height: height - pad * 2)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { hovering in
                            hoveredID = hovering ? opt.id : (hoveredID == opt.id ? nil : hoveredID)
                        }
                    }
                }
                .padding(.horizontal, pad)
            }
            .onAppear {
                let idx = currentIndex
                thumbIndex = idx
                let x0 = CGFloat(idx) * segW
                tx.x = x0; tx.to = x0; renderX = x0
            }
            .onChange(of: geo.size.width) { _, newW in
                let sw = max(1, newW - pad * 2) / CGFloat(count)
                let x = CGFloat(currentIndex) * sw
                tx.x = x; tx.to = x; renderX = x
            }
            .onChange(of: selectedID) { _, _ in
                let idx = currentIndex
                if idx != thumbIndex {
                    let prev = thumbIndex
                    runSoftSlide(from: prev, to: idx, segW: segW, pad: pad)
                }
            }
        }
        .frame(height: height)
        .onDisappear {
            if let id = tickerID { engine.removeTicker(id: id) }
        }
    }

    private func runSoftSlide(from prev: Int, to next: Int, segW: CGFloat, pad: CGFloat) {
        thumbIndex = next
        let xTo = CGFloat(next) * segW
        tx.to = xTo

        if let existing = tickerID { engine.removeTicker(id: existing) }
        tickerID = engine.registerTicker { dt in
            renderX = tx.step(dt)
            renderVel = tx.v
            if tx.isSettled {
                renderX = tx.to
                renderVel = 0
                tickerID = nil
                return false
            }
            return true
        }
    }
}

// MARK: - 4. Smooth 1:1 Slider (Zero Drag Canvas Overhead, Silky Native Feel)

public struct SakugaSliderRow: View {
    @Environment(\.colorScheme) private var colorScheme
    public let engine: SakugaFXEngine
    public let icon: String
    public let label: String
    public let isAccentTrack: Bool
    public let showActiveDot: Bool
    public let value: Int
    public let range: ClosedRange<Int>
    public let defaultValue: Int
    public let onChange: (Int) -> Void

    @State private var isDragging: Bool = false
    @State private var isHovered: Bool = false
    @State private var resetPop: Bool = false

    public init(
        engine: SakugaFXEngine,
        icon: String,
        label: String,
        isAccentTrack: Bool = true,
        showActiveDot: Bool = false,
        value: Int,
        range: ClosedRange<Int>,
        defaultValue: Int,
        onChange: @escaping (Int) -> Void
    ) {
        self.engine = engine
        self.icon = icon
        self.label = label
        self.isAccentTrack = isAccentTrack
        self.showActiveDot = showActiveDot
        self.value = value
        self.range = range
        self.defaultValue = defaultValue
        self.onChange = onChange
    }

    private var frac: CGFloat {
        let span = CGFloat(max(1, range.upperBound - range.lowerBound))
        return SakugaMath.clamp(CGFloat(value - range.lowerBound) / span)
    }

    public var body: some View {
        let thumbD: CGFloat = 15.5
        let thumbScale: CGFloat = isDragging ? 1.14 : (isHovered ? 1.08 : 1.0)

        HStack(spacing: 8) {
            // Fixed optical rail: 14pt icon + 6pt + 26pt label + 10pt active-dot slot = 56pt EXACT across all 3 rows!
            HStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isAccentTrack ? SakugaPalette.accent(for: colorScheme) : SakugaPalette.textSecondary(for: colorScheme))
                    .frame(width: 14, alignment: .center)

                Spacer().frame(width: 6)

                Text(label)
                    .font(.system(size: 11, weight: isAccentTrack ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(isAccentTrack ? SakugaPalette.textPrimary(for: colorScheme) : SakugaPalette.textSecondary(for: colorScheme))
                    .frame(width: 26, alignment: .leading)
                    .lineLimit(1)

                ZStack {
                    if showActiveDot {
                        Circle()
                            .fill(SakugaPalette.rose)
                            .frame(width: 4.5, height: 4.5)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: 10, alignment: .center)
                .animation(.spring(response: 0.28, dampingFraction: 0.65), value: showActiveDot)
            }
            .frame(width: 56, alignment: .leading)

            GeometryReader { geo in
                let usableW = max(1, geo.size.width - thumbD)
                let thumbX = frac * usableW

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(SakugaPalette.trackBg(for: colorScheme))
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(isAccentTrack ? SakugaPalette.violet.opacity(0.86) : SakugaPalette.violet.opacity(0.30))
                                .frame(width: max(6, thumbX + thumbD * 0.5))
                        }
                        .clipShape(Capsule())
                        .frame(height: 5.5)

                    Circle()
                        .fill(Color.white)
                        .overlay(
                            Circle()
                                .strokeBorder(
                                    isAccentTrack ? SakugaPalette.violet.opacity(isHovered || isDragging ? 0.58 : 0.36) : SakugaPalette.cardStroke(for: colorScheme),
                                    lineWidth: 1.0
                                )
                        )
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.36 : 0.14), radius: isDragging ? 3.2 : 2.0, y: 1)
                        .frame(width: thumbD, height: thumbD)
                        .scaleEffect(thumbScale)
                        .animation(.spring(response: 0.20, dampingFraction: 0.72), value: thumbScale)
                        .offset(x: thumbX)
                }
                .frame(height: 20)
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            if !isDragging { isDragging = true }
                            let nextFrac = SakugaMath.clamp((drag.location.x - thumbD * 0.5) / usableW)
                            let nextVal = range.lowerBound + Int((nextFrac * CGFloat(range.upperBound - range.lowerBound)).rounded())
                            if nextVal != value {
                                onChange(nextVal)
                            }
                        }
                        .onEnded { _ in
                            isDragging = false
                        }
                )
            }
            .frame(height: 20)

            // Fixed 36pt right-aligned tabular readout (flush with inner right rail; click to smoothly reset!)
            Button {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.76)) {
                    onChange(defaultValue)
                    resetPop = true
                }
                engine.later(160) {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.72)) { resetPop = false }
                }
            } label: {
                Text("\(value)%")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .contentTransition(.numericText())
                    .foregroundStyle(isAccentTrack ? SakugaPalette.accent(for: colorScheme) : SakugaPalette.textSecondary(for: colorScheme))
                    .scaleEffect(resetPop ? 1.14 : 1.0)
                    .frame(width: 36, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("点击恢复默认 \(defaultValue)%")
        }
        .animation(.easeOut(duration: 0.16), value: isAccentTrack)
    }
}

// MARK: - 5. Soft Native Spring Checkbox (Drawn Checkmark + Hover + Starlight Pop)

private struct SakugaCheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.width * 0.20, y: rect.height * 0.54))
        p.addLine(to: CGPoint(x: rect.width * 0.43, y: rect.height * 0.77))
        p.addLine(to: CGPoint(x: rect.width * 0.82, y: rect.height * 0.26))
        return p
    }
}

public struct SakugaCheckbox: View {
    @Environment(\.colorScheme) private var colorScheme
    public let engine: SakugaFXEngine
    public let label: String
    public let isChecked: Bool
    public let onToggle: () -> Void

    @State private var boxFrame: CGRect = .zero
    @State private var isHovered: Bool = false
    @State private var boxScale: CGFloat = 1
    @State private var checkProgress: CGFloat = 0
    @State private var spring = SakugaSpring(1, k: 560, d: 15)
    @State private var tickerID: UUID?

    public init(
        engine: SakugaFXEngine,
        label: String,
        isChecked: Bool,
        onToggle: @escaping () -> Void
    ) {
        self.engine = engine
        self.label = label
        self.isChecked = isChecked
        self.onToggle = onToggle
    }

    public var body: some View {
        Button {
            let next = !isChecked
            onToggle()
            fireToggleFX(checked: next)
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(isChecked ? SakugaPalette.violet : SakugaPalette.cardFill(for: colorScheme))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(
                                    isChecked
                                        ? SakugaPalette.violet
                                        : SakugaPalette.textSecondary(for: colorScheme).opacity(isHovered ? 0.62 : 0.36),
                                    lineWidth: 1.1
                                )
                        )

                    SakugaCheckmarkShape()
                        .trim(from: 0, to: checkProgress)
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
                        .padding(2.5)
                }
                .frame(width: 15.5, height: 15.5)
                .scaleEffect(boxScale * (isHovered ? 1.06 : 1.0))
                .animation(.spring(response: 0.22, dampingFraction: 0.68), value: isHovered)
                .trackSakugaFrame { boxFrame = $0 }

                Text(label)
                    .font(.system(size: 10.5, weight: isChecked ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(isChecked ? SakugaPalette.textPrimary(for: colorScheme) : SakugaPalette.textSecondary(for: colorScheme))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .onAppear {
            checkProgress = isChecked ? 1 : 0
        }
        .onChange(of: isChecked) { _, next in
            withAnimation(.easeOut(duration: 0.18)) {
                checkProgress = next ? 1 : 0
            }
        }
        .onDisappear {
            if let id = tickerID { engine.removeTicker(id: id) }
        }
    }

    private func fireToggleFX(checked: Bool) {
        spring.x = 0.72
        spring.to = 1
        withAnimation(.easeOut(duration: checked ? 0.20 : 0.12)) {
            checkProgress = checked ? 1 : 0
        }
        if let existing = tickerID { engine.removeTicker(id: existing) }
        tickerID = engine.registerTicker { dt in
            boxScale = spring.step(dt)
            if spring.isSettled {
                boxScale = 1
                tickerID = nil
                return false
            }
            return true
        }

        guard boxFrame != .zero else { return }
        let c = CGPoint(x: boxFrame.midX, y: boxFrame.midY)
        if checked {
            engine.spawnHaloRipple(at: c, startRadius: 6, endRadius: 19, lineWidth: 1.6, life: 0.32, color: SakugaPalette.violet, layer: .back)
            engine.spawnStardustBurst(at: c, count: 5, speed: 38, radius: 2.5, life: 0.38)
            engine.spawnStarlightGlint(at: CGPoint(x: c.x + 8, y: c.y - 8), radius: 5.8, life: 0.40, color: SakugaPalette.rose)
        } else {
            engine.spawnSoftMist(at: c, count: 2, size: 4.4, vx: 0, vy: -7, life: 0.28)
        }
    }
}

// MARK: - 6. Calm Starlight AI Status Capsule (Live Breathing Pulse Dot + Phase Transition FX)

public enum SakugaAgentVisualState: Equatable {
    case idle
    case thinking
    case tool
    case editing
    case background
    case swarm
    case boost
    case plan
    case goal
    case awaitingUser
    case error
    case done
}

public struct SakugaAgentStatusPill: View {
    @Environment(\.colorScheme) private var colorScheme
    public let engine: SakugaFXEngine
    public let visualState: SakugaAgentVisualState
    public let sessionCount: Int
    public let isRadarToggleable: Bool
    public let isRadarOpen: Bool

    @State private var pillFrame: CGRect = .zero
    @State private var lastState: SakugaAgentVisualState = .idle
    @State private var scaleX: CGFloat = 1
    @State private var scaleY: CGFloat = 1
    @State private var pulseRing: Bool = false

    @State private var spring = SakugaSpring(1, k: 440, d: 18)
    @State private var tickerID: UUID?

    public init(
        engine: SakugaFXEngine,
        visualState: SakugaAgentVisualState,
        sessionCount: Int,
        isRadarToggleable: Bool = false,
        isRadarOpen: Bool = false
    ) {
        self.engine = engine
        self.visualState = visualState
        self.sessionCount = sessionCount
        self.isRadarToggleable = isRadarToggleable
        self.isRadarOpen = isRadarOpen
    }

    private var shortTitle: String {
        if isRadarOpen { return "雷达" }
        let countSuffix = sessionCount > 1 ? " ×\(sessionCount)" : ""
        switch visualState {
        case .idle: return "待命"
        case .thinking: return "思考\(countSuffix)"
        case .tool: return "执行\(countSuffix)"
        case .editing: return "编写\(countSuffix)"
        case .background: return "巡航\(countSuffix)"
        case .swarm: return "蜂群\(countSuffix)"
        case .boost: return "极速\(countSuffix)"
        case .plan: return "规划\(countSuffix)"
        case .goal: return "守望\(countSuffix)"
        case .awaitingUser: return "待确认\(countSuffix)"
        case .error: return "异常\(countSuffix)"
        case .done: return "完工"
        }
    }

    private var isActive: Bool {
        visualState != .idle
    }

    private var tintColor: Color {
        switch visualState {
        case .idle: return SakugaPalette.textSecondary(for: colorScheme)
        case .thinking, .background, .boost: return SakugaPalette.sky
        case .tool, .editing, .plan: return SakugaPalette.accent(for: colorScheme)
        case .swarm, .goal: return Color(red: 0.86, green: 0.56, blue: 0.14)
        case .awaitingUser, .done: return SakugaPalette.rose
        case .error: return SakugaPalette.danger
        }
    }

    public var body: some View {
        HStack(spacing: 4.5) {
            ZStack {
                if isActive && visualState != .done {
                    Circle()
                        .stroke(tintColor.opacity(pulseRing ? 0.0 : 0.45), lineWidth: 1.2)
                        .frame(width: pulseRing ? 12 : 5.5, height: pulseRing ? 12 : 5.5)
                        .animation(.easeOut(duration: 1.35).repeatForever(autoreverses: false), value: pulseRing)
                }

                if visualState == .done {
                    SakugaCheckmarkShape()
                        .stroke(tintColor, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                        .frame(width: 8, height: 7.5)
                } else {
                    Circle()
                        .fill(isActive ? tintColor : tintColor.opacity(0.45))
                        .frame(width: 5.5, height: 5.5)
                }
            }
            .frame(width: 10, height: 10)

            Text(shortTitle)
                .font(.system(size: 10, weight: isActive ? .bold : .medium, design: .rounded))
                .foregroundStyle(isActive ? tintColor : SakugaPalette.textSecondary(for: colorScheme))
                .contentTransition(.numericText())
                .lineLimit(1)

            if isRadarToggleable && isActive {
                Image(systemName: isRadarOpen ? "chevron.down" : "chevron.right")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(tintColor.opacity(0.85))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            Capsule()
                .fill(isActive ? tintColor.opacity(isRadarOpen ? 0.20 : 0.11) : SakugaPalette.trackBg(for: colorScheme))
                .overlay(
                    Capsule()
                        .strokeBorder(isActive ? tintColor.opacity(isRadarOpen ? 0.42 : 0.22) : Color.clear, lineWidth: 0.65)
                )
        )
        .scaleEffect(x: scaleX, y: scaleY)
        .animation(.spring(response: 0.30, dampingFraction: 0.72), value: visualState)
        .trackSakugaFrame { pillFrame = $0 }
        .onAppear {
            lastState = visualState
            pulseRing = isActive && visualState != .done
        }
        .onChange(of: visualState) { _, next in
            pulseRing = (next != .idle && next != .done)
            guard next != lastState else { return }
            lastState = next
            fireTransitionFX(for: next)
        }
        .onDisappear {
            pulseRing = false
            if let id = tickerID { engine.removeTicker(id: id) }
        }
    }

    private func fireTransitionFX(for state: SakugaAgentVisualState) {
        spring.x = (state == .idle) ? 0.94 : 0.84
        spring.to = 1
        if let existing = tickerID { engine.removeTicker(id: existing) }
        tickerID = engine.registerTicker { dt in
            let y = spring.step(dt)
            scaleX = 1 + (1 - y) * 0.24
            scaleY = y
            if spring.isSettled {
                scaleX = 1; scaleY = 1
                tickerID = nil
                return false
            }
            return true
        }

        guard pillFrame != .zero, state != .idle else { return }
        let c = CGPoint(x: pillFrame.midX, y: pillFrame.midY)
        switch state {
        case .idle:
            break
        case .thinking, .background, .plan, .goal:
            engine.spawnStardustBurst(at: c, count: 4, speed: 34, dir: -.pi / 2, arc: 1.6, radius: 2.5, life: 0.42, color: SakugaPalette.sky, accentColor: SakugaPalette.lavender)
        case .tool, .editing:
            engine.spawnAccentTicks(at: CGPoint(x: pillFrame.maxX + 2, y: c.y), count: 3, radius: 4, length: 6.5, dir: -0.25, life: 0.30, color: SakugaPalette.violet)
            engine.spawnStarlightGlint(at: CGPoint(x: pillFrame.maxX, y: pillFrame.minY), radius: 5.8, life: 0.38, color: SakugaPalette.violet)
        case .swarm, .boost:
            let col = (state == .swarm) ? Color(red: 0.92, green: 0.66, blue: 0.18) : SakugaPalette.sky
            engine.spawnHaloRipple(at: c, startRadius: 6, endRadius: 20, lineWidth: 1.6, life: 0.34, color: col, layer: .back)
            engine.spawnStardustBurst(at: c, count: 5, speed: 40, radius: 2.6, life: 0.42, color: col, accentColor: SakugaPalette.violet)
        case .awaitingUser:
            engine.spawnHaloRipple(at: c, startRadius: 6, endRadius: 19, lineWidth: 1.5, life: 0.36, color: SakugaPalette.rose, layer: .back)
        case .error:
            engine.spawnHaloRipple(at: c, startRadius: 6, endRadius: 20, lineWidth: 1.7, life: 0.34, color: SakugaPalette.danger, layer: .back)
        case .done:
            engine.spawnStarlightGlint(at: CGPoint(x: pillFrame.maxX + 1, y: pillFrame.minY - 1), radius: 7.8, life: 0.48, color: SakugaPalette.rose)
            engine.spawnStardustBurst(at: c, count: 5, speed: 42, radius: 2.6, life: 0.44, color: SakugaPalette.rose, accentColor: SakugaPalette.lavender)
        }
    }
}
