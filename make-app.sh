#!/bin/bash
# Builds "Inspector.app" (release build, with its icon) and copies it to /Applications.
#   ./make-app.sh               build and install
#   ./make-app.sh --no-install  build only; the app is left in .build/app
#   ./make-app.sh --sandbox     build, sign it on this Mac only, with the App Store sandbox
#                               switched on, and install: to test how the App Store build behaves
#   ./make-app.sh --notarize    build for both Apple silicon and Intel, sign with your
#                               "Developer ID Application" certificate, send it to Apple to be
#                               notarized, and make a ZIP to hand out (see AppStore/README.md)
set -euo pipefail
cd "$(dirname "$0")"

MODE="${1:-}"
case "$MODE" in
    ""|--no-install|--sandbox|--notarize) ;;
    *) echo "Unknown option: $MODE"; exit 1 ;;
esac

APP_NAME="Inspector"
VERSION="1.0"
# Must go up with every build sent to Apple.
BUILD="${BUILD:-$(date +%Y%m%d%H%M)}"
OUT=".build/app"
APP="$OUT/$APP_NAME.app"
ENTITLEMENTS="AppStore/Inspector.entitlements"
NOTARY_PROFILE="${NOTARY_PROFILE:-inspector}"

# A signed build needs its certificate before the long compile, so check that first.
IDENTITY=""
if [ "$MODE" = "--notarize" ]; then
    # Sign by the certificate's SHA-1 hash: a name with an accent (é) can get garbled on the
    # way to codesign, which then finds no identity.
    LINE="$(security find-identity -v -p codesigning | grep 'Developer ID Application' | head -1 || true)"
    IDENTITY="$(echo "$LINE" | awk '{print $2}')"
    if [ -z "$IDENTITY" ]; then
        echo "error: no \"Developer ID Application\" certificate in your keychain. See AppStore/README.md, step 2."
        exit 1
    fi
    echo "Signing as: $(echo "$LINE" | sed -n 's/.*"\(.*\)".*/\1/p') ($IDENTITY)"
fi

ARCH_ARGS=()
if [ "$MODE" = "--notarize" ]; then
    ARCH_ARGS=(--arch arm64 --arch x86_64)   # one app for Apple silicon and Intel Macs
fi

echo "Building (release)… this takes a few minutes the first time."
swift build -c release --product Inspector ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"}
BIN="$(swift build -c release --show-bin-path ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"})"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Inspector" "$APP/Contents/MacOS/Inspector"
# The files from the resource bundles (placeholder picture, badges, fab profiles) go into
# Contents/Resources/<target>, where the app looks first. Nothing may sit next to Contents,
# or code signing fails.
for b in "$BIN"/Inspector_*.bundle; do
    [ -e "$b" ] || continue
    target="$(basename "$b" .bundle)"; target="${target#Inspector_}"
    src="$b"; [ -d "$b/Contents/Resources" ] && src="$b/Contents/Resources"
    mkdir -p "$APP/Contents/Resources/$target"
    (cd "$src" && find . -mindepth 1 -maxdepth 1 ! -name Info.plist ! -name Contents -exec cp -R {} "$OLDPWD/$APP/Contents/Resources/$target/" \;)
done
cp AppStore/PrivacyInfo.xcprivacy "$APP/Contents/Resources/"

# The icon, in all the sizes macOS wants.
ICONSET="$OUT/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
SRC="Sources/Inspector/Resources/AppIcon.png"
for s in 16 32 128 256 512; do
    sips -z $s $s "$SRC" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s * 2)) $((s * 2)) "$SRC" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

# The current macOS icon (artwork that fills the whole tile, with the system's own shape and
# light), from Icon/AppIcon.icon. Needs Xcode 26 or later; older Xcodes keep the .icns above.
ICON_NAME_KEY=""
if xcrun actool --version >/dev/null 2>&1 && \
   xcrun actool "Icon/AppIcon.icon" --compile "$APP/Contents/Resources" \
        --platform macosx --minimum-deployment-target 13.0 --app-icon AppIcon \
        --output-partial-info-plist "$OUT/icon-info.plist" >/dev/null 2>&1 && \
   [ -f "$APP/Contents/Resources/Assets.car" ]; then
    ICON_NAME_KEY="<key>CFBundleIconName</key><string>AppIcon</string>"
    echo "Icon: compiled with actool for the current macOS style."
else
    echo "Icon: using AppIcon.icns (this Xcode cannot compile Icon/AppIcon.icon)."
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>com.renenessler.Inspector</string>
    <key>CFBundleExecutable</key><string>Inspector</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    $ICON_NAME_KEY
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHumanReadableCopyright</key><string>© $(date +%Y) Capricorn Labs. All rights reserved.</string>
    <key>ITSAppUsesNonExemptEncryption</key><false/>
</dict>
</plist>
PLIST
plutil -lint "$APP/Contents/Info.plist" >/dev/null

case "$MODE" in
    --sandbox)
        # Signed for this Mac only ("-"), with the App Store's sandbox on.
        codesign --force --sign - --entitlements "$ENTITLEMENTS" "$APP"
        echo "Signed for this Mac, sandbox on."
        ;;
    --notarize)
        # Apple's servers are needed three times (time stamp, notary service, staple). A short
        # network drop should not end the run, so each step tries again a few times.
        retry() {
            local n
            for n in 1 2 3 4 5; do
                "$@" && return 0
                [ $n -lt 5 ] && { echo "…no answer from Apple, trying again in 15 seconds ($n/5)"; sleep 15; }
            done
            return 1
        }
        # Hardened runtime and a secure timestamp are what notarization requires.
        if ! retry codesign --force --options runtime --timestamp --sign "$IDENTITY" "$APP"; then
            echo "error: could not get a time stamp from Apple (timestamp.apple.com). Check the network and run again."
            exit 1
        fi
        codesign --verify --strict --verbose=2 "$APP"
        ZIP="$OUT/$APP_NAME.zip"
        rm -f "$ZIP"
        ditto -c -k --keepParent "$APP" "$ZIP"
        echo "Sending to Apple for notarization…"
        SUBMIT_LOG="$OUT/notary-submit.txt"
        if ! retry sh -c 'xcrun notarytool submit "$1" --keychain-profile "$2" | tee "$3"' _ "$ZIP" "$NOTARY_PROFILE" "$SUBMIT_LOG"; then
            echo "error: could not send the app to Apple. If it says the profile is missing, see AppStore/README.md, step 3."
            exit 1
        fi
        SUBMISSION="$(sed -n 's/^ *id: *//p' "$SUBMIT_LOG" | head -1)"
        [ -n "$SUBMISSION" ] || { echo "error: Apple did not return a submission id."; exit 1; }
        echo "Waiting for Apple (usually a few minutes)…"
        retry xcrun notarytool wait "$SUBMISSION" --keychain-profile "$NOTARY_PROFILE" || true
        STATUS="$(retry xcrun notarytool info "$SUBMISSION" --keychain-profile "$NOTARY_PROFILE" | sed -n 's/^ *status: *//p' | head -1 || true)"
        if [ "$STATUS" != "Accepted" ]; then
            echo "error: notarization status is \"${STATUS:-unknown}\" (submission $SUBMISSION). Apple's report:"
            xcrun notarytool log "$SUBMISSION" --keychain-profile "$NOTARY_PROFILE" || true
            exit 1
        fi
        retry xcrun stapler staple "$APP"
        rm -f "$ZIP"
        ditto -c -k --keepParent "$APP" "$ZIP"
        spctl --assess --type execute --verbose "$APP"
        echo "Notarized. To hand out: $ZIP"
        ;;
esac

if [ "$MODE" = "--no-install" ]; then
    echo "Built: $APP"
    exit 0
fi

# The app used to be called "PCB Review"; take that old copy away so only one is left.
if [ -e "/Applications/PCB Review.app" ]; then
    rm -rf "/Applications/PCB Review.app" 2>/dev/null \
        && echo "Removed the old /Applications/PCB Review.app" \
        || echo "Note: could not remove the old /Applications/PCB Review.app. Drag it to the Trash."
fi
# An older copy can belong to another user (from an earlier install, or a copy dragged in by
# hand). Then it can't be replaced without an administrator password, so say how.
DEST="/Applications/$APP_NAME.app"
INSTALL_LOG="$OUT/install-error.txt"
if ! { rm -rf "$DEST" && ditto "$APP" "$DEST"; } 2>"$INSTALL_LOG"; then
    echo ""
    echo "error: could not install into $DEST. macOS said:"
    sed 's/^/    /' "$INSTALL_LOG"
    echo "If it says \"Permission denied\" or \"Operation not permitted\", remove the old copy once"
    echo "with your Mac password, then run ./make-app.sh again:"
    echo "    sudo rm -rf \"$DEST\" \"/Applications/PCB Review.app\""
    echo "(\"Operation not permitted\" can also mean Terminal needs System Settings › Privacy & Security › App Management.)"
    exit 1
fi
echo "Installed: /Applications/$APP_NAME.app"
# Make Finder and the Dock show the current icon, not a cached older one.
touch "/Applications/$APP_NAME.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -f "/Applications/$APP_NAME.app" >/dev/null 2>&1 || true
killall Dock >/dev/null 2>&1 || true
open -R "/Applications/$APP_NAME.app"
