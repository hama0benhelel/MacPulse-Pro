import Foundation

enum MetricSection: String, CaseIterable, Identifiable {
    case cpu = "CPU"
    case memory = "Mémoire"
    case swap = "Swap"
    case storage = "Stockage"
    case energy = "Batterie"
    case disk = "Disque"
    case network = "Réseau"
    case processes = "Processus"

    var id: Self { self }
}

enum Theme: String, CaseIterable, Identifiable {
    case system = "Système"
    case light = "Clair"
    case dark = "Sombre"

    var id: Self { self }
}

@MainActor
final class Preferences: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var interval = 2 { didSet { defaults.set(interval, forKey: "interval") } }
    @Published var economyEnabled = true { didSet { defaults.set(economyEnabled, forKey: "economyEnabled") } }
    @Published var alwaysOnTop = false { didSet { defaults.set(alwaysOnTop, forKey: "alwaysOnTop") } }
    @Published var opacity = 0.96 { didSet { defaults.set(opacity, forKey: "opacity") } }
    @Published var expanded = false { didSet { defaults.set(expanded, forKey: "expanded") } }
    @Published var theme = Theme.system { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    @Published var historySeconds = 60 { didSet { defaults.set(historySeconds, forKey: "historySeconds") } }
    @Published var showMenuCPU = true { didSet { defaults.set(showMenuCPU, forKey: "showMenuCPU") } }
    @Published var showMenuRAM = true { didSet { defaults.set(showMenuRAM, forKey: "showMenuRAM") } }
    @Published var visible = Set(MetricSection.allCases) {
        didSet { defaults.set(visible.map(\.rawValue), forKey: "visible") }
    }
    @Published var alerts = false { didSet { defaults.set(alerts, forKey: "alerts") } }
    @Published var cpuThreshold = 90.0 { didSet { defaults.set(cpuThreshold, forKey: "cpuThreshold") } }
    @Published var batteryThreshold = 15.0 { didSet { defaults.set(batteryThreshold, forKey: "batteryThreshold") } }
    @Published var storageThreshold = 10.0 { didSet { defaults.set(storageThreshold, forKey: "storageThreshold") } }

    init() {
        defaults.register(defaults: [
            "interval": 2, "economyEnabled": true, "opacity": 0.96, "historySeconds": 60,
            "showMenuCPU": true, "showMenuRAM": true, "cpuThreshold": 90.0,
            "batteryThreshold": 15.0, "storageThreshold": 10.0
        ])
        interval = [1, 2, 5].contains(defaults.integer(forKey: "interval")) ? defaults.integer(forKey: "interval") : 2
        economyEnabled = defaults.bool(forKey: "economyEnabled")
        alwaysOnTop = defaults.bool(forKey: "alwaysOnTop")
        opacity = defaults.double(forKey: "opacity")
        expanded = defaults.bool(forKey: "expanded")
        theme = Theme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .system
        historySeconds = defaults.integer(forKey: "historySeconds") == 300 ? 300 : 60
        showMenuCPU = defaults.bool(forKey: "showMenuCPU")
        showMenuRAM = defaults.bool(forKey: "showMenuRAM")
        if let stored = defaults.stringArray(forKey: "visible") {
            visible = Set(stored.compactMap(MetricSection.init(rawValue:)))
        }
        alerts = defaults.bool(forKey: "alerts")
        cpuThreshold = defaults.double(forKey: "cpuThreshold")
        batteryThreshold = defaults.double(forKey: "batteryThreshold")
        storageThreshold = defaults.double(forKey: "storageThreshold")
    }
}
