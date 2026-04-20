#!/usr/bin/env bash
#
# Re-install the high-res Dota 2 icon (runtime Dock BMP + Finder .icns)
# after Steam has overwritten it (verify-integrity, game update, etc).
#
# Reads the source logo from:
#   <repo>/assets/dota_2_logo.png
#
# And installs to (inside the Steam library):
#   .../dota 2 beta/game/dota/resource/game-icon.bmp
#   .../dota 2 beta/game/bin/osx64/dota2.app/Contents/Resources/appicons.icns
#
# Usage:
#   ./install-dota-icon.sh              # run install
#   ./install-dota-icon.sh --dry-run    # print actions only
#   ./install-dota-icon.sh --restore    # restore the original BMP from backup (if present)
#   STEAM_LIBRARY=/path/to/lib ./install-dota-icon.sh
#     (override if your Steam library lives somewhere other than ~/Library/Application Support/Steam)

set -euo pipefail

# ----- path setup -------------------------------------------------------------

# Resolve this script's directory even if invoked via a symlink.
SCRIPT_PATH="${BASH_SOURCE[0]}"
while [ -L "$SCRIPT_PATH" ]; do
    DIR="$(cd -P "$(dirname "$SCRIPT_PATH")" && pwd)"
    SCRIPT_PATH="$(readlink "$SCRIPT_PATH")"
    [[ "$SCRIPT_PATH" != /* ]] && SCRIPT_PATH="$DIR/$SCRIPT_PATH"
done
SCRIPT_DIR="$(cd -P "$(dirname "$SCRIPT_PATH")" && pwd)"
REPO_DIR="$(cd -P "$SCRIPT_DIR/.." && pwd)"

SOURCE_LOGO="${SOURCE_LOGO:-$REPO_DIR/assets/dota_2_logo.png}"

STEAM_LIBRARY="${STEAM_LIBRARY:-$HOME/Library/Application Support/Steam}"
DOTA_DIR="$STEAM_LIBRARY/steamapps/common/dota 2 beta"

BMP_DEST="$DOTA_DIR/game/dota/resource/game-icon.bmp"
BMP_BACKUP="$BMP_DEST.bak"
APP_BUNDLE="$DOTA_DIR/game/bin/osx64/dota2.app"
ICNS_DEST="$APP_BUNDLE/Contents/Resources/appicons.icns"

DRY_RUN=0
MODE="install"

# ----- helpers ----------------------------------------------------------------

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarn:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

run() {
    if [[ $DRY_RUN -eq 1 ]]; then
        printf '  [dry-run] '
        printf '%q ' "$@"
        printf '\n'
    else
        "$@"
    fi
}

require() {
    command -v "$1" >/dev/null 2>&1 \
        || die "required command not found: $1${2:+ ($2)}"
}

# ----- arg parsing ------------------------------------------------------------

for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN=1 ;;
        --restore) MODE="restore" ;;
        -h|--help)
            sed -n '2,20p' "$SCRIPT_PATH" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *) die "unknown argument: $arg" ;;
    esac
done

# ----- preflight --------------------------------------------------------------

[[ -d "$DOTA_DIR"    ]] || die "Dota 2 install not found at: $DOTA_DIR"
[[ -d "$APP_BUNDLE"  ]] || die "App bundle not found at: $APP_BUNDLE"

if [[ "$MODE" == "restore" ]]; then
    [[ -f "$BMP_BACKUP" ]] || die "no backup to restore: $BMP_BACKUP"
    log "Restoring original game-icon.bmp from backup"
    run cp "$BMP_BACKUP" "$BMP_DEST"
    if [[ -f "$ICNS_DEST" ]]; then
        log "Removing custom .icns: $ICNS_DEST"
        run rm "$ICNS_DEST"
    fi
    run /System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister -f "$APP_BUNDLE"
    run killall Dock Finder 2>/dev/null || true
    log "Restore complete."
    exit 0
fi

[[ -f "$SOURCE_LOGO" ]] || die "source logo not found: $SOURCE_LOGO"

require magick    "install with: brew install imagemagick"
require iconutil  "ships with macOS / Xcode command line tools"

# ----- install ----------------------------------------------------------------

log "Source logo:  $SOURCE_LOGO"
log "Target BMP:   $BMP_DEST"
log "Target ICNS:  $ICNS_DEST"

# 1. Back up the original BMP once (only if we don't already have a backup).
if [[ -f "$BMP_DEST" && ! -f "$BMP_BACKUP" ]]; then
    log "Backing up original BMP -> $(basename "$BMP_BACKUP")"
    run cp "$BMP_DEST" "$BMP_BACKUP"
fi

# 2. Build the runtime Dock icon: 512x512 32-bit BMP v4 with alpha.
log "Generating 512x512 32-bit BMP with alpha"
run magick "$SOURCE_LOGO" \
    -resize 512x512 \
    -background none -alpha on \
    -define bmp:format=bmp4 \
    "BMP:$BMP_DEST"

# 3. Build the bundle Finder icon: multi-resolution .icns.
TMP_ICONSET="$(mktemp -d -t dota-iconset.XXXXXX)/appicons.iconset"
TMP_ICNS="$(dirname "$TMP_ICONSET")/appicons.icns"
trap 'rm -rf "$(dirname "$TMP_ICONSET")"' EXIT
run mkdir -p "$TMP_ICONSET"

log "Rendering iconset PNGs"
for size in 16 32 128 256 512; do
    s2=$((size * 2))
    run magick "$SOURCE_LOGO" -colorspace sRGB -strip \
        -resize "${size}x${size}" \
        "$TMP_ICONSET/icon_${size}x${size}.png"
    run magick "$SOURCE_LOGO" -colorspace sRGB -strip \
        -resize "${s2}x${s2}" \
        "$TMP_ICONSET/icon_${size}x${size}@2x.png"
done

log "Compiling .icns with iconutil"
run iconutil --convert icns "$TMP_ICONSET" --output "$TMP_ICNS"

log "Installing .icns into app bundle"
run mkdir -p "$APP_BUNDLE/Contents/Resources"
run cp "$TMP_ICNS" "$ICNS_DEST"
run touch "$APP_BUNDLE"

# 4. Refresh Launch Services and the Dock so the new icon shows immediately.
log "Re-registering app with Launch Services"
run /System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister -f "$APP_BUNDLE"

log "Restarting Dock & Finder to refresh icon cache"
if [[ $DRY_RUN -eq 0 ]]; then
    killall Dock   2>/dev/null || true
    killall Finder 2>/dev/null || true
else
    printf '  [dry-run] killall Dock Finder\n'
fi

log "Done. Fully quit and relaunch Dota 2 to see the new in-app Dock icon."
