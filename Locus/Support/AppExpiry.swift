import Foundation
import UserNotifications

/// Reads the sideload signing expiry from embedded.mobileprovision and
/// schedules reminders before the app stops opening.
enum AppExpiry {
    private static let notificationIDs = ["locus.expiry.1day", "locus.expiry.2hours"]

    /// Expiry date of the signing profile, or nil if it can't be read.
    static let expirationDate: Date? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex)
        else { return nil }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        else { return nil }
        return plist["ExpirationDate"] as? Date
    }()

    /// e.g. "Expires in 3 days", "Expires in 5 hours", "Expired".
    static func summary(now: Date = Date()) -> String? {
        guard let date = expirationDate else { return nil }
        let seconds = date.timeIntervalSince(now)
        if seconds <= 0 { return "Expired — re-install with Sideloadly" }
        let hours = Int(seconds / 3600)
        if hours < 24 { return "Expires in \(max(hours, 1)) hour\(hours == 1 ? "" : "s")" }
        let days = Int((seconds / 86400).rounded(.down))
        return "Expires in \(days) day\(days == 1 ? "" : "s")"
    }

    static func isExpiringSoon(now: Date = Date()) -> Bool {
        guard let date = expirationDate else { return false }
        return date.timeIntervalSince(now) < 2 * 86400
    }

    static func formattedDate() -> String? {
        guard let date = expirationDate else { return nil }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    /// Schedules "expires tomorrow" and "expires in 2 hours" notifications.
    static func scheduleReminders() {
        guard let date = expirationDate else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: notificationIDs)
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let reminders: [(String, TimeInterval, String)] = [
                (notificationIDs[0], 86400, "Locus expires tomorrow. Re-install it with Sideloadly to keep using it."),
                (notificationIDs[1], 7200, "Locus expires in 2 hours. Re-install it with Sideloadly soon."),
            ]
            for (id, before, body) in reminders {
                let fire = date.addingTimeInterval(-before)
                guard fire > Date() else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Locus is expiring"
                content.body = body
                content.sound = .default
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            }
        }
    }
}
