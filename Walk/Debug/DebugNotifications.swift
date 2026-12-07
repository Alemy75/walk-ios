#if DEBUG
import Foundation
import UserNotifications

/// Test reminders from the debug menu, shown even while the app is in the foreground.
enum DebugNotifications {
    enum Kind { case goal, gift }

    private static let delegate = ForegroundPresenter()

    static func send(_ kind: Kind, in seconds: TimeInterval = 5) async -> Bool {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true else { return false }
        if center.delegate == nil { center.delegate = delegate }
        let content = UNMutableNotificationContent()
        switch kind {
        case .goal:
            content.title = "Волк заждался"
            content.body = "До цели осталось \(Format.steps(2500)). Прогуляемся?"
        case .gift:
            content.title = "Подарок дня ждёт"
            content.body = "Загляни к волку и забери монеты «Недели волка»."
        }
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        let id = "debug.\(kind == .goal ? "goal" : "gift").\(UUID().uuidString)"
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        return true
    }

    private final class ForegroundPresenter: NSObject, UNUserNotificationCenterDelegate {
        nonisolated func userNotificationCenter(
            _ center: UNUserNotificationCenter,
            willPresent notification: UNNotification
        ) async -> UNNotificationPresentationOptions {
            [.banner, .sound, .list]
        }
    }
}
#endif
