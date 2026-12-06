import Foundation
import UserNotifications

/// Local reminders (no paid developer account needed). At most two a day:
/// 19:30 if today's goal isn't met, 10:00 if the daily gift isn't claimed.
enum ReminderScheduler {
    static let enabledKey = "settings.remindersEnabled"
    private static let goalId = "reminder.goal"
    private static let giftId = "reminder.gift"

    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func update(todaySteps: Int, goal: Int, giftClaimedToday: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [goalId, giftId])
        guard isEnabled else { return }

        let calendar = Calendar.current
        let now = Date()

        if todaySteps < goal, let at = calendar.date(bySettingHour: 19, minute: 30, second: 0, of: now), at > now {
            let left = goal - todaySteps
            schedule(id: goalId, at: at, title: "Волк заждался", body: "До цели осталось \(Format.steps(left)). Прогуляемся?")
        }

        let giftDay = giftClaimedToday ? calendar.date(byAdding: .day, value: 1, to: now)! : now
        if let at = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: giftDay), at > now {
            schedule(id: giftId, at: at, title: "Подарок дня ждёт", body: "Загляни к волку и забери монеты «Недели волка».")
        }
    }

    private static func schedule(id: String, at date: Date, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
