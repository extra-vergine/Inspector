import AppKit
import SwiftUI
import KiCadKit

/// Where a finding comes from, as shown on its badge: KiCad's own DRC (DRC), the KiCad rules
/// as Inspector checks them (RULES), or a fab's limits (FAB).
enum FindingSource: Hashable {
    case kicadDRC
    case kicadRules
    case jlcpcb
    case pcbway
    /// A fab profile with no logo of its own.
    case otherFab(name: String)

    init(_ suite: CheckSuite) {
        switch suite {
        case .kicadDRC:
            self = .kicadDRC
        case .kicad:
            self = .kicadRules
        case .fab(let id, let name):
            let key = (id + " " + name).lowercased()
            if key.contains("jlc") { self = .jlcpcb }
            else if key.contains("pcbway") { self = .pcbway }
            else { self = .otherFab(name: name) }
        }
    }

    /// The badge's text.
    var label: String {
        switch self {
        case .kicadDRC: return "DRC"
        case .kicadRules: return "RULES"
        case .jlcpcb, .pcbway, .otherFab: return "FAB"
        }
    }

    /// Who the badge stands for, for tooltips and VoiceOver.
    var name: String {
        switch self {
        case .kicadDRC, .kicadRules: return "KiCad"
        case .jlcpcb: return "JLCPCB"
        case .pcbway: return "PCBWay"
        case .otherFab(let name): return name
        }
    }

    var help: String {
        switch self {
        case .kicadDRC: return "KiCad's own DRC, run with kicad-cli (DRC)"
        case .kicadRules: return "KiCad design rules, checked by Inspector (RULES)"
        default: return "\(name) fabrication limits (FAB)"
        }
    }

    /// The brand color, for the badge's text.
    var tint: Color {
        switch self {
        case .kicadDRC, .kicadRules: return Color(red: 0.18, green: 0.27, blue: 0.66)
        case .jlcpcb: return Color(red: 0.11, green: 0.42, blue: 0.85)
        case .pcbway: return Color(red: 0.0, green: 0.58, blue: 0.22)
        case .otherFab: return Color(white: 0.4)
        }
    }

    /// The logo file in Resources/Badges.
    private var logoFile: String? {
        switch self {
        case .kicadDRC, .kicadRules: return "kicad"
        case .jlcpcb: return "jlcpcb"
        case .pcbway: return "pcbway"
        case .otherFab: return nil
        }
    }

    /// KiCad's mark is a square app icon; JLCPCB's mark and PCBWay's wordmark are wider than tall.
    var logoIsSquare: Bool { self == .kicadDRC || self == .kicadRules }

    private static var cache: [String: NSImage] = [:]

    var logo: NSImage? {
        guard let file = logoFile else { return nil }
        if let image = Self.cache[file] { return image }
        let url = AppResources.url(forResource: file, withExtension: "png", subdirectory: "Badges")
        guard let image = url.flatMap(NSImage.init(contentsOf:)) else { return nil }
        Self.cache[file] = image
        return image
    }
}

/// A small capsule with the source's logo and "DRC", "RULES" or "FAB", so a finding's origin shows at a glance.
/// The fill is a light gray, so the badge sits quietly in the list; it stays light in Dark Mode too,
/// since the logos are made for a light background.
struct SourceBadge: View {
    static let fill = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 0.78, alpha: 1) : NSColor(white: 0.9, alpha: 1)
    })

    let source: FindingSource
    /// The logo's height in points; the text follows it.
    var size: CGFloat = 13
    /// False leaves out "DRC", "RULES" or "FAB" where space is tight; KiCad keeps its text,
    /// since its two badges share a logo.
    var showsLabel = true
    /// True stretches the capsule to the width it is offered, with the logo and text centered,
    /// so badges side by side can all be the same width.
    var fillsWidth = false

    init(_ source: FindingSource, size: CGFloat = 13, showsLabel: Bool = true, fillsWidth: Bool = false) {
        self.source = source
        self.size = size
        self.showsLabel = showsLabel
        self.fillsWidth = fillsWidth
    }

    init(_ suite: CheckSuite, size: CGFloat = 13) {
        self.init(FindingSource(suite), size: size)
    }

    var body: some View {
        HStack(spacing: size * 0.3) {
            logo
            if labelShown {
                Text(source.label)
                    .font(.system(size: size * 0.78, weight: .heavy, design: .rounded))
                    .foregroundStyle(source.tint)
                    .fixedSize()
            }
        }
        .padding(.leading, size * 0.25)
        .padding(.trailing, labelShown ? size * 0.45 : size * 0.25)
        .padding(.vertical, size * 0.15)
        .fixedSize()
        .frame(maxWidth: fillsWidth ? .infinity : nil)
        .background(Capsule().fill(Self.fill))
        .fixedSize(horizontal: !fillsWidth, vertical: true)
        .help(source.help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(source.name) \(source.label)")
    }

    private var labelShown: Bool { showsLabel || source.logo == nil || source.logoIsSquare }

    @ViewBuilder private var logo: some View {
        if let image = source.logo {
            if !source.logoIsSquare {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.18, style: .continuous))
            } else {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            }
        } else {
            Image(systemName: "building.2.fill")
                .font(.system(size: size * 0.8))
                .foregroundStyle(source.tint)
                .frame(width: size, height: size)
        }
    }
}

extension SourceBadge {
    /// The badge as a picture, for the PDF report.
    @MainActor
    static func image(_ source: FindingSource, size: CGFloat) -> NSImage? {
        let renderer = ImageRenderer(content: SourceBadge(source, size: size).environment(\.colorScheme, .light))
        renderer.scale = 4
        return renderer.nsImage
    }
}
