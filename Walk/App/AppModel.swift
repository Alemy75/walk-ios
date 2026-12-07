import Foundation
import Observation

/// Single source of app state. Server is authoritative for coins, inventory and streak;
/// HealthKit is authoritative for today's live step count.
@Observable
final class AppModel {
    enum Phase { case loading, onboarding, ready }

    struct EarnedToast: Equatable, Identifiable {
        let id = UUID()
        let coins: Int
    }

    // MARK: State

    var phase: Phase = .loading
    var config: AppConfig = Persisted.config ?? .fallback
    var me: Me? = Persisted.me(for: BackendMode.current)
    /// Day (`DayKey`) the cached `me` was fetched for; its day-scoped fields are ignored on other days.
    private(set) var meDay: String? = Persisted.meDay(for: BackendMode.current)
    var healthTodaySteps = 0
    /// Day `healthTodaySteps` was read for.
    private var healthDay: String?
    /// Generation of the sync in flight (nil — none). Tied to the session generation so a sync
    /// left over from a previous session/mode doesn't block the new one.
    private var syncingGeneration: Int?
    /// A refresh requested while a sync was running: run once more afterwards (value = force).
    @ObservationIgnored private var pendingRefresh: Bool?
    /// Drops responses from an old session or older than the `me` already shown.
    @ObservationIgnored private var gate = ResponseGate()
    var isSyncing: Bool { syncingGeneration != nil && syncingGeneration == gate.generation }
    var earned: EarnedToast?
    var notice: String?

    #if DEBUG
    /// Debug menu (Profile → Отладка, or shake).
    var showDebugMenu = false
    /// Onboarding failed with a network error in remote mode.
    var serverUnreachable = false
    private(set) var moodOverride: WolfMood?
    private(set) var hourOverride: Int?
    #endif

    var apiBaseURL: String {
        didSet { UserDefaults.standard.set(apiBaseURL, forKey: Keys.baseURL); remote.baseURL = Self.url(apiBaseURL) }
    }

    var useMockSteps: Bool {
        didSet {
            UserDefaults.standard.set(useMockSteps, forKey: Keys.mockSteps)
            steps = Self.makeProvider(mock: useMockSteps)
            #if DEBUG
            DayKey.debugOffsetAllowed = useMockSteps
            #endif
        }
    }

    // MARK: Derived

    var todaySteps: Int {
        Self.todaySteps(health: healthTodaySteps, healthDay: healthDay, me: me, meDay: meDay, today: DayKey.today())
    }

    /// True when the cached `me` describes today (its `todaySteps` / `dailyReward.claimedToday` are current).
    var meIsToday: Bool { meDay == DayKey.today() }

    /// Values read on another day (cache from yesterday, offline after midnight) don't count for today.
    static func todaySteps(health: Int, healthDay: String?, me: Me?, meDay: String?, today: String) -> Int {
        let fromHealth = healthDay == today ? health : 0
        let fromServer = meDay == today ? (me?.todaySteps ?? 0) : 0
        return max(fromHealth, fromServer)
    }
    var dailyGoal: Int { me?.dailyGoal ?? 6000 }
    var goalProgress: Double { min(Double(todaySteps) / Double(max(dailyGoal, 1)), 1) }

    /// Hour of day for the wolf and the sky (debug override in DEBUG).
    var currentHour: Int {
        #if DEBUG
        if let hourOverride { return hourOverride }
        #endif
        return Calendar.current.component(.hour, from: Date())
    }

    var mood: WolfMood {
        #if DEBUG
        if let moodOverride { return moodOverride }
        #endif
        return WolfMood.from(steps: todaySteps, hour: currentHour, thresholds: config.wolfThresholds)
    }

    var appleSignInEnabled: Bool {
        Bundle.main.object(forInfoDictionaryKey: "WalkAppleSignInEnabled") as? Bool ?? false
    }

    // MARK: Internals

    /// The real server client (always exists; used in `.remote` mode).
    let remote: APIClient
    #if DEBUG
    /// On-device backend; created on first use of local mode.
    @ObservationIgnored private var _local: LocalBackend?
    var localBackend: LocalBackend {
        if let _local { return _local }
        let l = LocalBackend(token: Keychain.get(Keys.token(.local)))
        _local = l
        return l
    }
    #endif

    private(set) var backendMode: BackendMode = BackendMode.current

    /// The backend for the current mode.
    var api: any WalkAPI {
        #if DEBUG
        if backendMode == .local { return localBackend }
        #endif
        return remote
    }

    private(set) var steps: StepsProvider
    private var lastSync: (date: Date, steps: Int)?

    private enum Keys {
        static let baseURL = "settings.apiBaseURL"
        static let mockSteps = "debug.useMockSteps"
        /// Separate sessions per mode so switching never loses either account.
        static func authMethod(_ mode: BackendMode) -> String { mode == .remote ? "auth.method" : "auth.method.local" }
        static func token(_ mode: BackendMode) -> String { mode == .remote ? "session.token" : "session.token.local" }
        static func deviceId(_ mode: BackendMode) -> String { mode == .remote ? "deviceId" : "deviceId.local" }
        static let moodOverride = "debug.moodOverride"
        static let hourOverride = "debug.hourOverride"
    }

    init() {
        let defaultURL = Bundle.main.object(forInfoDictionaryKey: "WalkAPIBaseURL") as? String ?? "http://localhost:8080"
        let base = UserDefaults.standard.string(forKey: Keys.baseURL) ?? defaultURL
        #if targetEnvironment(simulator)
        let mock = UserDefaults.standard.object(forKey: Keys.mockSteps) as? Bool ?? true
        #else
        let mock = UserDefaults.standard.object(forKey: Keys.mockSteps) as? Bool ?? false
        #endif
        apiBaseURL = base
        useMockSteps = mock
        steps = Self.makeProvider(mock: mock)
        remote = APIClient(baseURL: Self.url(base), token: Keychain.get(Keys.token(.remote)))
        #if DEBUG
        DayKey.debugOffsetAllowed = mock
        moodOverride = UserDefaults.standard.string(forKey: Keys.moodOverride).flatMap(WolfMood.init(rawValue:))
        hourOverride = UserDefaults.standard.object(forKey: Keys.hourOverride) as? Int
        SceneArt.debugHourOverride = hourOverride
        #endif
    }

    /// Device sign-in id; the local backend gets its own so signing out there never touches the server account.
    private func deviceId() -> String {
        guard backendMode == .local else { return Keychain.deviceId() }
        if let id = Keychain.get(Keys.deviceId(.local)) { return id }
        let id = UUID().uuidString
        Keychain.set(id, for: Keys.deviceId(.local))
        return id
    }

    private static func url(_ s: String) -> URL {
        URL(string: s.trimmingCharacters(in: .whitespaces)) ?? URL(string: "http://localhost:8080")!
    }

    private static func makeProvider(mock: Bool) -> StepsProvider {
        #if DEBUG
        mock ? DebugStepsProvider() : HealthKitStepsProvider()
        #else
        mock ? MockStepsProvider() : HealthKitStepsProvider()
        #endif
    }

    // MARK: Lifecycle

    /// Called from `application(_:didFinishLaunchingWithOptions:)`, also on background relaunches by
    /// HealthKit: the step observer has to be registered there for background delivery to work.
    func didFinishLaunching() {
        guard api.token != nil else { return }
        phase = .ready
        startObservingSteps()
    }

    func start() async {
        Task { await loadConfig() }
        if api.token == nil {
            phase = .onboarding
            return
        }
        phase = .ready
        startObservingSteps()
        await refresh(force: true)
    }

    /// Idempotent per provider. The observer's background-delivery completion waits for the sync.
    private func startObservingSteps() {
        steps.startObserving { [weak self] in await self?.refresh(force: true) }
    }

    func loadConfig() async {
        if let c = try? await api.config() {
            config = c
            Persisted.config = c
        }
    }

    /// Onboarding finish: Health access → reminders → account.
    func completeOnboarding(appleIdentityToken: String? = nil) async -> Bool {
        do {
            try await steps.requestAuthorization()
        } catch {
            // Denied or unavailable — the app still works, the wolf just won't move.
        }
        if ReminderScheduler.isEnabled { _ = await ReminderScheduler.requestPermission() }
        let gen = gate.generation
        do {
            let res: AuthResponse
            if let appleIdentityToken {
                res = try await api.authApple(identityToken: appleIdentityToken, timezone: DayKey.timezone)
                UserDefaults.standard.set("apple", forKey: Keys.authMethod(backendMode))
            } else {
                res = try await api.authDevice(deviceId: deviceId(), timezone: DayKey.timezone)
                UserDefaults.standard.set("device", forKey: Keys.authMethod(backendMode))
            }
            // The backend was switched meanwhile (DEBUG): this account belongs to the other mode.
            guard gen == gate.generation else { return false }
            #if DEBUG
            serverUnreachable = false
            #endif
            gate.invalidate() // new session: anything still in flight from before is stale
            setSession(token: res.token, me: res.me)
            phase = .ready
            startObservingSteps()
            await refresh(force: true)
            return true
        } catch {
            guard gen == gate.generation else { return false }
            #if DEBUG
            if backendMode == .remote, (error as? APIError)?.code == "network" {
                serverUnreachable = true
                notice = "Сервер недоступен. Можно включить локальный режим."
                return false
            }
            #endif
            notice = message(for: error)
            return false
        }
    }

    private func setSession(token: String?, me: Me?) {
        api.token = token
        Keychain.set(token, for: Keys.token(backendMode))
        gate.markNewest()
        apply(me, day: me == nil ? nil : DayKey.today())
    }

    /// Replaces `me`; `day` is the `DayKey` it was fetched for.
    private func apply(_ me: Me?, day: String?) {
        self.me = me
        meDay = day
        Persisted.setMe(me, day: day, for: backendMode)
    }

    /// Applies a response's `me` unless a newer one was applied or the session changed meanwhile.
    @discardableResult
    private func apply(_ me: Me, ticket: ResponseGate.Ticket, day: String) -> Bool {
        guard gate.finish(ticket) else { return false }
        apply(me, day: day)
        return true
    }

    // MARK: Sync

    /// Reads HealthKit and pushes the last 7 days to the server (throttled unless `force`).
    /// One sync at a time per session; a refresh requested meanwhile runs right after it.
    func refresh(force: Bool = false) async {
        guard phase == .ready else { return }
        guard !isSyncing else {
            pendingRefresh = (pendingRefresh ?? false) || force
            return
        }
        let gen = gate.generation
        syncingGeneration = gen
        defer { if syncingGeneration == gen { syncingGeneration = nil } }
        var force = force
        while true {
            pendingRefresh = nil
            await sync(force: force, generation: gen)
            guard let next = pendingRefresh, gen == gate.generation, phase == .ready else { break }
            force = next
        }
    }

    private func sync(force: Bool, generation gen: Int) async {
        let today = DayKey.today()
        let days: [DaySteps]
        do {
            days = try await steps.dailySteps(days: 7)
        } catch {
            // E.g. the phone is locked (Health data is encrypted): keep the last value, don't push an empty sync.
            return
        }
        guard gen == gate.generation else { return }
        healthTodaySteps = days.first(where: { $0.date == today })?.steps ?? 0
        healthDay = today

        if !force, let last = lastSync, last.steps == healthTodaySteps, Date().timeIntervalSince(last.date) < 300 {
            return
        }
        let api = self.api
        let ticket = gate.issue(.sync)
        do {
            let res = try await api.sync(today: today, timezone: DayKey.timezone, days: days)
            apply(res.me, ticket: ticket, day: today)
            guard gen == gate.generation else { return }
            lastSync = (Date(), healthTodaySteps)
            celebrate(res.awards)
        } catch {
            gate.finish(ticket)
            await handle(error, generation: gen)
        }
        guard gen == gate.generation else { return }
        scheduleReminders()
    }

    private func celebrate(_ awards: [Award]) {
        let total = awards.reduce(0) { $0 + $1.coins }
        if total > 0 { earned = EarnedToast(coins: total) }
    }

    func scheduleReminders() {
        guard let me else { return }
        // A `me` cached on another day says nothing about today's gift.
        ReminderScheduler.update(todaySteps: todaySteps, goal: me.dailyGoal, giftClaimedToday: meIsToday && me.dailyReward.claimedToday)
    }

    // MARK: Actions

    @discardableResult
    func claimDailyReward() async -> ClaimResponse? {
        let (api, today, ticket) = (self.api, DayKey.today(), gate.issue(.mutation))
        do {
            let res = try await api.claimDaily(today: today)
            apply(res.me, ticket: ticket, day: today)
            guard ticket.generation == gate.generation else { return nil }
            scheduleReminders()
            return res
        } catch {
            gate.finish(ticket)
            await handle(error, generation: ticket.generation)
            return nil
        }
    }

    func buy(_ item: Item) async -> Bool {
        let (api, today, ticket) = (self.api, DayKey.today(), gate.issue(.mutation))
        do {
            apply(try await api.buy(itemId: item.id), ticket: ticket, day: today)
            return ticket.generation == gate.generation
        } catch {
            gate.finish(ticket)
            await handle(error, generation: ticket.generation)
            return false
        }
    }

    func equip(_ slot: Slot, _ itemId: String?) async {
        guard var optimistic = me else { return }
        let (previous, previousDay) = (optimistic, meDay)
        optimistic.equipped[slot] = itemId
        let (api, today, ticket) = (self.api, DayKey.today(), gate.issue(.mutation))
        gate.markApplied(ticket) // older responses in flight must not undo the optimistic change
        apply(optimistic, day: previousDay)
        do {
            apply(try await api.equip(slot: slot, itemId: itemId), ticket: ticket, day: today)
        } catch {
            if gate.finish(ticket) { apply(previous, day: previousDay) }
            await handle(error, generation: ticket.generation)
        }
    }

    func updateProfile(_ patch: ProfilePatch) async -> Bool {
        let (api, today, ticket) = (self.api, DayKey.today(), gate.issue(.mutation))
        do {
            apply(try await api.updateMe(patch), ticket: ticket, day: today)
            guard ticket.generation == gate.generation else { return false }
            scheduleReminders()
            return true
        } catch {
            gate.finish(ticket)
            await handle(error, generation: ticket.generation)
            return false
        }
    }

    /// `me` returned by a request made elsewhere (friends, invites) — just now, so it's the newest.
    func applyServerMe(_ me: Me, awards: [Award] = []) {
        gate.markNewest()
        apply(me, day: DayKey.today())
        celebrate(awards)
    }

    func deleteAccount() async -> Bool {
        let (api, gen) = (self.api, gate.generation)
        do {
            try await api.deleteMe()
            guard gen == gate.generation else { return false }
            signOutLocally()
            return true
        } catch {
            await handle(error, generation: gen)
            return false
        }
    }

    func signOutLocally() {
        gate.invalidate()
        setSession(token: nil, me: nil)
        Keychain.set(nil, for: Keys.deviceId(backendMode)) // new device id → a fresh account next time
        UserDefaults.standard.removeObject(forKey: Keys.authMethod(backendMode))
        lastSync = nil
        healthDay = nil
        phase = .onboarding
    }

    // MARK: Errors

    func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    /// `gen` — session generation captured before the failed request; errors from an older
    /// session (signed out, switched backend) are dropped.
    private func handle(_ error: Error, generation gen: Int) async {
        guard gen == gate.generation else { return }
        if let apiError = error as? APIError, apiError.code == "unauthorized" {
            // Device accounts can silently sign back in; Apple accounts go through onboarding.
            if phase == .ready, UserDefaults.standard.string(forKey: Keys.authMethod(backendMode)) == "device" {
                let res = try? await api.authDevice(deviceId: deviceId(), timezone: DayKey.timezone)
                guard gen == gate.generation else { return }
                if let res {
                    setSession(token: res.token, me: res.me)
                    return
                }
            }
            gate.invalidate()
            setSession(token: nil, me: nil)
            phase = .onboarding
            return
        }
        notice = message(for: error)
    }
}

#if DEBUG
// MARK: - Debug (backend mode, overrides, local data tools)

extension AppModel {
    /// Switches the backend and reloads config + me; lands on onboarding if that mode has no session.
    func switchBackend(to mode: BackendMode) async {
        guard mode != backendMode else { return }
        gate.invalidate() // responses still in flight belong to the old mode
        UserDefaults.standard.set(mode.rawValue, forKey: BackendMode.storageKey)
        backendMode = mode
        serverUnreachable = false
        lastSync = nil
        healthTodaySteps = 0
        healthDay = nil
        me = Persisted.me(for: mode)
        meDay = Persisted.meDay(for: mode)
        if mode == .local { localBackend.token = Keychain.get(Keys.token(.local)) }
        await reloadSession()
    }

    /// Re-reads config and the session of the current mode.
    func reloadSession() async {
        await loadConfig()
        guard api.token != nil else {
            apply(nil, day: nil)
            phase = .onboarding
            return
        }
        phase = .ready
        startObservingSteps()
        await reloadMe()
        await refresh(force: true)
    }

    func reloadMe() async {
        let (api, today, ticket) = (self.api, DayKey.today(), gate.issue(.sync))
        do {
            apply(try await api.me(today: today), ticket: ticket, day: today)
        } catch {
            gate.finish(ticket)
            await handle(error, generation: ticket.generation)
        }
    }

    /// Onboarding couldn't reach the server: switch to local mode and finish there.
    func continueOnboardingLocally() async {
        await switchBackend(to: .local)
        if phase == .onboarding { _ = await completeOnboarding() }
    }

    var hasDebugOverrides: Bool { moodOverride != nil || hourOverride != nil || backendMode == .local || DayKey.debugDayOffset != 0 }

    func setMoodOverride(_ mood: WolfMood?) {
        moodOverride = mood
        UserDefaults.standard.set(mood?.rawValue, forKey: Keys.moodOverride)
    }

    func setHourOverride(_ hour: Int?) {
        hourOverride = hour
        SceneArt.debugHourOverride = hour
        if let hour { UserDefaults.standard.set(hour, forKey: Keys.hourOverride) } else { UserDefaults.standard.removeObject(forKey: Keys.hourOverride) }
    }

    /// Runs a local-data tool, then reloads `me` so the UI shows the result.
    func localDebug(_ action: (LocalBackend) throws -> Void) async {
        guard backendMode == .local else { return }
        do {
            try action(localBackend)
        } catch {
            notice = message(for: error)
        }
        await reloadMe()
    }

    /// Moves the local clock one day forward (local mode only).
    func advanceDebugDay() async {
        guard backendMode == .local else { return }
        DayKey.debugDayOffset += 1
        if useMockSteps { DebugStepsProvider.set(0, for: DayKey.today()) }
        lastSync = nil
        await reloadMe()
        await refresh(force: true)
    }

    func resetDebugDay() async {
        DayKey.debugDayOffset = 0
        lastSync = nil
        await reloadMe()
        await refresh(force: true)
    }

    /// Wipes every local account; the local session goes with it.
    func resetLocalData() async {
        localBackend.debugResetAll()
        Keychain.set(nil, for: Keys.token(.local))
        Persisted.setMe(nil, day: nil, for: .local)
        DayKey.debugDayOffset = 0
        if backendMode == .local {
            gate.invalidate()
            me = nil
            meDay = nil
            lastSync = nil
            phase = .onboarding
        }
    }
}
#endif

/// Small JSON cache so the wolf renders instantly and offline.
private enum Persisted {
    static var config: AppConfig? {
        get { load("cache.config") }
        set { save(newValue, "cache.config") }
    }

    static func me(for mode: BackendMode) -> Me? { load(key(mode)) }
    /// `DayKey` the cached `me` was fetched for (nil for caches written before it was stored → treated as stale).
    static func meDay(for mode: BackendMode) -> String? { UserDefaults.standard.string(forKey: key(mode) + ".day") }
    static func setMe(_ me: Me?, day: String?, for mode: BackendMode) {
        save(me, key(mode))
        UserDefaults.standard.set(me == nil ? nil : day, forKey: key(mode) + ".day")
    }
    private static func key(_ mode: BackendMode) -> String { mode == .remote ? "cache.me" : "cache.me.local" }

    private static func load<T: Decodable>(_ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func save<T: Encodable>(_ value: T?, _ key: String) {
        if let value, let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

/// Decides whether a response may replace `me`.
/// - Generation: bumped on sign-out, account deletion, onboarding, backend switch; anything
///   requested before is dropped (results and errors).
/// - Sequence: each request gets a number when issued; a response older than the `me` already
///   applied is dropped. A sync/reload response is also dropped if a mutation (claim, buy, equip,
///   profile) was in flight while it ran — the server may have served it before the mutation, so
///   its `me` could undo the mutation (old hat, gift unclaimed). The next sync catches up.
struct ResponseGate {
    enum Kind { case sync, mutation }

    struct Ticket: Equatable {
        let generation: Int
        let seq: Int
        let kind: Kind
    }

    private(set) var generation = 0
    private var issued = 0
    private var applied = 0
    private var mutationsInFlight = 0
    /// Value of `issued` when the last mutation finished.
    private var lastMutationEnd = 0

    mutating func issue(_ kind: Kind) -> Ticket {
        issued += 1
        if kind == .mutation { mutationsInFlight += 1 }
        return Ticket(generation: generation, seq: issued, kind: kind)
    }

    /// Ends the request (call exactly once per ticket, also on failure).
    /// Returns true if its result may be applied; it then counts as the newest applied.
    @discardableResult
    mutating func finish(_ t: Ticket) -> Bool {
        guard t.generation == generation else { return false }
        if t.kind == .mutation {
            mutationsInFlight = max(0, mutationsInFlight - 1)
            lastMutationEnd = issued
        }
        guard t.seq >= applied else { return false }
        if t.kind == .sync, mutationsInFlight > 0 || lastMutationEnd >= t.seq { return false }
        applied = t.seq
        return true
    }

    /// A local change made on behalf of `t` (optimistic update) is now the newest.
    mutating func markApplied(_ t: Ticket) {
        guard t.generation == generation else { return }
        applied = max(applied, t.seq)
    }

    /// Something applied right now outside a request (new session, `me` from elsewhere) is the newest.
    mutating func markNewest() {
        issued += 1
        applied = issued
    }

    /// New session: everything in flight is stale.
    mutating func invalidate() {
        generation += 1
        mutationsInFlight = 0
    }
}
