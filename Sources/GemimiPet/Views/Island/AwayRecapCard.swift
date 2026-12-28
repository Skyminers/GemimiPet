import SwiftUI

/// "While you were away" card above her head. Each row leads back to Antigravity.
struct AwayRecapCard: View {
    let recap: AwayRecap
    let onOpen: (AwayRecap.Item) -> Void
    let onDismiss: () -> Void

    static let maxRows = 4
    private let ink = Color(red: 0.22, green: 0.18, blue: 0.31)

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text("你离开的 \(ActivityJournal.durationLabel(recap.until.timeIntervalSince(recap.since)))里")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(ink.opacity(0.62))
                Spacer(minLength: 4)
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(ink.opacity(0.55))
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(Color.black.opacity(0.06)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("知道了")
            }
            Text(recap.headline)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            ForEach(recap.items.prefix(Self.maxRows)) { item in
                Button { onOpen(item) } label: { row(item) }
                    .buttonStyle(.plain)
                    .help("回到 Antigravity")
            }
            if recap.items.count > Self.maxRows {
                Text("还有 \(recap.items.count - Self.maxRows) 个，见面板里的今日时间线")
                    .font(.system(size: 8.6, design: .rounded))
                    .foregroundStyle(ink.opacity(0.55))
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(width: 236)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(red: 0.985, green: 0.978, blue: 0.998).opacity(0.97))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color(red: 0.66, green: 0.58, blue: 0.88).opacity(0.30), lineWidth: 0.8)
                )
        )
        .shadow(color: Color(red: 0.24, green: 0.16, blue: 0.44).opacity(0.10), radius: 4.5, y: 1.5)
    }

    private func row(_ item: AwayRecap.Item) -> some View {
        HStack(spacing: 5) {
            Image(systemName: item.kind.symbolName)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(item.kind.color)
                .frame(width: 12)
            Text(item.workspace ?? "会话")
                .font(.system(size: 9.4, weight: .bold, design: .rounded))
                .foregroundStyle(ink)
                .lineLimit(1)
                .layoutPriority(1)
            Text(item.detail)
                .font(.system(size: 9, design: .rounded))
                .foregroundStyle(ink.opacity(0.65))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 1.5)
        .contentShape(Rectangle())
    }
}

extension AwayRecap.Kind {
    var symbolName: String {
        switch self {
        case .awaiting: return "questionmark.bubble.fill"
        case .failed: return "xmark.octagon.fill"
        case .stalled: return "hourglass"
        case .completed: return "checkmark.circle.fill"
        case .ended: return "circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .awaiting: return Color(red: 0.86, green: 0.40, blue: 0.66)
        case .failed: return Color(red: 0.88, green: 0.30, blue: 0.32)
        case .stalled: return Color(red: 0.88, green: 0.54, blue: 0.12)
        case .completed: return Color(red: 0.14, green: 0.66, blue: 0.44)
        case .ended: return Color(red: 0.58, green: 0.55, blue: 0.68)
        }
    }
}
