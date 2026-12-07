#if DEBUG
import Foundation

/// The Walk backend running on device (DEBUG only), so the app can be debugged without a server.
/// Mirrors `backend/src/services/{users,game,social}.ts` rule for rule and throws the same
/// `APIError` codes. Every mutation runs on a copy of the state (all-or-nothing, like a DB
/// transaction) and is written atomically to `walk-local.json`.
final class LocalBackend: WalkAPI {
    var token: String?

    let storageURL: URL
    private(set) var state: LocalState
    /// Set when `walk-local.json` existed but couldn't be read: the file was moved aside and the
    /// backend started empty. Human-readable (Russian), for the debug menu.
    private(set) var recoveredFromCorruptFile: String?
    /// False when an unreadable file couldn't be moved aside: saving would overwrite it.
    private var canPersist = true
    private let todayProvider: () -> String
    private let nowProvider: () -> Date
    private let seedBots: Bool
    private let catalog = AppConfig.fallback

    enum Rules {
        static let dailyRewards = [5, 5, 10, 10, 15, 15, 25]
        static let maxStepsPerDay = 100_000
        static let syncWindowDays = 7
        static let maxSyncDays = 14
        static let defaultDailyGoal = 6000
        static let globalLimit = 100
        static let friendCodeAlphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        static var exclusiveItemId: String {
            AppConfig.fallback.items.first(where: \.exclusive)?.id ?? "head_moon_bandana"
        }
    }

    static var defaultStorageURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return dir.appending(path: "walk-local.json")
    }

    /// - Parameters:
    ///   - today: the local calendar date used where the API has no `date` (buy, equip, …).
    ///   - now: wall clock for timestamps and bots' partial "today".
    init(
        storageURL: URL = LocalBackend.defaultStorageURL,
        token: String? = nil,
        seedBots: Bool = true,
        today: @escaping () -> String = { DayKey.today() },
        now: @escaping () -> Date = { DayKey.now() }
    ) {
        self.storageURL = storageURL
        self.token = token
        self.seedBots = seedBots
        self.todayProvider = today
        self.nowProvider = now
        state = LocalState()
        loadState()
    }

    /// Empty state only when there is no file. An unreadable file is never overwritten:
    /// it's moved to `<name>.corrupt-<timestamp>.json` next to it first.
    private func loadState() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: storageURL.path(percentEncoded: false)) else { return }
        let failure: String
        do {
            let data = try Data(contentsOf: storageURL)
            let decoded = try JSONDecoder().decode(LocalState.self, from: data)
            if decoded.version > LocalState.currentVersion {
                failure = "файл новой версии \(decoded.version) (поддерживается \(LocalState.currentVersion))"
            } else {
                // Future migrations go here, keyed on `decoded.version`.
                var migrated = decoded
                migrated.version = LocalState.currentVersion
                state = migrated
                return
            }
        } catch {
            failure = String(describing: error)
        }

        let backup = corruptBackupURL()
        do {
            try fm.moveItem(at: storageURL, to: backup)
            recoveredFromCorruptFile = "Локальные данные не прочитались (\(failure)). Файл сохранён как \(backup.lastPathComponent), начато с чистого листа."
        } catch {
            canPersist = false
            recoveredFromCorruptFile = "Локальные данные не прочитались (\(failure)) и файл не удалось отложить (\(error.localizedDescription)). Изменения не сохраняются, чтобы не затереть его."
        }
    }

    private func corruptBackupURL() -> URL {
        let dir = storageURL.deletingLastPathComponent()
        let base = storageURL.deletingPathExtension().lastPathComponent
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let stamp = f.string(from: Date())
        var url = dir.appending(path: "\(base).corrupt-\(stamp).json")
        var n = 1
        while FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            n += 1
            url = dir.appending(path: "\(base).corrupt-\(stamp)-\(n).json")
        }
        return url
    }

    // MARK: - WalkAPI

    func config() async throws -> AppConfig { catalog }

    func authDevice(deviceId: String, timezone: String) async throws -> AuthResponse {
        guard (8...128).contains(deviceId.count) else { throw Self.error("validation", "deviceId: expected 8..128 characters") }
        try validateTimezone(timezone)
        return try mutate { s in
            if let u = s.users.first(where: { $0.deviceId == deviceId }) {
                return self.session(&s, u.id, isNew: false)
            }
            let id = self.createUser(&s, deviceId: deviceId, appleSub: nil, timezone: timezone)
            return self.session(&s, id, isNew: true)
        }
    }

    /// No Apple verification offline: the identity token itself is the stable `sub`.
    func authApple(identityToken: String, timezone: String) async throws -> AuthResponse {
        guard identityToken.count >= 10 else { throw Self.error("validation", "identityToken: too short") }
        try validateTimezone(timezone)
        return try mutate { s in
            if let u = s.users.first(where: { $0.appleSub == identityToken }) {
                return self.session(&s, u.id, isNew: false)
            }
            let id = self.createUser(&s, deviceId: nil, appleSub: identityToken, timezone: timezone)
            return self.session(&s, id, isNew: true)
        }
    }

    func me(today: String) async throws -> Me {
        let uid = try requireUser()
        guard LocalDates.isValid(today) else { throw Self.error("validation", "date: expected YYYY-MM-DD") }
        return try loadMe(state, uid, today)
    }

    func updateMe(_ patch: ProfilePatch) async throws -> Me {
        let uid = try requireUser()
        if let name = patch.username, !Self.isValidUsername(name) {
            throw Self.error("validation", "username: 3–20 letters, digits or _")
        }
        if let goal = patch.dailyGoal, !catalog.dailyGoalOptions.contains(goal) {
            throw Self.error("validation", "dailyGoal: unsupported goal")
        }
        if let tz = patch.timezone { try validateTimezone(tz) }
        return try mutate { s in
            let i = try self.index(s, uid)
            if let name = patch.username {
                let taken = s.users.contains { $0.id != uid && $0.username.lowercased() == name.lowercased() }
                if taken { throw Self.error("username_taken", "username is taken") }
                s.users[i].username = name
            }
            if let goal = patch.dailyGoal { s.users[i].dailyGoal = goal }
            if let tz = patch.timezone { s.users[i].timezone = tz }
            if let hide = patch.hideFromGlobal { s.users[i].hideFromGlobal = hide }
            return try self.loadMe(s, uid, self.todayProvider())
        }
    }

    func deleteMe() async throws {
        let uid = try requireUser()
        try mutate { s in
            s.users.removeAll { $0.id == uid }
            s.sessions = s.sessions.filter { $0.value != uid }
            s.steps[uid] = nil
            s.dayAwards[uid] = nil
            s.ledger.removeAll { $0.userId == uid }
            s.friendships.removeAll { $0.requesterId == uid || $0.addresseeId == uid }
        }
        token = nil
    }

    func sync(today: String, timezone: String, days: [DaySteps]) async throws -> SyncResponse {
        let uid = try requireUser()
        guard LocalDates.isValid(today) else { throw Self.error("validation", "today: expected YYYY-MM-DD") }
        try validateTimezone(timezone)
        guard days.count <= Rules.maxSyncDays else { throw Self.error("validation", "days: at most \(Rules.maxSyncDays)") }
        for d in days {
            guard LocalDates.isValid(d.date) else { throw Self.error("validation", "days.date: expected YYYY-MM-DD") }
            guard (0...10_000_000).contains(d.steps) else { throw Self.error("validation", "days.steps: out of range") }
        }
        return try mutate { s in
            let i = try self.index(s, uid)
            if s.users[i].timezone != timezone { s.users[i].timezone = timezone }
            let awards = try self.syncSteps(&s, uid, today: today, days: days)
            return SyncResponse(awards: awards, me: try self.loadMe(s, uid, today))
        }
    }

    func claimDaily(today: String) async throws -> ClaimResponse {
        let uid = try requireUser()
        guard LocalDates.isValid(today) else { throw Self.error("validation", "today: expected YYYY-MM-DD") }
        return try mutate { s in
            let i = try self.index(s, uid)
            let u = s.users[i]
            if let last = u.rewardLastDate, LocalDates.diffDays(last, today) <= 0 {
                throw Self.error("already_claimed", "daily reward already claimed")
            }
            // Missed days pause the cycle; only a completed cycle starts over.
            let progress = u.rewardProgress >= Rules.dailyRewards.count ? 0 : u.rewardProgress
            let coins = Rules.dailyRewards[progress]
            let isLastDay = progress == Rules.dailyRewards.count - 1

            var granted: String?
            if isLastDay && !u.exclusiveClaimed {
                let item = Rules.exclusiveItemId
                if !s.users[i].inventory.contains(item) { s.users[i].inventory.append(item) }
                granted = item
            }
            s.users[i].rewardProgress = progress + 1
            s.users[i].rewardLastDate = today
            s.users[i].exclusiveClaimed = u.exclusiveClaimed || granted != nil
            self.credit(&s, uid, coins, "daily_reward", ref: today)
            return ClaimResponse(
                award: Award(date: today, kind: "daily_reward", coins: coins),
                grantedItemId: granted,
                me: try self.loadMe(s, uid, today)
            )
        }
    }

    func buy(itemId: String) async throws -> Me {
        let uid = try requireUser()
        return try mutate { s in
            guard let item = self.catalog.item(itemId) else { throw Self.error("not_found", "item not found") }
            if item.exclusive { throw Self.error("forbidden", "exclusive item cannot be bought") }
            let i = try self.index(s, uid)
            if s.users[i].inventory.contains(itemId) { throw Self.error("already_owned", "item already owned") }
            if s.users[i].balance < item.price { throw Self.error("insufficient_funds", "not enough coins") }
            self.credit(&s, uid, -item.price, "purchase", ref: itemId)
            s.users[i].inventory.append(itemId)
            return try self.loadMe(s, uid, self.todayProvider())
        }
    }

    func equip(slot: Slot, itemId: String?) async throws -> Me {
        let uid = try requireUser()
        return try mutate { s in
            let i = try self.index(s, uid)
            if let itemId {
                guard let item = self.catalog.item(itemId), item.slot == slot else {
                    throw Self.error("validation", "item does not fit this slot")
                }
                guard s.users[i].inventory.contains(itemId) else { throw Self.error("not_owned", "item not owned") }
                s.users[i].equipped[slot.rawValue] = itemId
            } else {
                s.users[i].equipped[slot.rawValue] = nil
            }
            return try self.loadMe(s, uid, self.todayProvider())
        }
    }

    func friends(today: String) async throws -> FriendsResponse {
        let uid = try requireUser()
        guard LocalDates.isValid(today) else { throw Self.error("validation", "date: expected YYYY-MM-DD") }
        let s = state
        let friendIds = Self.friendIds(s, uid)
        let pending = s.friendships.filter { $0.status == .pending && ($0.requesterId == uid || $0.addresseeId == uid) }
        let hour = currentHour()
        let friends = friendIds.compactMap { id -> FriendsResponse.Friend? in
            guard let u = s.users.first(where: { $0.id == id }) else { return nil }
            return FriendsResponse.Friend(user: u.summary, todaySteps: stepsOn(s, u, date: today, today: today, hour: hour))
        }
        .sorted { $0.todaySteps != $1.todaySteps ? $0.todaySteps > $1.todaySteps : $0.user.username.localizedCompare($1.user.username) == .orderedAscending }
        let summary = { (id: String) in s.users.first(where: { $0.id == id })?.summary }
        return FriendsResponse(
            friends: friends,
            incoming: pending.filter { $0.addresseeId == uid }.compactMap { summary($0.requesterId) },
            outgoing: pending.filter { $0.requesterId == uid }.compactMap { summary($0.addresseeId) }
        )
    }

    func requestFriend(code: String) async throws -> FriendRequestResponse {
        let uid = try requireUser()
        guard (4...12).contains(code.count) else { throw Self.error("validation", "code: expected 4..12 characters") }
        return try mutate { s in
            let normalized = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard let target = s.users.first(where: { $0.friendCode == normalized }) else {
                throw Self.error("not_found", "no user with this code")
            }
            if target.id == uid { throw Self.error("self_friend", "cannot add yourself") }
            let existing = s.friendships.first { $0.involves(uid, target.id) }
            if existing?.status == .accepted { throw Self.error("already_friends", "already friends") }
            if let existing, existing.requesterId == target.id {
                // They already asked us — accept right away.
                let awards = try self.accept(&s, requester: target.id, addressee: uid)
                return FriendRequestResponse(status: "accepted", awards: awards, me: try self.loadMe(s, uid, self.todayProvider()))
            }
            if existing == nil {
                s.friendships.append(LocalFriendship(requesterId: uid, addresseeId: target.id, status: .pending))
            }
            return FriendRequestResponse(status: "requested", awards: [], me: try self.loadMe(s, uid, self.todayProvider()))
        }
    }

    func acceptFriend(_ userId: String) async throws -> AwardsMeResponse {
        let uid = try requireUser()
        try Self.validateUUID(userId)
        return try mutate { s in
            guard let f = s.friendships.first(where: { $0.involves(uid, userId) }),
                  f.status == .pending, f.requesterId == userId else {
                throw Self.error("not_found", "no pending request from this user")
            }
            let awards = try self.accept(&s, requester: userId, addressee: uid)
            return AwardsMeResponse(awards: awards, me: try self.loadMe(s, uid, self.todayProvider()))
        }
    }

    func declineFriend(_ userId: String) async throws {
        let uid = try requireUser()
        try Self.validateUUID(userId)
        try mutate { s in
            s.friendships.removeAll { $0.requesterId == userId && $0.addresseeId == uid && $0.status == .pending }
        }
    }

    func removeFriend(_ userId: String) async throws {
        let uid = try requireUser()
        try Self.validateUUID(userId)
        try mutate { s in s.friendships.removeAll { $0.involves(uid, userId) } }
    }

    func leaderboard(scope: LeaderboardScope, period: LeaderboardPeriod, today: String) async throws -> Leaderboard {
        let uid = try requireUser()
        guard LocalDates.isValid(today) else { throw Self.error("validation", "date: expected YYYY-MM-DD") }
        let s = state
        let range = Self.periodRange(period, today)
        let population: [LocalUser]
        switch scope {
        case .friends:
            let ids = Set([uid] + Self.friendIds(s, uid))
            population = s.users.filter { ids.contains($0.id) }
        case .global:
            population = s.users.filter { (!$0.hideFromGlobal && !$0.isSuspicious) || $0.id == uid }
        }
        let hour = currentHour()
        let totals = population
            .map { u in (user: u, steps: totalSteps(s, u, from: range.from, to: range.to, today: today, hour: hour)) }
            .sorted { $0.steps != $1.steps ? $0.steps > $1.steps : $0.user.username.lowercased() < $1.user.username.lowercased() }
        // RANK(): ties share a rank, the next rank skips.
        var ranked: [(user: LocalUser, steps: Int, rank: Int)] = []
        for (i, t) in totals.enumerated() {
            let rank = i > 0 && totals[i - 1].steps == t.steps ? ranked[i - 1].rank : i + 1
            ranked.append((t.user, t.steps, rank))
        }
        let top = scope == .global ? Array(ranked.prefix(Rules.globalLimit)) : ranked
        let mine = ranked.first { $0.user.id == uid }
        return Leaderboard(
            period: Leaderboard.Period(from: range.from, to: range.to),
            entries: top.map { Leaderboard.Entry(rank: $0.rank, user: $0.user.summary, steps: $0.steps, isMe: $0.user.id == uid) },
            me: mine.map { Leaderboard.MyPlace(rank: $0.rank, steps: $0.steps) }
        )
    }

    // MARK: - Debug tools (debug menu)

    /// Credits coins through the ledger, like any server-side award.
    func debugCredit(_ amount: Int) throws {
        let uid = try requireUser()
        try mutate { s in
            _ = try self.index(s, uid)
            self.credit(&s, uid, amount, "debug")
        }
    }

    func debugGrantAllItems() throws {
        let uid = try requireUser()
        try mutate { s in
            let i = try self.index(s, uid)
            for item in self.catalog.items where !s.users[i].inventory.contains(item.id) {
                s.users[i].inventory.append(item.id)
            }
        }
    }

    /// Today's gift becomes claimable again; cycle progress is kept, so repeating
    /// claim → reset walks through the whole week.
    func debugResetDailyReward() throws {
        let uid = try requireUser()
        try mutate { s in
            let i = try self.index(s, uid)
            s.users[i].rewardLastDate = nil
        }
    }

    /// Breaks the streak today and yesterday. Only days whose goal is already met are marked:
    /// their goal bonus stays paid (no double pay on re-sync), while a day that reaches its goal
    /// later counts normally.
    func debugResetStreak(today: String) throws {
        let uid = try requireUser()
        try mutate { s in
            _ = try self.index(s, uid)
            for date in [today, LocalDates.addDays(today, -1)] {
                guard var row = s.dayAwards[uid]?[date], row.goalMet else { continue }
                row.streakBroken = true
                s.dayAwards[uid]?[date] = row
            }
        }
    }

    /// A fake wolf that has no relation to the player yet sends a friend request. Returns its name.
    @discardableResult
    func debugAddIncomingRequest() throws -> String {
        let uid = try requireUser()
        return try mutate { s in
            _ = try self.index(s, uid)
            let free = s.users.first { u in u.isBot && !s.friendships.contains { $0.involves(uid, u.id) } }
            let bot: LocalUser
            if let free {
                bot = free
            } else {
                let index = s.users.filter(\.isBot).count
                let name = self.uniqueUsername(s, prefix: "Волчонок_")
                bot = LocalBots.makeBot(
                    index: index, name: name, code: self.uniqueFriendCode(s), baseSteps: 3000 + (index * 1337) % 9000,
                    registrationDate: self.todayProvider(), createdAt: self.timestamp()
                )
                s.users.append(bot)
            }
            s.friendships.append(LocalFriendship(requesterId: bot.id, addresseeId: uid, status: .pending))
            return bot.username
        }
    }

    func debugStateJSON() -> String {
        String(data: (try? Self.encoder.encode(state)) ?? Data(), encoding: .utf8) ?? "{}"
    }

    /// Wipes every local account and the file.
    func debugResetAll() {
        state = LocalState()
        token = nil
        try? FileManager.default.removeItem(at: storageURL)
        // The unreadable file the user chose to wipe is gone: saving is safe again.
        canPersist = !FileManager.default.fileExists(atPath: storageURL.path(percentEncoded: false))
        recoveredFromCorruptFile = nil
    }

    // MARK: - Rules

    private func syncSteps(_ s: inout LocalState, _ uid: String, today: String, days: [DaySteps]) throws -> [Award] {
        let user = s.users[try index(s, uid)]
        let economy = catalog.economy
        var awards: [Award] = []
        let minDate = max(user.registrationDate, LocalDates.addDays(today, -Rules.syncWindowDays))

        // Latest value per date wins inside one request; oldest first so streaks build up.
        var byDate: [String: Int] = [:]
        for d in days { byDate[d.date] = max(byDate[d.date] ?? 0, d.steps) }

        var suspicious = false
        for (date, raw) in byDate.sorted(by: { $0.key < $1.key }) {
            if date < minDate || date > today { continue }
            var steps = raw
            if steps > Rules.maxStepsPerDay {
                steps = Rules.maxStepsPerDay
                suspicious = true
            }
            // Steps for a day only grow.
            let total = max(s.steps[uid]?[date] ?? 0, steps)
            s.steps[uid, default: [:]][date] = total

            var row = s.dayAwards[uid]?[date] ?? LocalDayAward()
            let earned = Self.stepCoins(total, economy)
            let stepDelta = earned - row.stepCoins
            if stepDelta > 0 {
                credit(&s, uid, stepDelta, "steps", ref: date)
                awards.append(Award(date: date, kind: "steps", coins: stepDelta))
            }
            row.stepCoins = max(earned, row.stepCoins)

            if !row.goalMet && total >= user.dailyGoal {
                let streakBefore = Self.consecutiveGoalDays(s, uid, before: date)
                let goalBonus = economy.goalBonus
                let streakBonus = min(max(streakBefore + 1, 0), economy.streakBonusCap)
                credit(&s, uid, goalBonus, "goal", ref: date)
                credit(&s, uid, streakBonus, "streak", ref: date)
                awards.append(Award(date: date, kind: "goal", coins: goalBonus))
                awards.append(Award(date: date, kind: "streak", coins: streakBonus))
                row.goalMet = true
                row.streakBroken = false
                row.goalBonus += goalBonus
                row.streakBonus += streakBonus
            }
            s.dayAwards[uid, default: [:]][date] = row
        }

        if suspicious, let i = s.users.firstIndex(where: { $0.id == uid }) { s.users[i].isSuspicious = true }
        return awards
    }

    private static func stepCoins(_ steps: Int, _ e: EconomyConfig) -> Int {
        min(steps / max(e.stepsPerCoin, 1), e.maxStepCoinsPerDay)
    }

    private static func goalDates(_ s: LocalState, _ uid: String) -> Set<String> {
        Set((s.dayAwards[uid] ?? [:]).filter { $0.value.goalMet && !$0.value.streakBroken }.keys)
    }

    private static func consecutiveGoalDays(_ s: LocalState, _ uid: String, before date: String) -> Int {
        let set = goalDates(s, uid)
        var n = 0
        var cursor = LocalDates.addDays(date, -1)
        while set.contains(cursor) {
            n += 1
            cursor = LocalDates.addDays(cursor, -1)
        }
        return n
    }

    /// Streak ending today, or yesterday while today's goal isn't met yet.
    private static func currentStreak(_ s: LocalState, _ uid: String, today: String) -> Int {
        let set = goalDates(s, uid)
        var cursor = set.contains(today) ? today : LocalDates.addDays(today, -1)
        var n = 0
        while set.contains(cursor) {
            n += 1
            cursor = LocalDates.addDays(cursor, -1)
        }
        return n
    }

    private func accept(_ s: inout LocalState, requester: String, addressee: String) throws -> [Award] {
        guard let i = s.friendships.firstIndex(where: { $0.requesterId == requester && $0.addresseeId == addressee && $0.status == .pending }) else {
            throw Self.error("not_found", "no pending request from this user")
        }
        s.friendships[i].status = .accepted
        // Both sides get the bonus while they have slots left; only the caller's is returned.
        var mine: Award?
        for id in [requester, addressee].sorted() {
            let other = id == requester ? addressee : requester
            if let award = grantFriendBonus(&s, id, friendId: other), id == addressee { mine = award }
        }
        return mine.map { [$0] } ?? []
    }

    private func grantFriendBonus(_ s: inout LocalState, _ uid: String, friendId: String) -> Award? {
        guard let i = s.users.firstIndex(where: { $0.id == uid }) else { return nil }
        let e = catalog.economy
        guard s.users[i].friendBonusCount < e.friendBonusLimit else { return nil }
        // Paid at most once per distinct friend: remove + re-add gives nothing.
        if s.ledger.contains(where: { $0.userId == uid && $0.reason == "friend" && $0.ref == friendId }) { return nil }
        s.users[i].friendBonusCount += 1
        credit(&s, uid, e.friendBonus, "friend", ref: friendId)
        return Award(date: todayProvider(), kind: "friend", coins: e.friendBonus)
    }

    private static func friendIds(_ s: LocalState, _ uid: String) -> [String] {
        s.friendships
            .filter { $0.status == .accepted && ($0.requesterId == uid || $0.addresseeId == uid) }
            .map { $0.other(than: uid) }
    }

    static func periodRange(_ period: LeaderboardPeriod, _ date: String) -> (from: String?, to: String?) {
        switch period {
        case .day: (date, date)
        case .week: { let w = LocalDates.isoWeek(date); return (w.from, w.to) }()
        case .month: { let m = LocalDates.monthRange(date); return (m.from, m.to) }()
        case .all: (nil, nil)
        }
    }

    // MARK: - Steps lookup

    private func stepsOn(_ s: LocalState, _ u: LocalUser, date: String, today: String, hour: Int) -> Int {
        if let bot = u.bot {
            return date >= u.registrationDate ? LocalBots.steps(bot, date: date, today: today, hour: hour) : 0
        }
        return s.steps[u.id]?[date] ?? 0
    }

    private func totalSteps(_ s: LocalState, _ u: LocalUser, from: String?, to: String?, today: String, hour: Int) -> Int {
        if let bot = u.bot {
            let start = max(from ?? u.registrationDate, u.registrationDate)
            let end = min(to ?? today, today)
            return LocalDates.days(from: start, to: end).reduce(0) { $0 + LocalBots.steps(bot, date: $1, today: today, hour: hour) }
        }
        return (s.steps[u.id] ?? [:]).reduce(0) { sum, kv in
            if let from, kv.key < from { return sum }
            if let to, kv.key > to { return sum }
            return sum + kv.value
        }
    }

    private func currentHour() -> Int { Calendar.current.component(.hour, from: nowProvider()) }

    // MARK: - Users & sessions

    private func createUser(_ s: inout LocalState, deviceId: String?, appleSub: String?, timezone: String) -> String {
        let today = todayProvider()
        let createdAt = timestamp()
        if seedBots && s.botsSeededOn == nil {
            s.users.append(contentsOf: LocalBots.seedUsers(today: today, createdAt: createdAt))
            s.botsSeededOn = today
        }
        let user = LocalUser(
            id: UUID().uuidString.lowercased(), username: uniqueUsername(s, prefix: "wolf_"), friendCode: uniqueFriendCode(s),
            deviceId: deviceId, appleSub: appleSub, balance: 0, dailyGoal: Rules.defaultDailyGoal, timezone: timezone,
            hideFromGlobal: false, isSuspicious: false, registrationDate: today, rewardProgress: 0, rewardLastDate: nil,
            exclusiveClaimed: false, friendBonusCount: 0, createdAt: createdAt, inventory: [], equipped: [:], bot: nil
        )
        s.users.append(user)
        credit(&s, user.id, catalog.economy.signupBonus, "signup")
        // Offline the pack would be empty: the first fake wolf knocks on the door.
        if seedBots, let bot = s.users.first(where: \.isBot) {
            s.friendships.append(LocalFriendship(requesterId: bot.id, addresseeId: user.id, status: .pending))
        }
        return user.id
    }

    private func session(_ s: inout LocalState, _ uid: String, isNew: Bool) -> AuthResponse {
        let token = UUID().uuidString + UUID().uuidString
        s.sessions[token] = uid
        self.token = token
        // `loadMe` without a date uses the user's "today".
        let me = (try? loadMe(s, uid, todayProvider()))!
        return AuthResponse(token: token, me: me, isNew: isNew)
    }

    private func uniqueUsername(_ s: LocalState, prefix: String) -> String {
        while true {
            let name = "\(prefix)\(Int.random(in: 1000..<1_000_000))"
            if !s.users.contains(where: { $0.username.lowercased() == name.lowercased() }) { return name }
        }
    }

    private func uniqueFriendCode(_ s: LocalState) -> String {
        while true {
            let code = String((0..<6).map { _ in Rules.friendCodeAlphabet.randomElement()! })
            if !s.users.contains(where: { $0.friendCode == code }) { return code }
        }
    }

    private func requireUser() throws -> String {
        guard let token else { throw Self.error("unauthorized", "missing bearer token") }
        guard let uid = state.sessions[token] else { throw Self.error("unauthorized", "invalid session") }
        return uid
    }

    private func index(_ s: LocalState, _ uid: String) throws -> Int {
        guard let i = s.users.firstIndex(where: { $0.id == uid }) else { throw Self.error("not_found", "user not found") }
        return i
    }

    private func loadMe(_ s: LocalState, _ uid: String, _ today: String) throws -> Me {
        let u = s.users[try index(s, uid)]
        return Me(
            id: u.id, username: u.username, friendCode: u.friendCode, balance: u.balance, dailyGoal: u.dailyGoal,
            timezone: u.timezone, hideFromGlobal: u.hideFromGlobal, createdAt: u.createdAt,
            registrationDate: u.registrationDate, equipped: u.equippedValue, inventory: u.inventory,
            streak: Self.currentStreak(s, uid, today: today),
            todaySteps: s.steps[uid]?[today] ?? 0,
            dailyReward: DailyRewardState(
                claimedInCycle: u.rewardProgress,
                claimedToday: u.rewardLastDate.map { $0 >= today } ?? false,
                rewards: Rules.dailyRewards,
                exclusiveItemId: Rules.exclusiveItemId,
                exclusiveClaimed: u.exclusiveClaimed
            )
        )
    }

    /// The only way the balance changes: always paired with a ledger entry.
    private func credit(_ s: inout LocalState, _ uid: String, _ delta: Int, _ reason: String, ref: String? = nil) {
        guard delta != 0, let i = s.users.firstIndex(where: { $0.id == uid }) else { return }
        s.users[i].balance += delta
        s.ledger.append(LocalLedgerEntry(userId: uid, delta: delta, reason: reason, ref: ref, at: timestamp()))
    }

    // MARK: - Storage

    /// Applies `body` to a copy and commits it only once it is written to disk.
    /// On a write error nothing changes (state and token) and `internal` is thrown.
    @discardableResult
    private func mutate<T>(_ body: (inout LocalState) throws -> T) throws -> T {
        var copy = state
        let tokenBefore = token
        let result: T
        do {
            result = try body(&copy)
            try save(copy)
        } catch {
            token = tokenBefore
            throw error
        }
        state = copy
        return result
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private func save(_ state: LocalState) throws {
        guard canPersist else {
            throw Self.error("internal", "Локальные данные не сохраняются: файл повреждён и не был отложен")
        }
        do {
            let dir = storageURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try Self.encoder.encode(state).write(to: storageURL, options: .atomic)
        } catch {
            throw Self.error("internal", "Не удалось сохранить локальные данные: \(error.localizedDescription)")
        }
        // Application Support is backed up by default; local debug data must not leave the device.
        var url = storageURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }

    private func timestamp() -> String { ISO8601DateFormatter().string(from: nowProvider()) }

    // MARK: - Validation & errors

    private static let statuses: [String: Int] = [
        "unauthorized": 401, "validation": 400, "not_found": 404, "insufficient_funds": 409,
        "already_owned": 409, "not_owned": 409, "already_claimed": 409, "username_taken": 409,
        "self_friend": 400, "already_friends": 409, "forbidden": 403, "internal": 500,
    ]

    static func error(_ code: String, _ message: String) -> APIError {
        APIError(status: statuses[code] ?? 500, code: code, message: message)
    }

    static func isValidUsername(_ name: String) -> Bool {
        name.range(of: "^[A-Za-z0-9_А-Яа-яЁё]{3,20}$", options: .regularExpression) != nil
    }

    private func validateTimezone(_ tz: String) throws {
        guard tz.count <= 64, TimeZone(identifier: tz) != nil else { throw Self.error("validation", "timezone: unknown time zone") }
    }

    private static func validateUUID(_ id: String) throws {
        guard UUID(uuidString: id) != nil else { throw error("validation", "userId: invalid uuid") }
    }
}
#endif
