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
    var me: Me? = Persisted.me
    var healthTodaySteps = 0
    var isSyncing = false
    var earned: EarnedToast?
    var notice: String?

    var apiBaseURL: String {
        didSet { UserDefaults.standard.set(apiBaseURL, forKey: Keys.baseURL); api.baseURL = Self.url(apiBaseURL) }
    }

    var useMockSteps: Bool {
        didSet {
            UserDefaults.standard.set(useMockSteps, forKey: Keys.mockSteps)
            steps = Self.makeProvider(mock: useMockSteps)
        }
    }

    // MARK: Derived

    var todaySteps: Int { max(healthTodaySteps, me?.todaySteps ?? 0) }
    var dailyGoal: Int { me?.dailyGoal ?? 6000 }
    var goalProgress: Double { min(Double(todaySteps) / Double(max(dailyGoal, 1)), 1) }

    var mood: WolfMood {
        WolfMood.from(steps: todaySteps, hour: Calendar.current.component(.hour, from: Date()), thresholds: config.wolfThresholds)
    }

    var appleSignInEnabled: Bool {
        Bundle.main.object(forInfoDictionaryKey: "WalkAppleSignInEnabled") as? Bool ?? false
    }

    // MARK: Internals

    let api: APIClient
    private(set) var steps: StepsProvider
    private var lastSync: (date: Date, steps: Int)?

    private enum Keys {
        static let baseURL = "settings.apiBaseURL"
        static let mockSteps = "debug.useMockSteps"
        static let authMethod = "auth.method"
        static let token = "session.token"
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
        api = APIClient(baseURL: Self.url(base), token: Keychain.get(Keys.token))
    }

    private static func url(_ s: String) -> URL {
        URL(string: s.trimmingCharacters(in: .whitespaces)) ?? URL(string: "http://localhost:8080")!
    }

    private static func makeProvider(mock: Bool) -> StepsProvider {
        mock ? MockStepsProvider() : HealthKitStepsProvider()
    }

    // MARK: Lifecycle

    func start() async {
        Task { await loadConfig() }
        if api.token == nil {
            phase = .onboarding
            return
        }
        phase = .ready
        steps.startObserving { [weak self] in Task { await self?.refresh(force: true) } }
        await refresh(force: true)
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
        do {
            let res: AuthResponse
            if let appleIdentityToken {
                res = try await api.authApple(identityToken: appleIdentityToken, timezone: DayKey.timezone)
                UserDefaults.standard.set("apple", forKey: Keys.authMethod)
            } else {
                res = try await api.authDevice(deviceId: Keychain.deviceId(), timezone: DayKey.timezone)
                UserDefaults.standard.set("device", forKey: Keys.authMethod)
            }
            setSession(token: res.token, me: res.me)
            phase = .ready
            steps.startObserving { [weak self] in Task { await self?.refresh(force: true) } }
            await refresh(force: true)
            return true
        } catch {
            notice = message(for: error)
            return false
        }
    }

    private func setSession(token: String?, me: Me?) {
        api.token = token
        Keychain.set(token, for: Keys.token)
        apply(me)
    }

    private func apply(_ me: Me?) {
        self.me = me
        Persisted.me = me
    }

    // MARK: Sync

    /// Reads HealthKit and pushes the last 7 days to the server (throttled unless `force`).
    func refresh(force: Bool = false) async {
        guard phase == .ready, !isSyncing else { return }
        let days = (try? await steps.dailySteps(days: 7)) ?? []
        let today = DayKey.today()
        healthTodaySteps = days.first(where: { $0.date == today })?.steps ?? 0

        if !force, let last = lastSync, last.steps == healthTodaySteps, Date().timeIntervalSince(last.date) < 300 {
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let res = try await api.sync(today: today, timezone: DayKey.timezone, days: days)
            apply(res.me)
            lastSync = (Date(), healthTodaySteps)
            celebrate(res.awards)
        } catch {
            await handle(error)
        }
        scheduleReminders()
    }

    private func celebrate(_ awards: [Award]) {
        let total = awards.reduce(0) { $0 + $1.coins }
        if total > 0 { earned = EarnedToast(coins: total) }
    }

    func scheduleReminders() {
        guard let me else { return }
        ReminderScheduler.update(todaySteps: todaySteps, goal: me.dailyGoal, giftClaimedToday: me.dailyReward.claimedToday)
    }

    // MARK: Actions

    @discardableResult
    func claimDailyReward() async -> ClaimResponse? {
        do {
            let res = try await api.claimDaily(today: DayKey.today())
            apply(res.me)
            scheduleReminders()
            return res
        } catch {
            await handle(error)
            return nil
        }
    }

    func buy(_ item: Item) async -> Bool {
        do {
            apply(try await api.buy(itemId: item.id))
            return true
        } catch {
            await handle(error)
            return false
        }
    }

    func equip(_ slot: Slot, _ itemId: String?) async {
        guard var optimistic = me else { return }
        let previous = optimistic
        optimistic.equipped[slot] = itemId
        apply(optimistic)
        do {
            apply(try await api.equip(slot: slot, itemId: itemId))
        } catch {
            apply(previous)
            await handle(error)
        }
    }

    func updateProfile(_ patch: ProfilePatch) async -> Bool {
        do {
            apply(try await api.updateMe(patch))
            scheduleReminders()
            return true
        } catch {
            await handle(error)
            return false
        }
    }

    func applyServerMe(_ me: Me, awards: [Award] = []) {
        apply(me)
        celebrate(awards)
    }

    func deleteAccount() async -> Bool {
        do {
            try await api.deleteMe()
            signOutLocally()
            return true
        } catch {
            await handle(error)
            return false
        }
    }

    func signOutLocally() {
        setSession(token: nil, me: nil)
        Keychain.set(nil, for: "deviceId") // new device id → a fresh account next time
        lastSync = nil
        phase = .onboarding
    }

    // MARK: Errors

    func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    private func handle(_ error: Error) async {
        if let api = error as? APIError, api.code == "unauthorized" {
            // Device accounts can silently sign back in; Apple accounts go through onboarding.
            if UserDefaults.standard.string(forKey: Keys.authMethod) == "device",
               let res = try? await self.api.authDevice(deviceId: Keychain.deviceId(), timezone: DayKey.timezone) {
                setSession(token: res.token, me: res.me)
                return
            }
            setSession(token: nil, me: nil)
            phase = .onboarding
            return
        }
        notice = message(for: error)
    }
}

/// Small JSON cache so the wolf renders instantly and offline.
private enum Persisted {
    static var config: AppConfig? {
        get { load("cache.config") }
        set { save(newValue, "cache.config") }
    }

    static var me: Me? {
        get { load("cache.me") }
        set { save(newValue, "cache.me") }
    }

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
