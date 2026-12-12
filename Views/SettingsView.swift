import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    let alerts: AlertService
    @State private var loginEnabled = SMAppService.mainApp.status == .enabled
    @State private var loginMessage: String?
    @State private var alertMessage: String?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Form {
            Section("Général") {
                Picker("Actualisation du tableau de bord", selection: $preferences.interval) {
                    ForEach([1, 2, 5], id: \.self) { Text("\($0) s").tag($0) }
                }
                Toggle("Mode éco", isOn: $preferences.economyEnabled)
                    .help("Ralentit la collecte quand le panneau est masqué et espace les relevés de batterie et de stockage.")
                Toggle("Ouvrir à la connexion", isOn: $loginEnabled)
                    .onChange(of: loginEnabled) { _, enabled in
                        let status = SMAppService.mainApp.status
                        guard enabled ? status == .notRegistered : status == .enabled || status == .requiresApproval else { return }
                        do {
                            if enabled { try SMAppService.mainApp.register() }
                            else { try SMAppService.mainApp.unregister() }
                            loginMessage = SMAppService.mainApp.status == .requiresApproval ?
                                Localization.text("Autorisez MacPulse Pro dans Réglages Système → Général → Ouverture.") : nil
                        } catch {
                            loginMessage = error.localizedDescription
                            loginEnabled = status == .enabled || status == .requiresApproval
                        }
                    }
                if let loginMessage { Text(loginMessage).foregroundStyle(.secondary) }
                Toggle("Toujours au premier plan", isOn: $preferences.alwaysOnTop)
                Toggle("Vue détaillée", isOn: $preferences.expanded)
                Slider(value: $preferences.opacity, in: 0.7...1) { Text("Opacité du tableau de bord") }
                Picker("Apparence", selection: $preferences.theme) {
                    ForEach(Theme.allCases) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
                }
            }
            Section("Barre des menus") {
                Toggle("Afficher le CPU", isOn: $preferences.showMenuCPU)
                Toggle("Afficher la RAM", isOn: $preferences.showMenuRAM)
            }
            Section("Mesures du tableau de bord") {
                ForEach(MetricSection.allCases) { section in
                    Toggle(LocalizedStringKey(section.rawValue), isOn: Binding(
                        get: { preferences.visible.contains(section) },
                        set: { visible in
                            if visible { preferences.visible.insert(section) }
                            else { preferences.visible.remove(section) }
                        }
                    ))
                }
            }
            Section("Notifications") {
                Toggle("Activer les alertes", isOn: $preferences.alerts)
                    .onChange(of: preferences.alerts) { _, enabled in
                        alertMessage = nil
                        guard enabled else { return }
                        Task {
                            do {
                                if try await !alerts.requestAuthorization() {
                                    alertMessage = Localization.text("Autorisez les notifications dans Réglages Système.")
                                }
                            } catch {
                                alertMessage = Localization.text("Impossible de demander l’autorisation.")
                            }
                        }
                    }
                if preferences.alerts {
                    threshold("Seuil CPU", value: $preferences.cpuThreshold, range: 50...100)
                    threshold("Seuil de batterie", value: $preferences.batteryThreshold, range: 5...50)
                    threshold("Espace disponible minimal", value: $preferences.storageThreshold, range: 1...50)
                }
                if let alertMessage { Text(alertMessage).foregroundStyle(.secondary) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 590)
        .onChange(of: phase) { _, phase in
            if phase == .active {
                let status = SMAppService.mainApp.status
                loginEnabled = status == .enabled || status == .requiresApproval
            }
        }
    }

    private func threshold(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        LabeledContent(LocalizedStringKey(title)) {
            Slider(value: value, in: range, step: 1).frame(width: 100)
            Text(MetricFormat.percent(value.wrappedValue / 100)).monospacedDigit()
        }
    }
}
