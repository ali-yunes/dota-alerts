import Foundation

/// A concrete, scheduled occurrence of a game event.
struct UpcomingEvent: Sendable, Hashable {
    let type: EventType
    /// The clock time (seconds since horn) at which the event fires.
    let clockTime: Int
    /// Human-readable phrase for the notification body.
    let label: String
}

/// Decides which upcoming events should trigger a notification right now.
///
/// Driven by a `Schedule` loaded from JSON. Each call to `process` returns
/// a (possibly empty) list of events that just entered the configured
/// lead-time window. We track which events have already been delivered
/// per-match so we don't double-fire when GSI re-sends the same clock tick.
@MainActor
final class EventScheduler {
    let schedule: Schedule
    private var notifiedKeys: Set<String> = []
    private(set) var currentMatch: String?

    init(schedule: Schedule = .load()) {
        self.schedule = schedule
    }

    func reset() {
        notifiedKeys.removeAll()
    }

    /// Returns events whose fire time falls in `(clockTime, clockTime + lead]`
    /// for each enabled event type's per-event lead time.
    func process(state: GameState, preferences: Preferences) -> [UpcomingEvent] {
        if state.matchId != currentMatch {
            currentMatch = state.matchId
            reset()
        }

        guard let phase = state.phase, phase.isLive else { return [] }

        let maxLead = preferences.maxLeadTime
        let lower = state.clockTime + 1
        let upper = state.clockTime + maxLead
        guard upper >= lower else { return [] }

        var fires: [UpcomingEvent] = []
        for t in lower...upper {
            for rule in schedule.rules {
                let eventType = rule.eventType
                guard preferences.enabledEvents.contains(eventType) else { continue }
                let eventLead = preferences.leadTime(for: eventType)
                guard t <= state.clockTime + eventLead else { continue }
                guard let label = schedule.fireLabel(for: rule, at: t) else { continue }
                let key = "\(eventType.rawValue)@\(t)"
                if notifiedKeys.insert(key).inserted {
                    fires.append(UpcomingEvent(type: eventType, clockTime: t, label: label))
                }
            }
        }
        return fires
    }

    /// A list of the next `limit` upcoming events, for UI display.
    func upcoming(state: GameState, preferences: Preferences, limit: Int) -> [UpcomingEvent] {
        let start = state.clockTime + 1
        let horizon = start + 60 * 60
        var events: [UpcomingEvent] = []
        events.reserveCapacity(limit * 2)
        var t = start
        while t <= horizon {
            for rule in schedule.rules {
                let eventType = rule.eventType
                guard preferences.enabledEvents.contains(eventType) else { continue }
                if let label = schedule.fireLabel(for: rule, at: t) {
                    events.append(UpcomingEvent(type: eventType, clockTime: t, label: label))
                }
            }
            if events.count >= limit { break }
            t += 1
        }
        return events
            .sorted { $0.clockTime < $1.clockTime }
            .prefix(limit)
            .map { $0 }
    }
}
