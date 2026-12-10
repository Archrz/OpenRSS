import Foundation
import UserNotifications

enum Notifier {
    private static var available: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    static func requestAuthorization() {
        guard available else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [
            .alert, .sound,
        ]) { _, _ in }
    }

    static func summary(feed: String, count: Int, firstTitle: String) -> (
        title: String, body: String
    ) {
        count == 1
            ? (feed, firstTitle) : (feed, "\(firstTitle) and \(count - 1) more")
    }

    static func post(feed: String, count: Int, firstTitle: String) {
        guard available, count > 0 else { return }
        let content = UNMutableNotificationContent()
        let text = summary(feed: feed, count: count, firstTitle: firstTitle)
        content.title = text.title
        content.body = text.body
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(
                identifier: UUID().uuidString, content: content, trigger: nil))
    }
}
