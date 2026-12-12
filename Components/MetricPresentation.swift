import SwiftUI
import Charts
import WidgetKit

enum Localization {
    static func text(_ key: String, bundle: Bundle = .main) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: .autoupdatingCurrent, arguments: arguments)
    }
}

enum MetricFormat {
    static let missing = "—"

    static func percent(_ value: Double?) -> String {
        value.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? missing
    }

    static func bytes(_ value: Double?, locale: Locale = .autoupdatingCurrent, bundle: Bundle = .main) -> String {
        guard let value else { return missing }
        let units = ["o", "Ko", "Mo", "Go", "To"]
        var amount = value
        var index = 0
        while amount >= 1_000, index < units.count - 1 {
            amount /= 1_000
            index += 1
        }
        let digits = index == 0 || amount >= 10 ? 0 : 1
        return "\(amount.formatted(.number.precision(.fractionLength(digits)).locale(locale))) \(Localization.text(units[index], bundle: bundle))"
    }

    static func rate(_ value: Double?) -> String {
        guard let value else { return missing }
        return "\(bytes(value))/s"
    }

    static func byteCount(_ value: UInt64?, locale: Locale = .autoupdatingCurrent, bundle: Bundle = .main) -> String {
        bytes(value.map { Double($0) }, locale: locale, bundle: bundle)
    }

    static func gibibytes(_ bytes: Double?, locale: Locale = .autoupdatingCurrent, bundle: Bundle = .main) -> String {
        guard let bytes else { return missing }
        let value = bytes / MemoryAccounting.bytesPerGibibyte
        return "\(value.formatted(.number.precision(.fractionLength(2)).locale(locale))) \(Localization.text("Gio", bundle: bundle))"
    }

    static func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle().hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
            .second(.twoDigits))
    }
}

struct MetricRing: View {
    let title: String
    let symbol: String
    let value: Double?
    let tint: Color
    var diameter: CGFloat = 46

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().strokeBorder(.primary.opacity(0.12), lineWidth: 3)
                if let value {
                    Circle()
                        .inset(by: 1.5)
                        .trim(from: 0, to: min(1, max(0, value)))
                        .stroke(tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .widgetAccentable()
                }
                VStack(spacing: 1) {
                    Image(systemName: symbol).font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(tint)
                    Text(MetricFormat.percent(value))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.68)
                        .lineLimit(1)
                }
                .padding(4)
            }
            .frame(width: diameter, height: diameter)
            Text(verbatim: Localization.text(title)).font(.system(size: 10, weight: .medium)).lineLimit(1)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Localization.text(title))
        .accessibilityValue(value == nil ? Localization.text("Indisponible") : MetricFormat.percent(value))
    }
}

struct MetricBar: View {
    let title: String
    let detail: String
    let value: Double?
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: Localization.text(title)).fontWeight(.medium)
                Spacer(minLength: 3)
                Text(detail).monospacedDigit().foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            GeometryReader { geometry in
                Capsule().fill(.primary.opacity(0.10)).overlay(alignment: .leading) {
                    if let value, value > 0 {
                        Capsule()
                            .fill(tint)
                            .frame(width: geometry.size.width * min(value, 1))
                            .widgetAccentable()
                    }
                }
            }
            .frame(height: 3)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

struct HistoryLine: Identifiable {
    let name: String
    let tint: Color
    let value: KeyPath<MetricSample, Double?>
    var id: String { name }
}

struct HistoryChart: View {
    let samples: [MetricSample]
    let lines: [HistoryLine]
    var ceiling: Double? = nil
    var maximumGap: TimeInterval? = nil
    var showsSamplePoints = false
    var emptyMessage = "Historique indisponible"

    private struct ChartPoint: Identifiable {
        let date: Date
        let value: Double
        let series: String
        var id: Date { date }
    }

    private func points(for line: HistoryLine) -> [ChartPoint] {
        var segment = 0
        var previousDate: Date?
        return samples.compactMap { sample in
            guard let value = sample[keyPath: line.value] else {
                segment += 1
                previousDate = nil
                return nil
            }
            if let previousDate, let maximumGap, sample.date.timeIntervalSince(previousDate) > maximumGap {
                segment += 1
            }
            previousDate = sample.date
            return ChartPoint(date: sample.date, value: value, series: "\(line.name)-\(segment)")
        }
    }

    var body: some View {
        if samples.count < 2 || !lines.contains(where: { line in
            samples.lazy.filter { $0[keyPath: line.value] != nil }.prefix(2).count == 2
        }) {
            Text(verbatim: Localization.text(emptyMessage)).font(.caption2).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let maxValue = ceiling ?? max(1, lines.flatMap { line in
                samples.compactMap { $0[keyPath: line.value] }
            }.max() ?? 1)
            let time = Localization.text("Heure")
            let series = Localization.text("Série")
            Chart {
                ForEach(lines) { line in
                    let seriesPoints = points(for: line)
                    let name = Localization.text(line.name)
                    if #available(macOS 15.0, *) {
                        LinePlot(seriesPoints, x: .value(time, \.date),
                                 y: .value(name, \.value), series: .value(series, \.series))
                            .foregroundStyle(line.tint)
                            .lineStyle(.init(lineWidth: 1.5, lineCap: .round))
                        if showsSamplePoints {
                            PointPlot(seriesPoints, x: .value(time, \.date), y: .value(name, \.value))
                                .foregroundStyle(line.tint)
                                .symbolSize(8)
                        }
                    } else {
                        ForEach(seriesPoints) { point in
                            LineMark(x: .value(time, point.date), y: .value(name, point.value),
                                     series: .value(series, point.series))
                                .foregroundStyle(line.tint)
                                .lineStyle(.init(lineWidth: 1.5, lineCap: .round))
                            if showsSamplePoints {
                                PointMark(x: .value(time, point.date), y: .value(name, point.value))
                                    .foregroundStyle(line.tint)
                                    .symbolSize(8)
                            }
                        }
                    }
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .chartYScale(domain: 0...maxValue)
            .accessibilityLabel(lines.map { Localization.text($0.name) }.joined(separator: ", "))
        }
    }
}
