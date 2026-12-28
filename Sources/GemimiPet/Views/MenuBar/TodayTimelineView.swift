import SwiftUI

/// Everything the agents did today, newest first, with running sessions on top.
struct TodayTimelineView: View {
    @Environment(\.colorScheme) private var colorScheme
    let journal: ActivityJournal
    /// `ImageRenderer` can't draw scroll views, so previews lay the rows out directly.
    var isStatic = false
    let onClose: () -> Void

    private struct Row: Identifiable {
        let id: String
        let time: Date
        let title: String
        let duration: String
        let waiting: TimeInterval
        let status: String
        let color: Color
    }

    var body: some View {
        // Running sessions keep counting while the panel is open.
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(now: context.date)
        }
    }

    private func content(now: Date) -> some View {
        let summary = journal.todaySummary(now: now)
        let rows = makeRows(now: now)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(SakugaPalette.accent(for: colorScheme))
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("返回")
                Text("今日时间线")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                Spacer(minLength: 4)
                Text("运行 \(ActivityJournal.durationLabel(summary.workedSeconds)) · 等你 \(ActivityJournal.durationLabel(summary.waitingSeconds))")
                    .font(.system(size: 9.6, weight: .medium, design: .rounded))
                    .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
                    .help("各会话时长相加，并行的会话会分别计入")
            }

            Group {
                if rows.isEmpty {
                    Text("今天还没有任务记录")
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if isStatic {
                    list(rows).frame(maxHeight: .infinity, alignment: .top).clipped()
                } else {
                    ScrollView(.vertical, showsIndicators: false) { list(rows) }
                }
            }
            .background(SakugaCardSurface(cornerRadius: PanelGrid.cardRadius))
            .clipShape(RoundedRectangle(cornerRadius: PanelGrid.cardRadius, style: .continuous))
        }
    }

    private func list(_ rows: [Row]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                HStack(spacing: 7) {
                    Text(row.time, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                        .font(.system(size: 9.4, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
                        .frame(width: 32, alignment: .leading)
                    Circle().fill(row.color).frame(width: 6, height: 6)
                    Text(row.title)
                        .font(.system(size: 10.2, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(row.status) \(row.duration)")
                            .font(.system(size: 9.4, weight: .medium, design: .rounded))
                        if row.waiting >= 60 {
                            Text("等你 \(ActivityJournal.durationLabel(row.waiting))")
                                .font(.system(size: 8.4, design: .rounded))
                                .foregroundStyle(AwayRecap.Kind.awaiting.color)
                        }
                    }
                    .foregroundStyle(SakugaPalette.textSecondary(for: colorScheme))
                    .fixedSize()
                }
                .frame(minHeight: 28)
                .padding(.horizontal, PanelGrid.cardPadH)
            }
        }
        .padding(.vertical, 5)
    }

    private func makeRows(now: Date) -> [Row] {
        let running = journal.openRuns.values.sorted { $0.startedAt > $1.startedAt }.map { run in
            Row(
                id: "run:\(run.sessionID)", time: run.startedAt, title: title(run.workspace, run.goal),
                duration: ActivityJournal.durationLabel(now.timeIntervalSince(run.startedAt)),
                waiting: run.waitingSeconds(at: now),
                status: run.awaitingSince != nil ? "等你确认" : "进行中",
                color: run.awaitingSince != nil ? AwayRecap.Kind.awaiting.color : SakugaPalette.sky
            )
        }
        let finished = journal.todayRecords(now: now).map { record in
            let look: (String, Color)
            switch record.outcome {
            case .completed: look = ("完工", AwayRecap.Kind.completed.color)
            case .failed: look = ("中断", AwayRecap.Kind.failed.color)
            case .canceled: look = ("已取消", AwayRecap.Kind.ended.color)
            case .ended: look = ("已结束", AwayRecap.Kind.ended.color)
            case .unanswered: look = ("未回复", AwayRecap.Kind.awaiting.color)
            }
            return Row(
                id: record.id.uuidString, time: record.startedAt, title: title(record.workspace, record.goal),
                duration: ActivityJournal.durationLabel(record.duration),
                waiting: record.outcome == .unanswered ? 0 : record.waitingSeconds, status: look.0, color: look.1
            )
        }
        return running + finished
    }

    private func title(_ workspace: String?, _ goal: String?) -> String {
        [workspace, goal].compactMap { $0 }.joined(separator: " · ").nonEmpty ?? "会话"
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
