import Foundation
import UserNotifications
import BackgroundTasks

private final class BackgroundRefreshTaskBox: @unchecked Sendable {
    let task: BGAppRefreshTask
    init(_ task: BGAppRefreshTask) {
        self.task = task
    }
}

enum NotificationService {
    static func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    static func currentAuthorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }

    static func syncDailyReminders(_ reminders: [DailyReminder], preferredLanguage: AppLanguage) async {
        let center = UNUserNotificationCenter.current()
        let status = await currentAuthorizationStatus()
        guard status == .authorized || status == .provisional else {
            return
        }

        let existing = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix("nextnews.reminder.") }
        center.removePendingNotificationRequests(withIdentifiers: existing)

        for reminder in reminders where reminder.isEnabled {
            let content = UNMutableNotificationContent()
            content.title = "\(reminder.kind.emoji) NEXT NEWS · \(reminder.title.value(for: preferredLanguage))"
            content.body = preferredLanguage == .luganda
                ? "Essaawa yo ey'obulamu etuuse. Labira obulamu bwo obulungi."
                : "Your scheduled daily wellness reminder has arrived."
            content.sound = .default

            var comps = DateComponents()
            comps.hour = reminder.hour
            comps.minute = reminder.minute

            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            let request = UNNotificationRequest(
                identifier: "nextnews.reminder.\(reminder.id)",
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: "com.nextnews.ios.refresh")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func handleBackgroundRefresh(task: BGAppRefreshTask) {
        scheduleBackgroundRefresh()
        let box = BackgroundRefreshTaskBox(task)
        let job = Task {
            let service = NewsDiscoveryService()
            do {
                _ = try await service.fetchLiveVerifiedNews(category: .all, query: "")
                box.task.setTaskCompleted(success: true)
            } catch {
                box.task.setTaskCompleted(success: false)
            }
        }
        task.expirationHandler = {
            job.cancel()
        }
    }
}
