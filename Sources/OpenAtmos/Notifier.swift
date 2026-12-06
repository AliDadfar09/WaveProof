import AppKit
import UserNotifications

/// Posts a notification when a batch ends while the app is in the background.
enum Notifier {
    private static var asked = false

    /// Called at the first conversion, so the system prompt comes at first use.
    static func requestPermissionIfNeeded() {
        guard !asked else { return }
        asked = true
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func convertFinished(done: Int, failed: Int) {
        guard !NSApp.isActive else { return }
        let content = UNMutableNotificationContent()
        content.title = failed > 0 ? "Conversion finished with errors" : "Conversion finished"
        content.body = failed > 0 ? "\(done) converted, \(failed) failed" : "\(done) converted"
        let request = UNNotificationRequest(
            identifier: UUID().uuidString, content: content, trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
