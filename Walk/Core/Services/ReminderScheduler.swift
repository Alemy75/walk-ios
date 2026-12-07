import Foundation
import UserNotifications

/// Local reminders (no paid developer account needed). At most two pending at a time:
/// 19:30 if the goal isn't met, 10:00 if the daily gift isn't claimed. When today's slot has
/// passed or no longer applies, tomorrow's is scheduled instead, so a reminder is always queued
/// even if the app isn't opened again.
enum ReminderScheduler {
    static let enabledKey = "settings.remindersEnabled"
    private static let goalId = "reminder.goal"
    private static let giftId = "reminder.gift"

    static let goalTime = (hour: 19, minute: 30)
    static let giftTime = (hour: 10, minute: 0)

    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    struct Slot: Equatable {
        let date: Date
        /// False when it's tomorrow's reminder (today's steps say nothing about tomorrow).
        let isToday: Bool
    }

    struct Plan: Equatable {
        let goal: Slot?
        let gift: Slot?
    }

    /// Pure scheduling decision: today's slot if it's still ahead and still applies, else tomorrow's.
    static func plan(now: Date, goalMet: Bool, giftClaimedToday: Bool, calendar: Calendar = .current) -> Plan {
        func slot(_ time: (hour: Int, minute: Int), doneToday: Bool) -> Slot? {
            if !doneToday, let at = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: now), at > now {
                return Slot(date: at, isToday: true)
            }
            guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
                  let at = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: tomorrow) else { return nil }
            return Slot(date: at, isToday: false)
        }
        return Plan(goal: slot(goalTime, doneToday: goalMet), gift: slot(giftTime, doneToday: giftClaimedToday))
    }

    static func update(todaySteps: Int, goal: Int, giftClaimedToday: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [goalId, giftId])
        guard isEnabled else { return }

        let plan = plan(now: Date(), goalMet: todaySteps >= goal, giftClaimedToday: giftClaimedToday)

        if let goalSlot = plan.goal {
            let body = goalSlot.isToday
                ? "До цели осталось \(Format.steps(goal - todaySteps)). Прогуляемся?"
                : "Волк ждёт прогулки. Цель на сегодня — \(Format.steps(goal))."
            schedule(id: goalId, at: goalSlot.date, title: "Волк заждался", body: body)
        }
        if let giftSlot = plan.gift {
            schedule(id: giftId, at: giftSlot.date, title: "Подарок дня ждёт", body: "Загляни к волку и забери монеты «Недели волка».")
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
