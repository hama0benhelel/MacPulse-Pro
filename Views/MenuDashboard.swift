import SwiftUI

struct MenuLabel: View {
    @ObservedObject var model: MonitorModel
    @ObservedObject var preferences: Preferences

    var body: some View {
        let cpu = "CPU \(MetricFormat.percent(model.reading?.sample.cpu))"
        let ram = "RAM \(MetricFormat.percent(model.reading?.sample.ram))"
        let values = [preferences.showMenuCPU ? cpu : nil, preferences.showMenuRAM ? ram : nil].compactMap { $0 }
        Label(values.isEmpty ? "MacPulse Pro" : values.joined(separator: "  "), systemImage: "waveform.path")
            .labelStyle(values.isEmpty ? AnyLabelStyle(IconOnlyLabelStyle()) : AnyLabelStyle(TitleOnlyLabelStyle()))
            .monospacedDigit()
    }
}

private struct AnyLabelStyle: LabelStyle {
    let render: (Configuration) -> AnyView
    init<S: LabelStyle>(_ style: S) {
        render = { AnyView(style.makeBody(configuration: $0)) }
    }
    func makeBody(configuration: Configuration) -> some View { render(configuration) }
}

struct MenuDashboard: View {
    let controller: AppController
    @ObservedObject var model: MonitorModel
    @ObservedObject var preferences: Preferences
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("MacPulse Pro").font(.headline)
            HStack(spacing: 18) {
                if preferences.visible.contains(.cpu) {
                    MetricRing(title: "CPU", symbol: "cpu", value: model.reading?.sample.cpu, tint: .mint)
                }
                if preferences.visible.contains(.memory) {
                    MetricRing(title: "RAM", symbol: "memorychip", value: model.reading?.sample.ram, tint: .blue)
                }
                if preferences.visible.contains(.energy) {
                    MetricRing(title: "Batterie", symbol: "battery.75percent", value: model.reading?.sample.battery, tint: .yellow)
                }
            }
            Divider()
            Button("Afficher ou masquer le tableau de bord", systemImage: "macwindow", action: controller.togglePanel)
            Button("Réglages", systemImage: "gearshape") {
                NSApp.activate()
                openSettings()
            }
            Button("Moniteur d’activité", systemImage: "waveform.path.ecg", action: controller.openActivityMonitor)
            Button("Quitter MacPulse Pro", systemImage: "power") { NSApp.terminate(nil) }
        }
        .buttonStyle(.borderless)
        .padding(16)
        .frame(width: 275, alignment: .leading)
        .onAppear { model.setMenuVisible(true, settings: preferences) }
        .onDisappear { model.setMenuVisible(false, settings: preferences) }
    }
}
