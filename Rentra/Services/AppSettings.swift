import Foundation

enum AppSettings {
    static let remindersKey = "rentRemindersEnabled"
    static let graceDaysKey = "rentGraceDays"
    static let reminderHourKey = "rentReminderHour"

    static var remindersEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: remindersKey) }
        set { UserDefaults.standard.set(newValue, forKey: remindersKey) }
    }

    /// Días tras el día de cobro antes de avisar de que no ha llegado el pago.
    static var graceDays: Int {
        UserDefaults.standard.object(forKey: graceDaysKey) as? Int ?? 3
    }

    static var reminderHour: Int {
        UserDefaults.standard.object(forKey: reminderHourKey) as? Int ?? 10
    }
}
