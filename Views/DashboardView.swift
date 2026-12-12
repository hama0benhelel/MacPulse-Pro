import AppKit
import SwiftUI

struct DashboardView: View {
    @ObservedObject var model: MonitorModel
    @ObservedObject var preferences: Preferences

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 13) {
                    if let reading = model.reading {
                        summary(reading)
                        if preferences.expanded { details(reading) }
                    } else {
                        ProgressView("Relevé des mesures…")
                            .frame(maxWidth: .infinity, minHeight: 130)
                    }
                }
                .padding(.vertical, 2)
            }
            .defaultScrollAnchor(.top)
            if let date = model.reading?.sample.date {
                Text(Localization.format("Relevé à %@", MetricFormat.time(date)))
                    .font(.caption2).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .padding(.horizontal, 17)
        .padding(.top, 32)
        .padding(.bottom, 12)
        .background(.regularMaterial)
    }

    private var header: some View {
        HStack {
            Image(systemName: "waveform.path")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.mint)
                .accessibilityHidden(true)
            Text("MacPulse Pro").font(.system(.title2, design: .rounded, weight: .semibold))
            Spacer()
            Button {
                preferences.expanded.toggle()
            } label: {
                Image(systemName: preferences.expanded ? "rectangle.compress.vertical" : "rectangle.expand.vertical")
            }
            .help(Localization.text(preferences.expanded ? "Vue compacte" : "Vue détaillée"))
            .accessibilityLabel(Localization.text(preferences.expanded ? "Vue compacte" : "Vue détaillée"))
        }
    }

    @ViewBuilder
    private func summary(_ reading: MonitorReading) -> some View {
        let sample = reading.sample
        if preferences.visible.contains(.cpu) || preferences.visible.contains(.memory) || preferences.visible.contains(.energy) {
            HStack(spacing: 19) {
                if preferences.visible.contains(.cpu) {
                    MetricRing(title: "CPU", symbol: "cpu", value: sample.cpu, tint: .mint)
                }
                if preferences.visible.contains(.memory) {
                    MetricRing(title: "RAM", symbol: "memorychip", value: sample.ram, tint: .blue)
                }
                if preferences.visible.contains(.energy) {
                    MetricRing(title: "Batterie", symbol: "battery.75percent", value: sample.battery, tint: .yellow)
                }
            }
            .frame(maxWidth: .infinity)
        }
        VStack(spacing: 8) {
            if preferences.visible.contains(.swap) {
                MetricBar(title: "Swap utilisé / alloué",
                          detail: binaryCapacity(reading.swap?.used, reading.swap?.total),
                          value: sample.swap, tint: .purple)
                    .help("1 Gio = 1 073 741 824 octets")
            }
            if preferences.visible.contains(.storage) {
                MetricBar(title: "Stockage", detail: capacity(reading.storage?.used, reading.storage?.total),
                          value: sample.storage, tint: .cyan)
            }
        }
        .font(.caption)
        if preferences.visible.contains(.disk) {
            rates("Disque", icon: "internaldrive", firstLabel: "Lecture", first: sample.diskRead,
                  secondLabel: "Écriture", second: sample.diskWrite, tint: .cyan)
        }
        if preferences.visible.contains(.network) {
            rates("Réseau", icon: "network", firstLabel: "Réception", first: sample.download,
                  secondLabel: "Envoi", second: sample.upload, tint: .teal)
        }
        if preferences.visible.isEmpty {
            Text("Activez des mesures dans les réglages.").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func details(_ reading: MonitorReading) -> some View {
        Divider()
        Picker("Durée de l’historique", selection: $preferences.historySeconds) {
            Text("60 secondes").tag(60)
            Text("5 minutes").tag(300)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityLabel("Durée de l’historique")

        let cutoff = reading.sample.date.addingTimeInterval(-Double(preferences.historySeconds))
        let points = reading.history.filter { $0.date >= cutoff }
        if preferences.visible.contains(.cpu) {
            chart("Processeur", samples: points, lines: [.init(name: "CPU", tint: .mint, value: \.cpu)], ceiling: 1)
            row("Utilisateur · Système · Repos", [reading.cpu?.user, reading.cpu?.system, reading.cpu?.idle]
                .map(MetricFormat.percent).joined(separator: " · "))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 65))], alignment: .leading, spacing: 6) {
                ForEach(Array(reading.cores.enumerated()), id: \.offset) { index, usage in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Localization.format("Cœur %lld", Int64(index + 1))).foregroundStyle(.secondary)
                        Text(MetricFormat.percent(usage?.busy)).monospacedDigit()
                    }.font(.caption2)
                }
            }
        }
        if preferences.visible.contains(.memory) {
            chart("Mémoire", samples: points, lines: [.init(name: "RAM", tint: .blue, value: \.ram)], ceiling: 1)
            row("Utilisée / physique", binaryCapacity(reading.memory?.used, reading.memory?.total))
            row("Disponible (estimée)", MetricFormat.gibibytes(reading.memory.map { Double($0.available) }))
            row("Câblée", MetricFormat.gibibytes(reading.memory.map { Double($0.wired) }))
            row("Compressée", MetricFormat.gibibytes(reading.memory.map { Double($0.compressed) }))
            row("Pression mémoire", reading.pressure.map { Localization.text($0.rawValue) } ?? MetricFormat.missing,
                tint: reading.pressure == .critical ? .red : reading.pressure == .warning ? .orange : .secondary)
        }
        if preferences.visible.contains(.swap) {
            chart("Swap utilisé (Gio)", samples: points,
                  lines: [.init(name: "Swap (Gio)", tint: .purple, value: \.swapUsedGiB)])
        }
        if preferences.visible.contains(.storage) {
            row("Stockage disponible", MetricFormat.byteCount(reading.storage?.available))
        }
        if preferences.visible.contains(.energy) {
            row("Alimentation", reading.battery?.source.map { Localization.text($0) } ?? MetricFormat.missing)
            row("État", reading.battery?.charging.map { Localization.text($0 ? "En charge" : "Hors charge") } ?? MetricFormat.missing)
            row("Temps estimé", reading.battery?.minutes.map { Localization.format("%lld h %lld min", Int64($0 / 60), Int64($0 % 60)) } ?? MetricFormat.missing)
            row("Puissance de la batterie", Localization.text("Indisponible"))
        }
        if preferences.visible.contains(.disk) {
            chart("Activité du disque", samples: points, lines: [
                .init(name: "Lecture", tint: .cyan, value: \.diskRead),
                .init(name: "Écriture", tint: .blue, value: \.diskWrite)
            ])
        }
        if preferences.visible.contains(.network) {
            chart("Trafic réseau", samples: points, lines: [
                .init(name: "Réception", tint: .teal, value: \.download),
                .init(name: "Envoi", tint: .mint, value: \.upload)
            ])
            row("Interface principale", reading.network.interface ?? MetricFormat.missing)
            row("Adresses IP", reading.network.addresses.isEmpty ? MetricFormat.missing : reading.network.addresses.joined(separator: "\n"))
        }
        if preferences.visible.contains(.processes) {
            if #available(macOS 15.0, *) {
                processLists(reading)
                    .onScrollVisibilityChange(threshold: 0.01) { visible in
                        model.setProcessListVisible(visible, settings: preferences)
                    }
                    .onDisappear { model.setProcessListVisible(false, settings: preferences) }
            } else {
                processLists(reading)
                    .onAppear { model.setProcessListVisible(true, settings: preferences) }
                    .onDisappear { model.setProcessListVisible(false, settings: preferences) }
            }
        }
    }

    private func processLists(_ reading: MonitorReading) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            processList("Processus · CPU", rows: reading.cpuProcesses) { MetricFormat.percent($0.cpu) }
            processList("Processus · RAM", rows: reading.memoryProcesses) { MetricFormat.byteCount($0.memory) }
        }
    }

    private func rates(_ title: String, icon: String, firstLabel: String, first: Double?, secondLabel: String,
                       second: Double?, tint: Color) -> some View {
        HStack(spacing: 9) {
            Label(LocalizedStringKey(title), systemImage: icon).foregroundStyle(tint)
            Spacer(minLength: 0)
            Text("↓ \(MetricFormat.rate(first))").accessibilityLabel("\(Localization.text(firstLabel)), \(MetricFormat.rate(first))")
            Text("↑ \(MetricFormat.rate(second))").accessibilityLabel("\(Localization.text(secondLabel)), \(MetricFormat.rate(second))")
        }
        .font(.caption)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .monospacedDigit()
    }

    private func chart(_ title: String, samples: [MetricSample], lines: [HistoryLine], ceiling: Double? = nil) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(LocalizedStringKey(title)).font(.headline)
            if lines.count > 1 {
                HStack {
                    ForEach(lines) { line in
                        Label(LocalizedStringKey(line.name), systemImage: "minus").foregroundStyle(line.tint)
                    }
                }.font(.caption2)
            }
            HistoryChart(samples: samples, lines: lines, ceiling: ceiling).frame(height: 44)
        }
    }

    private func row(_ name: String, _ value: String, tint: Color = .secondary) -> some View {
        LabeledContent(LocalizedStringKey(name)) {
            Text(value).foregroundStyle(tint).multilineTextAlignment(.trailing).monospacedDigit()
        }.font(.caption)
    }

    private func processList(_ title: String, rows: [ProcessReading],
                             value: @escaping (ProcessReading) -> String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(LocalizedStringKey(title)).font(.headline)
            if rows.isEmpty { Text("Mesures indisponibles").font(.caption).foregroundStyle(.secondary) }
            ForEach(rows) { process in
                HStack {
                    if let icon = NSRunningApplication(processIdentifier: process.id)?.icon {
                        Image(nsImage: icon).resizable().frame(width: 15, height: 15).accessibilityHidden(true)
                    }
                    Text(process.name).lineLimit(1)
                    Spacer()
                    Text(value(process)).foregroundStyle(.secondary).monospacedDigit()
                }.font(.caption)
            }
        }
    }

    private func capacity(_ used: UInt64?, _ total: UInt64?) -> String {
        guard let used, let total else { return MetricFormat.missing }
        return "\(MetricFormat.byteCount(used)) / \(MetricFormat.byteCount(total))"
    }

    private func binaryCapacity(_ used: UInt64?, _ total: UInt64?) -> String {
        guard let used, let total else { return MetricFormat.missing }
        return "\(MetricFormat.gibibytes(Double(used))) / \(MetricFormat.gibibytes(Double(total)))"
    }
}
