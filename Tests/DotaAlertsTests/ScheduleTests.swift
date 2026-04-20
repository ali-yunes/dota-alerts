import Foundation
import Testing
@testable import DotaAlertsLib

@Suite("Schedule")
struct ScheduleTests {
    @Test func fallbackScheduleHasAllPeriodicEvents() {
        let eventTypes = Schedule.fallback.rules.map(\.eventType)
        #expect(eventTypes.contains(.bountyRunes))
        #expect(eventTypes.contains(.powerRunes))
        #expect(eventTypes.contains(.wisdomRunes))
        #expect(eventTypes.contains(.lotusPool))
        #expect(eventTypes.contains(.stackCamps))
        #expect(eventTypes.contains(.tormentor))
        #expect(eventTypes.contains(.roshan))
        #expect(eventTypes.contains(.dayNight))
    }

    @Test func fallbackPatchVersion() {
        #expect(Schedule.fallback.patch == "7.41")
    }

    @Test func periodicRuleFiresAtFirst() {
        let rule = Schedule.Rule.periodic(eventType: .bountyRunes, first: 0, interval: 240, label: "test")
        let schedule = Schedule(patch: "test", rules: [rule])
        #expect(schedule.fireLabel(for: rule, at: 0) != nil)
    }

    @Test func periodicRuleFiresAtInterval() {
        let rule = Schedule.Rule.periodic(eventType: .bountyRunes, first: 0, interval: 240, label: "test")
        let schedule = Schedule(patch: "test", rules: [rule])
        #expect(schedule.fireLabel(for: rule, at: 240) != nil)
        #expect(schedule.fireLabel(for: rule, at: 480) != nil)
    }

    @Test func periodicRuleDoesNotFireBetween() {
        let rule = Schedule.Rule.periodic(eventType: .bountyRunes, first: 0, interval: 240, label: "test")
        let schedule = Schedule(patch: "test", rules: [rule])
        #expect(schedule.fireLabel(for: rule, at: 120) == nil)
        #expect(schedule.fireLabel(for: rule, at: 180) == nil)
    }

    @Test func periodicRuleDoesNotFireBeforeFirst() {
        let rule = Schedule.Rule.periodic(eventType: .powerRunes, first: 120, interval: 120, label: "test")
        let schedule = Schedule(patch: "test", rules: [rule])
        #expect(schedule.fireLabel(for: rule, at: 0) == nil)
        #expect(schedule.fireLabel(for: rule, at: 60) == nil)
        #expect(schedule.fireLabel(for: rule, at: 120) != nil)
    }

    @Test func oneshotRule() {
        let rule = Schedule.Rule.oneshot(eventType: .tormentor, at: 1200, label: "spawn")
        let schedule = Schedule(patch: "test", rules: [rule])
        #expect(schedule.fireLabel(for: rule, at: 1199) == nil)
        #expect(schedule.fireLabel(for: rule, at: 1200) != nil)
        #expect(schedule.fireLabel(for: rule, at: 1201) == nil)
    }

    @Test func dayNightRuleAlternatesLabels() {
        let rule = Schedule.Rule.dayNight(
            eventType: .dayNight, first: 300, interval: 300,
            oddLabel: "night", evenLabel: "day"
        )
        let schedule = Schedule(patch: "test", rules: [rule])
        #expect(schedule.fireLabel(for: rule, at: 300) == "night")
        #expect(schedule.fireLabel(for: rule, at: 600) == "day")
        #expect(schedule.fireLabel(for: rule, at: 900) == "night")
    }

    @Test func dayNightRuleDoesNotFireBeforeFirst() {
        let rule = Schedule.Rule.dayNight(
            eventType: .roshan, first: 900, interval: 300,
            oddLabel: "bottom", evenLabel: "top"
        )
        let schedule = Schedule(patch: "test", rules: [rule])
        #expect(schedule.fireLabel(for: rule, at: 300) == nil)
        #expect(schedule.fireLabel(for: rule, at: 600) == nil)
        #expect(schedule.fireLabel(for: rule, at: 900) != nil)
    }

    @Test func stackCampsFiringPattern() {
        let rule = Schedule.Rule.periodic(eventType: .stackCamps, first: 53, interval: 60, label: "stack")
        let schedule = Schedule(patch: "test", rules: [rule])
        #expect(schedule.fireLabel(for: rule, at: 53) != nil)
        #expect(schedule.fireLabel(for: rule, at: 113) != nil)
        #expect(schedule.fireLabel(for: rule, at: 173) != nil)
        #expect(schedule.fireLabel(for: rule, at: 52) == nil)
        #expect(schedule.fireLabel(for: rule, at: 54) == nil)
        #expect(schedule.fireLabel(for: rule, at: 60) == nil)
    }

    // MARK: - JSON round-trip

    @Test func fallbackRoundTripsThroughJSON() throws {
        let original = Schedule.fallback
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(Schedule.self, from: data)
        #expect(decoded.patch == original.patch)
        #expect(decoded.rules.count == original.rules.count)
        // Compare labels at a few sample clock times to verify rules round-trip.
        for (a, b) in zip(original.rules, decoded.rules) {
            #expect(a.eventType == b.eventType)
            for t in [0, 53, 60, 120, 240, 300, 480, 900, 1200] {
                #expect(original.fireLabel(for: a, at: t) == decoded.fireLabel(for: b, at: t))
            }
        }
    }

    // MARK: - Validation

    @Test func decodeRejectsZeroInterval() {
        let json = #"""
        {
            "patch": "test",
            "rules": [
                {"eventType": "bountyRunes", "kind": "periodic", "first": 0, "interval": 0, "label": "x"}
            ]
        }
        """#.data(using: .utf8)!
        #expect(throws: Error.self) {
            _ = try JSONDecoder().decode(Schedule.self, from: json)
        }
    }

    @Test func decodeRejectsNegativeInterval() {
        let json = #"""
        {
            "patch": "test",
            "rules": [
                {"eventType": "bountyRunes", "kind": "periodic", "first": 0, "interval": -10, "label": "x"}
            ]
        }
        """#.data(using: .utf8)!
        #expect(throws: Error.self) {
            _ = try JSONDecoder().decode(Schedule.self, from: json)
        }
    }

    @Test func decodeRejectsUnknownEventType() {
        let json = #"""
        {
            "patch": "test",
            "rules": [
                {"eventType": "fakeRunes", "kind": "periodic", "first": 0, "interval": 60, "label": "x"}
            ]
        }
        """#.data(using: .utf8)!
        #expect(throws: Error.self) {
            _ = try JSONDecoder().decode(Schedule.self, from: json)
        }
    }

    @Test func decodeAcceptsValidPayload() throws {
        let json = #"""
        {
            "patch": "test-7.99",
            "rules": [
                {"eventType": "bountyRunes", "kind": "periodic", "first": 0, "interval": 240, "label": "Bounty"},
                {"eventType": "tormentor", "kind": "oneshot", "at": 1200, "label": "Torm"},
                {"eventType": "dayNight", "kind": "dayNight", "first": 300, "interval": 300, "oddLabel": "Night", "evenLabel": "Day"}
            ]
        }
        """#.data(using: .utf8)!
        let schedule = try JSONDecoder().decode(Schedule.self, from: json)
        #expect(schedule.patch == "test-7.99")
        #expect(schedule.rules.count == 3)
    }
}
