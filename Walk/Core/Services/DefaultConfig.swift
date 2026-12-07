import Foundation

/// Offline fallback until `/v1/config` arrives. Must mirror backend `src/domain/economy.ts`.
extension AppConfig {
    static let fallback = AppConfig(
        wolfThresholds: WolfThresholds(walk: 1000, run: 5000, sleepUntilHour: 11),
        economy: EconomyConfig(
            stepsPerCoin: 1000, maxStepCoinsPerDay: 50, goalBonus: 5, streakBonusCap: 7,
            signupBonus: 20, friendBonus: 20, friendBonusLimit: 5
        ),
        dailyGoalOptions: [4000, 6000, 8000, 10000, 12000],
        items: [
            Item(id: "head_cap", slot: .head, name: "Кепка", rarity: .common, price: 15, exclusive: false),
            Item(id: "head_beanie", slot: .head, name: "Шапка-бини", rarity: .common, price: 25, exclusive: false),
            Item(id: "head_headband", slot: .head, name: "Спортивная повязка", rarity: .rare, price: 50, exclusive: false),
            Item(id: "head_cowboy", slot: .head, name: "Ковбойская шляпа", rarity: .rare, price: 90, exclusive: false),
            Item(id: "head_viking", slot: .head, name: "Шлем викинга", rarity: .epic, price: 200, exclusive: false),
            Item(id: "head_crown", slot: .head, name: "Корона", rarity: .legendary, price: 600, exclusive: false),
            Item(id: "head_moon_bandana", slot: .head, name: "Лунная бандана", rarity: .epic, price: 0, exclusive: true),
        ]
    )
}
