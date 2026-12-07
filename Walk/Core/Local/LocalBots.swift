#if DEBUG
import Foundation

/// Deterministic fake wolves so the pack and world leaderboards have someone in them offline.
enum LocalBots {
    struct Seed {
        let name: String
        let code: String
        let baseSteps: Int
    }

    /// Codes use only the server's friend-code alphabet (no I, O, 0, 1).
    static let seeds: [Seed] = [
        Seed(name: "Акела", code: "AKELA7", baseSteps: 11_800),
        Seed(name: "Серый", code: "SERYY2", baseSteps: 8_600),
        Seed(name: "Луна", code: "LUNA88", baseSteps: 6_900),
        Seed(name: "Клык", code: "KLYK33", baseSteps: 4_200),
        Seed(name: "Буран", code: "BURAN5", baseSteps: 15_200),
        Seed(name: "Тайга", code: "TAYGA9", baseSteps: 9_800),
        Seed(name: "Snowpaw", code: "SNWPAW", baseSteps: 2_600),
        Seed(name: "Ветерок", code: "VETER6", baseSteps: 7_400),
    ]

    /// Bots "registered" this many days before the first local launch, so all-time boards differ.
    static let historyDays = 120

    static func botId(_ index: Int) -> String {
        String(format: "00000000-0000-4000-8000-%012d", index + 1)
    }

    static func makeBot(index: Int, name: String, code: String, baseSteps: Int, registrationDate: String, createdAt: String) -> LocalUser {
        var equipped: [String: String] = [:]
        var inventory: [String] = []
        for (slotIndex, slot) in Slot.allCases.enumerated() {
            let options = AppConfig.fallback.items.filter { $0.slot == slot && !$0.exclusive }
            guard !options.isEmpty else { continue }
            // Every bot gets a hat; other slots are sometimes left empty.
            if slot != .head && (index + slotIndex) % 3 == 0 { continue }
            let item = options[(index * 3 + slotIndex) % options.count]
            equipped[slot.rawValue] = item.id
            inventory.append(item.id)
        }
        return LocalUser(
            id: botId(index), username: name, friendCode: code, deviceId: nil, appleSub: nil,
            balance: 0, dailyGoal: 6000, timezone: "Europe/Moscow", hideFromGlobal: false, isSuspicious: false,
            registrationDate: registrationDate, rewardProgress: 0, rewardLastDate: nil, exclusiveClaimed: false,
            friendBonusCount: 0, createdAt: createdAt, inventory: inventory, equipped: equipped,
            bot: LocalBot(baseSteps: baseSteps, seed: index * 7919 + 17)
        )
    }

    static func seedUsers(today: String, createdAt: String) -> [LocalUser] {
        let registration = LocalDates.addDays(today, -historyDays)
        return seeds.enumerated().map { i, s in
            makeBot(index: i, name: s.name, code: s.code, baseSteps: s.baseSteps, registrationDate: registration, createdAt: createdAt)
        }
    }

    /// Plausible steps for one bot day. Today is partial, growing with the hour.
    static func steps(_ bot: LocalBot, date: String, today: String, hour: Int) -> Int {
        guard date <= today else { return 0 }
        let r = Double(hash(seed: bot.seed, date) % 1000) / 1000
        var steps = Double(bot.baseSteps) * (0.55 + 0.9 * r)
        if date == today { steps *= min(1, max(0.05, Double(hour - 6) / 15)) }
        return Int(steps / 10) * 10
    }

    /// FNV-1a: stable across launches (unlike `Hasher`).
    static func hash(seed: Int, _ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325 ^ UInt64(truncatingIfNeeded: seed)
        for b in s.utf8 {
            h ^= UInt64(b)
            h = h &* 0x0000_0100_0000_01B3
        }
        return h
    }
}
#endif
