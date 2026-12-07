#if DEBUG
import Foundation
import Observation

/// Last requests made by `APIClient`, for the debug menu. In memory only, DEBUG only.
@Observable
final class NetworkLog {
    struct Entry: Identifiable {
        let id = UUID()
        let at: Date
        let method: String
        let path: String
        let status: Int?
        let error: String?
        let duration: TimeInterval

        var ok: Bool { status.map { (200..<300).contains($0) } ?? false }
    }

    static let shared = NetworkLog()
    static let capacity = 50

    private(set) var entries: [Entry] = []

    func record(_ req: URLRequest, status: Int?, error: String?, started: Date) {
        let entry = Entry(
            at: started,
            method: req.httpMethod ?? "GET",
            path: req.url?.path() ?? "?",
            status: status,
            error: error,
            duration: Date().timeIntervalSince(started)
        )
        entries.insert(entry, at: 0)
        if entries.count > Self.capacity { entries.removeLast(entries.count - Self.capacity) }
    }

    func clear() { entries.removeAll() }
}
#endif
