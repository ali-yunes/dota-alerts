#!/usr/bin/env bash
#
# Install the DotaAlerts Game State Integration config into the local Dota 2
# install so Dota will POST live game data to the DotaAlerts.app menubar app.
#
# Usage:
#   ./install-gsi.sh                 # install to default port 53339
#   ./install-gsi.sh --port 5000     # pick a different port
#   ./install-gsi.sh --uninstall     # remove the cfg
#   STEAM_LIBRARY=/path/to/lib ./install-gsi.sh
#
# After running this, just launch DotaAlerts.app (menubar app) before
# starting a match. Dota auto-loads any cfg in this directory.

set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd -P "$SCRIPT_DIR/.." && pwd)"

TEMPLATE="$REPO_DIR/Resources/gamestate_integration_dotaalerts.cfg.template"
STEAM_LIBRARY="${STEAM_LIBRARY:-$HOME/Library/Application Support/Steam}"
GSI_DIR="$STEAM_LIBRARY/steamapps/common/dota 2 beta/game/dota/cfg/gamestate_integration"
CFG_DEST="$GSI_DIR/gamestate_integration_dotaalerts.cfg"

PORT=53339
MODE="install"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarn:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
    case "$1" in
        --port)       PORT="$2"; shift 2 ;;
        --port=*)     PORT="${1#*=}"; shift ;;
        --uninstall)  MODE="uninstall"; shift ;;
        -h|--help)    sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)            die "unknown argument: $1" ;;
    esac
done

[[ -d "$STEAM_LIBRARY" ]] || die "Steam library not found at: $STEAM_LIBRARY (set STEAM_LIBRARY to override)"
[[ -d "$(dirname "$GSI_DIR")" ]] || die "Dota 2 cfg dir not found. Is Dota installed in this library?"

if [[ "$MODE" == "uninstall" ]]; then
    if [[ -f "$CFG_DEST" ]]; then
        log "Removing $CFG_DEST"
        rm "$CFG_DEST"
    else
        warn "nothing to remove (not found at $CFG_DEST)"
    fi
    exit 0
fi

[[ -f "$TEMPLATE" ]] || die "template not found at $TEMPLATE"
[[ "$PORT" =~ ^[0-9]+$ ]] || die "port must be an integer, got: $PORT"

mkdir -p "$GSI_DIR"
log "Writing $CFG_DEST (port $PORT)"
sed "s/__PORT__/$PORT/g" "$TEMPLATE" > "$CFG_DEST"

log "Done."
cat <<EOF

Next steps:
  1. Launch DotaAlerts.app (the menubar app).
  2. Start a Dota match; the clock should appear in the menubar.

EOF
