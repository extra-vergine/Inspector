# How we work on Inspector

These rules are the same in every Capricorn Labs app repo (Drippy, Roomy, Vector, Inspector, Convertor,
Verbatim, Saltglass, FOREX hub). Only the app name and paths differ.

## Where things live

- The repo is checked out in René's iCloud project folder:
  `~/Library/Mobile Documents/com~apple~CloudDocs/Projects/Project 023 Inspector/Inspector/`.
  Never clone or build copies in `~/`, `~/Developer` or `Downloads`.
- Git's database is **outside iCloud** in `~/.inspector.git`. The repo's `.git` is a one-line file pointing there
  (`gitdir: /Users/rnessler/.inspector.git`). Don't replace it with a `.git` folder. A new clone is moved out with
  `git init --separate-git-dir ~/.<app>.git` run in the repo folder.
- Next to the repo, in the project folder: `Builds/` (release zips), `Branding/`, `Docs/` (material not in the repo)
  and `Inbox/` (screenshots and files for René). Build output never goes into iCloud.

## Getting code to the Mac

- Work reaches the Mac only as GitHub branches and pull requests. No patch files, no zips.
- René uses GitHub Desktop (Fetch origin, Pull, switch branch).

## Building, testing, running (on the Mac, not on GitHub)

- `scripts/mac.sh build | test | run | install | release | doctor` (see the top of the script).
- Inspector is a Swift package, not an Xcode project. René builds in Xcode by opening `Package.swift`,
  scheme **Inspector**, **My Mac**, ⌘R. `scripts/mac.sh` puts the `.app` together itself and keeps all build
  output (also `swift build`'s) in `~/Library/Developer/Xcode/DerivedData/Inspector-mac`, never in `.build` in the repo.
- A pull request is merged after `scripts/mac.sh build` and `scripts/mac.sh test` pass on the Mac with 0 warnings.
- No GitHub Actions for builds or releases. Releases are built, notarized and zipped on the Mac
  (`scripts/mac.sh release`). Details: `docs/RELEASE.md`.
- The one GitHub Action left (`.github/workflows/test.yml`) runs the KiCadKit tests on Linux, so cloud sessions
  (which have no Swift) can see test results. It does not build the app.

## Inspector specifics

- App text is US English (Center, Color, Gray).
- Update the built-in help (`Sources/Inspector/HelpView.swift`) whenever a feature changes.
