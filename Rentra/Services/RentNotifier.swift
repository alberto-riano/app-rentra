import Foundation
import SwiftData
import UserNotifications

/// Avisos locales de cobro: el día que toca cobrar y, si sigue sin pagarse, unos días después.
enum RentNotifier {
    static let prefix = "rent."
    /// Meses por delante que se programan. iOS admite 64 avisos pendientes por app.
    static let monthsAhead = 2

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Un aviso pendiente de programar.
    struct Reminder: Equatable {
        let identifier: String
        let date: Date
        let title: String
        let body: String
    }

    /// Los avisos que tocan para estos inquilinos a partir de `now`. Sin efectos, para poder probarlo.
    static func reminders(for tenants: [Tenant], now: Date = .now, graceDays: Int, hour: Int, calendar: Calendar = .current) -> [Reminder] {
        let thisMonth = calendar.startOfMonth(for: now)
        var result: [Reminder] = []
        for tenant in tenants {
            let place = tenant.property?.name ?? ""
            for offset in 0...monthsAhead {
                guard let month = calendar.date(byAdding: .month, value: offset, to: thisMonth),
                      tenant.owesRent(forMonth: month) else { continue }
                let payment = tenant.payment(forMonth: month)
                if payment?.isPaid == true { continue }
                let amount = Format.money(payment?.remaining ?? tenant.monthlyRent)
                let dueDay = calendar.date(byAdding: .day, value: tenant.dueDay - 1, to: month)!
                let key = "\(prefix)\(tenant.id.uuidString).\(calendar.component(.year, from: month))-\(calendar.component(.month, from: month))"

                if let due = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: dueDay), due > now {
                    result.append(Reminder(
                        identifier: key + ".due",
                        date: due,
                        title: "Hoy toca cobrar a \(tenant.name)",
                        body: [place, amount].filter { !$0.isEmpty }.joined(separator: " · ")
                    ))
                }
                if let lateDay = calendar.date(byAdding: .day, value: graceDays, to: dueDay),
                   let late = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: lateDay), late > now {
                    result.append(Reminder(
                        identifier: key + ".late",
                        date: late,
                        title: "\(tenant.name) no ha pagado \(Format.monthName(month))",
                        body: "Faltan \(amount)\(place.isEmpty ? "" : " de \(place)"). Si ya lo has cobrado, márcalo en Rentra."
                    ))
                }
            }
        }
        return Array(result.sorted { $0.date < $1.date }.prefix(60))
    }

    /// Vuelve a programar todos los avisos. Se llama al abrir la app y al cambiar un cobro o un inquilino.
    @MainActor
    static func reschedule(in context: ModelContext) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard AppSettings.remindersEnabled else { return }

        // Los inquilinos de ejemplo no avisan: solo están para ver cómo queda la app.
        let tenants = ((try? context.fetch(FetchDescriptor<Tenant>())) ?? []).filter { $0.property?.isSample != true }
        let calendar = Calendar.current
        for reminder in reminders(for: tenants, graceDays: AppSettings.graceDays, hour: AppSettings.reminderHour) {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger))
        }
    }
}
