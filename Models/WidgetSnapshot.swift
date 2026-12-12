import Foundation
import Darwin

struct WidgetSnapshot: Codable {
    let latest: MetricSample
    let history: [MetricSample]

    func isStale(at date: Date) -> Bool {
        date.timeIntervalSince(latest.date) >= 3_600
    }
}

struct WidgetSnapshotStore {
    static let kind = "MacPulseDesktop"
    static let dashboardURL = URL(string: "macpulsepro://dashboard")!

    let directory: URL

    static func shared() -> Self? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "MacPulseAppGroup") as? String,
              let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        else { return nil }
        return Self(directory: directory)
    }

    private var file: URL { directory.appendingPathComponent("monitoring-v1.json") }

    func read() -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    func write(_ snapshot: WidgetSnapshot) throws {
        try JSONEncoder().encode(snapshot).write(to: file, options: .atomic)
    }
}

struct LocalWidgetHistoryStore {
    static let window: TimeInterval = 6 * 60 * 60
    static let capacity = 48
    static let minimumInterval: TimeInterval = 60

    let directory: URL

    static func inWidgetContainer() -> Self? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            .map { Self(directory: $0.appendingPathComponent("MacPulsePro Widget", isDirectory: true)) }
    }

    private var store: WidgetSnapshotStore { WidgetSnapshotStore(directory: directory) }

    func read() -> WidgetSnapshot? { store.read() }

    @discardableResult
    func record(_ sample: MetricSample) throws -> WidgetSnapshot {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lock = directory.appendingPathComponent("history.lock")
        let descriptor = open(lock.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { flock(descriptor, LOCK_UN) }

        let previous = store.read()
        if let previous, abs(sample.date.timeIntervalSince(previous.latest.date)) < Self.minimumInterval {
            return previous
        }
        let snapshot = WidgetSnapshot(latest: sample, history: Self.history(from: previous?.history ?? [], adding: sample))
        try store.write(snapshot)
        return snapshot
    }

    static func history(from prior: [MetricSample], adding sample: MetricSample) -> [MetricSample] {
        let start = sample.date.addingTimeInterval(-window)
        var points = prior.filter { $0.date >= start && $0.date < sample.date }
        if sample.cpu != nil || sample.ram != nil {
            points.append(MetricSample(date: sample.date, cpu: sample.cpu, ram: sample.ram))
        }
        return Array(points.suffix(capacity))
    }
}
