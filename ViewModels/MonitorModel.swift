import AppKit
import Combine

@MainActor
final class MonitorModel: ObservableObject {
    @Published private(set) var reading: MonitorReading?

    private let monitor = MonitorService()
    let alerts = AlertService()
    private var task: Task<Void, Never>?
    private var wakeObserver: AnyCancellable?
    private var intervalObserver: AnyCancellable?
    private var panelVisible = false
    private var menuVisible = false
    private var processListVisible = false

    func start(settings: Preferences) {
        restart(settings: settings)
        intervalObserver = settings.$interval.combineLatest(settings.$economyEnabled).dropFirst().sink { [weak self] _ in
            Task { @MainActor [weak self] in self?.restart(settings: settings) }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    await self.monitor.resetCounters()
                    self.alerts.resetSustainedCPU()
                    self.restart(settings: settings)
                }
            }
    }

    func setPanelVisible(_ visible: Bool, settings: Preferences) {
        guard panelVisible != visible else { return }
        panelVisible = visible
        restart(settings: settings)
    }

    func setMenuVisible(_ visible: Bool, settings: Preferences) {
        guard menuVisible != visible else { return }
        menuVisible = visible
        if !panelVisible { restart(settings: settings) }
    }

    func setProcessListVisible(_ visible: Bool, settings: Preferences) {
        guard processListVisible != visible else { return }
        processListVisible = visible
        if visible && panelVisible { restart(settings: settings) }
    }

    private func restart(settings: Preferences) {
        task?.cancel()
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let cadence = MonitoringCadence(preferredInterval: settings.interval, economyEnabled: settings.economyEnabled)
                let isVisible = self.panelVisible || self.menuVisible
                let reading = await self.monitor.read(
                    includeProcesses: self.panelVisible && self.processListVisible &&
                        settings.expanded && settings.visible.contains(.processes),
                    capacityInterval: cadence.capacityInterval
                )
                guard !Task.isCancelled else { return }
                self.reading = reading
                self.alerts.evaluate(reading, settings: settings)
                try? await Task.sleep(for: .seconds(cadence.interval(isVisible: isVisible)),
                                      tolerance: isVisible ? .milliseconds(100) : .seconds(1))
            }
        }
    }
}
