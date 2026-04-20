import Foundation

struct GameState: Sendable, Equatable {
    enum Phase: String, Sendable {
        case initial             = "DOTA_GAMERULES_STATE_INIT"
        case waitForPlayersLoad  = "DOTA_GAMERULES_STATE_WAIT_FOR_PLAYERS_TO_LOAD"
        case customGameSetup     = "DOTA_GAMERULES_STATE_CUSTOM_GAME_SETUP"
        case heroSelection       = "DOTA_GAMERULES_STATE_HERO_SELECTION"
        case strategyTime        = "DOTA_GAMERULES_STATE_STRATEGY_TIME"
        case teamShowcase        = "DOTA_GAMERULES_STATE_TEAM_SHOWCASE"
        case waitForMapToLoad    = "DOTA_GAMERULES_STATE_WAIT_FOR_MAP_TO_LOAD"
        case preGame             = "DOTA_GAMERULES_STATE_PRE_GAME"
        case inProgress          = "DOTA_GAMERULES_STATE_GAME_IN_PROGRESS"
        case postGame            = "DOTA_GAMERULES_STATE_POST_GAME"
        case disconnect          = "DOTA_GAMERULES_STATE_DISCONNECT"
        case playerDraft         = "DOTA_GAMERULES_STATE_PLAYER_DRAFT"
        case scenarioSetup       = "DOTA_GAMERULES_STATE_SCENARIO_SETUP"

        var isLive: Bool {
            switch self {
            case .preGame, .inProgress: return true
            default: return false
            }
        }

        var human: String {
            switch self {
            case .initial:            return "init"
            case .waitForPlayersLoad: return "loading"
            case .customGameSetup:    return "custom setup"
            case .heroSelection:      return "hero selection"
            case .strategyTime:       return "strategy"
            case .teamShowcase:       return "showcase"
            case .waitForMapToLoad:   return "map load"
            case .preGame:            return "pre-game"
            case .inProgress:         return "in progress"
            case .postGame:           return "post-game"
            case .disconnect:         return "disconnected"
            case .playerDraft:        return "player draft"
            case .scenarioSetup:      return "scenario"
            }
        }
    }

    let matchId: String?
    /// Seconds since the horn; negative during pre-game.
    let clockTime: Int
    let isPaused: Bool
    let isDaytime: Bool
    let phase: Phase?

    static func parse(from json: [String: Any]) -> GameState? {
        guard let map = json["map"] as? [String: Any] else { return nil }
        let matchId: String?
        if let id = map["matchid"] as? String {
            matchId = id
        } else if let id = map["matchid"] as? Int {
            matchId = String(id)
        } else {
            matchId = nil
        }
        let clockTime = (map["clock_time"] as? Int) ?? 0
        let paused = (map["paused"] as? Bool) ?? false
        let daytime = (map["daytime"] as? Bool) ?? true
        let phase = (map["game_state"] as? String).flatMap(Phase.init(rawValue:))
        return GameState(
            matchId: matchId,
            clockTime: clockTime,
            isPaused: paused,
            isDaytime: daytime,
            phase: phase
        )
    }
}
