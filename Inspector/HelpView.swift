import SwiftUI

/// The built-in help: Help › Inspector Help (⌘?) opens a window with a list of topics on
/// the left, a search field, and the topic on the right.
enum HelpWindow {
    static let id = "help"
}

/// Which topic the help window shows, so a menu item can open it at a given topic.
final class HelpNavigator: ObservableObject {
    static let shared = HelpNavigator()
    @Published var topicID: String? = HelpTopic.all.first?.id
}

/// One block of a help topic.
enum HelpBlock {
    case heading(String)
    case text(String)
    case bullets([String])
    /// Key or action on the left, what it does on the right.
    case keys([(String, String)])
    /// The Capricorn Labs logo, the version and the copyright.
    case company

    /// All the words in the block, for the search.
    var searchText: String {
        switch self {
        case .heading(let s), .text(let s): return s
        case .bullets(let items): return items.joined(separator: " ")
        case .keys(let rows): return rows.map { $0.0 + " " + $0.1 }.joined(separator: " ")
        case .company: return Company.name + " " + Company.tagline + " copyright version"
        }
    }
}

struct HelpTopic: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let blocks: [HelpBlock]

    func matches(_ query: String) -> Bool {
        let words = query.lowercased().split(separator: " ")
        guard !words.isEmpty else { return true }
        let text = (title + " " + blocks.map(\.searchText).joined(separator: " ")).lowercased()
        return words.allSatisfy { text.contains($0) }
    }
}

struct HelpView: View {
    @ObservedObject private var navigator = HelpNavigator.shared
    @State private var query = ""

    private var topics: [HelpTopic] { HelpTopic.all.filter { $0.matches(query) } }

    var body: some View {
        NavigationSplitView {
            List(topics, selection: $navigator.topicID) { topic in
                Label(topic.title, systemImage: topic.symbol)
                    .tag(topic.id)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 280)
            .overlay {
                if topics.isEmpty {
                    Text("No topic mentions “\(query)”.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding()
                }
            }
        } detail: {
            if let topic = HelpTopic.all.first(where: { $0.id == navigator.topicID }) {
                HelpTopicView(topic: topic)
            } else {
                Text("Choose a topic on the left.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .searchable(text: $query, placement: .sidebar, prompt: "Search Help")
        .onChange(of: query) { _ in
            // Keep a topic on screen that matches the search.
            if let id = navigator.topicID, topics.contains(where: { $0.id == id }) { return }
            navigator.topicID = topics.first?.id
        }
        .frame(minWidth: 720, minHeight: 480)
    }
}

struct HelpTopicView: View {
    let topic: HelpTopic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Label(topic.title, systemImage: topic.symbol)
                    .font(.largeTitle.bold())
                    .padding(.bottom, 4)
                ForEach(Array(topic.blocks.enumerated()), id: \.offset) { _, block in
                    blockView(block)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: 640, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func blockView(_ block: HelpBlock) -> some View {
        switch block {
        case .heading(let s):
            Text(s).font(.title3.bold()).padding(.top, 8)
        case .text(let s):
            Text(s).fixedSize(horizontal: false, vertical: true)
        case .bullets(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(.secondary)
                        Text(item).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .keys(let rows):
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        Text(row.0)
                            .font(.body.monospaced())
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
                        Text(row.1).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .company:
            VStack(spacing: 10) {
                CompanyLockup(markHeight: 64)
                Text("Inspector " + AppVersion.text)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
                Text(Company.copyright)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }
}

// MARK: - The topics

extension HelpTopic {
    static let all: [HelpTopic] = [
        gettingStarted, window, navigating, layers, findings, details, find, measure, rulers, threeD, export, settings, shortcuts, about,
    ]

    static let gettingStarted = HelpTopic(id: "start", title: "Getting Started", symbol: "star", blocks: [
        .text("Inspector opens a KiCad board file and checks it, without changing the file. Use it to look over a board before you send it to a fab."),
        .heading("Open a board"),
        .bullets([
            "Choose File › Open Board… (⌘O), click Open Board… in the empty window, or drop a .kicad_pcb file onto the window.",
            "The project file (.kicad_pro) and the custom rules (.kicad_dru) next to the board are read too, so the checks use the board's own rules.",
            "File › Open Recent lists the last ten boards.",
            "A second board opens in a new tab of the same window. File › New Window (⌘N) and New Tab (⌘T) give you an empty one.",
        ]),
        .heading("What happens next"),
        .text("The board is drawn in the middle of the window, and the checks run right away. Their results appear on the right, under Findings. Click a finding to zoom to it on the board."),
        .heading("Close a board"),
        .text("File › Close Board (⌘W) closes the board and leaves the window open."),
    ])

    static let window = HelpTopic(id: "window", title: "The Window", symbol: "macwindow", blocks: [
        .text("The window has three parts."),
        .heading("Left panel"),
        .bullets([
            "The viewfinder: a small picture of the whole board. Drag its frame to move the view; double-click it for zoom to fit and the default layers. In 3D a view cube sits above it, and the red frame shows the part of the board the 3D view shows, seen from above: it turns with the view and gets flatter as the view tilts.",
            "Find (⌘F), Measure (M), Copper only and Defaults, Flip X / Flip Y, and Front / Back.",
            "The 2D / 3D switch, and the menus for the origin, the board material, the solder mask color and the silkscreen color.",
            "Show / hide: components, vias, zone fills, rulers, origin, and the 3D options.",
            "Dimensions: the board size and the mounting-hole spacing, drawn on the board.",
            "The list of layers, with their colors.",
        ]),
        .heading("Middle"),
        .text("The board, in 2D or 3D. The tabs above it show all active layers, or one copper layer at a time (⌘1, ⌘2, …). The bar at the bottom shows the pointer position, the origin and the net under the pointer."),
        .heading("Right panel"),
        .text("Two parts, switched at the top: Findings (the check results) and Details (details of the board and of the item you click)."),
    ])

    static let navigating = HelpTopic(id: "navigate", title: "Moving Around the Board", symbol: "hand.draw", blocks: [
        .keys([
            ("Pinch", "Zoom"),
            ("⌘ + scroll", "Zoom"),
            ("Mouse wheel", "Zoom"),
            ("Two-finger scroll", "Pan"),
            ("Drag", "Pan"),
            ("Arrow keys", "Pan (with ⇧ further)"),
            ("⌘+  /  ⌘−", "Zoom in / out (also ⌘ numpad + and ⌘⇧1)"),
            ("⌘0", "Zoom to fit"),
            ("Click", "Select an item and show it in the Details panel"),
            ("Esc", "Clear the selection"),
        ]),
        .heading("Flip and side"),
        .bullets([
            "Flip X (⇧⌘X) mirrors the view left–right, Flip Y (⇧⌘Y) top–bottom.",
            "Front and Back in the left panel show the board from the top or the bottom side.",
        ]),
    ])

    static let layers = HelpTopic(id: "layers", title: "Layers and Colors", symbol: "square.3.layers.3d", blocks: [
        .bullets([
            "Click a layer's green check mark to switch it on or off. ⌥-click switches all copper layers, or all other layers, at once.",
            "Click a color swatch to choose a new color for a layer; right-click it to reset the color.",
            "Copper only shows the copper layers and the board edge. Defaults brings back the usual set.",
            "The tabs above the board show all active layers or a single copper layer (⌘1, ⌘2, …). ⌥⌘ + the tab number switches that tab's layer off and on (Layers menu).",
            "Layers › Show Components, or Components in the left panel, hides the pads, footprint graphics and 3D models.",
            "The Board, Mask and Silkscreen menus change the board's look: what the file says, or the choices JLCPCB and PCBWay offer.",
        ]),
    ])

    static let findings = HelpTopic(id: "findings", title: "Findings and Checks", symbol: "checkmark.shield", blocks: [
        .text("The checks run on their own when a board opens. They are deterministic: the same board always gives the same findings, and every limit comes from a stated source."),
        .heading("Which rules"),
        .text("The four badges at the top of the panel turn sources on and off: KiCad DRC, KiCad rules, JLCPCB and PCBWay. Turn on as many as you like; a faded badge is off."),
        .bullets([
            "KiCad rules (RULES badge): the board's own rules from the .kicad_pro (board setup minimums, net class clearances) and the .kicad_dru (custom rules; the last matching rule wins, as in KiCad).",
            "Fab limits (FAB badge): JLCPCB or PCBWay. Each fab that is turned on is checked; turn on both to check against both at once.",
            "KiCad DRC (DRC badge): KiCad's own DRC (kicad-cli, from KiCad in the Applications folder) runs on the same file as a cross-check, so you can compare.",
            "Without kicad-cli (and always in the App Store version, which may not start other programs), Inspector reads a DRC report saved from KiCad instead: in the PCB Editor choose Inspect › Design Rules Checker, click Run DRC, then Save… as JSON next to the board (KiCad suggests DRC.json). You can also drop a report onto the window or use Checks › Import KiCad DRC Report…. If the board was saved after the report, the panel says so.",
        ]),
        .heading("Reading the list"),
        .bullets([
            "Under the badges, for the sources that are on: the blue Σ is the total number of findings, the red mark counts errors, the orange mark counts warnings and the purple circle with a slash counts KiCad DRC violations.",
            "Errors, Warnings and Violations are on/off buttons that show or hide findings in the list. A finding shows when any button that is on matches it, so a KiCad DRC violation that is a warning shows with either Warnings or Violations on.",
            "Below the Run Tests Again and Export PDF Report buttons are the date and time of the last run and how many seconds it took.",
            "Click a finding to zoom to it; its items flash red on the board. The details below the list show the rule, the measured value and the limit.",
            "A question mark means the fab's value was not confirmed word for word on its page, so it gives a warning rather than an error. Silkscreen limits also give warnings.",
            "A custom rule whose condition the checker doesn't understand is listed under “Rules not checked” instead of being guessed.",
        ]),
        .heading("What is checked"),
        .text("Copper clearance (tracks, pads, vias, zone fills), hole to copper, hole to hole, copper to board edge, track width, via size, drill and annular ring, pad drill, slot width and annular ring, silkscreen line width and clearance to pads, text height and thickness, and board thickness."),
        .text("Not checked yet: connectivity (unrouted nets), zone fill rules, courtyards and solder mask. KiCad's DRC cross-check covers those."),
        .heading("Commands"),
        .keys([
            ("⌘↑  /  ⌘↓", "Previous / next finding"),
            ("⇧⌘K", "Run Tests Again (KiCad DRC included)"),
            ("⇧⌘C", "Copy Findings as Text"),
            ("Export PDF Report…", "Saves every finding, grouped by check, with the board name, the date, the Inspector version and the counts. The Inspector logo is at the top right of the first page, and a header with the board name and date runs along the top of the pages (from page 2, or on page 1 if the report has only one page)"),
        ]),
    ])

    static let details = HelpTopic(id: "details", title: "Details Panel", symbol: "info.circle", blocks: [
        .text("Click Details at the top of the right panel."),
        .bullets([
            "With nothing selected, it shows the board: revision, size, thickness, copper layers, how many footprints, pads, tracks, vias, zones and nets, the net classes and the custom rules, and any warnings from reading the files.",
            "Click a pad, via, track, zone or component on the board to see its details and its net.",
            "For a component with a link in its Datasheet field, Open shows the datasheet and Download Datasheet saves it.",
        ]),
    ])

    static let find = HelpTopic(id: "find", title: "Find", symbol: "magnifyingglass", blocks: [
        .bullets([
            "Press ⌘F, or click the Find field in the left panel.",
            "Type a reference (U302), a value (10k) or a net name, and press Return. The view zooms to the first match and flashes it.",
            "⌘G finds the next match, ⇧⌘G the previous one.",
        ]),
    ])

    static let measure = HelpTopic(id: "measure", title: "Measure", symbol: "ruler", blocks: [
        .bullets([
            "Press M, or click Measure in the left panel.",
            "Click the start point, then the end point. Points snap to pad and via centers.",
            "The panel shows both points, the distance and the angle. Coordinates count from the origin with Y up; the angle runs counterclockwise from +X.",
            "Press Esc, M or the Measure button to stop.",
        ]),
    ])

    static let rulers = HelpTopic(id: "rulers", title: "Rulers, Guides and Origin", symbol: "ruler.fill", blocks: [
        .bullets([
            "⌘R shows or hides the rulers.",
            "Click a ruler to switch units: mm → in → pt → mil. View › Switch Units does the same. The default unit is set in Settings.",
            "Drag from a ruler onto the board to place a guide. Drag a guide back onto its ruler to remove it, or choose View › Clear All Guides.",
            "⌥⌘O shows or hides the origin marker. Click the marker, or choose View › Next Origin, to step the origin: file origin, lower left, lower right, center, upper right, upper left, and back. The Origin menu in the left panel picks one directly.",
            "In 3D the rulers are exact only in the top view with the orthographic camera.",
        ]),
    ])

    static let threeD = HelpTopic(id: "3d", title: "3D View", symbol: "cube", blocks: [
        .text("Switch with the 2D / 3D control in the left panel, or ⌥2 and ⌥3."),
        .keys([
            ("Drag", "Rotate"),
            ("Scroll or pinch", "Zoom"),
            ("Two fingers or ⌥-drag", "Pan"),
            ("Arrow keys", "Pan (with ⇧ further)"),
            ("⌘0", "Zoom to fit"),
        ]),
        .heading("View cube"),
        .bullets([
            "Click a face of the cube to look from that side.",
            "The house returns to the home view (set in Settings).",
            "The eye switches between perspective and orthographic.",
        ]),
        .heading("Options in the left panel"),
        .bullets([
            "Shadow and Reflection under the board.",
            "Expand layers pulls the copper layers apart, with vias as barrels, to see how they run from layer to layer.",
            "Mark missing 3D models puts red marks on parts whose 3D model was not found or could not be converted.",
            "Background: switch off for a transparent background, or click the swatch for another color.",
        ]),
        .text("If a board was made on another Mac and its 3D model paths point to that Mac's user folder, Inspector looks for the same path in your user folder, and then for a .wrl file with the same name in the board's folder (for example a shapes3D folder in the project)."),
        .text("Settings › 3D Input chooses what each trackpad gesture and mouse button does."),
    ])

    static let export = HelpTopic(id: "export", title: "Export and Print", symbol: "square.and.arrow.up", blocks: [
        .text("File › Export saves the current view:"),
        .bullets([
            "PDF (true scale), for printing at 1:1.",
            "PNG Image, with a choice of resolution and a transparent background.",
            "SVG Drawing, with text as curves if you like.",
            "HP-GL Plot (HP-GL or HP-GL/2).",
            "GLB and USD 3D models of the board.",
        ]),
        .text("File › Page Setup (⇧⌘P) and Print (⌘P) print the board. The Export PDF Report… button under Findings saves the check results."),
    ])

    static let settings = HelpTopic(id: "settings", title: "Settings", symbol: "gearshape", blocks: [
        .text("Inspector › Settings (⌘,) has three tabs:"),
        .bullets([
            "General: Light, Dark or System appearance, and the default ruler units.",
            "3D Input: what the trackpad swipe and each mouse button do (rotate, pan or zoom), zoom direction and speed.",
            "3D View: what the house button shows, perspective or orthographic by default, and whether shadow and reflection start on.",
        ]),
    ])

    static let about = HelpTopic(id: "about", title: "About Inspector", symbol: "building.2", blocks: [
        .company,
        .text("Inspector is made by Capricorn Labs, designed in Switzerland by René Nessler."),
        .text("Inspector › About Inspector shows the version, and so does the first page of an exported PDF report. Please include the version when you report a problem."),
    ])

    static let shortcuts = HelpTopic(id: "shortcuts", title: "Keyboard Shortcuts", symbol: "keyboard", blocks: [
        .heading("Files and windows"),
        .keys([
            ("⌘O", "Open Board"),
            ("⌘N", "New Window"),
            ("⌘T", "New Tab"),
            ("⌘← / ⌘→", "Previous / next tab"),
            ("⌘W", "Close Board"),
            ("⇧⌘P", "Page Setup"),
            ("⌘P", "Print"),
            ("⌘?", "Inspector Help"),
        ]),
        .heading("View"),
        .keys([
            ("⌥2 / ⌥3", "2D / 3D view"),
            ("⌘+ / ⌘−", "Zoom in / out"),
            ("⌘0", "Zoom to fit"),
            ("Arrow keys", "Pan (with ⇧ further)"),
            ("⇧⌘X / ⇧⌘Y", "Flip X / Flip Y"),
            ("⌘R", "Show or hide rulers"),
            ("⌥⌘O", "Show or hide the origin"),
            ("Esc", "Clear the selection, or stop measuring"),
        ]),
        .heading("Layers"),
        .keys([
            ("⌘1 … ⌘9", "Show a layer tab"),
            ("⌥⌘1 … ⌥⌘9", "Switch that tab's layer off or on"),
        ]),
        .heading("Tools"),
        .keys([
            ("⌘F", "Find"),
            ("⌘G / ⇧⌘G", "Find next / previous"),
            ("M", "Measure"),
        ]),
        .heading("Checks"),
        .keys([
            ("⌘↑ / ⌘↓", "Previous / next finding"),
            ("⇧⌘K", "Run Tests Again"),
            ("⇧⌘C", "Copy Findings as Text"),
        ]),
    ])
}
