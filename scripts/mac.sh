#!/bin/bash
# Build, test, run, install and release the app on the Mac.
# The same commands are in every Capricorn Labs app repo; only the settings below differ.
# Inspector is a Swift package (no .xcodeproj), so this copy builds with `swift build`
# and puts the .app together itself.
#
#   scripts/mac.sh build      Debug build, prints the warning count
#   scripts/mac.sh test       unit tests (KiCadKit)
#   scripts/mac.sh run        Debug build, then opens the app
#   scripts/mac.sh install    Release build, copied to /Applications
#                             (install --sandbox: signed for this Mac with the App Store sandbox on)
#   scripts/mac.sh release    universal Release build, signed with Developer ID, notarized,
#                             zip into Builds/ (App Store upload: not yet for a Swift package)
#   scripts/mac.sh doctor     checks the folder layout (iCloud, Git database, Builds folder)
#
# Build output stays out of iCloud, in ~/Library/Developer/Xcode/DerivedData/<App>-mac.

# ---- Settings for this app -------------------------------------------------------------
APP="Inspector"                           # product name (Inspector.app)
PROJECT=""                                # empty = Swift package (Package.swift at the repo root)
PRODUCT="Inspector"                       # SwiftPM executable that becomes the app
BUNDLE_ID="com.renenessler.Inspector"
VERSION="1.0"                             # CFBundleShortVersionString
ENTITLEMENTS="AppStore/Inspector.entitlements"
NOTARY_PROFILE="${NOTARY_PROFILE:-inspector}"   # xcrun notarytool store-credentials inspector …
BUILDS_DIR=""                             # empty = "Builds" next to the repo folder
# -----------------------------------------------------------------------------------------

set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="$HOME/Library/Developer/Xcode/DerivedData/$APP-mac"
SCRATCH="$DERIVED/spm"
BUILDS="${BUILDS_DIR:-$(dirname "$REPO")/Builds}"
LOG_DIR="$DERIVED/logs"
mkdir -p "$LOG_DIR"
cd "$REPO"

sb() {
    # Runs swift build/test, keeps the full log, shows errors, fails on a failed build.
    local log="$1"; shift
    if ! swift "$@" --scratch-path "$SCRATCH" > "$log" 2>&1; then
        { grep -E " error: |error: fatal|Test Case .* failed|failed \(|BUILD FAILED" "$log" || tail -20 "$log"; } | sort -u | head -40
        echo "Failed. Full log: $log"
        exit 1
    fi
}

warnings() {
    local n
    # grep finds nothing on a clean build and returns 1, which set -e -o pipefail would treat as a failure.
    n=$({ grep " warning: " "$1" || true; } | { grep -v "/spm/checkouts/" || true; } | sort -u | tee "$1.warnings" | wc -l | tr -d " ")
    if [ "$n" -gt 0 ]; then cat "$1.warnings"; fi
    echo "Warnings: $n"
}

build() {
    # build <debug|release> [extra swift build args…]
    local config="$1"; shift
    local log="$LOG_DIR/build-$config.log"
    echo "Building $APP ($config)… the first build takes a few minutes."
    sb "$log" build -c "$config" "$@"
    echo "BUILD SUCCEEDED ($config)"
    warnings "$log"
}

bundle() {
    # bundle <debug|release> [extra swift build args…]: puts $APP.app together from the build,
    # in $DERIVED/app/<config>, and prints its path (its only output).
    local config="$1"; shift
    local bin out app
    bin="$(swift build -c "$config" --scratch-path "$SCRATCH" --show-bin-path "$@")"
    out="$DERIVED/app/$config"
    app="$out/$APP.app"
    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp "$bin/$PRODUCT" "$app/Contents/MacOS/$APP"
    # The files from the resource bundles (placeholder picture, badges, fab profiles) go into
    # Contents/Resources/<target>, where the app looks first. Nothing may sit next to Contents,
    # or code signing fails.
    local b target src
    for b in "$bin"/"$PRODUCT"_*.bundle; do
        [ -e "$b" ] || continue
        target="$(basename "$b" .bundle)"; target="${target#"$PRODUCT"_}"
        src="$b"; [ -d "$b/Contents/Resources" ] && src="$b/Contents/Resources"
        mkdir -p "$app/Contents/Resources/$target"
        (cd "$src" && find . -mindepth 1 -maxdepth 1 ! -name Info.plist ! -name Contents \
            -exec cp -R {} "$app/Contents/Resources/$target/" \;)
    done
    cp AppStore/PrivacyInfo.xcprivacy "$app/Contents/Resources/"

    # The icon, in all the sizes macOS wants.
    local iconset="$out/AppIcon.iconset" icon_src="Sources/Inspector/Resources/AppIcon.png" s
    rm -rf "$iconset"; mkdir -p "$iconset"
    for s in 16 32 128 256 512; do
        sips -z $s $s "$icon_src" --out "$iconset/icon_${s}x${s}.png" >/dev/null
        sips -z $((s * 2)) $((s * 2)) "$icon_src" --out "$iconset/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
    # The current macOS icon style, from Icon/AppIcon.icon (Xcode 26 or later; older Xcodes keep the .icns).
    local icon_name_key=""
    if xcrun actool --version >/dev/null 2>&1 && \
       xcrun actool "Icon/AppIcon.icon" --compile "$app/Contents/Resources" \
            --platform macosx --minimum-deployment-target 13.0 --app-icon AppIcon \
            --output-partial-info-plist "$out/icon-info.plist" >/dev/null 2>&1 && \
       [ -f "$app/Contents/Resources/Assets.car" ]; then
        icon_name_key="<key>CFBundleIconName</key><string>AppIcon</string>"
    fi

    cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP</string>
    <key>CFBundleDisplayName</key><string>$APP</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key><string>$APP</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    $icon_name_key
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>${BUILD:-$(date +%Y%m%d%H%M)}</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHumanReadableCopyright</key><string>© $(date +%Y) Capricorn Labs. All rights reserved.</string>
    <key>ITSAppUsesNonExemptEncryption</key><false/>
</dict>
</plist>
PLIST
    plutil -lint "$app/Contents/Info.plist" >/dev/null
    echo "$app"
}

retry() {
    # Apple's servers (time stamp, notary service, staple) sometimes drop; try again a few times.
    local n
    for n in 1 2 3 4 5; do
        "$@" && return 0
        [ $n -lt 5 ] && { echo "…no answer from Apple, trying again in 15 seconds ($n/5)"; sleep 15; }
    done
    return 1
}

case "${1:-}" in
build)
    build debug
    ;;
test)
    echo "Testing ${APP}…"
    sb "$LOG_DIR/test.log" test
    grep -E "Executed [0-9]+ tests?|Test run with" "$LOG_DIR/test.log" | tail -2 || true
    echo "TESTS PASSED"
    ;;
run)
    build debug --product "$PRODUCT"
    app="$(bundle debug)"
    open "$app"
    ;;
install)
    build release --product "$PRODUCT"
    app="$(bundle release)"
    if [ "${2:-}" = "--sandbox" ]; then
        # Signed for this Mac only ("-"), with the App Store's sandbox on.
        codesign --force --sign - --entitlements "$ENTITLEMENTS" "$app"
        echo "Signed for this Mac, sandbox on."
    fi
    if pgrep -xq "$APP"; then echo "Quit $APP first, then run install again."; exit 1; fi
    dest="/Applications/$APP.app"
    if ! { rm -rf "$dest" && ditto "$app" "$dest"; } 2>"$LOG_DIR/install-error.txt"; then
        sed 's/^/    /' "$LOG_DIR/install-error.txt"
        echo "Could not replace $dest. Remove the old copy once with your Mac password:"
        echo "    sudo rm -rf \"$dest\""
        echo "then run scripts/mac.sh install again."
        exit 1
    fi
    # Make Finder and the Dock show the current icon, not a cached older one.
    touch "$dest"
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
        -f "$dest" >/dev/null 2>&1 || true
    echo "Installed $dest"
    ;;
release)
    # A signed build needs its certificate before the long compile, so check that first.
    # Sign by the certificate's SHA-1 hash: a name with an accent (é) can get garbled on the way to codesign.
    line="$(security find-identity -v -p codesigning | grep 'Developer ID Application' | head -1 || true)"
    identity="$(echo "$line" | awk '{print $2}')"
    if [ -z "$identity" ]; then
        echo "No \"Developer ID Application\" certificate in your keychain. See docs/RELEASE.md."
        exit 1
    fi
    echo "Signing as: $(echo "$line" | sed -n 's/.*"\(.*\)".*/\1/p')"
    arch=(--arch arm64 --arch x86_64)   # one app for Apple silicon and Intel Macs
    build release --product "$PRODUCT" "${arch[@]}"
    app="$(bundle release "${arch[@]}")"
    if ! retry codesign --force --options runtime --timestamp --sign "$identity" "$app"; then
        echo "Could not get a time stamp from Apple (timestamp.apple.com). Check the network and run again."
        exit 1
    fi
    codesign --verify --strict --verbose=2 "$app"
    upload="$DERIVED/$APP-upload.zip"
    rm -f "$upload"
    ditto -c -k --keepParent "$app" "$upload"
    echo "Sending to Apple for notarization…"
    submit_log="$LOG_DIR/notary-submit.txt"
    if ! retry sh -c 'xcrun notarytool submit "$1" --keychain-profile "$2" | tee "$3"' _ "$upload" "$NOTARY_PROFILE" "$submit_log"; then
        echo "Could not send the app to Apple. If it says the profile is missing, see docs/RELEASE.md."
        exit 1
    fi
    submission="$(sed -n 's/^ *id: *//p' "$submit_log" | head -1)"
    [ -n "$submission" ] || { echo "Apple did not return a submission id."; exit 1; }
    echo "Waiting for Apple (usually a few minutes)…"
    retry xcrun notarytool wait "$submission" --keychain-profile "$NOTARY_PROFILE" || true
    status="$(retry xcrun notarytool info "$submission" --keychain-profile "$NOTARY_PROFILE" | sed -n 's/^ *status: *//p' | head -1 || true)"
    if [ "$status" != "Accepted" ]; then
        echo "Notarization status is \"${status:-unknown}\" (submission $submission). Apple's report:"
        xcrun notarytool log "$submission" --keychain-profile "$NOTARY_PROFILE" || true
        exit 1
    fi
    retry xcrun stapler staple "$app"
    spctl --assess --type execute --verbose "$app"
    number=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$app/Contents/Info.plist")
    commit=$(git rev-parse --short HEAD 2>/dev/null || echo nogit)
    if [ -n "$(git status --porcelain 2>/dev/null)" ]; then commit="$commit-modified"; fi
    mkdir -p "$BUILDS"
    zip="$BUILDS/$APP-$VERSION-($number)-$commit.zip"
    ditto -c -k --keepParent "$app" "$zip"
    echo "Saved $zip"
    if [ "${2:-}" != "--no-upload" ]; then
        echo "App Store upload is not set up yet for $APP (a Swift package, no Xcode project)."
    fi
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
    else
        echo "Git data:  none (not a Git checkout; clone it with GitHub Desktop, see CLAUDE.md)"; ok=0
    fi
    if [ -d "$REPO/.build" ]; then
        echo "Old build folder $REPO/.build is inside iCloud: delete it (rm -rf .build)"; ok=0
    fi
    echo "Builds:    $BUILDS"
    echo "Xcode:     $(xcodebuild -version | head -1)"
    echo "Swift:     $(swift --version 2>/dev/null | head -1)"
    if [ -n "$PROJECT" ]; then
        [ -d "$REPO/$PROJECT" ] || { echo "Missing $PROJECT"; ok=0; }
    else
        [ -f "$REPO/Package.swift" ] || { echo "Missing Package.swift"; ok=0; }
    fi
    if [ "$ok" -eq 1 ]; then echo "Layout OK"; else echo "Layout needs attention"; exit 1; fi
    ;;
*)
    sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
