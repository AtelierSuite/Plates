import Foundation
import UserNotifications

/// The notification that says a cooking timer is done while the app is off screen. iOS shows
/// nothing while the app is open, where the cooking view rings instead.
@MainActor
enum CookingTimerAlert {
    private static let identifier = "cooking-timer"

    static func schedule(at end: Date, for title: String) async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true,
              !Task.isCancelled, end.timeIntervalSinceNow > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Recipe.Cook.Timer.Finished")
        content.body = title
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: end.timeIntervalSinceNow, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}
