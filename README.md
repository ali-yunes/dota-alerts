# Dota Alerts

A macOS menubar app that listens to Dota 2's **Game State Integration** (GSI)
feed and alerts you before game events — runes, Roshan pit switches, lotus
pools, tormentors, day/night, stack windows, and more.

Alerts are delivered via a **custom in-game overlay** that draws on top of
fullscreen Dota (including exclusive fullscreen) and optionally via standard
**macOS system notifications**. Both channels are independently toggleable.

The menubar icon shows the live game clock while a match is in progress and
exposes a preferences pane where you can configure every aspect of the alerts.
Preferences persist across launches.

```
  timer  8:32
  ├─ Clock: 8:32
  ├─ Phase: in progress · day
  ├─ Upcoming
  │    Bounty Runes  — 8:00 (in 28s)
  │    Wisdom Runes  — 14:00 (in 5:28)
  │    Roshan Pit    — 15:00 (in 6:28)
  │    ...
  ├─ Snooze ▸
  ├─ Test Notification  ⌘T
  ├─ About Dota Alerts
  ├─ Preferences…       ⌘,
  └─ Quit               ⌘Q
```

## Build

You only need Swift 6 (ships with the Apple Command Line Tools). No Xcode
required.

```bash
./scripts/build-app.sh           # produces build/DotaAlerts.app
./scripts/build-app.sh --install # also copies it to /Applications
./scripts/build-app.sh --open    # reveals the .app in Finder when done
```

The script:
- compiles the Swift package in release mode (library + thin executable)
- assembles `DotaAlerts.app/Contents/{MacOS,Resources,Info.plist}`
- copies `Resources/schedule.json` into the bundle
- generates a high-res `AppIcon.icns` from `assets/dota_2_logo.png`
  (requires `imagemagick` + `iconutil`; if either is missing the app still
  builds, just without a custom icon)
- renders a menubar-sized Dota silhouette template icon
- ad-hoc codesigns the bundle so macOS notifications work

### Tests

```bash
swift test
```

57 tests across four suites (`ScheduleTests`, `EventSchedulerTests`,
`PreferencesTests`, `GameState parser`) covering periodic/oneshot/dayNight
rule firing, dedup, match reset, phase gating, per-event lead overrides,
Roshan pit parity, snooze logic, persistence round-trip, port clamping,
event-type migration, and GSI payload parse robustness. Uses the Swift
Testing framework (`import Testing`), no Xcode needed.

## Install the GSI config

Dota 2 won't POST anything until you drop a config file into its cfg tree.
Dota auto-loads any `.cfg` placed in the `gamestate_integration/` directory.

```bash
./scripts/install-gsi.sh           # writes the default port 53339 config
./scripts/install-gsi.sh --port 5000
./scripts/install-gsi.sh --uninstall
```

## Run

```bash
open build/DotaAlerts.app
# or, if installed to /Applications:
open /Applications/DotaAlerts.app
```

First launch will ask for notification permission. Grant it. The Dota logo
appears in the menubar with "Listening on 127.0.0.1:53339. Launch Dota."

Start Dota. Once you're past hero selection and the match is loaded, the menubar
icon flips to the live clock and upcoming events populate the dropdown.

## Preferences

Open via the menubar → **Preferences…** (⌘,).

- **Events** — toggle which categories trigger alerts. Each event type has its
  own enable/disable toggle. Defaults to everything on.
- **Per-event lead time** — a stepper next to each event lets you set a custom
  lead time (5–120s). Clear the override with the × button to inherit the
  global default. Useful for setting 10s for stack camps but 60s for Roshan.
- **Global default lead time** — the fallback lead (default 30s).
- **Delivery** — independently toggle the in-game overlay and system
  notifications. The overlay works over any fullscreen mode; system
  notifications are useful for Notification Center history but may be hidden
  under exclusive-fullscreen Dota.
- **In-game overlay placement** — pick which corner (top-right, top-left,
  bottom-right, bottom-left) and which monitor (focused screen, primary
  screen, or a specific named display). These settings only affect the custom
  overlay; system notifications are always positioned by macOS.
- **GSI port** — the loopback port the app listens on. If you change this,
  re-run `./scripts/install-gsi.sh --port N` and restart the app.

Settings are stored in `defaults read com.alexey.dotaalerts`.

## Snooze

During a match, the menubar dropdown exposes a **Snooze** submenu:

- **5 / 15 / 30 / 60 minutes** — suppresses alerts for that duration (game
  clock, not wall clock).
- **Until match end** — silences everything until the match transitions away.
- **Resume Alerts** — appears when snoozed, clears immediately.

Snooze auto-clears on match change and when the GSI connection goes idle.

## What the scheduler knows

Event timings are loaded from `Resources/schedule.json` (bundled) and reflect
patch **7.41**. You can override the schedule by placing a custom
`schedule.json` at `~/Library/Application Support/DotaAlerts/schedule.json` —
handy when a new patch changes timings before the app is rebuilt.

| Event         | Timing                                                              |
|---------------|---------------------------------------------------------------------|
| Bounty Runes  | spawn at 0:00, then every 4 min from 4:00 (jungle spots only)       |
| River Runes   | every 2 min from 2:00 (Water at 2:00 + 4:00, Power from 6:00)       |
| Wisdom Runes  | every 7 min from 7:00                                               |
| Lotus Pool    | every 3 min from 3:00                                               |
| Roshan        | switches pits every 5 min from 15:00 (top by day, bottom by night)  |
| Tormentor     | first spawn at 20:00                                                |
| Stack Camps   | :53 of each minute                                                  |
| Day / Night   | flips every 5 minutes from 0:00                                     |

Alerts only fire while the game is in `pre-game` or `in progress`. Pauses
freeze Dota's clock, so the scheduler naturally pauses with it.

**Roshan and Tormentor respawn timers are intentionally not tracked.** The app
only surfaces public, periodic timings that any player can compute from the
game clock alone. Death-derived timers (Aegis expiry, 8/11-min Roshan respawn,
10-min Tormentor respawn) would require either reading kill-state data from
GSI or a manual button, both of which we deliberately avoid to keep the app's
behaviour squarely in the "stopwatch" category rather than anything resembling
inferred game knowledge.

## Is this legal? (Read this.)

**Short answer:** there is no rule that explicitly permits or explicitly
forbids tools like this, and Valve has never published a definitive policy on
GSI-based timer apps. Use it at your own risk.

**What the app actually does:**

- Reads only periodic event timings derivable from the visible game clock
  (`clock_time`, `game_state`, `paused`, `daytime`, `matchid`).
- Does **not** read Dota's process memory, inject code, modify game files, or
  send any synthetic input to the game.
- Does **not** read kill-state, hero data, item data, fog-of-war, enemy
  cooldowns, or anything else that would reveal information unavailable on
  the standard HUD.
- Receives data via Valve's official **Game State Integration** (GSI), which
  the Dota client *pushes* to a local HTTP server. GSI is a documented Valve
  feature with a config-file directory shipped inside the Dota install.

**What Valve's policy says** (and what it leaves ambiguous):

- The [Steam Subscriber Agreement §4.B](https://store.steampowered.com/subscriber_agreement/)
  prohibits "Cheats" — broadly defined as software that gives "an unfair
  competitive advantage." It does not enumerate which tools qualify.
- Valve's [February 2023 anti-cheat blog post](https://www.dota2.com/newsentry/3677788723152833273)
  warned that "*if you are running any application that reads data from the
  Dota client as you're playing games, your account can be permanently banned
  from playing Dota.*" The 40,000-account ban wave that accompanied this
  statement targeted tools that read Dota's **process memory** for hidden data
  (fog-of-war reveals, enemy cooldowns, draft-time profile lookups). Whether
  Valve interprets "reads data from the Dota client" to include GSI consumers
  has never been clarified in writing.
- VAC (Valve Anti-Cheat) detects code loaded inside the game process. A
  separate localhost HTTP server is invisible to it.
- Tools like Overwolf's DotaPlus have used GSI in ranked Dota for years
  without a confirmed VAC ban for GSI use itself, but they have **no formal
  Valve endorsement**, and Valve has on at least one occasion patched the
  game to disable functionality that third-party tools relied on.

**The bottom line:**

> **You, the user, are solely responsible for any consequences of running
> this app on your Steam account.** No one — not Valve, not the author, not
> the maintainers, not contributors, not anyone who packaged or shared this
> code — guarantees that using it is safe, allowed, or that it will not
> result in matchmaking restrictions, game bans, account bans, or other
> enforcement action by Valve, by tournament organizers, or by anyone else.
> The author makes no claim about the legality, terms-of-service compliance,
> or competitive permissibility of this software in any context (ranked
> matchmaking, casual matches, lobbies, professional play, LAN events, or
> otherwise). Run it at your own risk.

If any of the above gives you pause, do not install or run this app.

## Data flow

The complete picture of what data the app reads, where it comes from, and where
it ends up. Three inputs in, two outputs out, no side channels.

```mermaid
flowchart LR
    dota["Dota 2 client"]
    server["GSIServer<br/>NWListener (loopback TCP)<br/>127.0.0.1:53339"]
    parse["GameState.parse<br/>extracts 6 map fields"]
    sched["EventScheduler.process<br/>+ Preferences (UserDefaults)"]
    notif["Notifier.deliver"]
    un["UNUserNotificationCenter<br/>(system banners)"]
    overlay["OverlayManager → NSPanel<br/>(in-game overlay)"]

    dota -->|"POST JSON: only map block"| server
    server --> parse
    parse --> sched
    sched --> notif
    notif --> un
    notif --> overlay
```

### What we read from Dota's GSI payload

The cfg requests **only the `map` block** (every other block is set to `0` in
[Resources/gamestate_integration_dotaalerts.cfg.template](Resources/gamestate_integration_dotaalerts.cfg.template)
— `player`, `hero`, `abilities`, `items`, `draft`, `wearables` are all
disabled, so Dota never sends them).

From the `map` block we extract exactly six fields:

| Field | Type | Purpose |
|---|---|---|
| `map.matchid` | String/Int | Detect when a new match starts (resets dedup state) |
| `map.clock_time` | Int (seconds since horn) | Drives every alert and the menubar clock |
| `map.game_time` | Int | Stored but currently unused after parsing |
| `map.paused` | Bool | Shown as "(paused)" in menubar |
| `map.daytime` | Bool | Shown as "day"/"night" in menubar |
| `map.game_state` | String enum | Phase gate — alerts only fire in `PRE_GAME` or `GAME_IN_PROGRESS` |

That's it. No hero data, no item data, no ability cooldowns, no enemy info,
no kill state, no Roshan state, no scores, no win prediction, no draft, no
positions.

### What we read from your Mac

| Source | Purpose |
|---|---|
| `Bundle.main` | App version, schedule.json, icon assets |
| `UserDefaults` (`com.alexey.dotaalerts`) | Persisting your preferences |
| `~/Library/Application Support/DotaAlerts/schedule.json` | Optional user schedule override |
| `NSScreen` | Picking which monitor and corner the overlay appears on |

### What the app does NOT do

- Does not read Dota's process memory, attach as a debugger, or link against
  Dota libraries.
- Does not modify Dota's process or game files at runtime. (The GSI cfg is
  installed once via [scripts/install-gsi.sh](scripts/install-gsi.sh) by you.)
- Does not capture your screen, read window contents, or use any AVFoundation
  capture.
- Does not send synthetic input (no `CGEvent.post()`, no key/mouse synthesis).
- Does not access your Steam account, inventory, friends, or matchmaking API.
- Does not make any outbound network calls. The only network access is the
  inbound TCP listener on `127.0.0.1:53339`. No telemetry, no analytics, no
  auto-update server, no error reporting.
- Does not request access to microphone, camera, contacts, calendar, location,
  accessibility, or any other Apple privacy-protected resource.

## Project layout

```
Package.swift                         # DotaAlertsLib (library) + DotaAlerts (executable) + tests
Sources/App/
  App.swift                           # @main entry + NSApplication bootstrap
Sources/DotaAlerts/
  AppDelegate.swift                   # wires scheduler, notifier, and UI together
  Preferences.swift                   # @Published, UserDefaults-backed, snooze, overlay position
  Events/
    EventType.swift                   # all event categories
    EventScheduler.swift              # data-driven clock → upcoming-events logic
    Schedule.swift                    # Codable loader for schedule.json (bundle + user override)
    Notifier.swift                    # UNUserNotificationCenter + osascript fallback + overlay
  GSI/
    GameState.swift                   # parsed GSI fields (clock, phase, daytime, paused only)
    GSIServer.swift                   # tiny HTTP server on loopback via Network.framework
  UI/
    StatusMenuController.swift        # NSStatusItem + menu (snooze, upcoming, test)
    PreferencesView.swift             # SwiftUI preferences pane (per-event lead, overlay, etc.)
    AboutView.swift                   # version, patch, links
    OverlayBannerView.swift           # SwiftUI banner visual
    OverlayWindow.swift               # NSPanel overlay manager (configurable corner + monitor)
    OverlayMetrics.swift              # banner sizing, spacing, animation constants (single source of truth)
  Util/
    Log.swift                         # categorized os.Logger instances (gsi, scheduler, notifier, overlay, app)
    Formatting.swift                  # shared formatClock / formatDelta helpers
    UserDefaults+Codable.swift        # typed JSON read/write for Codable preferences
Resources/
  schedule.json                       # 7.41 event timings (user-overridable)
  gamestate_integration_dotaalerts.cfg.template
Tests/DotaAlertsTests/
  ScheduleTests.swift                 # JSON schedule rule firing, decode validation, round-trip
  EventSchedulerTests.swift           # periodic scheduler, dedup, lead overrides, phase gating
  PreferencesTests.swift              # snooze, lead overrides, persistence, port clamping, migration
  GameStateTests.swift                # GSI payload parse robustness (missing fields, type coercion)
scripts/
  build-app.sh
  install-gsi.sh
  install-dota-icon.sh                # (unrelated — custom Dock icon for Dota itself)
assets/
  dota_2_logo.png
```

## Troubleshooting

**Nothing happens when I start a match.**
Verify
`~/Library/Application Support/Steam/steamapps/common/dota 2 beta/game/dota/cfg/gamestate_integration/gamestate_integration_dotaalerts.cfg`
exists and references the same port the app is listening on. You can test the
listener without Dota:

```bash
curl -s -X POST http://127.0.0.1:53339/ \
  -H "Content-Type: application/json" \
  -d '{"map":{"matchid":"debug","clock_time":210,"game_time":300,"paused":false,"daytime":true,"game_state":"DOTA_GAMERULES_STATE_GAME_IN_PROGRESS"}}'
```

This payload is 30s before bounty runes at 4:00 and should trigger a
notification immediately.

**No notifications, but menubar clock works.**
Re-run the app via `open /Applications/DotaAlerts.app` (the bundled path —
direct execution of the binary works for the clock but not always for
`UserNotifications`) and check
**System Settings → Notifications → Dota Alerts**. If permission was denied,
the app falls back to `osascript display notification`. The in-game overlay
always works regardless of notification permission.

**Notifications don't show over Dota (fullscreen).**
Enable the in-game overlay in Preferences → Delivery. The custom overlay draws
at the screensaver window level and works over exclusive-fullscreen apps. System
notifications require Dota to be in Borderless Window mode — macOS can't draw
banners over true exclusive-fullscreen.

**Port already in use.**
Open Preferences, pick a different port, re-run `./scripts/install-gsi.sh --port N`,
and restart the app.

**Timings are wrong after a Dota patch.**
Place an updated `schedule.json` at
`~/Library/Application Support/DotaAlerts/schedule.json` — the app loads it
in preference to the bundled version. Check the About pane to see which patch
the active schedule reflects.

## License

MIT — see [LICENSE](LICENSE) for the full text. In short: do what you want with
the code, just keep the copyright notice.
