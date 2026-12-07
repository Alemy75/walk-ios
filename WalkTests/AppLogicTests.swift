import Foundation
import Testing
@testable import Walk

struct ReminderPlanTests {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Moscow")!
        return c
    }()

    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    @Test func morningSchedulesBothToday() {
        let p = ReminderScheduler.plan(now: at(10, 8), goalMet: false, giftClaimedToday: false, calendar: calendar)
        #expect(p.gift == .init(date: at(10, 10), isToday: true))
        #expect(p.goal == .init(date: at(10, 19, 30), isToday: true))
    }

    @Test func claimedGiftMovesToTomorrow() {
        let p = ReminderScheduler.plan(now: at(10, 8), goalMet: false, giftClaimedToday: true, calendar: calendar)
        #expect(p.gift == .init(date: at(11, 10), isToday: false))
        #expect(p.goal?.date == at(10, 19, 30))
    }

    @Test func unclaimedGiftAfterTenSchedulesTomorrow() {
        let p = ReminderScheduler.plan(now: at(10, 12), goalMet: false, giftClaimedToday: false, calendar: calendar)
        #expect(p.gift == .init(date: at(11, 10), isToday: false))
    }

    @Test func goalMetSchedulesTomorrow() {
        let p = ReminderScheduler.plan(now: at(10, 12), goalMet: true, giftClaimedToday: true, calendar: calendar)
        #expect(p.goal == .init(date: at(11, 19, 30), isToday: false))
    }

    @Test func eveningAfterGoalTimeSchedulesTomorrow() {
        let p = ReminderScheduler.plan(now: at(10, 21), goalMet: false, giftClaimedToday: false, calendar: calendar)
        #expect(p.goal == .init(date: at(11, 19, 30), isToday: false))
        #expect(p.gift == .init(date: at(11, 10), isToday: false))
    }

    @Test func exactlyAtSlotCountsAsPassed() {
        let p = ReminderScheduler.plan(now: at(10, 19, 30), goalMet: false, giftClaimedToday: false, calendar: calendar)
        #expect(p.goal?.date == at(11, 19, 30))
    }

    @Test func monthBoundary() {
        let p = ReminderScheduler.plan(now: at(31, 22), goalMet: false, giftClaimedToday: false, calendar: calendar)
        let april1 = calendar.date(from: DateComponents(year: 2026, month: 4, day: 1, hour: 10))!
        #expect(p.gift?.date == april1)
    }
}

struct TodayStepsTests {
    func me(steps: Int) -> Me {
        Me(id: "u", username: "wolf", friendCode: "ABC", balance: 0, dailyGoal: 6000, timezone: "UTC",
           hideFromGlobal: false, createdAt: "", registrationDate: "2026-03-01", equipped: .none, inventory: [],
           streak: 0, todaySteps: steps,
           dailyReward: DailyRewardState(claimedInCycle: 0, claimedToday: true, rewards: [], exclusiveItemId: "", exclusiveClaimed: false))
    }

    @Test func usesMaxOfHealthAndServerForToday() {
        #expect(AppModel.todaySteps(health: 3000, healthDay: "2026-03-10", me: me(steps: 5000), meDay: "2026-03-10", today: "2026-03-10") == 5000)
        #expect(AppModel.todaySteps(health: 7000, healthDay: "2026-03-10", me: me(steps: 5000), meDay: "2026-03-10", today: "2026-03-10") == 7000)
    }

    @Test func ignoresYesterdaysCachedMe() {
        #expect(AppModel.todaySteps(health: 0, healthDay: nil, me: me(steps: 8000), meDay: "2026-03-09", today: "2026-03-10") == 0)
        #expect(AppModel.todaySteps(health: 0, healthDay: nil, me: me(steps: 8000), meDay: nil, today: "2026-03-10") == 0)
    }

    @Test func ignoresYesterdaysHealthRead() {
        #expect(AppModel.todaySteps(health: 9000, healthDay: "2026-03-09", me: nil, meDay: nil, today: "2026-03-10") == 0)
    }
}

struct ResponseGateTests {
    /// `#expect` can't call mutating members directly.
    func finish(_ g: inout ResponseGate, _ t: ResponseGate.Ticket) -> Bool { g.finish(t) }
    @Test func olderResponseIsDropped() {
        var g = ResponseGate()
        let a = g.issue(.sync)
        let b = g.issue(.sync)
        #expect(finish(&g, b))
        #expect(finish(&g, a) == false)
    }

    @Test func newSessionDropsEverythingInFlight() {
        var g = ResponseGate()
        let a = g.issue(.sync)
        let m = g.issue(.mutation)
        g.invalidate()
        #expect(finish(&g, a) == false)
        #expect(finish(&g, m) == false)
        #expect(a.generation != g.generation)
        // The new session isn't blocked by the old mutation.
        let next = g.issue(.sync)
        #expect(finish(&g, next))
    }

    @Test func syncDuringMutationCannotUndoIt() {
        var g = ResponseGate()
        let m = g.issue(.mutation)
        let s = g.issue(.sync)       // issued after the claim, but the server may serve it first
        #expect(finish(&g, s) == false)        // mutation still in flight
        #expect(finish(&g, m))
        let s2 = g.issue(.sync)
        let m2 = g.issue(.mutation)
        #expect(finish(&g, m2))
        #expect(finish(&g, s2) == false)       // mutation finished while the sync ran
        let next = g.issue(.sync)
        #expect(finish(&g, next))
    }

    @Test func optimisticUpdateBeatsEarlierSync() {
        var g = ResponseGate()
        let s = g.issue(.sync)
        let equip = g.issue(.mutation)
        g.markApplied(equip)
        #expect(finish(&g, s) == false)
        #expect(finish(&g, equip))     // the equip response itself still applies
    }

    @Test func markNewestSupersedesInFlight() {
        var g = ResponseGate()
        let s = g.issue(.sync)
        g.markNewest()
        #expect(finish(&g, s) == false)
    }
}

#if DEBUG
@MainActor
struct DayKeyOffsetTests {
    @Test func offsetIgnoredWithRealHealthKit() {
        let defaults = UserDefaults.standard
        let savedMode = defaults.object(forKey: BackendMode.storageKey)
        let savedOffset = defaults.object(forKey: "debug.dayOffset")
        let savedAllowed = DayKey.debugOffsetAllowed
        defer {
            defaults.set(savedMode, forKey: BackendMode.storageKey)
            defaults.set(savedOffset, forKey: "debug.dayOffset")
            DayKey.debugOffsetAllowed = savedAllowed
        }
        defaults.set(BackendMode.local.rawValue, forKey: BackendMode.storageKey)
        defaults.set(2, forKey: "debug.dayOffset")

        DayKey.debugOffsetAllowed = true
        #expect(DayKey.debugDayOffset == 2)
        DayKey.debugOffsetAllowed = false
        #expect(DayKey.debugDayOffset == 0)
        #expect(DayKey.today() == DayKey.string(for: Date()))
    }
}
#endif
