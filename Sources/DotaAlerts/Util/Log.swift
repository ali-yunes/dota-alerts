import Foundation
import os

/// Categorized loggers for the app. Use Console.app or `log show` with
/// `subsystem == "com.alexey.dotaalerts" AND category == "<name>"` to filter
/// by module:
///
///   - `gsi`        — incoming HTTP requests, parse outcomes, server lifecycle
///   - `scheduler`  — periodic-event firing decisions
///   - `notifier`   — UNUserNotificationCenter and osascript delivery paths
///   - `overlay`    — in-game banner placement and lifecycle
///   - `app`        — app-level lifecycle (launch, idle disconnect, windows)
enum Log {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.alexey.dotaalerts"

    static let gsi       = Logger(subsystem: subsystem, category: "gsi")
    static let scheduler = Logger(subsystem: subsystem, category: "scheduler")
    static let notifier  = Logger(subsystem: subsystem, category: "notifier")
    static let overlay   = Logger(subsystem: subsystem, category: "overlay")
    static let app       = Logger(subsystem: subsystem, category: "app")
}
