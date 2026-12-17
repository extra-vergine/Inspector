#!/bin/bash
# Build, test, run, install and release the app on the Mac.
# The same script is in every Capricorn Labs app repo; only the settings below differ.
#
#   scripts/mac.sh build      Debug build, prints the warning count
#   scripts/mac.sh test       unit tests (Xcode test scheme and local Swift packages)
#   scripts/mac.sh run        Debug build, then opens the app
#   scripts/mac.sh install    Release build, copied to /Applications
#                             (INSTALL_CONFIG below; install --app-store: the Release configuration)
#   scripts/mac.sh release    signed archive, zip into Builds/, upload to App Store Connect
#                             (release --no-upload: archive and zip only)
#   scripts/mac.sh doctor     checks the folder layout (iCloud, Git database, Builds folder)
#
# Build output stays out of iCloud, in ~/Library/Developer/Xcode/DerivedData/<App>-mac.

# ---- Settings for this app -------------------------------------------------------------
APP="Inspector"                           # product name (Inspector.app)
PROJECT="Inspector.xcodeproj"             # relative to the repo root
SCHEME="Inspector"
DESTINATION="platform=macOS,arch=arm64"   # iPhone apps: "generic/platform=iOS Simulator"
ARCHIVE_DESTINATION="generic/platform=macOS"  # iPhone apps: "generic/platform=iOS"
TEST_SCHEME=""                            # Xcode scheme with a test action; empty = none
PACKAGES=(KiCadKit)                       # local Swift packages with tests, e.g. (mac/RoomyKit)
BUILDS_DIR=""                             # empty = "Builds" next to the repo folder
INSTALL_CONFIG="Direct"                   # configuration that install builds; usually Release.
                                          # Inspector: Direct = no sandbox (runs kicad-cli)
# -----------------------------------------------------------------------------------------

set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="$HOME/Library/Developer/Xcode/DerivedData/$APP-mac"
BUILDS="${BUILDS_DIR:-$(dirname "$REPO")/Builds}"
LOG_DIR="$DERIVED/logs"
mkdir -p "$LOG_DIR"
cd "$REPO"

xcb() {
    # Runs xcodebuild, keeps the full log, shows errors and warnings, fails on a failed build.
    local log="$1"; shift
    if ! xcodebuild -project "$PROJECT" -derivedDataPath "$DERIVED" "$@" > "$log" 2>&1; then
        grep -E " error: |BUILD FAILED|ARCHIVE FAILED|TEST FAILED|EXPORT FAILED" "$log" | sort -u | head -40 || true
        echo "Failed. Full log: $log"
        exit 1
    fi
}

warnings() {
    local n
    # grep finds nothing on a clean build and returns 1, which set -e -o pipefail would treat as a failure.
    n=$({ grep " warning: " "$1" || true; } | { grep -v appintentsmetadataprocessor || true; } | sort -u | tee "$1.warnings" | wc -l | tr -d " ")
    if [ "$n" -gt 0 ]; then cat "$1.warnings"; fi
    echo "Warnings: $n"
}

build() {
    local config="$1" log="$LOG_DIR/build-$1.log"
    echo "Building $APP ($config)…"
    xcb "$log" -scheme "$SCHEME" -configuration "$config" -destination "$DESTINATION" build
    echo "BUILD SUCCEEDED ($config)"
    warnings "$log"
}

app_path() {
    echo "$DERIVED/Build/Products/$1/$APP.app"
}

case "${1:-}" in
build)
    build Debug
    ;;
test)
    ran=0
    if [ -n "$TEST_SCHEME" ]; then
        echo "Testing scheme ${TEST_SCHEME}…"
        xcb "$LOG_DIR/test.log" -scheme "$TEST_SCHEME" -destination "$DESTINATION" test
        echo "TESTS PASSED ($TEST_SCHEME)"; ran=1
    fi
    for pkg in ${PACKAGES[@]+"${PACKAGES[@]}"}; do
        echo "Testing package ${pkg}…"
        swift test --package-path "$REPO/$pkg" --scratch-path "$DERIVED/spm-$(basename "$pkg")"
        ran=1
    done
    if [ "$ran" -eq 0 ]; then echo "No unit tests are set up for $APP."; fi
    ;;
run)
    build Debug
    open "$(app_path Debug)"
    ;;
install)
    config="${INSTALL_CONFIG:-Release}"
    if [ "${2:-}" = "--app-store" ]; then config=Release; fi
    build "$config"
    if pgrep -xq "$APP"; then echo "Quit $APP first, then run install again."; exit 1; fi
    rm -rf "/Applications/$APP.app"
    ditto "$(app_path "$config")" "/Applications/$APP.app"
    echo "Installed /Applications/$APP.app"
    ;;
release)
    archive="$DERIVED/$APP.xcarchive"
    echo "Archiving ${APP}…"
    rm -rf "$archive"
    xcb "$LOG_DIR/archive.log" -scheme "$SCHEME" -configuration Release -destination "$ARCHIVE_DESTINATION" \
        -archivePath "$archive" -allowProvisioningUpdates archive
    info="$archive/Products/Applications/$APP.app/Contents/Info.plist"
    [ -f "$info" ] || info="$archive/Products/Applications/$APP.app/Info.plist"
    version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$info")
    number=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$info")
    commit=$(git rev-parse --short HEAD)
    mkdir -p "$BUILDS"
    zip="$BUILDS/$APP-$version-($number)-$commit.zip"
    ditto -c -k --keepParent "$archive/Products/Applications/$APP.app" "$zip"
    echo "Saved $zip"
    if [ "${2:-}" = "--no-upload" ]; then exit 0; fi
    opts="$DERIVED/ExportOptions.plist"
    cat > "$opts" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>signingStyle</key><string>automatic</string>
</dict></plist>
PLIST
    echo "Uploading $APP $version ($number) to App Store Connect…"
    if ! xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$opts" \
            -exportPath "$DERIVED/export" -allowProvisioningUpdates > "$LOG_DIR/upload.log" 2>&1; then
        grep -E "error|EXPORT FAILED" "$LOG_DIR/upload.log" | head -20 || true
        echo "Upload failed. Full log: $LOG_DIR/upload.log"
        exit 1
    fi
    echo "Uploaded. It appears in App Store Connect ▸ TestFlight after Apple's processing."
    ;;
doctor)
    ok=1
    echo "Repo:      $REPO"
    case "$REPO" in
        *"/Mobile Documents/com~apple~CloudDocs/Projects/"*) echo "           in the iCloud Projects folder: good" ;;
        *) echo "           NOT in the iCloud Projects folder"; ok=0 ;;
    esac
    if [ -f "$REPO/.git" ]; then
        gitdir=$(git rev-parse --absolute-git-dir)
        echo "Git data:  $gitdir"
        case "$gitdir" in
            *"/Mobile Documents/"*) echo "           inside iCloud: should be outside"; ok=0 ;;
            *) echo "           outside iCloud: good" ;;
        esac
    elif [ -d "$REPO/.git" ]; then
        echo "Git data:  $REPO/.git (inside iCloud: should be moved out, see CLAUDE.md)"; ok=0
    fi
    echo "Builds:    $BUILDS"
    echo "Xcode:     $(xcodebuild -version | head -1)"
    [ -d "$REPO/$PROJECT" ] || { echo "Missing $PROJECT"; ok=0; }
    if [ "$ok" -eq 1 ]; then echo "Layout OK"; else echo "Layout needs attention"; exit 1; fi
    ;;
*)
    sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
