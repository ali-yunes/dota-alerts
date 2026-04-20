import Foundation

/// Known, user-selectable event categories.
///
/// All events are schedule-driven (loaded from `schedule.json`). Roshan and
/// Tormentor respawn tracking was intentionally removed to keep the app's
/// behaviour limited to public, periodic timers — no inference from
/// kill-feed-style data.
enum EventType: String, CaseIterable, Codable, Sendable {
    case bountyRunes
    case powerRunes
    case wisdomRunes
    case lotusPool
    case roshan
    case tormentor
    case stackCamps
    case dayNight

    var displayName: String {
        switch self {
        case .bountyRunes: return "Bounty Runes"
        case .powerRunes:  return "River Runes"
        case .wisdomRunes: return "Wisdom Runes"
        case .lotusPool:   return "Lotus Pool"
        case .roshan:      return "Roshan Pit Switch"
        case .tormentor:   return "Tormentor"
        case .stackCamps:  return "Stack Camps"
        case .dayNight:    return "Day / Night"
        }
    }

    var shortDescription: String {
        switch self {
        case .bountyRunes: return "0:00, then every 4 min from 4:00"
        case .powerRunes:  return "Every 2 min from 2:00 (water 2:00–4:00, power 6:00+)"
        case .wisdomRunes: return "Every 7 min from 7:00"
        case .lotusPool:   return "Every 3 min from 3:00"
        case .roshan:      return "Switches pits every 5 min from 15:00"
        case .tormentor:   return "Spawns at 20:00"
        case .stackCamps:  return ":53 of each minute"
        case .dayNight:    return "Every 5 min"
        }
    }
}
