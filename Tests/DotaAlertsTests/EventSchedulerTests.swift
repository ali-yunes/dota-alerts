import Foundation
import Testing
@testable import DotaAlertsLib

private func makeState(
    matchId: String = "test",
    clockTime: Int,
    phase: GameState.Phase = .inProgress
) -> GameState {
    GameState(
        matchId: matchId,
        clockTime: clockTime,
        isPaused: false,
        isDaytime: true,
        phase: phase
    )
}

@Suite("EventScheduler")
@MainActor
struct EventSchedulerTests {
    /// Each call returns a freshly-instantiated Preferences backed by an
    /// in-memory UserDefaults suite, so tests don't share or pollute state.
    private func makePrefs(
        enabled: Set<EventType> = Set(EventType.allCases),
        lead: Int = 30,
        overrides: [EventType: Int] = [:]
    ) -> Preferences {
        let suite = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        let prefs = Preferences(defaults: suite)
        prefs.enabledEvents = enabled
        prefs.leadTimeSeconds = lead
        prefs.leadTimeOverrides = overrides
        return prefs
    }

    @Test func bountyRunesFiresAtCorrectBoundary() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.bountyRunes], lead: 30)
        let state = makeState(clockTime: 210)
        let fires = scheduler.process(state: state, preferences: prefs)
        #expect(fires.contains(where: { $0.type == .bountyRunes && $0.clockTime == 240 }))
    }

    @Test func bountyRunesFiresAtZero() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.bountyRunes], lead: 30)
        let state = makeState(clockTime: -30)
        let fires = scheduler.process(state: state, preferences: prefs)
        #expect(fires.contains(where: { $0.type == .bountyRunes && $0.clockTime == 0 }))
    }

    @Test func powerRunesFirstFireAt120() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.powerRunes], lead: 30)
        let state = makeState(clockTime: 90)
        let fires = scheduler.process(state: state, preferences: prefs)
        #expect(fires.contains(where: { $0.type == .powerRunes && $0.clockTime == 120 }))
    }

    @Test func tormentorOneshotAt1200() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.tormentor], lead: 30)
        let state = makeState(clockTime: 1170)
        let fires = scheduler.process(state: state, preferences: prefs)
        #expect(fires.contains(where: { $0.type == .tormentor && $0.clockTime == 1200 }))
    }

    @Test func sameClockTickDoesNotDoubleFire() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.bountyRunes], lead: 30)
        let state = makeState(clockTime: 210)
        let first = scheduler.process(state: state, preferences: prefs)
        let second = scheduler.process(state: state, preferences: prefs)
        #expect(!first.isEmpty)
        #expect(second.isEmpty)
    }

    @Test func matchChangeResetsDedup() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.bountyRunes], lead: 30)
        let state1 = makeState(matchId: "match1", clockTime: 210)
        let first = scheduler.process(state: state1, preferences: prefs)
        #expect(!first.isEmpty)
        let state2 = makeState(matchId: "match2", clockTime: 210)
        let second = scheduler.process(state: state2, preferences: prefs)
        #expect(!second.isEmpty)
    }

    @Test func disabledEventDoesNotFire() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.powerRunes], lead: 30)
        let state = makeState(clockTime: 210)
        let fires = scheduler.process(state: state, preferences: prefs)
        #expect(fires.allSatisfy { $0.type == .powerRunes })
    }

    @Test func perEventLeadOverride() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.bountyRunes], lead: 10, overrides: [.bountyRunes: 60])
        let state = makeState(clockTime: 180)
        let fires = scheduler.process(state: state, preferences: prefs)
        #expect(fires.contains(where: { $0.type == .bountyRunes && $0.clockTime == 240 }))
    }

    @Test func globalLeadHonored() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.bountyRunes], lead: 10)
        let state = makeState(clockTime: 180)
        let fires = scheduler.process(state: state, preferences: prefs)
        #expect(!fires.contains(where: { $0.type == .bountyRunes && $0.clockTime == 240 }))
    }

    @Test func roshanFirstSwitchAt900() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.roshan], lead: 30)
        let state = makeState(clockTime: 870)
        let fires = scheduler.process(state: state, preferences: prefs)
        #expect(fires.contains(where: { $0.type == .roshan && $0.clockTime == 900 }))
    }

    @Test func roshanAlternatesPits() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.roshan], lead: 30)
        let state1 = makeState(clockTime: 870)
        let fires1 = scheduler.process(state: state1, preferences: prefs)
        let rosh900 = fires1.first(where: { $0.type == .roshan && $0.clockTime == 900 })
        #expect(rosh900 != nil)
        #expect(rosh900?.label.contains("bottom") == true)

        let state2 = makeState(clockTime: 1170)
        let fires2 = scheduler.process(state: state2, preferences: prefs)
        let rosh1200 = fires2.first(where: { $0.type == .roshan && $0.clockTime == 1200 })
        #expect(rosh1200 != nil)
        #expect(rosh1200?.label.contains("top") == true)
    }

    @Test func roshanDoesNotFireBefore900() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.roshan], lead: 30)
        let state = makeState(clockTime: 270)
        let fires = scheduler.process(state: state, preferences: prefs)
        #expect(fires.allSatisfy { $0.type != .roshan })
    }

    @Test func noFiresDuringHeroSelection() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: Set(EventType.allCases), lead: 30)
        let state = makeState(clockTime: 210, phase: .heroSelection)
        let fires = scheduler.process(state: state, preferences: prefs)
        #expect(fires.isEmpty)
    }

    @Test func firesDuringPreGame() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: [.bountyRunes], lead: 30)
        let state = makeState(clockTime: -30, phase: .preGame)
        let fires = scheduler.process(state: state, preferences: prefs)
        #expect(fires.contains(where: { $0.type == .bountyRunes }))
    }

    @Test func upcomingReturnsSorted() {
        let scheduler = EventScheduler(schedule: .fallback)
        let prefs = makePrefs(enabled: Set(EventType.allCases), lead: 30)
        let state = makeState(clockTime: 100)
        let upcoming = scheduler.upcoming(state: state, preferences: prefs, limit: 10)
        for i in 1..<upcoming.count {
            #expect(upcoming[i-1].clockTime <= upcoming[i].clockTime)
        }
    }
}
