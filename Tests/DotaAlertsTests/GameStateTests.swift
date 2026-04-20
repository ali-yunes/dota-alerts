import Testing
@testable import DotaAlertsLib

@Suite("GameState parser")
struct GameStateTests {
    @Test func validFullPayloadParses() {
        let json: [String: Any] = [
            "map": [
                "matchid": "12345",
                "clock_time": 250,
                "game_time": 340,
                "paused": false,
                "daytime": true,
                "game_state": "DOTA_GAMERULES_STATE_GAME_IN_PROGRESS",
            ],
        ]
        let state = GameState.parse(from: json)
        #expect(state != nil)
        #expect(state?.matchId == "12345")
        #expect(state?.clockTime == 250)
        #expect(state?.isPaused == false)
        #expect(state?.isDaytime == true)
        #expect(state?.phase == .inProgress)
    }

    @Test func missingMapKeyReturnsNil() {
        let json: [String: Any] = ["provider": ["name": "Dota 2"]]
        #expect(GameState.parse(from: json) == nil)
    }

    @Test func matchIdAsIntIsCoerced() {
        let json: [String: Any] = [
            "map": [
                "matchid": 7777,
                "clock_time": 0,
                "game_state": "DOTA_GAMERULES_STATE_PRE_GAME",
            ],
        ]
        let state = GameState.parse(from: json)
        #expect(state?.matchId == "7777")
    }

    @Test func matchIdAsStringIsPreserved() {
        let json: [String: Any] = [
            "map": [
                "matchid": "abc-uuid",
                "clock_time": 0,
            ],
        ]
        let state = GameState.parse(from: json)
        #expect(state?.matchId == "abc-uuid")
    }

    @Test func missingMatchIdParsesAsNil() {
        let json: [String: Any] = [
            "map": ["clock_time": 0],
        ]
        let state = GameState.parse(from: json)
        #expect(state != nil)
        #expect(state?.matchId == nil)
    }

    @Test func missingClockTimeDefaultsToZero() {
        let json: [String: Any] = [
            "map": ["matchid": "x"],
        ]
        let state = GameState.parse(from: json)
        #expect(state?.clockTime == 0)
    }

    @Test func missingPausedDefaultsToFalse() {
        let json: [String: Any] = [
            "map": ["matchid": "x"],
        ]
        let state = GameState.parse(from: json)
        #expect(state?.isPaused == false)
    }

    @Test func missingDaytimeDefaultsToTrue() {
        let json: [String: Any] = [
            "map": ["matchid": "x"],
        ]
        let state = GameState.parse(from: json)
        #expect(state?.isDaytime == true)
    }

    @Test func unknownGameStateYieldsNilPhase() {
        let json: [String: Any] = [
            "map": [
                "matchid": "x",
                "game_state": "DOTA_GAMERULES_STATE_NEWLY_INVENTED",
            ],
        ]
        let state = GameState.parse(from: json)
        // Whole struct still parses; phase specifically is nil.
        #expect(state != nil)
        #expect(state?.phase == nil)
    }

    @Test func negativeClockTimeIsAccepted() {
        let json: [String: Any] = [
            "map": [
                "matchid": "x",
                "clock_time": -45,
                "game_state": "DOTA_GAMERULES_STATE_PRE_GAME",
            ],
        ]
        let state = GameState.parse(from: json)
        #expect(state?.clockTime == -45)
    }

    @Test func phaseIsLiveOnlyForPreGameAndInProgress() {
        #expect(GameState.Phase.preGame.isLive)
        #expect(GameState.Phase.inProgress.isLive)
        #expect(!GameState.Phase.heroSelection.isLive)
        #expect(!GameState.Phase.postGame.isLive)
        #expect(!GameState.Phase.disconnect.isLive)
        #expect(!GameState.Phase.strategyTime.isLive)
    }
}
