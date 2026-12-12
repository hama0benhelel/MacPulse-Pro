import Foundation
import OSLog

/// Called by WidgetKit when no shared snapshot is available. Each rate uses two
/// real readings from this invocation, so it doesn't depend on the last launch.
actor WidgetLocalSampler {
    static let shared = WidgetLocalSampler()

    private let store = LocalWidgetHistoryStore.inWidgetContainer()
    private var latest: WidgetSnapshot?
    private var inFlight: Task<WidgetSnapshot?, Never>?

    func sample() async -> WidgetSnapshot? {
        if let inFlight { return await inFlight.value }
        if latest == nil { latest = store?.read() }
        if let latest {
            let age = Date().timeIntervalSince(latest.latest.date)
            if age >= 0, age < LocalWidgetHistoryStore.minimumInterval { return latest }
        }

        let task = Task {
            guard let sample = await Self.collect() else { return self.latest }
            return self.record(sample)
        }
        inFlight = task
        let result = await task.value
        inFlight = nil
        if let result { latest = result }
        return result ?? latest
    }

    private func record(_ sample: MetricSample) -> WidgetSnapshot {
        let logger = Logger(subsystem: "com.macpulsepro.desktop.widget", category: "History")
        if let store {
            do {
                let snapshot = try store.record(sample)
                logger.notice("Historique local : \(snapshot.history.count, privacy: .public) relevés enregistrés")
                return snapshot
            } catch {
                logger.error("Enregistrement de l’historique local impossible : \(error.localizedDescription)")
            }
        }
        return WidgetSnapshot(latest: sample, history: LocalWidgetHistoryStore.history(from: latest?.history ?? [], adding: sample))
    }

    private static func collect() async -> MetricSample? {
        var cpu = CPUService()
        var disk = TrafficRateService()
        var network = TrafficRateService()

        let baseTime = ProcessInfo.processInfo.systemUptime
        _ = cpu.read()
        _ = DiskService.readRates(using: &disk)
        _ = network.read(NetworkService.read().counters, time: baseTime)
        do {
            try await Task.sleep(for: .milliseconds(650))
        } catch {
            return nil
        }
        let time = ProcessInfo.processInfo.systemUptime
        let swap = SwapService.read()
        let (diskRead, diskWrite) = DiskService.readRates(using: &disk)
        let (download, upload) = network.read(NetworkService.read().counters, time: time)
        let sample = MetricSample(
            date: .now, cpu: cpu.read().total?.busy, ram: MemoryService.read()?.fraction,
            swap: swap.flatMap { $0.total > 0 ? Double($0.used) / Double($0.total) : nil },
            swapUsed: swap.map { Double($0.used) }, storage: StorageService.read()?.fraction,
            battery: BatteryService.read()?.fraction, diskRead: diskRead, diskWrite: diskWrite,
            download: download, upload: upload
        )
        guard sample.hasMetrics else { return nil }
        let count = [sample.cpu, sample.ram, sample.swapUsed, sample.storage, sample.battery,
                     sample.diskRead, sample.diskWrite, sample.download, sample.upload].compactMap { $0 }.count
        Logger(subsystem: "com.macpulsepro.desktop.widget", category: "Sampling")
            .notice("Relevé local disponible pour \(count, privacy: .public) mesures")
        return sample
    }
}
