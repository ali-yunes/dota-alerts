import AppKit
import Foundation
import UserNotifications

@MainActor
final class Notifier {
    /// True once UNUserNotificationCenter authorization has been granted.
    /// Until then (and forever if the user denies), we use the osascript
    /// fallback so the alert still surfaces somewhere.
    private var useUserNotifications = false
    private let preferences: Preferences
    private let overlay: OverlayManager

    init(preferences: Preferences, overlay: OverlayManager) {
        self.preferences = preferences
        self.overlay = overlay
    }

    func requestAuthorization() {
        guard Bundle.main.bundleIdentifier != nil else {
            Log.notifier.info("No bundle id; using osascript fallback for delivery")
            return
        }
        // The async API avoids Swift 6's isolation-inference traps that
        // would otherwise mis-tag the completion closure as @MainActor and
        // crash when UN calls it from a background queue.
        Task { [weak self] in
            await self?.performAuthorizationRequest()
        }
    }

    private func performAuthorizationRequest() async {
        let options: UNAuthorizationOptions = [.alert, .badge, .timeSensitive]
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: options)
            Log.notifier.info("Notification authorization granted=\(granted, privacy: .public)")
            useUserNotifications = granted
        } catch {
            Log.notifier.error("Authorization error: \(error.localizedDescription, privacy: .public)")
        }
    }

    func deliver(_ event: UpcomingEvent, leadSeconds: Int) {
        let title = event.type.displayName
        let clock = formatClock(event.clockTime)
        let body = "\(event.label) at \(clock) (in \(leadSeconds)s)"
        deliverRaw(title: title, body: body)
    }

    func deliverTest() {
        deliverRaw(
            title: "Dota Alerts",
            body: "Notifications are working. You'll see alerts before each event during a match."
        )
    }

    private func deliverRaw(title: String, body: String) {
        Log.notifier.debug(
            "deliver(useUN=\(self.useUserNotifications, privacy: .public)): \(title, privacy: .public) — \(body, privacy: .public)"
        )

        if preferences.showOverlayBanners {
            overlay.show(title: title, body: body)
        }
        guard preferences.deliverSystemNotifications else { return }
        if useUserNotifications {
            postSystemNotification(title: title, body: body)
        } else {
            postOsascript(title: title, body: body)
        }
    }

    private func postSystemNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.interruptionLevel = .timeSensitive
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        Task {
            do {
                try await UNUserNotificationCenter.current().add(request)
            } catch {
                Log.notifier.error("UNUserNotificationCenter.add failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func postOsascript(title: String, body: String) {
        let escTitle = title.replacingOccurrences(of: "\"", with: "\\\"")
        let escBody = body.replacingOccurrences(of: "\"", with: "\\\"")
        let script = "display notification \"\(escBody)\" with title \"\(escTitle)\""
        let task = Process()
        task.launchPath = "/usr/bin/osascript"
        task.arguments = ["-e", script]
        do { try task.run() } catch {
            Log.notifier.error("osascript fallback failed: \(String(describing: error), privacy: .public)")
        }
    }
}
