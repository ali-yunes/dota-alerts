import AppKit
import SwiftUI

@MainActor
package final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = Preferences.shared
    private let scheduler = EventScheduler()
    private let overlay: OverlayManager
    private let notifier: Notifier

    private lazy var statusController: StatusMenuController = StatusMenuController(
        preferences: preferences,
        onPreferences: { [weak self] in self?.showPreferences() },
        onAbout: { [weak self] in self?.showAbout() },
        onTestNotification: { [weak self] in self?.notifier.deliverTest() },
        onQuit: { NSApp.terminate(nil) }
    )

    private var gsiServer: GSIServer?
    private var preferencesWindow: NSWindow?
    private var aboutWindow: NSWindow?

    private var lastGsiAt: Date?
    private var idleTimer: Timer?

    package override init() {
        let prefs = Preferences.shared
        let overlay = OverlayManager(preferences: prefs)
        self.overlay = overlay
        self.notifier = Notifier(preferences: prefs, overlay: overlay)
        super.init()
    }

    package func applicationDidFinishLaunching(_ notification: Notification) {
        statusController.install()
        statusController.setIdleMessage("Starting…")

        notifier.requestAuthorization()
        startGSIServer()
        startIdleTimer()
    }

    package func applicationWillTerminate(_ notification: Notification) {
        gsiServer?.stop()
        idleTimer?.invalidate()
    }

    // MARK: - GSI plumbing

    private func startGSIServer() {
        let port = preferences.gsiPort
        // The GSIServer invokes onUpdate from its private background queue.
        // Don't capture self directly in the outer closure (would imply
        // MainActor isolation under Swift 6 and trip a libdispatch assertion);
        // hop to MainActor inside via Task.
        let server = GSIServer(port: port) { state in
            Task { @MainActor [weak self] in self?.handle(state: state) }
        }
        do {
            try server.start()
            gsiServer = server
            statusController.setIdleMessage("Listening on 127.0.0.1:\(port). Launch Dota.")
        } catch {
            statusController.setIdleMessage("Server error: \(error.localizedDescription)")
        }
    }

    private func handle(state: GameState) {
        lastGsiAt = Date()

        // Clear snooze on match change.
        if state.matchId != scheduler.currentMatch {
            preferences.resumeAlerts()
        }

        let fires = scheduler.process(state: state, preferences: preferences)
        for fire in fires where !preferences.shouldSuppress(at: state.clockTime) {
            let lead = preferences.leadTime(for: fire.type)
            notifier.deliver(fire, leadSeconds: lead)
        }

        let upcoming = scheduler.upcoming(state: state, preferences: preferences, limit: 6)
        statusController.update(gameState: state, upcoming: upcoming)
    }

    private func startIdleTimer() {
        // Timer fires on the run-loop thread (main here); the closure isn't
        // captured as @MainActor in Swift 6 mode, so hop explicitly.
        idleTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            Task { @MainActor [weak self] in self?.checkIdle() }
        }
    }

    private func checkIdle() {
        guard let last = lastGsiAt else { return }
        if Date().timeIntervalSince(last) > 15 {
            lastGsiAt = nil
            scheduler.reset()
            preferences.resumeAlerts()
            statusController.clearGame()
            statusController.setIdleMessage("Waiting for Dota…")
        }
    }

    // MARK: - Windows

    private func showPreferences() {
        showWindow(title: "Dota Alerts Preferences",
                   view: PreferencesView(preferences: preferences),
                   slot: \.preferencesWindow)
    }

    private func showAbout() {
        showWindow(title: "About Dota Alerts",
                   view: AboutView(schedulePatch: scheduler.schedule.patch),
                   slot: \.aboutWindow)
    }

    /// Show (or front-bring) a single-instance utility window. The `slot`
    /// keypath identifies which AppDelegate property holds the window
    /// reference so we don't recreate it on every menu click.
    private func showWindow<V: View>(
        title: String,
        view: V,
        slot: ReferenceWritableKeyPath<AppDelegate, NSWindow?>
    ) {
        if let existing = self[keyPath: slot] {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let hosting = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hosting)
        window.title = title
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        window.delegate = self
        self[keyPath: slot] = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

extension AppDelegate: NSWindowDelegate {
    package func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if window === preferencesWindow { preferencesWindow = nil }
        if window === aboutWindow { aboutWindow = nil }
    }
}
