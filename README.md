# Inspector

A personal macOS app (Swift/SwiftUI) for reviewing KiCad 10 board files.

Planned:
1. KiCad 10 `.kicad_pcb` / `.kicad_pro` / `.kicad_dru` reader
2. Board view with layer toggles
3. Deterministic DRC and JLCPCB / PCBWay fab-rule checks with clickable findings
4. Separately labelled AI review

## Layout

- `Inspector.xcodeproj`: the Mac app project (open it in Xcode, scheme Inspector, ⌘R).
- `Inspector/`: the SwiftUI macOS app (board view, layers, findings and details).
- `KiCadKit/`: a Swift package with the reader library, the command line tool and the tests. Foundation only, so it also builds on Linux.
- `KiCadKit/Sources/KiCadKit`: the reader library (no UI). Parses `.kicad_pcb`, `.kicad_pro` and `.kicad_dru` into a board model in absolute millimeter coordinates.
- `KiCadKit/Sources/kicad-inspect`: a small command line tool that prints a summary of a board.
- `KiCadKit/Tests/KiCadKitTests`: tests against the THRH_Node (Roomy v4) sample board.

```sh
cd KiCadKit
swift test
swift run kicad-inspect Tests/KiCadKitTests/Fixtures/THRH_Node.kicad_pcb
```

## Running the app (macOS)

Open `Inspector.xcodeproj` in Xcode, pick the **Inspector** scheme and **My Mac**, and press ⌘R (or run `scripts/mac.sh run`). Then use File › Open Board (⌘O) or File › Open Recent.

Navigation: pinch, ⌘-scroll, ⌘+ (also ⌘ numpad + or ⌘⇧1) / ⌘− to zoom (a mouse wheel zooms directly), two-finger scroll, drag or the arrow keys to pan (Shift moves further), ⌘0 to fit, click to select, Esc to clear the selection.

- Tabs above the board: All active layers, then each copper layer (⌘1, ⌘2, …).
- Layers: green check marks switch layers on and off; click a color swatch to change its color (right-click to reset).
- View: rulers (⌘R, click a ruler to cycle mm → in → pt → mil, drag from a ruler to place a guide, drag a guide back onto its ruler to remove it, View › Clear All Guides), origin marker (click it to step the origin: file origin, lower left, lower right, center, upper right, upper left, back to the file origin), Flip X (⇧⌘X) and Flip Y (⇧⌘Y).
- Find (⌘F, above Measure in the left panel): a part by reference (U302) or value, or a net. Return zooms to the first match and flashes it, Edit › Find Next (⌘G) and Find Previous (⇧⌘G) step through the rest.
- Dimensions on User.Drawings: overall board size and mounting-hole spacing.
- Left panel: a viewfinder (drag the frame to move the view, double-click for zoom to fit and the default layers), and menus for the origin, the board material and the solder mask color (the file's, or what JLCPCB and PCBWay offer).
- 2D / 3D switch above the board. In 3D the viewfinder becomes a view cube: click a face to look from that side, the house returns to the home view, the eye switches between perspective and orthographic.
- File: Page Setup (⇧⌘P), Print (⌘P), and Export to PDF (true scale), PNG, SVG, HP-GL, GLB and USDZ.

Inspector is made by Capricorn Labs (`Inspector/Company.swift`): the name and logo are in About Inspector, Help › About Inspector, Finder's Get Info and the PDF report.

The user's manual is `docs/Inspector-Manual.pdf`, built from `docs/manual/` with `node docs/manual/build.mjs`; update it when a feature changes.

Help › Inspector Help (⌘?) opens the built-in help: every feature by topic, a search field, and a page of keyboard shortcuts (also Help › Keyboard Shortcuts). The text lives in `Inspector/HelpView.swift`; update it when a feature changes.

## Design checks

The Findings panel (right side) runs deterministic checks when a board opens, in two clearly separate sections:

- **KiCad rules**: the board's own rules from the `.kicad_pro` (board setup minimums, net class clearances) and the `.kicad_dru` (custom rules, with the last matching rule winning as in KiCad). A custom rule whose condition uses something the checker does not understand is listed under "Rules not checked" instead of being guessed.
- **Fab limits**: JLCPCB or PCBWay, picked at the top of the panel. Each limit lives in a data file in `KiCadKit/Sources/KiCadKit/Profiles/` with the fab's page, the wording on it and the date it was checked. Values not confirmed word for word give warnings, not errors, and so do silkscreen limits.

Checked: copper clearance (tracks, pads, vias, zone fills), hole to copper, hole to hole, copper to board edge, track width, via size, drill and annular ring, pad drill, slot width and annular ring, silkscreen line width and clearance to pads, text height and thickness, board thickness. Not checked yet: connectivity (unrouted nets), zone fill rules, courtyards and solder mask. Use KiCad's own DRC for those.

- **KiCad DRC cross-check**: the "Cross-check with KiCad DRC" button runs `kicad-cli pcb drc` (from KiCad in /Applications) on the same file and lists its violations, unconnected items and parity problems in a third section, so the two can be compared. The sandboxed App Store build (and a Mac without kicad-cli) reads a report saved from KiCad's Design Rules Checker as JSON next to the board (e.g. `DRC.json`) instead; Checks › Import KiCad DRC Report… or dropping the file works too.

Click a finding to zoom to it. Checks › Previous / Next Finding (⌘↑ / ⌘↓), Run Tests Again (⇧⌘K, KiCad DRC included), Copy Findings as Text (⇧⌘C).

```sh
cd KiCadKit
swift run kicad-inspect board.kicad_pcb --check jlcpcb   # or pcbway, or kicad
```

## Building on the Mac

From Terminal, in the repo folder, the same commands as in every Capricorn Labs app:

| Command | What it does |
|---|---|
| `scripts/mac.sh build` | Debug build, prints the warning count |
| `scripts/mac.sh test` | unit tests |
| `scripts/mac.sh run` | Debug build, then opens the app |
| `scripts/mac.sh install` | Direct (no sandbox) build, copied to `/Applications` (`install --app-store`: the sandboxed App Store build) |
| `scripts/mac.sh release` | signed archive, zip into `Builds/` next to the repo, upload to App Store Connect |
| `scripts/mac.sh doctor` | checks the folder layout |

Build output goes to `~/Library/Developer/Xcode/DerivedData/Inspector-mac`, never into iCloud. How the repo is set up
on the Mac (iCloud project folder, Git database in `~/.inspector.git`, GitHub Desktop) is in `CLAUDE.md`;
releasing is in `docs/RELEASE.md`.

## Install the app

```
scripts/mac.sh install
```

This builds a release version, makes `Inspector.app` with its icon and copies it to `/Applications`. Start it from Launchpad or the Applications folder, and keep it in the Dock (right-click its icon › Options › Keep in Dock). Run it again after pulling a new version in GitHub Desktop.
