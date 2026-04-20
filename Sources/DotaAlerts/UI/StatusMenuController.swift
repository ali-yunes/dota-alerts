import AppKit

@MainActor
final class StatusMenuController: NSObject {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let preferences: Preferences
    private let onPreferences: () -> Void
    private let onAbout: () -> Void
    private let onTestNotification: () -> Void
    private let onQuit: () -> Void

    private var idleMessage: String = "Waiting for Dota…"
    private var lastGameState: GameState?
    private var lastUpcoming: [UpcomingEvent] = []

    init(
        preferences: Preferences,
        onPreferences: @escaping () -> Void,
        onAbout: @escaping () -> Void,
        onTestNotification: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.preferences = preferences
        self.onPreferences = onPreferences
        self.onAbout = onAbout
        self.onTestNotification = onTestNotification
        self.onQuit = onQuit
        super.init()
    }

    func install() {
        if let button = statusItem.button {
            button.image = Self.makeMenubarIcon()
            button.imagePosition = .imageLeft
            button.imageHugsTitle = true
        }
        rebuildMenu()
    }

    private static func makeMenubarIcon() -> NSImage? {
        if let bundled = NSImage(named: "MenubarIcon") {
            bundled.size = NSSize(width: 18, height: 18)
            bundled.isTemplate = true
            return bundled
        }
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            .applying(.init(scale: .small))
        let fallback = NSImage(
            systemSymbolName: "timer",
            accessibilityDescription: "Dota Alerts"
        )?.withSymbolConfiguration(config)
        fallback?.isTemplate = true
        return fallback
    }

    func setIdleMessage(_ text: String) {
        idleMessage = text
        rebuildMenu()
    }

    func update(gameState: GameState, upcoming: [UpcomingEvent]) {
        lastGameState = gameState
        lastUpcoming = upcoming
        if let button = statusItem.button {
            if preferences.isSnoozed {
                button.title = " Snoozed"
            } else {
                button.title = " " + formatClock(gameState.clockTime)
            }
        }
        rebuildMenu()
    }

    func clearGame() {
        lastGameState = nil
        lastUpcoming = []
        if let button = statusItem.button {
            button.title = ""
        }
        rebuildMenu()
    }

    // MARK: - Menu

    private func rebuildMenu() {
        let menu = NSMenu()

        if let gs = lastGameState {
            let pausedSuffix = gs.isPaused ? "  (paused)" : ""
            menu.addItem(disabled("Clock: \(formatClock(gs.clockTime))\(pausedSuffix)"))
            let phase = gs.phase?.human ?? "—"
            let dayNight = gs.isDaytime ? "day" : "night"
            menu.addItem(disabled("Phase: \(phase) · \(dayNight)"))
            if preferences.isSnoozed {
                if let until = preferences.snoozedUntilClock {
                    menu.addItem(disabled("Snoozed until \(formatClock(until))"))
                } else {
                    menu.addItem(disabled("Snoozed until match end"))
                }
            }
        } else {
            menu.addItem(disabled(idleMessage))
        }

        menu.addItem(.separator())

        if let gs = lastGameState, !lastUpcoming.isEmpty {
            menu.addItem(disabled("Upcoming"))
            for u in lastUpcoming {
                let delta = u.clockTime - gs.clockTime
                let title = String(
                    format: "  %@ — %@ (in %@)",
                    u.type.displayName,
                    formatClock(u.clockTime),
                    formatDelta(delta)
                )
                menu.addItem(disabled(title))
            }
        } else if lastGameState != nil {
            menu.addItem(disabled("No upcoming events"))
        }

        menu.addItem(.separator())

        // Snooze submenu (only when in-game)
        if lastGameState != nil {
            let snoozeMenu = NSMenu()
            if preferences.isSnoozed {
                let resume = NSMenuItem(title: "Resume Alerts", action: #selector(handleSnoozeResume), keyEquivalent: "")
                resume.target = self
                snoozeMenu.addItem(resume)
            } else {
                for mins in [5, 15, 30, 60] {
                    let item = NSMenuItem(title: "\(mins) minutes", action: #selector(handleSnooze(_:)), keyEquivalent: "")
                    item.target = self
                    item.tag = mins
                    snoozeMenu.addItem(item)
                }
                snoozeMenu.addItem(.separator())
                let untilEnd = NSMenuItem(title: "Until match end", action: #selector(handleSnoozeTillEnd), keyEquivalent: "")
                untilEnd.target = self
                snoozeMenu.addItem(untilEnd)
            }
            let snoozeItem = NSMenuItem(title: "Snooze", action: nil, keyEquivalent: "")
            snoozeItem.submenu = snoozeMenu
            menu.addItem(snoozeItem)

            menu.addItem(.separator())
        }

        let test = NSMenuItem(title: "Test Notification", action: #selector(handleTestNotification), keyEquivalent: "t")
        test.target = self
        menu.addItem(test)

        let about = NSMenuItem(title: "About Dota Alerts", action: #selector(handleAbout), keyEquivalent: "")
        about.target = self
        menu.addItem(about)

        let prefs = NSMenuItem(title: "Preferences…", action: #selector(handlePreferences), keyEquivalent: ",")
        prefs.target = self
        menu.addItem(prefs)

        let quit = NSMenuItem(title: "Quit Dota Alerts", action: #selector(handleQuit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    @objc private func handlePreferences() { onPreferences() }
    @objc private func handleAbout() { onAbout() }
    @objc private func handleTestNotification() { onTestNotification() }
    @objc private func handleQuit() { onQuit() }

    @objc private func handleSnooze(_ sender: NSMenuItem) {
        let clock = lastGameState?.clockTime ?? 0
        preferences.snooze(minutes: sender.tag, currentClock: clock)
        rebuildMenu()
    }

    @objc private func handleSnoozeTillEnd() {
        preferences.snoozeUntilMatchEnd()
        rebuildMenu()
    }

    @objc private func handleSnoozeResume() {
        preferences.resumeAlerts()
        rebuildMenu()
    }
}
