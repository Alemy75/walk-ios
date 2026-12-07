#if DEBUG
import Foundation

/// Mock steps editable per day from the debug menu. Follows the debug clock (`DayKey.now()`),
/// so «Следующий день» works with it. Past days without an override use the same
/// deterministic values as `MockStepsProvider`.
final class DebugStepsProvider: StepsProvider {
    static let byDateKey = "debug.mockSteps.byDate"

    var isAvailable: Bool { true }

    func requestAuthorization() async throws {}

    func dailySteps(days: Int) async throws -> [DaySteps] {
        (0..<days).reversed().map { back in
            let key = Self.dateKey(daysBack: back)
            return DaySteps(date: key, steps: Self.steps(for: key, isToday: back == 0))
        }
    }

    // MARK: Editing

    static func dateKey(daysBack: Int) -> String {
        let date = Calendar.current.date(byAdding: .day, value: -daysBack, to: DayKey.now()) ?? DayKey.now()
        return DayKey.string(for: date)
    }

    static func steps(for date: String, isToday: Bool) -> Int {
        if let v = overrides[date] { return v }
        if isToday { return UserDefaults.standard.object(forKey: MockStepsProvider.todayKey) as? Int ?? 3200 }
        let seed = date.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 100_003 }
        return 4000 + seed % 6000
    }

    static func set(_ steps: Int, for date: String) {
        var o = overrides
        o[date] = max(0, steps)
        // Keep the store small: only the last few weeks matter.
        if o.count > 60 { o = Dictionary(uniqueKeysWithValues: o.sorted { $0.key > $1.key }.prefix(30).map { ($0.key, $0.value) }) }
        UserDefaults.standard.set(o, forKey: byDateKey)
        if date == DayKey.today() { UserDefaults.standard.set(max(0, steps), forKey: MockStepsProvider.todayKey) }
    }

    private static var overrides: [String: Int] {
        UserDefaults.standard.dictionary(forKey: byDateKey) as? [String: Int] ?? [:]
    }
}
#endif
