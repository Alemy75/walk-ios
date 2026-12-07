import Foundation
import HealthKit

struct DaySteps: Codable, Equatable {
    let date: String
    let steps: Int
}

/// Source of daily step totals. HealthKit on device, mock in the simulator / previews / debug.
protocol StepsProvider: AnyObject {
    var isAvailable: Bool { get }
    func requestAuthorization() async throws
    /// Totals for the last `days` local days including today, oldest first.
    func dailySteps(days: Int) async throws -> [DaySteps]
    /// Calls `onChange` (on the main actor) when new step data arrives, also in background.
    /// HealthKit's background-delivery completion is signalled only after `onChange` returns,
    /// so the sync it triggers gets to finish before iOS suspends the app.
    /// Register at app launch (`application(_:didFinishLaunchingWithOptions:)`) for background delivery.
    func startObserving(onChange: @escaping @MainActor () async -> Void)
}

extension StepsProvider {
    /// Mock providers have nothing to observe.
    func startObserving(onChange: @escaping @MainActor () async -> Void) {}
}

// MARK: - HealthKit

final class HealthKitStepsProvider: StepsProvider {
    private let store = HKHealthStore()
    private let stepType = HKQuantityType(.stepCount)
    private var observer: HKObserverQuery?

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAuthorization() async throws {
        guard isAvailable else { return }
        try await store.requestAuthorization(toShare: [], read: [stepType])
    }

    func dailySteps(days: Int) async throws -> [DaySteps] {
        guard isAvailable else { return [] }
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: Date())
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: startOfToday)!
        let end = calendar.date(byAdding: .day, value: 1, to: startOfToday)!

        // Manually entered steps are not counted (anti-cheat, docs/02-risks-and-flaws.md).
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: start, end: end),
            NSPredicate(format: "metadata.%K != YES", HKMetadataKeyWasUserEntered),
        ])
        // Statistics with cumulativeSum de-duplicate iPhone + Apple Watch.
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: HKSamplePredicate.quantitySample(type: stepType, predicate: predicate),
            options: .cumulativeSum,
            anchorDate: startOfToday,
            intervalComponents: DateComponents(day: 1)
        )
        let collection = try await descriptor.result(for: store)
        var result: [DaySteps] = []
        collection.enumerateStatistics(from: start, to: end) { stats, _ in
            let count = stats.sumQuantity()?.doubleValue(for: .count()) ?? 0
            result.append(DaySteps(date: DayKey.string(for: stats.startDate), steps: Int(count)))
        }
        return result
    }

    func startObserving(onChange: @escaping @MainActor () async -> Void) {
        guard isAvailable, observer == nil else { return }
        let query = Self.makeObserver(type: stepType, onChange: onChange)
        observer = query
        store.execute(query)
        // Needs the HealthKit Background Delivery entitlement; harmless if missing.
        store.enableBackgroundDelivery(for: stepType, frequency: .hourly) { _, _ in }
    }

    private nonisolated static func makeObserver(type: HKQuantityType, onChange: @escaping @MainActor () async -> Void) -> HKObserverQuery {
        HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
            guard error == nil else { completion(); return }
            let done = CompletionBox(completion)
            Task { @MainActor in
                await onChange()
                done.call()
            }
        }
    }
}

// MARK: - Mock

/// Deterministic fake steps. Today's value is adjustable from the debug menu.
final class MockStepsProvider: StepsProvider {
    static let todayKey = "debug.mockTodaySteps"

    var isAvailable: Bool { true }

    func requestAuthorization() async throws {}

    func dailySteps(days: Int) async throws -> [DaySteps] {
        let calendar = Calendar.current
        let today = UserDefaults.standard.object(forKey: Self.todayKey) as? Int ?? 3200
        return (0..<days).reversed().map { back in
            let date = calendar.date(byAdding: .day, value: -back, to: Date())!
            let key = DayKey.string(for: date)
            let seed = key.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 100_003 }
            let steps = back == 0 ? today : 4000 + seed % 6000
            return DaySteps(date: key, steps: steps)
        }
    }
}

/// HealthKit's observer completion handler, carried to the main actor and called once the sync is done.
private nonisolated final class CompletionBox: @unchecked Sendable {
    private let completion: () -> Void
    init(_ completion: @escaping () -> Void) { self.completion = completion }
    func call() { completion() }
}
