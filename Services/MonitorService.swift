import Foundation
import OSLog
import WidgetKit

struct MonitorReading {
    let sample: MetricSample
    let cpu: CPUUsage?
    let cores: [CPUUsage?]
    let memory: MemoryReading?
    let pressure: MemoryPressure?
    let swap: (used: UInt64, total: UInt64)?
    let storage: StorageReading?
    let battery: BatteryReading?
    let network: NetworkReading
    let cpuProcesses: [ProcessReading]
    let memoryProcesses: [ProcessReading]
    let history: [MetricSample]
}

actor MonitorService {
    private var cpu = CPUService()
    private var disk = TrafficRateService()
    private var network = TrafficRateService()
    private var processes = ProcessService()
    private var history = MetricHistory(capacity: 302)
    private var previousTime: Double?
    private var lastProcessTime: Double?
    private var lastCapacityTime: Double?
    private var storage: StorageReading?
    private var battery: BatteryReading?
    private var cpuProcesses: [ProcessReading] = []
    private var memoryProcesses: [ProcessReading] = []
    private var lastPublication: Double?
    private var didRequestWidgetReload = false
    private var sharedStore: WidgetSnapshotStore?
    private var loggedFailure = false

    func resetCounters() {
        cpu.reset()
        disk.reset()
        network.reset()
        resetProcessCounters()
        lastCapacityTime = nil
        previousTime = nil
    }

    private func resetProcessCounters() {
        processes.reset()
        lastProcessTime = nil
        cpuProcesses = []
        memoryProcesses = []
    }

    func read(includeProcesses: Bool, capacityInterval: TimeInterval) -> MonitorReading {
        let time = ProcessInfo.processInfo.systemUptime
        if let previousTime, time - previousTime > 15 {
            resetCounters()
        }
        previousTime = time
        let timestamp = Date()
        let processor = cpu.read()
        let memory = MemoryService.read()
        let swap = SwapService.read()
        if lastCapacityTime.map({ time - $0 >= capacityInterval }) ?? true {
            storage = StorageService.read()
            battery = BatteryService.read()
            lastCapacityTime = time
        }
        let net = NetworkService.read()
        let (download, upload) = network.read(net.counters, time: time)
        let (diskRead, diskWrite) = DiskService.readRates(using: &disk)
        if includeProcesses, lastProcessTime.map({ time - $0 >= 5 }) ?? true {
            let rows = processes.read(time: time)
            cpuProcesses = Array(rows.compactMap { row in row.cpu.map { (row, $0) } }
                .sorted { $0.1 > $1.1 }.prefix(5).map(\.0))
            memoryProcesses = Array(rows.sorted { $0.memory > $1.memory }.prefix(5))
            lastProcessTime = time
        } else if !includeProcesses, lastProcessTime != nil {
            resetProcessCounters()
        }
        let sample = MetricSample(date: timestamp, cpu: processor.total?.busy, ram: memory?.fraction,
                                  swap: swap.flatMap { $0.total > 0 ? Double($0.used) / Double($0.total) : nil },
                                  swapUsed: swap.map { Double($0.used) },
                                  storage: storage?.fraction, battery: battery?.fraction,
                                  diskRead: diskRead, diskWrite: diskWrite, download: download, upload: upload)
        history.append(sample)
        if sample.hasMetrics, lastPublication.map({ time - $0 >= 60 }) ?? (history.samples.count >= 2) {
            lastPublication = time
            publish(sample)
        }
        return .init(sample: sample, cpu: processor.total, cores: processor.cores,
                     memory: memory, pressure: MemoryService.pressure(), swap: swap, storage: storage,
                     battery: battery, network: net, cpuProcesses: cpuProcesses,
                     memoryProcesses: memoryProcesses, history: history.recent(seconds: 300, at: timestamp))
    }

    private func publish(_ sample: MetricSample) {
        defer {
            if !didRequestWidgetReload {
                WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotStore.kind)
                didRequestWidgetReload = true
            }
        }
        if sharedStore == nil { sharedStore = WidgetSnapshotStore.shared() }
        guard let store = sharedStore else { return }
        let recent = history.recent(seconds: 300, at: sample.date)
        let stride = max(1, (recent.count + 47) / 48)
        let compactHistory = recent.enumerated().compactMap { index, point in
            index % stride == 0 || index == recent.count - 1 ? point : nil
        }
        do {
            try store.write(.init(latest: sample, history: compactHistory))
        } catch {
            sharedStore = nil
            if !loggedFailure {
                Logger(subsystem: "com.macpulsepro.desktop", category: "Widget").error("Conteneur widget indisponible : \(error.localizedDescription)")
                loggedFailure = true
            }
        }
    }
}
