import SwiftUI
import WidgetKit

struct PulseEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    var isLocal = false
}

struct PulseProvider: TimelineProvider {
    func placeholder(in context: Context) -> PulseEntry {
        PulseEntry(date: .now, snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (PulseEntry) -> Void) {
        Task { completion(await entry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PulseEntry>) -> Void) {
        Task {
            let current = await entry()
            let next = current.date.addingTimeInterval(current.snapshot == nil ? 30 * 60 : 20 * 60)
            var entries = [current]
            if let snapshot = current.snapshot {
                let expires = snapshot.latest.date.addingTimeInterval(3_600)
                if expires > current.date {
                    entries.append(PulseEntry(date: expires, snapshot: snapshot, isLocal: current.isLocal))
                }
            }
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }

    private func entry() async -> PulseEntry {
        if let snapshot = WidgetSnapshotStore.shared()?.read() {
            return PulseEntry(date: .now, snapshot: snapshot)
        }
        let snapshot = await WidgetLocalSampler.shared.sample()
        return PulseEntry(date: .now, snapshot: snapshot, isLocal: snapshot != nil)
    }
}

@main
struct MacPulseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshotStore.kind, provider: PulseProvider()) { entry in
            PulseWidgetView(entry: entry)
                .widgetURL(WidgetSnapshotStore.dashboardURL)
        }
        .configurationDisplayName("MacPulse Pro")
        .description(Text(verbatim: Localization.text("Consultez le dernier relevé du CPU, de la mémoire et de l’activité de votre Mac.")))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct PulseWidgetView: View {
    let entry: PulseEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var sample: MetricSample? { entry.snapshot?.latest }

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemLarge ? 12 : 5) {
            Label("MacPulse Pro", systemImage: "waveform.path")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(palette(.mint))
                .widgetAccentable()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            switch family {
            case .systemSmall:
                Spacer(minLength: 0)
                rings(includeBattery: false)
                Spacer(minLength: 0)
            case .systemLarge:
                rings(includeBattery: true)
                capacity
                activity
                Divider()
                charts
            default:
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 7) {
                        rings(includeBattery: true)
                        charts
                    }
                    .frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 7) {
                        capacity
                        activity
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(family == .systemLarge ? 16 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) {
            Rectangle().fill(.regularMaterial)
        }
    }

    private func palette(_ color: Color) -> Color {
        renderingMode == .fullColor ? color : .primary
    }

    private func rings(includeBattery: Bool) -> some View {
        let diameter: CGFloat = family == .systemMedium ? 39 : 46
        return HStack(spacing: 0) {
            MetricRing(title: "CPU", symbol: "cpu", value: sample?.cpu, tint: palette(.mint), diameter: diameter)
                .frame(maxWidth: .infinity)
            MetricRing(title: "RAM", symbol: "memorychip", value: sample?.ram, tint: palette(.blue), diameter: diameter)
                .frame(maxWidth: .infinity)
            if includeBattery {
                MetricRing(title: "Batterie", symbol: "battery.75percent", value: sample?.battery,
                           tint: palette(.yellow), diameter: diameter)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var capacity: some View {
        VStack(spacing: 5) {
            MetricBar(title: "Swap utilisé", detail: swapDescription, value: sample?.swap, tint: palette(.purple))
            MetricBar(title: "Stockage", detail: MetricFormat.percent(sample?.storage), value: sample?.storage, tint: palette(.cyan))
        }
        .font(.system(size: 10))
    }

    private var swapDescription: String {
        if let used = sample?.swapUsed { return MetricFormat.gibibytes(used) }
        return MetricFormat.percent(sample?.swap)
    }

    private var activity: some View {
        VStack(spacing: 4) {
            rates("Disque", firstArrow: "↓", first: sample?.diskRead, secondArrow: "↑", second: sample?.diskWrite,
                  firstLabel: "Lecture", secondLabel: "Écriture", tint: .cyan)
            rates("Réseau", firstArrow: "↓", first: sample?.download, secondArrow: "↑", second: sample?.upload,
                  firstLabel: "Réception", secondLabel: "Envoi", tint: .teal)
        }
    }

    private func rates(_ title: String, firstArrow: String, first: Double?, secondArrow: String, second: Double?,
                       firstLabel: String, secondLabel: String, tint: Color) -> some View {
        let layout = family == .systemMedium ? AnyLayout(HStackLayout(spacing: 3)) :
            AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
        return layout {
            Text(verbatim: Localization.text(title)).fontWeight(.semibold).foregroundStyle(palette(tint))
            HStack(spacing: 5) {
                Text("\(firstArrow) \(MetricFormat.rate(first))")
                    .accessibilityLabel("\(Localization.text(firstLabel)) \(MetricFormat.rate(first))")
                Text("\(secondArrow) \(MetricFormat.rate(second))")
                    .accessibilityLabel("\(Localization.text(secondLabel)) \(MetricFormat.rate(second))")
            }.foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .monospacedDigit()
        .font(.system(size: 9))
        .lineLimit(1)
        .minimumScaleFactor(0.63)
    }

    private func history(title: String, tint: Color, value: KeyPath<MetricSample, Double?>) -> some View {
        let points = entry.snapshot?.history ?? []
        let start = entry.date.addingTimeInterval(-LocalWidgetHistoryStore.window)
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: Localization.text(title)).font(.caption2)
            HistoryChart(samples: entry.isLocal ? points.filter { $0.date >= start } : points,
                         lines: [.init(name: "Historique \(title)", tint: palette(tint), value: value)],
                         ceiling: 1, maximumGap: entry.isLocal ? 60 * 60 : nil,
                         showsSamplePoints: entry.isLocal, emptyMessage: entry.isLocal ? "En cours" : "—")
                .frame(height: family == .systemLarge ? 28 : 15)
                .widgetAccentable()
        }
        .frame(maxWidth: .infinity)
    }

    private var charts: some View {
        HStack(alignment: .top, spacing: family == .systemLarge ? 14 : 6) {
            history(title: "CPU", tint: .mint, value: \.cpu)
            history(title: "RAM", tint: .blue, value: \.ram)
        }
    }

    private var footer: some View {
        Group {
            if let snapshot = entry.snapshot {
                if snapshot.isStale(at: entry.date) {
                    let date = snapshot.latest.date
                    Text(Localization.format("Ancien · %@", date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))))
                        .accessibilityLabel(Localization.format("Dernier relevé ancien, %@", date.formatted()))
                } else {
                    let time = MetricFormat.time(snapshot.latest.date)
                    if family == .systemSmall {
                        Text(Localization.format(entry.isLocal ? "Local %@" : "Relevé %@", time))
                    } else {
                        Text(Localization.format(entry.isLocal ? "Local %@ · Historique 6 h max."
                                                 : "Relevé %@ · Historique 5 min", time))
                    }
                }
            } else {
                Text(verbatim: Localization.text("Aucun relevé"))
            }
        }
        .font(.system(size: 10, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
}
