import Foundation

/// Local calendar day as `YYYY-MM-DD` — the unit the backend counts steps in.
enum DayKey {
    static func string(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func today(calendar: Calendar = .current) -> String { string(for: Date(), calendar: calendar) }

    static var timezone: String { TimeZone.current.identifier }
}

enum Format {
    private static let grouped: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "\u{202F}" // narrow no-break space: 12 345
        f.maximumFractionDigits = 0
        return f
    }()

    static func number(_ n: Int) -> String { grouped.string(from: NSNumber(value: n)) ?? "\(n)" }

    /// Russian plural: plural(5, "шаг", "шага", "шагов") → "шагов".
    static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let n = abs(n)
        let mod100 = n % 100
        let mod10 = n % 10
        if (11...14).contains(mod100) { return many }
        if mod10 == 1 { return one }
        if (2...4).contains(mod10) { return few }
        return many
    }

    static func steps(_ n: Int) -> String { "\(number(n)) \(plural(n, "шаг", "шага", "шагов"))" }
    static func coins(_ n: Int) -> String { "\(number(n)) \(plural(n, "монета", "монеты", "монет"))" }
    static func days(_ n: Int) -> String { "\(n) \(plural(n, "день", "дня", "дней"))" }
}
