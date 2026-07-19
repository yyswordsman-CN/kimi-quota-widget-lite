import SwiftUI
import WidgetKit

private struct KimiHelperWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetQuotaSnapshot?
}

private struct KimiHelperWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> KimiHelperWidgetEntry {
        KimiHelperWidgetEntry(date: Date(), snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (KimiHelperWidgetEntry) -> Void) {
        completion(KimiHelperWidgetEntry(
            date: Date(),
            snapshot: WidgetSnapshotStore.load() ?? .preview
        ))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<KimiHelperWidgetEntry>) -> Void) {
        let now = Date()
        let entry = KimiHelperWidgetEntry(date: now, snapshot: WidgetSnapshotStore.load())
        let refresh = Calendar.current.date(byAdding: .minute, value: 5, to: now) ?? now.addingTimeInterval(300)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

private struct KimiHelperWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: KimiHelperWidgetEntry

    var body: some View {
        Group {
            if family == .systemMedium {
                MediumQuotaView(snapshot: entry.snapshot)
            } else {
                SmallQuotaView(snapshot: entry.snapshot)
            }
        }
        .modifier(QuotaWidgetBackground(level: quotaLevel))
    }

    private var quotaLevel: WidgetQuotaLevel {
        WidgetQuotaLevel(percent: entry.snapshot?.windows.first?.remainingPercent)
    }
}

private struct SmallQuotaView: View {
    let snapshot: WidgetQuotaSnapshot?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetHeader(window: primary)
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 12) {
                QuotaRing(percent: primary?.remainingPercent, size: 54)
                VStack(alignment: .leading, spacing: 3) {
                    Text(primary.map { "\(Int($0.remainingPercent.rounded()))%" } ?? "—")
                        .font(.title3.bold())
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .allowsTightening(true)
                    Text(isChinese ? "剩余" : "remaining")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .layoutPriority(1)
            }
            Spacer(minLength: 0)
            ResetLine(window: primary)
            if let secondary = snapshot?.windows.dropFirst().first {
                SecondaryQuotaBar(window: secondary)
            }
        }
    }

    private var primary: WidgetQuotaWindow? { snapshot?.windows.first }
}

private struct MediumQuotaView: View {
    let snapshot: WidgetQuotaSnapshot?

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                WidgetHeader(window: primary)
                HStack(spacing: 10) {
                    QuotaRing(percent: primary?.remainingPercent, size: 60)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(primary.map { "\(Int($0.remainingPercent.rounded()))%" } ?? "—")
                            .font(.title2.bold())
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .allowsTightening(true)
                        Text(isChinese ? "剩余额度" : "remaining")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .layoutPriority(1)
                }
                ResetLine(window: primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider().opacity(0.45)

            VStack(alignment: .leading, spacing: 8) {
                if let secondary = snapshot?.windows.dropFirst().first {
                    SecondaryQuotaSection(window: secondary)
                } else {
                    Text(isChinese ? "额度会随 Kimi 自动刷新" : "Quota refreshes with Kimi")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                UpdatedLine(fetchedAt: snapshot?.fetchedAt)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var primary: WidgetQuotaWindow? { snapshot?.windows.first }
}

private struct WidgetHeader: View {
    let window: WidgetQuotaWindow?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: "moon.stars.fill")
                .font(.caption)
                .foregroundStyle(WidgetQuotaLevel(percent: window?.remainingPercent).color)
            Text(window?.name ?? "Kimi")
                .font(.caption.weight(.semibold))
            if let plan = window?.planType, !plan.isEmpty {
                Text(plan.uppercased())
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .baselineOffset(0.5)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct QuotaRing: View {
    let percent: Double?
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.09), lineWidth: 7)
            Circle()
                .trim(from: 0, to: max(0.018, min((percent ?? 0) / 100, 1)))
                .stroke(
                    WidgetQuotaLevel(percent: percent).color,
                    style: StrokeStyle(lineWidth: 7, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Circle()
                .fill(WidgetQuotaLevel(percent: percent).color.opacity(0.14))
                .frame(width: 16, height: 16)
            Circle()
                .fill(WidgetQuotaLevel(percent: percent).color)
                .frame(width: 6, height: 6)
        }
        .frame(width: size, height: size)
    }
}

private struct ResetLine: View {
    let window: WidgetQuotaWindow?

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "clock")
            if let reset = window?.resetsAt, reset > Date() {
                Text(resetDescription(until: reset))
            } else {
                Text(isChinese ? "等待重置时间" : "Reset time unavailable")
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.72)
    }

    private func resetDescription(until reset: Date) -> String {
        let totalMinutes = max(1, Int(reset.timeIntervalSinceNow / 60))
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60

        if isChinese {
            if days > 0 { return "\(days)天\(hours)小时后" }
            if hours > 0 { return "\(hours)小时\(minutes)分钟后" }
            return "\(minutes)分钟后"
        }
        if days > 0 { return "in \(days)d \(hours)h" }
        if hours > 0 { return "in \(hours)h \(minutes)m" }
        return "in \(minutes)m"
    }
}

private struct UpdatedLine: View {
    let fetchedAt: Date?

    var body: some View {
        Label {
            Text(label)
        } icon: {
            Image(systemName: "arrow.clockwise")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.72)
    }

    private var label: String {
        guard let fetchedAt else { return isChinese ? "尚未更新" : "Not updated yet" }
        let formatter = DateFormatter()
        formatter.locale = isChinese ? Locale(identifier: "zh_CN") : Locale(identifier: "en_US")
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        let time = formatter.string(from: fetchedAt)
        return isChinese ? "更新于 \(time)" : "Updated \(time)"
    }
}

private func quotaDurationLabel(_ minutes: Int?) -> String {
    guard let minutes else {
        return isChinese ? "当前周期" : "Current window"
    }
    if minutes % 10080 == 0 {
        let weeks = minutes / 10080
        return isChinese ? "\(weeks) 周" : "\(weeks)w window"
    }
    if minutes % 1440 == 0 {
        let days = minutes / 1440
        return isChinese ? "\(days) 天" : "\(days)d window"
    }
    let hours = max(1, minutes / 60)
    return isChinese ? "\(hours) 小时" : "\(hours)h window"
}

private struct QuotaBar: View {
    let percent: Double
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule()
                    .fill(WidgetQuotaLevel(percent: percent).color)
                    .frame(width: proxy.size.width * min(max(percent / 100, 0), 1))
            }
        }
        .frame(height: height)
    }
}

private struct SecondaryQuotaSection: View {
    let window: WidgetQuotaWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(quotaDurationLabel(window.windowDurationMins))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Text("\(Int(window.remainingPercent.rounded()))%")
                    .font(.title3.bold())
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .allowsTightening(true)
            }
            QuotaBar(percent: window.remainingPercent)
            if let reset = window.resetsAt, reset > Date() {
                HStack(spacing: 5) {
                    Image(systemName: "clock")
                    Text(resetDescription(until: reset))
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            }
        }
    }

    private func resetDescription(until reset: Date) -> String {
        let totalMinutes = max(1, Int(reset.timeIntervalSinceNow / 60))
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60

        if isChinese {
            if days > 0 { return "\(days)天\(hours)小时后重置" }
            if hours > 0 { return "\(hours)小时\(minutes)分钟后重置" }
            return "\(minutes)分钟后重置"
        }
        if days > 0 { return "resets in \(days)d \(hours)h" }
        if hours > 0 { return "resets in \(hours)h \(minutes)m" }
        return "resets in \(minutes)m"
    }
}

private struct SecondaryQuotaBar: View {
    let window: WidgetQuotaWindow

    var body: some View {
        HStack(spacing: 6) {
            Text(quotaDurationLabel(window.windowDurationMins))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize()
            QuotaBar(percent: window.remainingPercent, height: 3)
            Text("\(Int(window.remainingPercent.rounded()))%")
                .font(.caption2.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
        }
    }
}

private struct QuotaWidgetBackground: ViewModifier {
    let level: WidgetQuotaLevel

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.containerBackground(for: .widget) { background }
        } else {
            content
                .padding(16)
                .background(background)
        }
    }

    private var background: some View {
        LinearGradient(
            colors: [Color(nsColor: .windowBackgroundColor), level.color.opacity(0.18)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private enum WidgetQuotaLevel {
    case healthy
    case attention
    case critical
    case unavailable

    init(percent: Double?) {
        guard let percent else { self = .unavailable; return }
        if percent >= 50 { self = .healthy }
        else if percent >= 10 { self = .attention }
        else { self = .critical }
    }

    var color: Color {
        switch self {
        case .healthy: return Color(red: 0.13, green: 0.58, blue: 0.52)
        case .attention: return Color(red: 0.91, green: 0.57, blue: 0.15)
        case .critical: return Color(red: 0.91, green: 0.29, blue: 0.36)
        case .unavailable: return .secondary
        }
    }
}

private var isChinese: Bool {
    Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") == true
}

private extension WidgetQuotaSnapshot {
    static var preview: WidgetQuotaSnapshot {
        WidgetQuotaSnapshot(
            windows: [
                WidgetQuotaWindow(
                    id: "kimi-primary",
                    name: "Kimi",
                    planType: "Advanced",
                    remainingPercent: 87,
                    windowDurationMins: 300,
                    resetsAt: Date().addingTimeInterval(78 * 60)
                ),
                WidgetQuotaWindow(
                    id: "kimi-secondary",
                    name: "Kimi",
                    planType: "Advanced",
                    remainingPercent: 97,
                    windowDurationMins: 10080,
                    resetsAt: Date().addingTimeInterval(2 * 24 * 60 * 60)
                )
            ],
            resetCredits: 0,
            fetchedAt: Date()
        )
    }
}

struct KimiHelperQuotaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kimiHelperWidgetKind, provider: KimiHelperWidgetProvider()) { entry in
            KimiHelperWidgetView(entry: entry)
        }
        .configurationDisplayName("Kimi Quota Lite")
        .description("Kimi 5-hour and weekly remaining quota.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct KimiHelperWidgetBundle: WidgetBundle {
    var body: some Widget {
        KimiHelperQuotaWidget()
    }
}
