#if DEBUG
import Foundation
import Testing
@testable import Walk

/// Mutable test clock shared with the backend under test.
final class TestClock {
    var today: String
    var hour = 15
    init(_ today: String) { self.today = today }

    func advance(_ days: Int = 1) { today = LocalDates.addDays(today, days) }

    var now: Date {
        var c = Calendar.current
        c.timeZone = .current
        let d = LocalDates.parse(today)!
        let comps = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: d)
        return c.date(from: DateComponents(year: comps.year, month: comps.month, day: comps.day, hour: hour))!
    }
}

@MainActor
struct LocalBackendTests {
    let clock = TestClock("2026-12-07")
    let url = FileManager.default.temporaryDirectory.appending(path: "walk-local-test-\(UUID().uuidString).json")

    func makeBackend(seedBots: Bool = false, token: String? = nil) -> LocalBackend {
        let clock = clock
        return LocalBackend(storageURL: url, token: token, seedBots: seedBots, today: { clock.today }, now: { clock.now })
    }

    /// Fresh player signed in with a device id.
    func signUp(_ api: LocalBackend, device: String = "device-0001") async throws -> AuthResponse {
        try await api.authDevice(deviceId: device, timezone: "Europe/Moscow")
    }

    func sync(_ api: LocalBackend, _ days: [(String, Int)]) async throws -> SyncResponse {
        try await api.sync(today: clock.today, timezone: "Europe/Moscow", days: days.map { DaySteps(date: $0.0, steps: $0.1) })
    }

    func errorCode(_ block: () async throws -> Void) async -> String? {
        do {
            try await block()
            return nil
        } catch let e as APIError {
            return e.code
        } catch {
            return "other"
        }
    }

    func coins(_ awards: [Award], _ kind: String) -> Int { awards.filter { $0.kind == kind }.reduce(0) { $0 + $1.coins } }

    // MARK: Auth

    @Test func signupBonusOnceAndSameAccountOnSecondLogin() async throws {
        let api = makeBackend()
        let first = try await signUp(api)
        #expect(first.isNew)
        #expect(first.me.balance == 20)
        #expect(first.me.registrationDate == "2026-12-07")
        let again = try await signUp(api)
        #expect(!again.isNew)
        #expect(again.me.id == first.me.id)
        #expect(again.me.balance == 20)
    }

    @Test func unauthorizedWithoutToken() async {
        let api = makeBackend()
        #expect(await errorCode { _ = try await api.me(today: clock.today) } == "unauthorized")
    }

    @Test func statePersistsAcrossInstances() async throws {
        let api = makeBackend()
        let auth = try await signUp(api)
        _ = try await sync(api, [(clock.today, 3000)])
        let reopened = makeBackend(token: auth.token)
        let me = try await reopened.me(today: clock.today)
        #expect(me.balance == 23)
        #expect(me.todaySteps == 3000)
    }

    // MARK: Storage

    /// A file from before several fields existed (no `version`, user flags, `streakBroken`, …).
    static let oldFormatFixture = #"""
    {
      "users": [{
        "id": "11111111-1111-4111-8111-111111111111",
        "username": "old_wolf",
        "friendCode": "OLDW22",
        "deviceId": "device-old-1",
        "balance": 37,
        "dailyGoal": 6000,
        "timezone": "Europe/Moscow",
        "registrationDate": "2026-12-05",
        "createdAt": "2026-12-05T09:00:00Z",
        "inventory": ["head_beanie"]
      }],
      "sessions": { "old-token": "11111111-1111-4111-8111-111111111111" },
      "steps": { "11111111-1111-4111-8111-111111111111": { "2026-12-06": 7000, "2026-12-07": 2000 } },
      "dayAwards": { "11111111-1111-4111-8111-111111111111": { "2026-12-06": { "stepCoins": 7, "goalMet": true } } },
      "ledger": [{ "userId": "11111111-1111-4111-8111-111111111111", "delta": 37, "reason": "signup", "at": "2026-12-05T09:00:00Z" }],
      "friendships": [{ "requesterId": "a", "addresseeId": "b", "status": "something_new" }]
    }
    """#

    @Test func oldFormatFileDecodesWithDefaults() async throws {
        try Data(Self.oldFormatFixture.utf8).write(to: url)
        let api = makeBackend(token: "old-token")
        #expect(api.recoveredFromCorruptFile == nil)
        #expect(api.state.version == LocalState.currentVersion)
        let u = try #require(api.state.users.first)
        #expect(u.rewardProgress == 0 && !u.exclusiveClaimed && u.friendBonusCount == 0 && u.equipped.isEmpty)
        #expect(!u.hideFromGlobal && !u.isSuspicious)
        #expect(api.state.friendships.first?.status == .pending)

        let me = try await api.me(today: clock.today)
        #expect(me.username == "old_wolf")
        #expect(me.balance == 37)
        #expect(me.todaySteps == 2000)
        #expect(me.streak == 1)
        // Still writable, and the account survives a reload.
        _ = try await sync(api, [(clock.today, 6000)])
        let reopened = makeBackend(token: "old-token")
        #expect(try await reopened.me(today: clock.today).streak == 2)
    }

    @Test func garbageFileIsMovedAsideNotOverwritten() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "walk-local-corrupt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "walk-local.json")
        let garbage = Data("{ not json".utf8)
        try garbage.write(to: file)

        let clock = clock
        let api = LocalBackend(storageURL: file, seedBots: false, today: { clock.today }, now: { clock.now })
        #expect(api.recoveredFromCorruptFile != nil)
        #expect(api.state == LocalState())

        let moved = try FileManager.default.contentsOfDirectory(atPath: dir.path(percentEncoded: false))
            .filter { $0.hasPrefix("walk-local.corrupt-") && $0.hasSuffix(".json") }
        #expect(moved.count == 1)
        let backup = dir.appending(path: try #require(moved.first))
        #expect(try Data(contentsOf: backup) == garbage)

        // New writes go to the original path; the backup is untouched.
        _ = try await signUp(api)
        #expect(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
        #expect(try Data(contentsOf: backup) == garbage)
    }

    @Test func saveFailureThrowsInternalAndKeepsState() async throws {
        // A regular file where the directory should be: createDirectory fails.
        let blocker = FileManager.default.temporaryDirectory.appending(path: "walk-local-blocker-\(UUID().uuidString)")
        try Data().write(to: blocker)
        defer { try? FileManager.default.removeItem(at: blocker) }
        let clock = clock
        let api = LocalBackend(storageURL: blocker.appending(path: "walk-local.json"), seedBots: false,
                               today: { clock.today }, now: { clock.now })
        #expect(await errorCode { _ = try await signUp(api) } == "internal")
        #expect(api.state.users.isEmpty)
        #expect(api.token == nil)
    }

    // MARK: Steps & coins

    @Test func syncIsIdempotent() async throws {
        let api = makeBackend()
        _ = try await signUp(api)
        let r1 = try await sync(api, [(clock.today, 3500)])
        #expect(coins(r1.awards, "steps") == 3)
        let r2 = try await sync(api, [(clock.today, 3500)])
        #expect(r2.awards.isEmpty)
        #expect(r2.me.balance == 23)
        let r3 = try await sync(api, [(clock.today, 4200)])
        #expect(coins(r3.awards, "steps") == 1)
        #expect(r3.me.balance == 24)
    }

    @Test func stepsOnlyGrow() async throws {
        let api = makeBackend()
        _ = try await signUp(api)
        _ = try await sync(api, [(clock.today, 5000)])
        let r = try await sync(api, [(clock.today, 3000)])
        #expect(r.me.todaySteps == 5000)
        #expect(r.awards.isEmpty)
    }

    @Test func stepCoinsCappedAt50AndStepsClampedTo100k() async throws {
        let api = makeBackend()
        _ = try await signUp(api)
        let r = try await sync(api, [(clock.today, 150_000)])
        #expect(coins(r.awards, "steps") == 50)
        #expect(r.me.todaySteps == 100_000)
        #expect(api.state.users.first { !$0.isBot }?.isSuspicious == true)
    }

    @Test func goalAndStreakBonus() async throws {
        let api = makeBackend()
        _ = try await signUp(api)
        let d1 = try await sync(api, [(clock.today, 7000)])
        #expect(coins(d1.awards, "steps") == 7)
        #expect(coins(d1.awards, "goal") == 5)
        #expect(coins(d1.awards, "streak") == 1)
        #expect(d1.me.streak == 1)
        // Goal bonus is paid once per day.
        let again = try await sync(api, [(clock.today, 9000)])
        #expect(coins(again.awards, "goal") == 0)

        clock.advance()
        let d2 = try await sync(api, [(clock.today, 6000)])
        #expect(coins(d2.awards, "streak") == 2)
        #expect(d2.me.streak == 2)

        // Next day without the goal yet: streak still counts up to yesterday.
        clock.advance()
        let d3 = try await sync(api, [(clock.today, 100)])
        #expect(d3.me.streak == 2)
        // Skipping a whole day breaks it.
        clock.advance(2)
        let d5 = try await sync(api, [(clock.today, 6500)])
        #expect(coins(d5.awards, "streak") == 1)
        #expect(d5.me.streak == 1)
    }

    @Test func streakBonusCappedAt7() async throws {
        let api = makeBackend()
        _ = try await signUp(api)
        var last: SyncResponse?
        for _ in 0..<9 {
            last = try await sync(api, [(clock.today, 6000)])
            clock.advance()
        }
        #expect(coins(last!.awards, "streak") == 7)
    }

    @Test func ignoresDaysBeforeRegistrationOutsideWindowAndInFuture() async throws {
        let api = makeBackend()
        _ = try await signUp(api) // registered 2026-12-07
        let before = try await sync(api, [("2026-12-06", 9000), ("2026-12-08", 9000)])
        #expect(before.awards.isEmpty)

        clock.advance(10) // 2026-12-17; window starts 2026-12-10
        let r = try await sync(api, [("2026-12-08", 9000), ("2026-12-10", 2000)])
        #expect(r.awards.map(\.date) == ["2026-12-10"])
    }

    // MARK: Daily reward

    @Test func dailyRewardCyclePausesAndGrantsExclusiveOnce() async throws {
        let api = makeBackend()
        _ = try await signUp(api)
        let exclusive = AppConfig.fallback.items.first(where: \.exclusive)!.id

        let c1 = try await api.claimDaily(today: clock.today)
        #expect(c1.award.coins == 5)
        #expect(c1.me.dailyReward.claimedToday)
        #expect(await errorCode { _ = try await api.claimDaily(today: clock.today) } == "already_claimed")

        // Missing days pauses the cycle, it doesn't reset it.
        clock.advance(3)
        let c2 = try await api.claimDaily(today: clock.today)
        #expect(c2.award.coins == 5)
        #expect(c2.me.dailyReward.claimedInCycle == 2)

        var coinsSeen: [Int] = []
        var granted: [String?] = []
        for _ in 0..<5 {
            clock.advance()
            let c = try await api.claimDaily(today: clock.today)
            coinsSeen.append(c.award.coins)
            granted.append(c.grantedItemId)
        }
        #expect(coinsSeen == [10, 10, 15, 15, 25])
        #expect(granted == [nil, nil, nil, nil, exclusive])
        let me = try await api.me(today: clock.today)
        #expect(me.inventory.contains(exclusive))
        #expect(me.dailyReward.exclusiveClaimed)

        // Next cycle starts over and the exclusive isn't granted again.
        var second: [ClaimResponse] = []
        for _ in 0..<7 {
            clock.advance()
            second.append(try await api.claimDaily(today: clock.today))
        }
        #expect(second.map(\.award.coins) == [5, 5, 10, 10, 15, 15, 25])
        #expect(second.allSatisfy { $0.grantedItemId == nil })
    }

    @Test func claimedTodayAlsoForEarlierDates() async throws {
        let api = makeBackend()
        _ = try await signUp(api)
        _ = try await api.claimDaily(today: clock.today)
        // A client whose "today" lags behind the last claim still sees it as claimed.
        let me = try await api.me(today: LocalDates.addDays(clock.today, -1))
        #expect(me.dailyReward.claimedToday)
        #expect(await errorCode { _ = try await api.claimDaily(today: LocalDates.addDays(clock.today, -1)) } == "already_claimed")
    }

    // MARK: Shop & wardrobe

    @Test func buyErrorsAndSuccess() async throws {
        let api = makeBackend()
        _ = try await signUp(api)
        let items = AppConfig.fallback.items
        let cheap = items.filter { !$0.exclusive }.min { $0.price < $1.price }!
        let pricey = items.filter { !$0.exclusive && $0.price > 20 }.max { $0.price < $1.price }!
        let exclusive = items.first(where: \.exclusive)!

        #expect(await errorCode { _ = try await api.buy(itemId: pricey.id) } == "insufficient_funds")
        #expect(await errorCode { _ = try await api.buy(itemId: exclusive.id) } == "forbidden")
        #expect(await errorCode { _ = try await api.buy(itemId: "nope") } == "not_found")

        let me = try await api.buy(itemId: cheap.id)
        #expect(me.balance == 20 - cheap.price)
        #expect(me.owns(cheap.id))
        #expect(await errorCode { _ = try await api.buy(itemId: cheap.id) } == "already_owned")
        // Ledger matches the balance.
        let ledger = api.state.ledger.filter { $0.userId == me.id }.reduce(0) { $0 + $1.delta }
        #expect(ledger == me.balance)
    }

    @Test func equipValidation() async throws {
        let api = makeBackend()
        _ = try await signUp(api)
        let slot = Slot.allCases[0]
        let item = AppConfig.fallback.items.filter { $0.slot == slot && !$0.exclusive }.min { $0.price < $1.price }!

        #expect(await errorCode { _ = try await api.equip(slot: slot, itemId: item.id) } == "not_owned")
        #expect(await errorCode { _ = try await api.equip(slot: slot, itemId: "nope") } == "validation")
        if let otherSlot = Slot.allCases.first(where: { $0 != slot }),
           let wrong = AppConfig.fallback.items.first(where: { $0.slot == otherSlot }) {
            #expect(await errorCode { _ = try await api.equip(slot: slot, itemId: wrong.id) } == "validation")
        }

        _ = try await api.buy(itemId: item.id)
        let on = try await api.equip(slot: slot, itemId: item.id)
        #expect(on.equipped[slot] == item.id)
        let off = try await api.equip(slot: slot, itemId: nil)
        #expect(off.equipped[slot] == nil)
    }

    // MARK: Friends

    @Test func friendBonusLimitAndOncePerFriend() async throws {
        let api = makeBackend()
        let host = try await signUp(api, device: "host-device")
        var guests: [(token: String, id: String)] = []
        for i in 0..<6 {
            let g = try await signUp(api, device: "guest-device-\(i)")
            _ = try await api.requestFriend(code: host.me.friendCode)
            guests.append((g.token, g.me.id))
        }

        api.token = host.token
        let incoming = try await api.friends(today: clock.today).incoming
        #expect(incoming.count == 6)
        var paid = 0
        for g in guests {
            let r = try await api.acceptFriend(g.id)
            paid += coins(r.awards, "friend")
            #expect(r.awards.allSatisfy { $0.date == clock.today })
        }
        #expect(paid == 5 * 20)
        #expect(try await api.me(today: clock.today).balance == 20 + 100)
        #expect(try await api.friends(today: clock.today).friends.count == 6)

        // Guest side got its own bonus too.
        api.token = guests[0].token
        #expect(try await api.me(today: clock.today).balance == 40)

        // Remove + re-add the same friend pays nobody again.
        try await api.removeFriend(host.me.id)
        _ = try await api.requestFriend(code: host.me.friendCode)
        api.token = host.token
        let re = try await api.acceptFriend(guests[0].id)
        #expect(re.awards.isEmpty)
        api.token = guests[0].token
        #expect(try await api.me(today: clock.today).balance == 40)
    }

    @Test func friendRequestRules() async throws {
        let api = makeBackend()
        let a = try await signUp(api, device: "device-aaaa")
        let b = try await signUp(api, device: "device-bbbb")
        // b is signed in.
        #expect(await errorCode { _ = try await api.requestFriend(code: b.me.friendCode) } == "self_friend")
        #expect(await errorCode { _ = try await api.requestFriend(code: "ZZZZZZ") } == "not_found")
        let r1 = try await api.requestFriend(code: a.me.friendCode.lowercased())
        #expect(r1.status == "requested")
        // Repeating doesn't create a second row.
        _ = try await api.requestFriend(code: a.me.friendCode)
        #expect(api.state.friendships.count == 1)

        // Mutual request auto-accepts, with the bonus for the caller.
        api.token = a.token
        let r2 = try await api.requestFriend(code: b.me.friendCode)
        #expect(r2.status == "accepted")
        #expect(coins(r2.awards, "friend") == 20)
        #expect(api.state.friendships.count == 1)
        #expect(await errorCode { _ = try await api.requestFriend(code: b.me.friendCode) } == "already_friends")
        #expect(await errorCode { _ = try await api.acceptFriend(b.me.id) } == "not_found")
    }

    @Test func botsSeedWithIncomingRequest() async throws {
        let api = makeBackend(seedBots: true)
        _ = try await signUp(api)
        let fr = try await api.friends(today: clock.today)
        #expect(fr.incoming.count == 1)
        let world = try await api.leaderboard(scope: .global, period: .week, today: clock.today)
        #expect(world.entries.count == LocalBots.seeds.count + 1)
        #expect(world.me != nil)
        // Accepting the bot pays the friend bonus and puts it in the pack board.
        let r = try await api.acceptFriend(fr.incoming[0].id)
        #expect(coins(r.awards, "friend") == 20)
        let pack = try await api.leaderboard(scope: .friends, period: .day, today: clock.today)
        #expect(pack.entries.count == 2)
        #expect(pack.entries.contains { !$0.isMe && $0.steps > 0 })
    }

    // MARK: Leaderboards

    @Test func leaderboardPeriods() async throws {
        clock.today = "2026-12-01" // Tuesday
        let api = makeBackend()
        _ = try await signUp(api)
        clock.today = "2026-12-09" // Wednesday
        _ = try await sync(api, [("2026-12-06", 1000), ("2026-12-07", 2000), ("2026-12-09", 4000)])

        let week = try await api.leaderboard(scope: .friends, period: .week, today: clock.today)
        #expect(week.period.from == "2026-12-07")
        #expect(week.period.to == "2026-12-13")
        #expect(week.me?.steps == 6000)

        // Sunday still belongs to the same ISO week.
        let sunday = try await api.leaderboard(scope: .friends, period: .week, today: "2026-12-13")
        #expect(sunday.period.from == "2026-12-07")

        let day = try await api.leaderboard(scope: .friends, period: .day, today: clock.today)
        #expect(day.me?.steps == 4000)
        let month = try await api.leaderboard(scope: .friends, period: .month, today: clock.today)
        #expect(month.period.from == "2026-12-01")
        #expect(month.period.to == "2026-12-31")
        #expect(month.me?.steps == 7000)
        let all = try await api.leaderboard(scope: .global, period: .all, today: clock.today)
        #expect(all.period.from == nil)
        #expect(all.me?.rank == 1)
    }

    @Test func hiddenUserStillSeesOwnPlace() async throws {
        let api = makeBackend(seedBots: true)
        _ = try await signUp(api)
        _ = try await api.updateMe(ProfilePatch(hideFromGlobal: true))
        let world = try await api.leaderboard(scope: .global, period: .day, today: clock.today)
        #expect(world.me != nil)
        #expect(world.entries.contains { $0.isMe })
    }

    @Test func isoWeekHelper() {
        #expect(LocalDates.isoWeek("2026-12-07") == ("2026-12-07", "2026-12-13"))
        #expect(LocalDates.isoWeek("2026-12-13") == ("2026-12-07", "2026-12-13"))
        #expect(LocalDates.isoWeek("2027-01-01") == ("2026-12-28", "2027-01-03"))
        #expect(LocalDates.monthRange("2028-02-10") == ("2028-02-01", "2028-02-29"))
    }

    // MARK: Profile

    @Test func profileValidation() async throws {
        let api = makeBackend(seedBots: true)
        _ = try await signUp(api)
        #expect(await errorCode { _ = try await api.updateMe(ProfilePatch(username: "ab")) } == "validation")
        #expect(await errorCode { _ = try await api.updateMe(ProfilePatch(dailyGoal: 7777)) } == "validation")
        #expect(await errorCode { _ = try await api.updateMe(ProfilePatch(username: LocalBots.seeds[0].name.uppercased())) } == "username_taken")
        let me = try await api.updateMe(ProfilePatch(username: "Волчара_1", dailyGoal: 10000))
        #expect(me.username == "Волчара_1")
        #expect(me.dailyGoal == 10000)
    }

    @Test func deleteRemovesEverything() async throws {
        let api = makeBackend(seedBots: true)
        let auth = try await signUp(api)
        _ = try await sync(api, [(clock.today, 3000)])
        try await api.deleteMe()
        #expect(api.token == nil)
        #expect(!api.state.users.contains { $0.id == auth.me.id })
        #expect(api.state.ledger.allSatisfy { $0.userId != auth.me.id })
        #expect(api.state.friendships.allSatisfy { $0.requesterId != auth.me.id && $0.addresseeId != auth.me.id })
        api.token = auth.token
        #expect(await errorCode { _ = try await api.me(today: clock.today) } == "unauthorized")
    }

    // MARK: Debug tools

    @Test func resetStreakThenReachingTodaysGoalCounts() async throws {
        let api = makeBackend()
        _ = try await signUp(api)
        _ = try await sync(api, [(clock.today, 7000)])
        clock.advance()
        _ = try await sync(api, [(clock.today, 3000)])
        try api.debugResetStreak(today: clock.today)
        // Only the day whose goal was met is marked; today has no row flag.
        #expect(api.state.dayAwards.values.first?[clock.today]?.streakBroken == false)
        #expect(try await api.me(today: clock.today).streak == 0)

        let r = try await sync(api, [(clock.today, 7000)])
        #expect(coins(r.awards, "goal") == 5)
        #expect(coins(r.awards, "streak") == 1)
        #expect(r.me.streak == 1)
    }

    @Test func friendsValidatesDate() async throws {
        let api = makeBackend()
        _ = try await signUp(api)
        #expect(await errorCode { _ = try await api.friends(today: "07.12.2026") } == "validation")
    }

    @Test func debugToolsGoThroughLedger() async throws {
        let api = makeBackend(seedBots: true)
        _ = try await signUp(api)
        try api.debugCredit(1000)
        var me = try await api.me(today: clock.today)
        #expect(me.balance == 1020)
        #expect(api.state.ledger.contains { $0.reason == "debug" && $0.delta == 1000 })

        _ = try await api.claimDaily(today: clock.today)
        try api.debugResetDailyReward()
        me = try await api.me(today: clock.today)
        #expect(!me.dailyReward.claimedToday)
        #expect(me.dailyReward.claimedInCycle == 1)

        _ = try await sync(api, [(clock.today, 7000)])
        try api.debugResetStreak(today: clock.today)
        let r = try await sync(api, [(clock.today, 8000)])
        #expect(r.me.streak == 0)
        #expect(coins(r.awards, "goal") == 0)

        #expect(await errorCode { _ = try await api.friends(today: "2026-13-40") } == "validation")
        let before = try await api.friends(today: clock.today).incoming.count
        try api.debugAddIncomingRequest()
        #expect(try await api.friends(today: clock.today).incoming.count == before + 1)
    }
}
#endif
