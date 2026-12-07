import Foundation

struct APIError: Error, LocalizedError, Equatable {
    let status: Int
    let code: String
    let message: String

    var errorDescription: String? {
        switch code {
        case "insufficient_funds": "Не хватает монет"
        case "already_owned": "Этот предмет уже есть"
        case "already_claimed": "Награда уже получена сегодня"
        case "username_taken": "Это имя уже занято"
        case "self_friend": "Это твой собственный код"
        case "already_friends": "Вы уже в одной стае"
        case "not_found": "Не найдено"
        case "unauthorized": "Нужно войти заново"
        case "network": "Нет связи с сервером"
        default: message
        }
    }

    static func network(_ error: Error) -> APIError {
        APIError(status: 0, code: "network", message: error.localizedDescription)
    }
}

/// Everything the app asks the backend. `APIClient` talks to the server;
/// in DEBUG builds `LocalBackend` implements the same rules on device.
protocol WalkAPI: AnyObject, Sendable {
    var token: String? { get set }

    func config() async throws -> AppConfig
    func authDevice(deviceId: String, timezone: String) async throws -> AuthResponse
    func authApple(identityToken: String, timezone: String) async throws -> AuthResponse
    func me(today: String) async throws -> Me
    func updateMe(_ patch: ProfilePatch) async throws -> Me
    func deleteMe() async throws
    func sync(today: String, timezone: String, days: [DaySteps]) async throws -> SyncResponse
    func claimDaily(today: String) async throws -> ClaimResponse
    func buy(itemId: String) async throws -> Me
    func equip(slot: Slot, itemId: String?) async throws -> Me
    func friends(today: String) async throws -> FriendsResponse
    func requestFriend(code: String) async throws -> FriendRequestResponse
    func acceptFriend(_ userId: String) async throws -> AwardsMeResponse
    func declineFriend(_ userId: String) async throws
    func removeFriend(_ userId: String) async throws
    func leaderboard(scope: LeaderboardScope, period: LeaderboardPeriod, today: String) async throws -> Leaderboard
}

/// Where the app's data lives. Local mode exists only in DEBUG builds.
enum BackendMode: String, CaseIterable, Identifiable {
    case remote, local
    var id: String { rawValue }
    var title: String { self == .remote ? "Сервер" : "Локально" }

    static let storageKey = "debug.backendMode"

    /// Persisted choice; always `.remote` in Release.
    static var current: BackendMode {
        #if DEBUG
        UserDefaults.standard.string(forKey: storageKey).flatMap(BackendMode.init(rawValue:)) ?? .remote
        #else
        .remote
        #endif
    }
}

/// Thin JSON client for the Walk API (docs/api.md).
final class APIClient: WalkAPI {
    var baseURL: URL
    var token: String?
    private let session: URLSession
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init(baseURL: URL, token: String? = nil) {
        self.baseURL = baseURL
        self.token = token
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.waitsForConnectivity = false
        self.session = URLSession(configuration: config)
    }

    // MARK: Endpoints

    func config() async throws -> AppConfig { try await send("GET", "/v1/config") }

    func authDevice(deviceId: String, timezone: String) async throws -> AuthResponse {
        try await send("POST", "/v1/auth/device", body: ["deviceId": deviceId, "timezone": timezone])
    }

    func authApple(identityToken: String, timezone: String) async throws -> AuthResponse {
        try await send("POST", "/v1/auth/apple", body: ["identityToken": identityToken, "timezone": timezone])
    }

    func me(today: String) async throws -> Me { try await send("GET", "/v1/me", query: ["date": today]) }

    func updateMe(_ patch: ProfilePatch) async throws -> Me { try await send("PATCH", "/v1/me", body: patch) }

    func deleteMe() async throws { try await sendEmpty("DELETE", "/v1/me") }

    func sync(today: String, timezone: String, days: [DaySteps]) async throws -> SyncResponse {
        try await send("POST", "/v1/steps/sync", body: SyncBody(today: today, timezone: timezone, days: days))
    }

    func claimDaily(today: String) async throws -> ClaimResponse {
        try await send("POST", "/v1/rewards/daily/claim", body: ["today": today])
    }

    func buy(itemId: String) async throws -> Me {
        let r: MeEnvelope = try await send("POST", "/v1/shop/buy", body: ["itemId": itemId])
        return r.me
    }

    func equip(slot: Slot, itemId: String?) async throws -> Me {
        let r: MeEnvelope = try await send("POST", "/v1/wardrobe/equip", body: EquipBody(slot: slot, itemId: itemId))
        return r.me
    }

    func friends(today: String) async throws -> FriendsResponse {
        try await send("GET", "/v1/friends", query: ["date": today])
    }

    func requestFriend(code: String) async throws -> FriendRequestResponse {
        try await send("POST", "/v1/friends/request", body: ["code": code])
    }

    func acceptFriend(_ userId: String) async throws -> AwardsMeResponse {
        try await send("POST", "/v1/friends/\(userId)/accept")
    }

    func declineFriend(_ userId: String) async throws { try await sendEmpty("POST", "/v1/friends/\(userId)/decline") }

    func removeFriend(_ userId: String) async throws { try await sendEmpty("DELETE", "/v1/friends/\(userId)") }

    func leaderboard(scope: LeaderboardScope, period: LeaderboardPeriod, today: String) async throws -> Leaderboard {
        try await send("GET", "/v1/leaderboard", query: ["scope": scope.rawValue, "period": period.rawValue, "date": today])
    }

    // MARK: Transport

    private func request(_ method: String, _ path: String, query: [String: String], body: (any Encodable)?) throws -> URLRequest {
        var comps = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { comps.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try encoder.encode(body)
        }
        return req
    }

    private func perform(_ req: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        #if DEBUG
        let started = Date()
        #endif
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            #if DEBUG
            NetworkLog.shared.record(req, status: nil, error: error.localizedDescription, started: started)
            #endif
            // A cancelled task (e.g. SwiftUI `.task(id:)` restarting) is not a connectivity problem.
            if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw APIError.network(error)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        #if DEBUG
        NetworkLog.shared.record(req, status: status, error: nil, started: started)
        #endif
        guard (200..<300).contains(status) else {
            struct Envelope: Decodable { struct E: Decodable { let code: String; let message: String }; let error: E }
            if let env = try? decoder.decode(Envelope.self, from: data) {
                throw APIError(status: status, code: env.error.code, message: env.error.message)
            }
            throw APIError(status: status, code: "http_\(status)", message: "Ошибка сервера (\(status))")
        }
        return data
    }

    private func send<T: Decodable>(_ method: String, _ path: String, query: [String: String] = [:], body: (any Encodable)? = nil) async throws -> T {
        let data = try await perform(try request(method, path, query: query, body: body))
        return try decoder.decode(T.self, from: data)
    }

    private func sendEmpty(_ method: String, _ path: String) async throws {
        _ = try await perform(try request(method, path, query: [:], body: nil))
    }
}

struct ProfilePatch: Encodable {
    var username: String?
    var dailyGoal: Int?
    var timezone: String?
    var hideFromGlobal: Bool?
}

private struct SyncBody: Encodable {
    let today: String
    let timezone: String
    let days: [DaySteps]
}

/// `itemId: null` must be sent explicitly to unequip.
private struct EquipBody: Encodable {
    let slot: Slot
    let itemId: String?
    enum CodingKeys: String, CodingKey { case slot, itemId }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(slot, forKey: .slot)
        try c.encode(itemId, forKey: .itemId)
    }
}
