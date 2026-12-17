# Releasing Inspector

All release steps run on the Mac with `scripts/mac.sh` (no GitHub Actions). Entitlements and the privacy
manifest are in `AppStore/`.

## Notarized build (hand the app out yourself)

1. Be in the Apple Developer Program (paid).
2. Make the certificate: Xcode › Settings › Accounts › your team › Manage Certificates… › + › **Developer ID Application**.
3. Once, store a notarization password in the keychain:
   - At [account.apple.com](https://account.apple.com) › Sign-In and Security › App-Specific Passwords, make one named "notarytool".
   - Find your Team ID at [developer.apple.com/account](https://developer.apple.com/account) › Membership details.
   - Run (it asks for the app-specific password):
     ```sh
     xcrun notarytool store-credentials inspector --apple-id YOUR_APPLE_ID --team-id 3F2HR8NXJ7
     ```
4. Build (universal: Apple silicon and Intel), sign, notarize, staple and zip:
   ```sh
   scripts/mac.sh release
   ```
   The ZIP to hand out is saved as `Inspector-<version>-(<build>)-<commit>.zip` in `Builds/` next to the repo
   (in the iCloud project folder). The version is `VERSION` at the top of `scripts/mac.sh`; the build number is
   the date and time. Each call to Apple is tried five times; if the network still drops it,
   run `scripts/mac.sh release` again.

The notarized build is not sandboxed and works exactly like the normal build.

## Testing the App Store sandbox

```sh
scripts/mac.sh install --sandbox
```

Signs the app for this Mac only, with the sandbox from `Inspector.entitlements`, and installs it.
Things to try: open a board (the app asks once for its folder), Open Recent after a relaunch,
the 3D view, exports, datasheet download, and the KiCad DRC badge: the sandboxed app does not
run kicad-cli; it reads a DRC report saved from KiCad (Design Rules Checker › Save… as JSON,
next to the board, e.g. DRC.json), or one dropped onto the window / Checks › Import KiCad DRC Report….

## What the sandbox changes in the app

- `SandboxAccess.swift`: asks once for a board's folder so the `.kicad_pro`, `.kicad_dru` and
  3D models next to it can be read, and keeps security-scoped bookmarks for recent boards.
- KiCad's settings and user 3D models are read from the real home folder
  (`KiCadKitResources.realHomeDirectory`), through a read-only exception in the entitlements.
  App Review asks why: "Inspector reads KiCad's own path settings and 3D model folder so the
  3D view shows the same models as KiCad. Nothing is written there."
- Resources live in `Contents/Resources/<target>` (nothing next to `Contents`), as code signing requires.
- `PrivacyInfo.xcprivacy`: no data collected; UserDefaults and file dates used for the app's own work.

## Mac App Store upload

Not set up yet. Vector's `scripts/mac.sh release` uploads an Xcode archive to App Store Connect; Inspector is a
Swift package without an Xcode project, so its release stops at the notarized ZIP. Uploading needs either an
Xcode project or a signed installer package (Apple Distribution certificate and a provisioning profile).

## Company name

Inspector is made by **Capricorn Labs**. The name appears in About Inspector, in Finder's Get Info
(`NSHumanReadableCopyright` in `scripts/mac.sh`: "© <year> Capricorn Labs. All rights reserved."),
in Help › About Inspector and on the first page of the PDF report. `Company.swift` holds the name.

In App Store Connect, set the app's **Copyright** field to "2026 Capricorn Labs". The **seller**
name under the app's title comes from the Apple Developer account, not from the app: an
individual account shows the person's legal name; showing "Capricorn Labs" there needs an
organization account (with a D-U-N-S number for the company).

## Notes

- Pull requests are built on the Mac with `scripts/mac.sh build` (0 warnings) and `scripts/mac.sh test` before they are merged.
