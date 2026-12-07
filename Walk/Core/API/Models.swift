import Foundation

// Mirrors docs/api.md. Keep in sync with the backend contract.

/// Cosmetic slots. Only hats exist today; kept as an enum so the API shape can grow.
enum Slot: String, Codable, CaseIterable, Identifiable {
    case head
    var id: String { rawValue }

    var title: String {
        switch self {
        case .head: "Голова"
        }
    }
}

enum Rarity: String, Codable, CaseIterable {
    case common, rare, epic, legendary

    var title: String {
        switch self {
        case .common: "Обычный"
        case .rare: "Редкий"
        case .epic: "Эпический"
        case .legendary: "Легендарный"
        }
    }
}

/// Unknown keys in server JSON (e.g. legacy slots) are ignored by the synthesized decoder.
struct Equipped: Codable, Equatable, Hashable {
    var head: String?

    static let none = Equipped()

    subscript(slot: Slot) -> String? {
        get {
            switch slot {
            case .head: head
            }
        }
        set {
            switch slot {
            case .head: head = newValue
            }
        }
    }
}

struct Item: Codable, Identifiable, Hashable {
    let id: String
    let slot: Slot
    let name: String
    let rarity: Rarity
    let price: Int
    let exclusive: Bool
}

struct WolfThresholds: Codable, Equatable {
    var walk: Int
    var run: Int
    var sleepUntilHour: Int
}

struct EconomyConfig: Codable, Equatable {
    var stepsPerCoin: Int
    var maxStepCoinsPerDay: Int
    var goalBonus: Int
    var streakBonusCap: Int
    var signupBonus: Int
    var friendBonus: Int
    var friendBonusLimit: Int
}

struct AppConfig: Codable, Equatable {
    var wolfThresholds: WolfThresholds
    var economy: EconomyConfig
    var dailyGoalOptions: [Int]
    var items: [Item]

    func item(_ id: String?) -> Item? {
        guard let id else { return nil }
        return items.first { $0.id == id }
    }
}

extension AppConfig {
    private enum CodingKeys: String, CodingKey { case wolfThresholds, economy, dailyGoalOptions, items }

    /// Items with a slot this client doesn't know are skipped instead of failing the whole config.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        wolfThresholds = try c.decode(WolfThresholds.self, forKey: .wolfThresholds)
        economy = try c.decode(EconomyConfig.self, forKey: .economy)
        dailyGoalOptions = try c.decode([Int].self, forKey: .dailyGoalOptions)
        items = try c.decode([LossyItem].self, forKey: .items).compactMap(\.item)
    }

    private struct LossyItem: Decodable {
        let item: Item?
        init(from decoder: Decoder) throws { item = try? Item(from: decoder) }
    }
}

struct DailyRewardState: Codable, Equatable {
    var claimedInCycle: Int
    var claimedToday: Bool
    var rewards: [Int]
    var exclusiveItemId: String
    var exclusiveClaimed: Bool

    /// 0-based index of the day that the next claim will pay out.
    var nextIndex: Int { claimedInCycle >= rewards.count ? 0 : claimedInCycle }
    var canClaim: Bool { !claimedToday }
}

struct Me: Codable, Equatable {
    var id: String
    var username: String
    var friendCode: String
    var balance: Int
    var dailyGoal: Int
    var timezone: String
    var hideFromGlobal: Bool
    var createdAt: String
    var registrationDate: String
    var equipped: Equipped
    var inventory: [String]
    var streak: Int
    var todaySteps: Int
    var dailyReward: DailyRewardState

    func owns(_ itemId: String) -> Bool { inventory.contains(itemId) }
}

struct Award: Codable, Equatable {
    var date: String
    var kind: String
    var coins: Int
}

struct UserSummary: Codable, Identifiable, Hashable {
    let id: String
    let username: String
    let equipped: Equipped
}

// MARK: - Responses

struct AuthResponse: Decodable { let token: String; let me: Me; let isNew: Bool }
struct SyncResponse: Decodable { let awards: [Award]; let me: Me }
struct ClaimResponse: Decodable { let award: Award; let grantedItemId: String?; let me: Me }
struct MeEnvelope: Decodable { let me: Me }
struct AwardsMeResponse: Decodable { let awards: [Award]; let me: Me }
struct FriendRequestResponse: Decodable { let status: String; let awards: [Award]; let me: Me }

struct FriendsResponse: Decodable {
    struct Friend: Decodable, Identifiable {
        let user: UserSummary
        let todaySteps: Int
        var id: String { user.id }
    }
    let friends: [Friend]
    let incoming: [UserSummary]
    let outgoing: [UserSummary]
}

enum LeaderboardScope: String, CaseIterable, Identifiable {
    case friends, global
    var id: String { rawValue }
    var title: String { self == .friends ? "Стая" : "Мир" }
}

enum LeaderboardPeriod: String, CaseIterable, Identifiable {
    case day, week, month, all
    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: "Сегодня"
        case .week: "Неделя"
        case .month: "Месяц"
        case .all: "Всё время"
        }
    }
}

struct Leaderboard: Decodable {
    struct Period: Decodable { let from: String?; let to: String? }
    struct Entry: Decodable, Identifiable {
        let rank: Int
        let user: UserSummary
        let steps: Int
        let isMe: Bool
        var id: String { user.id }
    }
    struct MyPlace: Decodable { let rank: Int; let steps: Int }

    let period: Period
    let entries: [Entry]
    let me: MyPlace?
}
