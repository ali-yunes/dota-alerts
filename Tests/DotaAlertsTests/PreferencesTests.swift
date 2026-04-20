import Foundation
import Testing
@testable import DotaAlertsLib

@Suite("Preferences")
@MainActor
struct PreferencesTests {
    /// A fresh in-memory UserDefaults suite per test, so changes don't leak.
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: "test-\(UUID().uuidString)")!
    }

    // MARK: - Snooze

    @Test func notSnoozedByDefault() {
        let prefs = Preferences(defaults: makeDefaults())
        #expect(!prefs.isSnoozed)
        #expect(!prefs.shouldSuppress(at: 100))
    }

    @Test func snoozeForMinutesSuppressesUntilDeadline() {
        let prefs = Preferences(defaults: makeDefaults())
        prefs.snooze(minutes: 5, currentClock: 100)
        #expect(prefs.isSnoozed)
        #expect(prefs.shouldSuppress(at: 100))
        #expect(prefs.shouldSuppress(at: 399))
        // 100 + 5*60 = 400 → at 400, no longer suppressed
        #expect(!prefs.shouldSuppress(at: 400))
        #expect(!prefs.shouldSuppress(at: 500))
    }

    @Test func snoozeUntilMatchEndAlwaysSuppresses() {
        let prefs = Preferences(defaults: makeDefaults())
        prefs.snoozeUntilMatchEnd()
        #expect(prefs.isSnoozed)
        #expect(prefs.shouldSuppress(at: 0))
        #expect(prefs.shouldSuppress(at: 99_999))
    }

    @Test func resumeAlertsClearsAllSnoozeState() {
        let prefs = Preferences(defaults: makeDefaults())
        prefs.snooze(minutes: 30, currentClock: 0)
        prefs.snoozedThroughMatch = true
        prefs.resumeAlerts()
        #expect(!prefs.isSnoozed)
        #expect(!prefs.shouldSuppress(at: 100))
    }

    // MARK: - Lead time

    @Test func defaultLeadTimeIs30() {
        let prefs = Preferences(defaults: makeDefaults())
        #expect(prefs.leadTimeSeconds == 30)
        #expect(prefs.leadTime(for: .bountyRunes) == 30)
    }

    @Test func leadTimeOverrideTakesPrecedence() {
        let prefs = Preferences(defaults: makeDefaults())
        prefs.leadTimeSeconds = 30
        prefs.leadTimeOverrides = [.bountyRunes: 60]
        #expect(prefs.leadTime(for: .bountyRunes) == 60)
        #expect(prefs.leadTime(for: .powerRunes) == 30) // no override → default
    }

    @Test func maxLeadTimeReturnsLargestValue() {
        let prefs = Preferences(defaults: makeDefaults())
        prefs.leadTimeSeconds = 30
        prefs.leadTimeOverrides = [.bountyRunes: 60, .roshan: 90]
        #expect(prefs.maxLeadTime == 90)

        prefs.leadTimeOverrides = [.bountyRunes: 10]
        #expect(prefs.maxLeadTime == 30) // override smaller than default → default wins
    }

    @Test func maxLeadTimeAlwaysAtLeastOne() {
        let prefs = Preferences(defaults: makeDefaults())
        prefs.leadTimeSeconds = 0
        #expect(prefs.maxLeadTime == 1)
    }

    // MARK: - Persistence round-trip

    @Test func basicValuesPersistAcrossInstances() {
        let defaults = makeDefaults()
        let p1 = Preferences(defaults: defaults)
        p1.leadTimeSeconds = 45
        p1.gsiPort = 50000
        p1.showOverlayBanners = false
        p1.deliverSystemNotifications = false
        p1.overlayPosition = .bottomLeft

        let p2 = Preferences(defaults: defaults)
        #expect(p2.leadTimeSeconds == 45)
        #expect(p2.gsiPort == 50000)
        #expect(p2.showOverlayBanners == false)
        #expect(p2.deliverSystemNotifications == false)
        #expect(p2.overlayPosition == .bottomLeft)
    }

    @Test func enabledEventsPersistRoundTrip() {
        let defaults = makeDefaults()
        let p1 = Preferences(defaults: defaults)
        p1.enabledEvents = [.bountyRunes, .roshan]

        let p2 = Preferences(defaults: defaults)
        #expect(p2.enabledEvents == [.bountyRunes, .roshan])
    }

    @Test func leadTimeOverridesPersistRoundTrip() {
        let defaults = makeDefaults()
        let p1 = Preferences(defaults: defaults)
        p1.leadTimeOverrides = [.bountyRunes: 45, .roshan: 60]

        let p2 = Preferences(defaults: defaults)
        #expect(p2.leadTimeOverrides == [.bountyRunes: 45, .roshan: 60])
    }

    @Test func overlayMonitorEnumWithAssociatedValuePersists() {
        let defaults = makeDefaults()
        let p1 = Preferences(defaults: defaults)
        p1.overlayMonitor = .named("Built-in Display")

        let p2 = Preferences(defaults: defaults)
        if case let .named(name) = p2.overlayMonitor {
            #expect(name == "Built-in Display")
        } else {
            #expect(Bool(false), "expected .named, got \(p2.overlayMonitor)")
        }
    }

    @Test func overlayMonitorPrimitiveCasesPersist() {
        let defaults = makeDefaults()
        let p1 = Preferences(defaults: defaults)
        p1.overlayMonitor = .primary

        let p2 = Preferences(defaults: defaults)
        #expect(p2.overlayMonitor == .primary)
    }

    // MARK: - Port clamping

    @Test func gsiPortClampsToValidRange() {
        let prefs = Preferences(defaults: makeDefaults())

        prefs.gsiPort = 0
        #expect(prefs.gsiPort == 1024)

        prefs.gsiPort = 100_000
        #expect(prefs.gsiPort == 65535)

        prefs.gsiPort = 53339
        #expect(prefs.gsiPort == 53339)
    }

    // MARK: - Migration

    @Test func newEventTypesAreAutoEnabledWhenMissingFromStored() {
        let defaults = makeDefaults()
        // Simulate a stored preference set with only bountyRunes (as if older
        // version that didn't know about roshan, dayNight, etc).
        defaults.set(["bountyRunes"], forKey: "enabledEvents")

        let prefs = Preferences(defaults: defaults)
        // bountyRunes preserved
        #expect(prefs.enabledEvents.contains(.bountyRunes))
        // Other event types auto-enabled because missing from stored set
        for event in EventType.allCases where event != .bountyRunes {
            #expect(prefs.enabledEvents.contains(event), "expected \(event) auto-enabled")
        }
    }

    // MARK: - Reset

    @Test func resetAllRestoresDefaults() {
        let prefs = Preferences(defaults: makeDefaults())
        prefs.leadTimeSeconds = 99
        prefs.leadTimeOverrides = [.bountyRunes: 5]
        prefs.gsiPort = 50000
        prefs.showOverlayBanners = false
        prefs.overlayPosition = .bottomLeft
        prefs.overlayMonitor = .primary
        prefs.snoozeUntilMatchEnd()

        prefs.resetAll()
        #expect(prefs.leadTimeSeconds == 30)
        #expect(prefs.leadTimeOverrides.isEmpty)
        #expect(prefs.gsiPort == 53339)
        #expect(prefs.showOverlayBanners == true)
        #expect(prefs.overlayPosition == .topRight)
        #expect(prefs.overlayMonitor == .focused)
        #expect(!prefs.isSnoozed)
        #expect(prefs.enabledEvents == Set(EventType.allCases))
    }
}
