import Foundation
import SwiftUI
import Testing
@testable import Walk

struct WolfMoodTests {
    let t = WolfThresholds(walk: 1000, run: 5000, sleepUntilHour: 11)

    @Test func runningAtAndAboveRunThreshold() {
        #expect(WolfMood.from(steps: 5000, hour: 15, thresholds: t) == .running)
        #expect(WolfMood.from(steps: 20000, hour: 7, thresholds: t) == .running)
    }

    @Test func walkingBetweenThresholds() {
        #expect(WolfMood.from(steps: 1000, hour: 15, thresholds: t) == .walking)
        #expect(WolfMood.from(steps: 4999, hour: 15, thresholds: t) == .walking)
    }

    @Test func lowStepsSleepInMorningAndSadLater() {
        #expect(WolfMood.from(steps: 999, hour: 10, thresholds: t) == .sleeping)
        #expect(WolfMood.from(steps: 0, hour: 11, thresholds: t) == .sad)
        #expect(WolfMood.from(steps: 0, hour: 23, thresholds: t) == .sad)
    }

    @Test func thresholdsComeFromConfig() {
        let custom = WolfThresholds(walk: 200, run: 300, sleepUntilHour: 0)
        #expect(WolfMood.from(steps: 250, hour: 12, thresholds: custom) == .walking)
        #expect(WolfMood.from(steps: 100, hour: 0, thresholds: custom) == .sad)
    }

    @Test func idleMoodsDoNotScroll() {
        #expect(WolfMood.sad.sceneSpeed == 0)
        #expect(WolfMood.sleeping.sceneSpeed == 0)
        #expect(WolfMood.running.sceneSpeed > WolfMood.walking.sceneSpeed)
    }
}

struct FormatTests {
    @Test(arguments: [
        (1, "шаг"), (2, "шага"), (4, "шага"), (5, "шагов"), (11, "шагов"), (12, "шагов"),
        (14, "шагов"), (21, "шаг"), (22, "шага"), (101, "шаг"), (111, "шагов"), (0, "шагов"),
    ])
    func russianPlural(n: Int, expected: String) {
        #expect(Format.plural(n, "шаг", "шага", "шагов") == expected)
    }

    @Test func numberGrouping() {
        #expect(Format.number(12345) == "12\u{202F}345")
        #expect(Format.number(999) == "999")
    }
}

struct DayKeyTests {
    @Test func usesTheCalendarsTimeZone() throws {
        // 2026-03-01 23:30 UTC is already March 2 in Moscow (UTC+3).
        let date = try #require(ISO8601DateFormatter().date(from: "2026-03-01T23:30:00Z"))
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try #require(TimeZone(identifier: "UTC"))
        var msk = Calendar(identifier: .gregorian)
        msk.timeZone = try #require(TimeZone(identifier: "Europe/Moscow"))
        #expect(DayKey.string(for: date, calendar: utc) == "2026-03-01")
        #expect(DayKey.string(for: date, calendar: msk) == "2026-03-02")
    }
}

struct ConfigFallbackTests {
    @Test func fallbackMatchesProductRules() {
        let c = AppConfig.fallback
        #expect(c.wolfThresholds.walk == 1000)
        #expect(c.wolfThresholds.run == 5000)
        #expect(Slot.allCases == [.head])
        #expect(c.items.allSatisfy { $0.slot == .head })
        let prices = Dictionary(uniqueKeysWithValues: c.items.map { ($0.id, $0.price) })
        #expect(prices == [
            "head_cap": 15, "head_beanie": 25, "head_headband": 50, "head_cowboy": 90,
            "head_viking": 200, "head_crown": 600, "head_moon_bandana": 0,
        ])
        #expect(c.items.filter(\.exclusive).map(\.id) == ["head_moon_bandana"])
    }

    /// Every catalog hat has its own art, not the neutral fallback shape for unknown ids.
    @MainActor @Test func everyFallbackItemHasArt() throws {
        func png(_ id: String) -> Data? {
            let item = Item(id: id, slot: .head, name: id, rarity: .common, price: 0, exclusive: false)
            let view = Canvas { ctx, size in ItemArt.drawIcon(item, in: ctx, size: size) }.frame(width: 92, height: 62)
            return ImageRenderer(content: view).uiImage?.pngData()
        }
        let fallback = try #require(png("unknown_item"))
        for item in AppConfig.fallback.items {
            #expect(png(item.id) != fallback, "no art for \(item.id)")
        }
    }

    @Test func configSkipsItemsWithUnknownSlot() throws {
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(AppConfig.fallback)) as! [String: Any]
        var items = json["items"] as! [[String: Any]]
        items.append(["id": "tail_bow", "slot": "tail", "name": "x", "rarity": "common", "price": 15, "exclusive": false])
        json["items"] = items
        let decoded = try JSONDecoder().decode(AppConfig.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.items == AppConfig.fallback.items)
    }

    @Test func equippedIgnoresUnknownKeys() throws {
        let data = Data(#"{"head":"head_cap","tail":"tail_bow","paws":null}"#.utf8)
        let e = try JSONDecoder().decode(Equipped.self, from: data)
        #expect(e == Equipped(head: "head_cap"))
        #expect(e[.head] == "head_cap")
    }
}
