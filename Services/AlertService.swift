import Foundation
import UserNotifications

@MainActor
final class AlertService {
    private var cpuStarted: Double?
    private var lastSent: [String: Double] = [:]

    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func evaluate(_ reading: MonitorReading, settings: Preferences) {
        guard settings.alerts else {
            cpuStarted = nil
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        if let cpu = reading.sample.cpu, cpu * 100 >= settings.cpuThreshold {
            if let started = cpuStarted {
                if now - started >= 30 {
                    notify("cpu", "Utilisation du CPU élevée", "Le seuil CPU est dépassé depuis 30 secondes.", at: now)
                }
            } else {
                cpuStarted = now
            }
        } else {
            cpuStarted = nil
        }
        if reading.pressure == .warning || reading.pressure == .critical {
            notify("memory", "Pression mémoire élevée", "Vérifiez les processus qui utilisent le plus de mémoire.", at: now)
        }
        if let storage = reading.sample.storage, (1 - storage) * 100 <= settings.storageThreshold {
            notify("storage", "Espace disque faible", "L’espace disponible est sous votre seuil.", at: now)
        }
        if let battery = reading.battery, battery.source == "Batterie",
           let charge = battery.fraction, charge * 100 <= settings.batteryThreshold {
            notify("battery", "Batterie faible", "Branchez votre Mac au secteur.", at: now)
        }
    }

    func resetSustainedCPU() { cpuStarted = nil }

    private func notify(_ id: String, _ title: String, _ body: String, at time: Double) {
        guard lastSent[id].map({ time - $0 >= 1_800 }) ?? true else { return }
        lastSent[id] = time
        let content = UNMutableNotificationContent()
        content.title = Localization.text(title)
        content.body = Localization.text(body)
        content.sound = .default
        UNUserNotificationCenter.current().add(.init(identifier: id, content: content, trigger: nil))
    }
}
