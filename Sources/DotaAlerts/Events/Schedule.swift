import Foundation

/// Data-driven event schedule loaded from JSON. Allows updating timings
/// for new Dota patches without recompiling the app.
struct Schedule: Sendable, Codable {
    let patch: String
    let rules: [Rule]

    enum Rule: Sendable, Codable {
        /// Fires at `first`, then every `interval` seconds after that.
        case periodic(eventType: EventType, first: Int, interval: Int, label: String)
        /// Fires exactly once at `at` seconds.
        case oneshot(eventType: EventType, at: Int, label: String)
        /// Fires at `first`, then every `interval`, alternating labels by
        /// `(t / interval) % 2` parity.
        case dayNight(eventType: EventType, first: Int, interval: Int, oddLabel: String, evenLabel: String)

        var eventType: EventType {
            switch self {
            case let .periodic(e, _, _, _):       return e
            case let .oneshot(e, _, _):           return e
            case let .dayNight(e, _, _, _, _):    return e
            }
        }

        // MARK: Codable

        private enum CodingKeys: String, CodingKey {
            case eventType, kind, first, interval, at, label, oddLabel, evenLabel
        }

        private enum Kind: String, Codable {
            case periodic, oneshot, dayNight
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let eventTypeRaw = try c.decode(String.self, forKey: .eventType)
            guard let eventType = EventType(rawValue: eventTypeRaw) else {
                throw LoadError.unknownEventType(eventTypeRaw)
            }
            let kind = try c.decode(Kind.self, forKey: .kind)
            switch kind {
            case .periodic:
                let first = try c.decode(Int.self, forKey: .first)
                let interval = try c.decode(Int.self, forKey: .interval)
                let label = try c.decode(String.self, forKey: .label)
                guard interval > 0 else { throw LoadError.invalidInterval(interval, eventType: eventTypeRaw) }
                guard first >= -300 else { throw LoadError.invalidFirst(first, eventType: eventTypeRaw) }
                self = .periodic(eventType: eventType, first: first, interval: interval, label: label)
            case .oneshot:
                let at = try c.decode(Int.self, forKey: .at)
                let label = try c.decode(String.self, forKey: .label)
                guard at >= -300 else { throw LoadError.invalidFirst(at, eventType: eventTypeRaw) }
                self = .oneshot(eventType: eventType, at: at, label: label)
            case .dayNight:
                let first = try c.decode(Int.self, forKey: .first)
                let interval = try c.decode(Int.self, forKey: .interval)
                let oddLabel = try c.decode(String.self, forKey: .oddLabel)
                let evenLabel = try c.decode(String.self, forKey: .evenLabel)
                guard interval > 0 else { throw LoadError.invalidInterval(interval, eventType: eventTypeRaw) }
                guard first >= -300 else { throw LoadError.invalidFirst(first, eventType: eventTypeRaw) }
                self = .dayNight(eventType: eventType, first: first, interval: interval,
                                 oddLabel: oddLabel, evenLabel: evenLabel)
            }
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(eventType.rawValue, forKey: .eventType)
            switch self {
            case let .periodic(_, first, interval, label):
                try c.encode(Kind.periodic, forKey: .kind)
                try c.encode(first, forKey: .first)
                try c.encode(interval, forKey: .interval)
                try c.encode(label, forKey: .label)
            case let .oneshot(_, at, label):
                try c.encode(Kind.oneshot, forKey: .kind)
                try c.encode(at, forKey: .at)
                try c.encode(label, forKey: .label)
            case let .dayNight(_, first, interval, oddLabel, evenLabel):
                try c.encode(Kind.dayNight, forKey: .kind)
                try c.encode(first, forKey: .first)
                try c.encode(interval, forKey: .interval)
                try c.encode(oddLabel, forKey: .oddLabel)
                try c.encode(evenLabel, forKey: .evenLabel)
            }
        }
    }

    /// Check if `rule` fires at clock time `t` and return its label.
    func fireLabel(for rule: Rule, at t: Int) -> String? {
        switch rule {
        case let .periodic(_, first, interval, label):
            guard t >= first, (t - first) % interval == 0 else { return nil }
            return label

        case let .oneshot(_, at, label):
            return t == at ? label : nil

        case let .dayNight(_, first, interval, oddLabel, evenLabel):
            guard t >= first, (t - first) % interval == 0 else { return nil }
            return (t / interval) % 2 == 1 ? oddLabel : evenLabel
        }
    }

    /// Errors thrown while parsing a schedule JSON file.
    enum LoadError: Error, LocalizedError {
        case unknownEventType(String)
        case invalidInterval(Int, eventType: String)
        case invalidFirst(Int, eventType: String)

        var errorDescription: String? {
            switch self {
            case .unknownEventType(let raw):
                return "Unknown event type: \(raw)"
            case .invalidInterval(let n, let event):
                return "Rule for \(event) has non-positive interval: \(n)"
            case .invalidFirst(let n, let event):
                return "Rule for \(event) has out-of-range first time: \(n)"
            }
        }
    }

    /// Load schedule from user override or fall back to the bundle.
    /// 1. `~/Library/Application Support/DotaAlerts/schedule.json`
    /// 2. `Bundle.main.url(forResource:)` — only works inside .app.
    /// 3. Hardcoded fallback so `swift run` still works during dev.
    static func load() -> Schedule {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first
        let userOverride = appSupport?
            .appendingPathComponent("DotaAlerts")
            .appendingPathComponent("schedule.json")

        if let url = userOverride, FileManager.default.fileExists(atPath: url.path) {
            do {
                let schedule = try load(from: url)
                Log.scheduler.info("Loaded user schedule override from \(url.path, privacy: .public) (patch \(schedule.patch, privacy: .public))")
                return schedule
            } catch {
                Log.scheduler.error("Schedule override at \(url.path, privacy: .public) failed to load: \(error.localizedDescription, privacy: .public). Falling back to bundle.")
            }
        }

        if let url = Bundle.main.url(forResource: "schedule", withExtension: "json") {
            do {
                let schedule = try load(from: url)
                Log.scheduler.info("Loaded bundled schedule (patch \(schedule.patch, privacy: .public))")
                return schedule
            } catch {
                Log.scheduler.error("Bundled schedule at \(url.path, privacy: .public) failed to load: \(error.localizedDescription, privacy: .public). Falling back to hardcoded.")
            }
        }

        Log.scheduler.info("Using hardcoded fallback schedule")
        return .fallback
    }

    private static func load(from url: URL) throws -> Schedule {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(Schedule.self, from: data)
    }

    /// Hardcoded 7.41 schedule used when no JSON is available (e.g. `swift run`).
    static let fallback = Schedule(patch: "7.41", rules: [
        .periodic(eventType: .bountyRunes, first: 0, interval: 240, label: "Bounty runes spawning"),
        .periodic(eventType: .powerRunes, first: 120, interval: 120, label: "River rune spawning"),
        .periodic(eventType: .wisdomRunes, first: 420, interval: 420, label: "Wisdom rune spawning"),
        .periodic(eventType: .lotusPool, first: 180, interval: 180, label: "Lotus pool filling"),
        .periodic(eventType: .stackCamps, first: 53, interval: 60, label: "Stack camps now"),
        .oneshot(eventType: .tormentor, at: 1200, label: "Tormentors spawning"),
        .dayNight(eventType: .roshan, first: 900, interval: 300,
                  oddLabel: "Roshan moves to bottom pit", evenLabel: "Roshan moves to top pit"),
        .dayNight(eventType: .dayNight, first: 300, interval: 300,
                  oddLabel: "Night falls", evenLabel: "Day breaks"),
    ])
}
