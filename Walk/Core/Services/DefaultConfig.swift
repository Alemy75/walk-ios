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
            Item(id: "shirt_white", slot: .shirt, name: "Белая футболка", rarity: .common, price: 15, exclusive: false),
            Item(id: "shirt_striped", slot: .shirt, name: "Полосатая футболка", rarity: .common, price: 25, exclusive: false),
            Item(id: "shirt_hoodie", slot: .shirt, name: "Худи", rarity: .rare, price: 60, exclusive: false),
            Item(id: "shirt_jersey", slot: .shirt, name: "Футбольная форма", rarity: .rare, price: 90, exclusive: false),
            Item(id: "shirt_tuxedo", slot: .shirt, name: "Смокинг", rarity: .epic, price: 220, exclusive: false),
            Item(id: "shirt_gold", slot: .shirt, name: "Золотой костюм", rarity: .legendary, price: 550, exclusive: false),
            Item(id: "shoes_canvas", slot: .shoes, name: "Кеды", rarity: .common, price: 15, exclusive: false),
            Item(id: "shoes_slipons", slot: .shoes, name: "Слипоны", rarity: .common, price: 25, exclusive: false),
            Item(id: "shoes_runners", slot: .shoes, name: "Беговые кроссовки", rarity: .rare, price: 60, exclusive: false),
            Item(id: "shoes_hitops", slot: .shoes, name: "Хайтопы", rarity: .rare, price: 90, exclusive: false),
            Item(id: "shoes_rocket", slot: .shoes, name: "Реактивные ботинки", rarity: .epic, price: 250, exclusive: false),
            Item(id: "shoes_gold", slot: .shoes, name: "Золотые кроссовки", rarity: .legendary, price: 650, exclusive: false),
        ]
    )
}
