# Releasing Inspector

Inspector is meant for the Mac App Store. A notarized Developer ID build is made alongside it for direct downloads.
Everything runs on the Mac (no GitHub Actions).

## One-time setup

1. Apple Developer Program (paid), Team ID **3F2HR8NXJ7**.
2. Xcode ▸ Settings ▸ Accounts: signed in with that Apple ID. The **Developer ID Application** certificate exists.
3. Notarization password in the keychain (done 2026-12-15, profile `inspector`):
   `xcrun notarytool store-credentials inspector --apple-id <your Apple ID> --team-id 3F2HR8NXJ7`
4. For the App Store: an app record in App Store Connect with the bundle ID `com.renenessler.Inspector`.

## Each release

1. Set the version under the Inspector target ▸ General ▸ Identity (`MARKETING_VERSION`, e.g. 1.0.1) and raise the
   build number (`CURRENT_PROJECT_VERSION`). Update the built-in help (`Inspector/HelpView.swift`) for new features.
2. Product ▸ Archive (Release: Apple silicon and Intel, hardened runtime on).
3. In the Organizer: Distribute App ▸ **Direct Distribution**. Xcode signs with Developer ID, notarizes and staples.
   Export the app and zip it (`ditto -c -k --keepParent Inspector.app Inspector-1.0.zip`).
4. For the Mac App Store, distribute the same archive again with **App Store Connect**, then submit the build for
   review in App Store Connect.

Shortcut for the App Store upload from Terminal: `scripts/mac.sh release` archives, saves
`Inspector-<version>-(<build>)-<commit>.zip` in `Builds/` next to the repo, and uploads the build to App Store Connect
(`scripts/mac.sh release --no-upload` stops after the zip).

To check a Developer ID build: `spctl -a -vv Inspector.app` should say "accepted, source=Notarized Developer ID".

### Developer ID build from the command line

Instead of steps 2 and 3:

```sh
xcodebuild -project Inspector.xcodeproj -scheme Inspector -configuration Release -archivePath build/Inspector.xcarchive archive \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" DEVELOPMENT_TEAM=3F2HR8NXJ7 \
  OTHER_CODE_SIGN_FLAGS=--timestamp
ditto -c -k --keepParent build/Inspector.xcarchive/Products/Applications/Inspector.app build/Inspector-upload.zip
xcrun notarytool submit build/Inspector-upload.zip --keychain-profile inspector --wait
xcrun stapler staple build/Inspector.xcarchive/Products/Applications/Inspector.app
```

On the office network the `--wait` can drop: then run `xcrun notarytool wait <id> --keychain-profile inspector`
before stapling. Zip the stapled app again to share it. No provisioning profile is needed: the entitlements are
sandbox-only, plus network client and a read-only home exception.

## What the sandbox changes in the app

Inspector runs in the App Sandbox in Debug and Release (entitlements: `Support/Inspector.entitlements`,
`CODE_SIGN_ENTITLEMENTS`). The sandboxed app does not run kicad-cli; for the KiCad DRC badge it reads a report
saved from KiCad (Design Rules Checker › Save… as JSON, next to the board, e.g. DRC.json), or one dropped onto the
window / Checks › Import KiCad DRC Report….


- `SandboxAccess.swift`: asks once for a board's folder so the `.kicad_pro`, `.kicad_dru` and
  3D models next to it can be read, and keeps security-scoped bookmarks for recent boards.
- KiCad's settings and user 3D models are read from the real home folder
  (`KiCadKitResources.realHomeDirectory`), through a read-only exception in the entitlements.
  App Review asks why: "Inspector reads KiCad's own path settings and 3D model folder so the
  3D view shows the same models as KiCad. Nothing is written there."
- App resources (`Inspector/Resources`) land flat in `Contents/Resources`; KiCadKit's fab profiles are in
  `Contents/Resources/KiCadKit_KiCadKit.bundle`.
- `PrivacyInfo.xcprivacy`: no data collected; UserDefaults and file dates used for the app's own work.

## Company name

Inspector is made by **Capricorn Labs**. The name appears in About Inspector, in Finder's Get Info
(`INFOPLIST_KEY_NSHumanReadableCopyright` in the target's build settings: "© 2026 Capricorn Labs. All rights reserved."),
in Help › About Inspector and on the first page of the PDF report. `Company.swift` holds the name.

In App Store Connect, set the app's **Copyright** field to "2026 Capricorn Labs". The **seller**
name under the app's title comes from the Apple Developer account, not from the app: an
individual account shows the person's legal name; showing "Capricorn Labs" there needs an
organization account (with a D-U-N-S number for the company).

## Notes

- Check a build's entitlements: `codesign -d --entitlements - Inspector.app`. To start over as on a first launch,
  quit Inspector and delete `~/Library/Containers/com.renenessler.Inspector`.
- Pull requests are built on the Mac with `scripts/mac.sh build` (0 warnings) and `scripts/mac.sh test` before they are merged.
