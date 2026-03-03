import Foundation
import os
import UserNotifications
import SwiftUI

private let logger = Logger(subsystem: "com.highlights.app", category: "Notifications")

@MainActor
class NotificationService: ObservableObject {
    static let shared = NotificationService()

    @Published var isAuthorized = false
    @Published var dailyReviewTime: DateComponents = {
        var components = DateComponents()
        components.hour = 9
        components.minute = 0
        return components
    }()

    private let notificationIdentifier = "daily-review-reminder"

    private init() {
        Task {
            await checkAuthorization()
        }
    }

    /// Request notification permission from the user
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(
                options: [.alert, .badge, .sound]
            )
            await MainActor.run {
                self.isAuthorized = granted
            }
            return granted
        } catch {
            logger.error("Notification authorization error: \(error)")
            return false
        }
    }

    /// Check current authorization status
    func checkAuthorization() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        await MainActor.run {
            self.isAuthorized = settings.authorizationStatus == .authorized
        }
    }

    /// Schedule the daily review reminder
    /// - Parameters:
    ///   - hour: Hour of day (0-23)
    ///   - minute: Minute (0-59)
    ///   - highlightPreview: Optional highlight text to show in notification
    func scheduleDailyReminder(hour: Int, minute: Int, highlightPreview: String? = nil) async {
        // Cancel existing notification first
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [notificationIdentifier]
        )

        guard isAuthorized else {
            logger.warning("Notifications not authorized")
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "Time to Review"
        content.sound = .default
        content.categoryIdentifier = "REVIEW_CATEGORY"

        if let preview = highlightPreview {
            let truncated = preview.count > 100 ? String(preview.prefix(97)) + "..." : preview
            content.body = "\"\(truncated)\""
        } else {
            content.body = "You have highlights waiting for review"
        }

        // Create daily trigger
        var dateComponents = DateComponents()
        dateComponents.hour = hour
        dateComponents.minute = minute

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: dateComponents,
            repeats: true
        )

        let request = UNNotificationRequest(
            identifier: notificationIdentifier,
            content: content,
            trigger: trigger
        )

        do {
            try await UNUserNotificationCenter.current().add(request)

            await MainActor.run {
                self.dailyReviewTime.hour = hour
                self.dailyReviewTime.minute = minute
            }

            logger.info("Daily reminder scheduled for \(hour):\(String(format: "%02d", minute))")
        } catch {
            logger.error("Failed to schedule notification: \(error)")
        }
    }

    /// Cancel all pending notifications
    func cancelAllReminders() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    /// Update the notification with a new highlight preview
    func updateNotificationPreview(_ highlight: Highlight) async {
        let hour = dailyReviewTime.hour ?? 9
        let minute = dailyReviewTime.minute ?? 0
        await scheduleDailyReminder(
            hour: hour,
            minute: minute,
            highlightPreview: highlight.content
        )
    }

    /// Get the scheduled notification time as a formatted string
    var scheduledTimeString: String {
        let hour = dailyReviewTime.hour ?? 9
        let minute = dailyReviewTime.minute ?? 0
        return String(format: "%d:%02d %@",
                      hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour),
                      minute,
                      hour >= 12 ? "PM" : "AM")
    }
}

// MARK: - Notification Categories and Actions

extension NotificationService {
    /// Set up notification categories with actions
    func setupNotificationCategories() {
        let reviewAction = UNNotificationAction(
            identifier: "REVIEW_ACTION",
            title: "Start Review",
            options: [.foreground]
        )

        let dismissAction = UNNotificationAction(
            identifier: "DISMISS_ACTION",
            title: "Later",
            options: []
        )

        let reviewCategory = UNNotificationCategory(
            identifier: "REVIEW_CATEGORY",
            actions: [reviewAction, dismissAction],
            intentIdentifiers: [],
            options: []
        )

        UNUserNotificationCenter.current().setNotificationCategories([reviewCategory])
    }
}
