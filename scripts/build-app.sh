#!/usr/bin/env bash
#
# Build DotaAlerts as a release binary and wrap it into a proper .app bundle.
#
# Produces:
#   build/DotaAlerts.app
#
# Usage:
#   ./build-app.sh                  # build, output in ./build
#   ./build-app.sh --install        # also copy into /Applications
#   ./build-app.sh --open           # reveal the .app in Finder when done

set -euo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd -P "$SCRIPT_DIR/.." && pwd)"

APP_NAME="DotaAlerts"
BUNDLE_ID="com.alexey.dotaalerts"
BUILD_DIR="$REPO_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"

ICON_SOURCE="$REPO_DIR/assets/dota_2_logo.png"

INSTALL=0
OPEN=0

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarn:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

for arg in "$@"; do
    case "$arg" in
        --install) INSTALL=1 ;;
        --open)    OPEN=1 ;;
        -h|--help) sed -n '2,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) die "unknown argument: $arg" ;;
    esac
done

command -v swift >/dev/null 2>&1 || die "swift not found"

log "Compiling release binary"
cd "$REPO_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/$APP_NAME"
[[ -f "$BIN_PATH" ]] || die "compiled binary missing: $BIN_PATH"

log "Assembling $APP_BUNDLE"
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

# Info.plist — minimal, LSUIElement=1 so no Dock tile.
cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>        <string>en</string>
    <key>CFBundleDisplayName</key>              <string>Dota Alerts</string>
    <key>CFBundleExecutable</key>               <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>               <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key>    <string>6.0</string>
    <key>CFBundleName</key>                     <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>              <string>APPL</string>
    <key>CFBundleShortVersionString</key>       <string>0.1.0</string>
    <key>CFBundleVersion</key>                  <string>1</string>
    <key>LSApplicationCategoryType</key>        <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>           <string>13.0</string>
    <key>LSUIElement</key>                      <true/>
    <key>NSHighResolutionCapable</key>          <true/>
    <key>CFBundleIconFile</key>                 <string>AppIcon</string>
    <key>NSHumanReadableCopyright</key>         <string>Personal project.</string>
</dict>
</plist>
PLIST

# Copy bundled resources.
if [[ -f "$REPO_DIR/Resources/schedule.json" ]]; then
    log "Copying schedule.json into bundle"
    cp "$REPO_DIR/Resources/schedule.json" "$RES_DIR/schedule.json"
fi

# Optional: bake an .icns from the repo's dota logo if imagemagick is around.
if [[ -f "$ICON_SOURCE" ]] && command -v magick >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
    log "Rendering AppIcon.icns from $ICON_SOURCE"
    TMP_ICONSET="$(mktemp -d -t dota-iconset.XXXXXX)/AppIcon.iconset"
    mkdir -p "$TMP_ICONSET"
    for size in 16 32 128 256 512; do
        s2=$((size * 2))
        magick "$ICON_SOURCE" -colorspace sRGB -strip \
            -resize "${size}x${size}" \
            "$TMP_ICONSET/icon_${size}x${size}.png"
        magick "$ICON_SOURCE" -colorspace sRGB -strip \
            -resize "${s2}x${s2}" \
            "$TMP_ICONSET/icon_${size}x${size}@2x.png"
    done
    iconutil --convert icns "$TMP_ICONSET" --output "$RES_DIR/AppIcon.icns"
    rm -rf "$(dirname "$TMP_ICONSET")"
else
    warn "skipping AppIcon generation (needs magick + iconutil)"
fi

# Menubar template icon: white silhouette of the Dota logo with transparency
# preserved. Registered as a template so macOS tints it per menubar context.
if [[ -f "$ICON_SOURCE" ]] && command -v magick >/dev/null 2>&1; then
    log "Rendering menubar template from $ICON_SOURCE"
    for pair in "18 MenubarIcon.png" "36 MenubarIcon@2x.png"; do
        read -r size name <<<"$pair"
        magick "$ICON_SOURCE" \
            -resize "${size}x${size}" \
            -background none -gravity center -extent "${size}x${size}" \
            -channel RGB -fill white -colorize 100 +channel \
            "$RES_DIR/$name"
    done
else
    warn "skipping menubar icon generation (needs magick)"
fi

# Ad-hoc codesign so macOS lets the notification framework work.
if command -v codesign >/dev/null 2>&1; then
    log "Ad-hoc signing bundle"
    codesign --force --deep --sign - "$APP_BUNDLE" || warn "codesign failed (non-fatal)"
fi

log "Built $APP_BUNDLE"

if [[ $INSTALL -eq 1 ]]; then
    log "Installing to /Applications"
    rm -rf "/Applications/$APP_NAME.app"
    cp -R "$APP_BUNDLE" "/Applications/$APP_NAME.app"
    log "Installed: /Applications/$APP_NAME.app"
fi

if [[ $OPEN -eq 1 ]]; then
    open -R "$APP_BUNDLE"
fi

cat <<EOF

First run:
  open "$APP_BUNDLE"

macOS will ask for notification permission the first time. Grant it, then
launch Dota 2.

EOF
