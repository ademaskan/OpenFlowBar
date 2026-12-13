import Foundation
import UserNotifications

@MainActor
final class NotificationManager {
    private var didRequestPermission = false
    private var notifiedLowBattery20 = false
    private var notifiedLowBattery10 = false

    private var canUseNotifications: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    func requestAuthorizationIfNeeded() {
        guard canUseNotifications, !didRequestPermission else { return }
        didRequestPermission = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func checkBattery(_ percent: Int, deviceName: String, enabled: Bool, language: AppLanguage) {
        if percent >= 25 {
            notifiedLowBattery20 = false
            notifiedLowBattery10 = false
            return
        }
        guard enabled, canUseNotifications else { return }

        if percent <= 10 && !notifiedLowBattery10 {
            notifiedLowBattery10 = true
            notifiedLowBattery20 = true
            post(
                id: "openflowbar.battery.critical",
                title: deviceName,
                body: L10n.format("notification.battery_critical", language: language, percent)
            )
        } else if percent <= 20 && !notifiedLowBattery20 {
            notifiedLowBattery20 = true
            post(
                id: "openflowbar.battery.low",
                title: deviceName,
                body: L10n.format("notification.battery_low", language: language, percent)
            )
        }
    }

    func notifyModeChanged(deviceName: String, modeTitle: String, enabled: Bool, language: AppLanguage) {
        guard enabled, canUseNotifications else { return }
        post(
            id: "openflowbar.mode.changed",
            title: deviceName,
            body: L10n.format("notification.mode_changed", language: language, modeTitle)
        )
    }

    private func post(id: String, title: String, body: String) {
        requestAuthorizationIfNeeded()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
