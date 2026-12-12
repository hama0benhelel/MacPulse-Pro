import Foundation
import XCTest

final class MonitoringTests: XCTestCase {
    func testLocalHistoryPersistsAcrossStoreInstances() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = MetricSample(date: Date(timeIntervalSince1970: 1_000), cpu: 0.21, ram: 0.63, battery: 0.99)
        let second = MetricSample(date: first.date.addingTimeInterval(1_200), cpu: 0.39, ram: 0.76)
        try LocalWidgetHistoryStore(directory: folder).record(first)
        let duplicate = MetricSample(date: first.date.addingTimeInterval(5), cpu: 0.52)
        XCTAssertEqual(try LocalWidgetHistoryStore(directory: folder).record(duplicate).latest.date, first.date)
        let persisted = try LocalWidgetHistoryStore(directory: folder).record(second)
        XCTAssertEqual(persisted.history.map(\.date), [first.date, second.date])
        XCTAssertEqual(persisted.history.map(\.cpu), [0.21, 0.39])
        XCTAssertEqual(persisted.history.map(\.ram), [0.63, 0.76])
        XCTAssertNil(persisted.history.first?.battery)
        XCTAssertEqual(LocalWidgetHistoryStore(directory: folder).read()?.latest.date, second.date)
    }

    func testLocalHistoryPrunesExpiredAndExcessPointsAndKeepsMissingValues() {
        let date = Date(timeIntervalSince1970: 100_000)
        let latest = MetricSample(date: date, ram: 0.74)
        let prior = (1...60).reversed().map { MetricSample(date: date.addingTimeInterval(-Double($0) * 70), cpu: 0.25) }
        let tooOld = MetricSample(date: date.addingTimeInterval(-LocalWidgetHistoryStore.window - 1), cpu: 0.9)
        let history = LocalWidgetHistoryStore.history(from: [tooOld] + prior, adding: latest)
        XCTAssertEqual(history.count, LocalWidgetHistoryStore.capacity)
        XCTAssertEqual(history.first?.date, prior[13].date)
        XCTAssertNil(history.last?.cpu)
        XCTAssertEqual(history.last?.ram, 0.74)
        XCTAssertEqual(LocalWidgetHistoryStore.history(from: [tooOld], adding: latest).count, 1)
    }

    func testEconomyModeKeepsLiveCadenceOnVisibleSurfaces() {
        let cadence = MonitoringCadence(preferredInterval: 2, economyEnabled: true)
        XCTAssertEqual(cadence.interval(isVisible: true), 2)
        XCTAssertEqual(cadence.interval(isVisible: false), 10)
        XCTAssertEqual(cadence.capacityInterval, 10)
    }

    func testTurningOffEconomyModePreservesConfiguredInterval() {
        let cadence = MonitoringCadence(preferredInterval: 5, economyEnabled: false)
        XCTAssertEqual(cadence.interval(isVisible: true), 5)
        XCTAssertEqual(cadence.interval(isVisible: false), 5)
        XCTAssertEqual(cadence.capacityInterval, 0)
    }

    func testRAMUsageExcludesFreePagesAndReclaimableCache() {
        let page: UInt64 = 16_384
        XCTAssertEqual(MemoryAccounting.used(total: 524_288 * page, free: 8_051 * page,
                                             speculative: 4_119 * page,
                                             fileBacked: 59_936 * page, purgeable: 250 * page),
                       460_170 * page)
        XCTAssertEqual(MemoryAccounting.used(total: 10, free: 8, speculative: 0,
                                             fileBacked: 4, purgeable: 1), 0)
    }

    private func languageBundle(_ language: String) throws -> Bundle {
        let resources = Bundle(for: Self.self)
        let path = try XCTUnwrap(resources.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    func testEnglishAndFrenchLabels() throws {
        let french = try languageBundle("fr")
        let english = try languageBundle("en")
        XCTAssertEqual(Localization.text("Batterie", bundle: french), "Batterie")
        XCTAssertEqual(Localization.text("Batterie", bundle: english), "Battery")
        XCTAssertEqual(Localization.text("Local %@ · Historique 6 h max.", bundle: english), "Local %@ · Up to 6 h history")
    }

    func testGibibytesUseBinaryUnitsWithTwoDecimalPlaces() throws {
        let french = try languageBundle("fr")
        let english = try languageBundle("en")
        let fr = Locale(identifier: "fr_FR")
        let en = Locale(identifier: "en_US")
        XCTAssertEqual(MetricFormat.gibibytes(3_043_819_520, locale: fr, bundle: french), "2,83 Gio")
        XCTAssertEqual(MetricFormat.gibibytes(8_589_934_592, locale: en, bundle: english), "8.00 GiB")
        XCTAssertEqual(MetricFormat.gibibytes(0, locale: fr, bundle: french), "0,00 Gio")
        XCTAssertEqual(MetricFormat.gibibytes(nil), "—")
    }

    func testByteCountConvertsLargeUnsignedIntegersNumerically() throws {
        let english = try languageBundle("en")
        let french = try languageBundle("fr")
        let en = Locale(identifier: "en_US")
        let fr = Locale(identifier: "fr_FR")
        XCTAssertEqual(MetricFormat.byteCount(245_000_000_000, locale: en, bundle: english), "245 GB")
        XCTAssertEqual(MetricFormat.byteCount(0, locale: fr, bundle: french), "0 o")
        XCTAssertEqual(MetricFormat.byteCount(nil), "—")
    }

    func testRateAndCounterReset() {
        XCTAssertEqual(CounterMath.rate(previous: 60, current: 100, seconds: 2), 20)
        XCTAssertNil(CounterMath.rate(previous: 100, current: 60, seconds: 1))
        XCTAssertNil(CounterMath.rate(previous: 100, current: 100, seconds: 0))
    }

    func testProcessRateScalesMachTicksOnAppleSilicon() {
        let fraction = CounterMath.cpuFraction(previousTicks: 1_000_000, currentTicks: 8_200_000,
                                               seconds: 1, nanosecondsPerTick: 125.0 / 3.0)
        XCTAssertEqual(fraction ?? -1, 0.3, accuracy: 0.000_001)
        XCTAssertNil(CounterMath.cpuFraction(previousTicks: 2, currentTicks: 1,
                                             seconds: 1, nanosecondsPerTick: 125.0 / 3.0))
    }

    func testCPUUsesDeltasAndReportsIdle() {
        let previous = CPUCounters(user: 10, system: 5, idle: 10, nice: 0)
        let current = CPUCounters(user: 14, system: 8, idle: 22, nice: 1)
        let usage = current.usage(since: previous)
        XCTAssertEqual(usage?.user, 0.25)
        XCTAssertEqual(usage?.system, 0.15)
        XCTAssertEqual(usage?.idle, 0.60)
        XCTAssertEqual(usage?.busy, 0.40)
        XCTAssertNil(previous.usage(since: current))
        XCTAssertNil(previous.usage(since: previous))
    }

    func testHistoryBoundsAndTimeWindow() {
        let start = Date(timeIntervalSince1970: 1_000)
        var history = MetricHistory(capacity: 3)
        for index in 0..<5 {
            history.append(.init(date: start.addingTimeInterval(Double(index)), cpu: 0.3))
        }
        XCTAssertEqual(history.samples.count, 3)
        XCTAssertEqual(history.recent(seconds: 1, at: start.addingTimeInterval(4)).count, 2)
    }

    func testSnapshotStorageKeepsTimestampsAndMissingMetrics() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = WidgetSnapshotStore(directory: folder)
        XCTAssertNil(store.read())
        let date = Date(timeIntervalSince1970: 1_234)
        let snapshot = WidgetSnapshot(latest: .init(date: date, cpu: 0.42), history: [])
        try store.write(snapshot)
        XCTAssertEqual(store.read()?.latest.date, date)
        XCTAssertEqual(store.read()?.latest.cpu, 0.42)
        XCTAssertNil(store.read()?.latest.battery)
        XCTAssertTrue(snapshot.isStale(at: date.addingTimeInterval(3_601)))
    }
}
