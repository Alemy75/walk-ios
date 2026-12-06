import Foundation

/// What the wolf is doing. Rules: walk/docs/06-economy-and-gamification.md → «Состояния волка».
enum WolfMood: String, CaseIterable, Identifiable {
    case sleeping, sad, walking, running
    var id: String { rawValue }

    static func from(steps: Int, hour: Int, thresholds: WolfThresholds) -> WolfMood {
        if steps >= thresholds.run { return .running }
        if steps >= thresholds.walk { return .walking }
        return hour < thresholds.sleepUntilHour ? .sleeping : .sad
    }

    /// Background scroll speed, points per second.
    var sceneSpeed: Double {
        switch self {
        case .sleeping, .sad: 0
        case .walking: 70
        case .running: 260
        }
    }

    /// Gait cycles per second.
    var gaitFrequency: Double {
        switch self {
        case .sleeping, .sad: 0
        case .walking: 1.3
        case .running: 2.6
        }
    }

    var caption: String {
        switch self {
        case .sleeping: "Волк ещё спит"
        case .sad: "Волку грустно — пойдём гулять?"
        case .walking: "Волк гуляет"
        case .running: "Волк мчится!"
        }
    }
}
