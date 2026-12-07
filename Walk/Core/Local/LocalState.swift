#if DEBUG
import Foundation

// On-device copy of the server's data model (backend src/db/migrations.ts), DEBUG only.
// Stored as JSON in Application Support, excluded from backups (never iCloud).
//
// Decoding is tolerant: every field is `decodeIfPresent` with a default, so adding a field
// never makes an older `walk-local.json` unreadable. Encoding stays synthesized. Bump
// `LocalState.currentVersion` and migrate in `LocalBackend.loadState` when a change needs more
// than a default.

struct LocalState: Codable, Equatable {
    static let currentVersion = 1

    var version = LocalState.currentVersion
    var users: [LocalUser] = []
    /// token → user id
    var sessions: [String: String] = [:]
    /// user id → date → steps (real users only; bots are generated on the fly)
    var steps: [String: [String: Int]] = [:]
    /// user id → date → what was already paid for that day (idempotency)
    var dayAwards: [String: [String: LocalDayAward]] = [:]
    var ledger: [LocalLedgerEntry] = []
    var friendships: [LocalFriendship] = []
    /// Date the fake wolves were created; nil until seeded.
    var botsSeededOn: String?
}

struct LocalUser: Codable, Equatable {
    var id: String
    var username: String
    var friendCode: String
    var deviceId: String?
    var appleSub: String?
    var balance: Int
    var dailyGoal: Int
    var timezone: String
    var hideFromGlobal: Bool
    var isSuspicious: Bool
    var registrationDate: String
    var rewardProgress: Int
    var rewardLastDate: String?
    var exclusiveClaimed: Bool
    var friendBonusCount: Int
    var createdAt: String
    /// Acquisition order, like `ORDER BY acquired_at`.
    var inventory: [String]
    /// slot raw value → item id; generic over `Slot.allCases`.
    var equipped: [String: String]
    /// Non-nil for the deterministic fake wolves.
    var bot: LocalBot?

    var isBot: Bool { bot != nil }

    var equippedValue: Equipped {
        var e = Equipped.none
        for slot in Slot.allCases { e[slot] = equipped[slot.rawValue] }
        return e
    }

    var summary: UserSummary { UserSummary(id: id, username: username, equipped: equippedValue) }
}

struct LocalBot: Codable, Equatable {
    /// Typical full-day steps.
    var baseSteps: Int
    var seed: Int
}

struct LocalDayAward: Codable, Equatable {
    var stepCoins = 0
    var goalMet = false
    var goalBonus = 0
    var streakBonus = 0
    /// Debug «сбросить серию»: the day no longer counts towards the streak, but its goal bonus
    /// stays paid (so a re-sync can't pay it twice).
    var streakBroken = false
}

struct LocalLedgerEntry: Codable, Equatable {
    var userId: String
    var delta: Int
    var reason: String
    var ref: String?
    var at: String
}

struct LocalFriendship: Codable, Equatable {
    enum Status: String, Codable { case pending, accepted }
    var requesterId: String
    var addresseeId: String
    var status: Status

    func involves(_ a: String, _ b: String) -> Bool {
        (requesterId == a && addresseeId == b) || (requesterId == b && addresseeId == a)
    }

    func other(than id: String) -> String { requesterId == id ? addresseeId : requesterId }
}

// MARK: - Tolerant decoding

extension LocalState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Files written before the field existed are version 1.
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        users = try c.decodeIfPresent([LocalUser].self, forKey: .users) ?? []
        sessions = try c.decodeIfPresent([String: String].self, forKey: .sessions) ?? [:]
        steps = try c.decodeIfPresent([String: [String: Int]].self, forKey: .steps) ?? [:]
        dayAwards = try c.decodeIfPresent([String: [String: LocalDayAward]].self, forKey: .dayAwards) ?? [:]
        ledger = try c.decodeIfPresent([LocalLedgerEntry].self, forKey: .ledger) ?? []
        friendships = try c.decodeIfPresent([LocalFriendship].self, forKey: .friendships) ?? []
        botsSeededOn = try c.decodeIfPresent(String.self, forKey: .botsSeededOn)
    }
}

extension LocalUser {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let now = ISO8601DateFormatter().string(from: Date())
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString.lowercased()
        username = try c.decodeIfPresent(String.self, forKey: .username) ?? "wolf_\(id.prefix(6))"
        friendCode = try c.decodeIfPresent(String.self, forKey: .friendCode) ?? ""
        deviceId = try c.decodeIfPresent(String.self, forKey: .deviceId)
        appleSub = try c.decodeIfPresent(String.self, forKey: .appleSub)
        balance = try c.decodeIfPresent(Int.self, forKey: .balance) ?? 0
        dailyGoal = try c.decodeIfPresent(Int.self, forKey: .dailyGoal) ?? 6000
        timezone = try c.decodeIfPresent(String.self, forKey: .timezone) ?? TimeZone.current.identifier
        hideFromGlobal = try c.decodeIfPresent(Bool.self, forKey: .hideFromGlobal) ?? false
        isSuspicious = try c.decodeIfPresent(Bool.self, forKey: .isSuspicious) ?? false
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt) ?? now
        registrationDate = try c.decodeIfPresent(String.self, forKey: .registrationDate)
            ?? (LocalDates.isValid(String(createdAt.prefix(10))) ? String(createdAt.prefix(10)) : LocalDates.format(Date()))
        rewardProgress = try c.decodeIfPresent(Int.self, forKey: .rewardProgress) ?? 0
        rewardLastDate = try c.decodeIfPresent(String.self, forKey: .rewardLastDate)
        exclusiveClaimed = try c.decodeIfPresent(Bool.self, forKey: .exclusiveClaimed) ?? false
        friendBonusCount = try c.decodeIfPresent(Int.self, forKey: .friendBonusCount) ?? 0
        inventory = try c.decodeIfPresent([String].self, forKey: .inventory) ?? []
        equipped = try c.decodeIfPresent([String: String].self, forKey: .equipped) ?? [:]
        bot = try c.decodeIfPresent(LocalBot.self, forKey: .bot)
    }
}

extension LocalBot {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        baseSteps = try c.decodeIfPresent(Int.self, forKey: .baseSteps) ?? 6000
        seed = try c.decodeIfPresent(Int.self, forKey: .seed) ?? 0
    }
}

extension LocalDayAward {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stepCoins = try c.decodeIfPresent(Int.self, forKey: .stepCoins) ?? 0
        goalMet = try c.decodeIfPresent(Bool.self, forKey: .goalMet) ?? false
        goalBonus = try c.decodeIfPresent(Int.self, forKey: .goalBonus) ?? 0
        streakBonus = try c.decodeIfPresent(Int.self, forKey: .streakBonus) ?? 0
        streakBroken = try c.decodeIfPresent(Bool.self, forKey: .streakBroken) ?? false
    }
}

extension LocalLedgerEntry {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = try c.decodeIfPresent(String.self, forKey: .userId) ?? ""
        delta = try c.decodeIfPresent(Int.self, forKey: .delta) ?? 0
        reason = try c.decodeIfPresent(String.self, forKey: .reason) ?? "unknown"
        ref = try c.decodeIfPresent(String.self, forKey: .ref)
        at = try c.decodeIfPresent(String.self, forKey: .at) ?? ""
    }
}

extension LocalFriendship {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        requesterId = try c.decodeIfPresent(String.self, forKey: .requesterId) ?? ""
        addresseeId = try c.decodeIfPresent(String.self, forKey: .addresseeId) ?? ""
        // Unknown status strings fall back to pending instead of failing the whole file.
        let raw = try c.decodeIfPresent(String.self, forKey: .status)
        status = raw.flatMap(Status.init(rawValue:)) ?? .pending
    }
}

/// Calendar-date helpers over `YYYY-MM-DD`, mirroring backend `src/domain/dates.ts` (no time zones).
enum LocalDates {
    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    static func parse(_ s: String) -> Date? {
        let parts = s.split(separator: "-", omittingEmptySubsequences: false)
        guard s.count == 10, parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              let date = utc.date(from: DateComponents(year: y, month: m, day: d)) else { return nil }
        return format(date) == s ? date : nil
    }

    static func isValid(_ s: String) -> Bool { parse(s) != nil }

    static func format(_ date: Date) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func addDays(_ s: String, _ n: Int) -> String {
        guard let d = parse(s), let r = utc.date(byAdding: .day, value: n, to: d) else { return s }
        return format(r)
    }

    /// b - a in days.
    static func diffDays(_ a: String, _ b: String) -> Int {
        guard let da = parse(a), let db = parse(b) else { return 0 }
        return utc.dateComponents([.day], from: da, to: db).day ?? 0
    }

    /// ISO week (Monday..Sunday) containing `s`.
    static func isoWeek(_ s: String) -> (from: String, to: String) {
        guard let d = parse(s) else { return (s, s) }
        let weekday = utc.component(.weekday, from: d) // Sunday = 1
        let fromMonday = (weekday + 5) % 7
        let from = addDays(s, -fromMonday)
        return (from, addDays(from, 6))
    }

    static func monthRange(_ s: String) -> (from: String, to: String) {
        guard let d = parse(s) else { return (s, s) }
        let c = utc.dateComponents([.year, .month], from: d)
        let first = utc.date(from: c)!
        let last = utc.date(byAdding: DateComponents(month: 1, day: -1), to: first)!
        return (format(first), format(last))
    }

    /// Every date from `from` to `to` inclusive.
    static func days(from: String, to: String) -> [String] {
        let n = diffDays(from, to)
        guard n >= 0 else { return [] }
        return (0...n).map { addDays(from, $0) }
    }
}
#endif
