import SwiftData
import SwiftUI
import UserNotifications

@main
struct RentraApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.locale, Format.locale)
                .tint(Color.accentColor)
        }
        .modelContainer(AppDatabase.current)
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            let context = AppDatabase.current.mainContext
            RentService.generatePayments(in: context)
            RecurringService.generate(in: context)
            Task { await RentNotifier.reschedule(in: context) }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
