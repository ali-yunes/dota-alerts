import Combine
import Foundation

/// Corner placement for the in-game overlay banners.
enum OverlayPosition: String, CaseIterable, Codable, Sendable {
    case topRight
    case topLeft
    case bottomRight
    case bottomLeft

    var displayName: String {
        switch self {
        case .topRight:    return "Top Right"
        case .topLeft:     return "Top Left"
        case .bottomRight: return "Bottom Right"
        case .bottomLeft:  return "Bottom Left"
        }
    }
}

/// Which monitor should display overlay banners.
enum OverlayMonitor: Codable, Sendable, Hashable {
    case focused
    case primary
    case named(String)

    var displayName: String {
        switch self {
        case .focused: return "Focused Screen"
        case .primary: return "Primary Screen"
        case .named(let n): return n
        }
    }
}

@MainActor
final class Preferences: ObservableObject {
    /// Process-wide singleton backed by `UserDefaults.standard`. Used by
    /// SwiftUI views (`@ObservedObject`) and as the default for the app's
    /// production wiring. Tests should construct their own instance via
    /// `init(defaults:)` to avoid cross-test state pollution.
    static let shared = Preferences(defaults: .standard)

    private let defaults: UserDefaults

    // MARK: - Persisted properties

    @Published var enabledEvents: Set<EventType> {
        didSet { defaults.set(enabledEvents.map(\.rawValue).sorted(), forKey: Keys.enabledEvents) }
    }

    @Published var leadTimeSeconds: Int {
        didSet { defaults.set(leadTimeSeconds, forKey: Keys.leadTime) }
    }

    @Published var leadTimeOverrides: [EventType: Int] {
        didSet {
            let raw = Dictionary(uniqueKeysWithValues: leadTimeOverrides.map { ($0.key.rawValue, $0.value) })
            defaults.set(raw, forKey: Keys.leadTimeOverrides)
        }
    }

    /// TCP port the GSI server listens on. Clamped to the non-privileged
    /// range (1024–65535) on assignment to prevent OS-level errors and
    /// avoid the `UInt16(_:)` trap on out-of-range values.
    @Published var gsiPort: Int {
        didSet {
            let clamped = min(max(gsiPort, 1024), 65535)
            if clamped != gsiPort {
                gsiPort = clamped
                return // didSet re-fires; the next pass will persist
            }
            defaults.set(gsiPort, forKey: Keys.gsiPort)
        }
    }

    @Published var showOverlayBanners: Bool {
        didSet { defaults.set(showOverlayBanners, forKey: Keys.showOverlayBanners) }
    }

    @Published var deliverSystemNotifications: Bool {
        didSet { defaults.set(deliverSystemNotifications, forKey: Keys.deliverSystemNotifications) }
    }

    @Published var overlayPosition: OverlayPosition {
        didSet { defaults.setCodable(overlayPosition, forKey: Keys.overlayPosition) }
    }

    @Published var overlayMonitor: OverlayMonitor {
        didSet { defaults.setCodable(overlayMonitor, forKey: Keys.overlayMonitor) }
    }

    // MARK: - Snooze (in-memory only)

    @Published var snoozedUntilClock: Int?
    @Published var snoozedThroughMatch: Bool = false

    var isSnoozed: Bool {
        snoozedThroughMatch || snoozedUntilClock != nil
    }

    func snooze(minutes: Int, currentClock: Int) {
        snoozedUntilClock = currentClock + minutes * 60
        snoozedThroughMatch = false
    }

    func snoozeUntilMatchEnd() {
        snoozedUntilClock = nil
        snoozedThroughMatch = true
    }

    func resumeAlerts() {
        snoozedUntilClock = nil
        snoozedThroughMatch = false
    }

    func shouldSuppress(at clockTime: Int) -> Bool {
        if snoozedThroughMatch { return true }
        if let until = snoozedUntilClock { return clockTime < until }
        return false
    }

    // MARK: - Computed lead time

    func leadTime(for event: EventType) -> Int {
        leadTimeOverrides[event] ?? leadTimeSeconds
    }

    var maxLeadTime: Int {
        let overrideMax = leadTimeOverrides.values.max() ?? 0
        return max(1, max(leadTimeSeconds, overrideMax))
    }

    // MARK: - Init / Reset

    /// Construct with a specific UserDefaults instance. Production code uses
    /// `.shared` (which uses `.standard`); tests pass an in-memory suite via
    /// `UserDefaults(suiteName: UUID().uuidString)` so each test starts clean.
    init(defaults: UserDefaults) {
        self.defaults = defaults

        // Load enabled events. Default: everything on.
        var enabled: Set<EventType>
        if let raw = defaults.array(forKey: Keys.enabledEvents) as? [String] {
            enabled = Set(raw.compactMap(EventType.init(rawValue:)))
        } else {
            enabled = Set(EventType.allCases)
        }

        // Migrate forward: auto-enable any event type added since the user
        // last persisted (i.e., not present in the recorded `knownEventTypes`
        // set). This preserves explicit user disables while still surfacing
        // new event categories on app upgrade.
        let knownBefore = Set((defaults.array(forKey: Keys.knownEventTypes) as? [String]) ?? [])
        for event in EventType.allCases where !knownBefore.contains(event.rawValue) {
            enabled.insert(event)
        }
        // Persist the current known set so future migrations only add net-new types.
        defaults.set(EventType.allCases.map(\.rawValue).sorted(), forKey: Keys.knownEventTypes)
        self.enabledEvents = enabled

        self.leadTimeSeconds = (defaults.object(forKey: Keys.leadTime) as? Int) ?? 30

        if let rawOverrides = defaults.dictionary(forKey: Keys.leadTimeOverrides) as? [String: Int] {
            self.leadTimeOverrides = Dictionary(uniqueKeysWithValues: rawOverrides.compactMap { key, value in
                EventType(rawValue: key).map { ($0, value) }
            })
        } else {
            self.leadTimeOverrides = [:]
        }

        self.gsiPort = (defaults.object(forKey: Keys.gsiPort) as? Int) ?? 53339
        self.showOverlayBanners = (defaults.object(forKey: Keys.showOverlayBanners) as? Bool) ?? true
        self.deliverSystemNotifications = (defaults.object(forKey: Keys.deliverSystemNotifications) as? Bool) ?? true
        self.overlayPosition = defaults.codable(OverlayPosition.self, forKey: Keys.overlayPosition, default: .topRight)
        self.overlayMonitor = defaults.codable(OverlayMonitor.self, forKey: Keys.overlayMonitor, default: .focused)
    }

    func resetAll() {
        enabledEvents = Set(EventType.allCases)
        leadTimeSeconds = 30
        leadTimeOverrides = [:]
        gsiPort = 53339
        showOverlayBanners = true
        deliverSystemNotifications = true
        overlayPosition = .topRight
        overlayMonitor = .focused
        resumeAlerts()
    }

    private enum Keys {
        static let enabledEvents              = "enabledEvents"
        static let knownEventTypes            = "knownEventTypes"
        static let leadTime                   = "leadTimeSeconds"
        static let leadTimeOverrides          = "leadTimeOverrides"
        static let gsiPort                    = "gsiPort"
        static let showOverlayBanners         = "showOverlayBanners"
        static let deliverSystemNotifications = "deliverSystemNotifications"
        static let overlayPosition            = "overlayPosition"
        static let overlayMonitor             = "overlayMonitor"
    }
}
