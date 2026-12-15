import SwiftUI
import AppKit
import CoreText

/// Inspector's own About window (Inspector › About Inspector), the same as in René's Vector app, replacing the standard About panel:
/// René's artwork, "Inspector" set in the Space Age display font, the version, and the copyright.
@MainActor
enum AboutWindow {
    private static var window: NSWindow?

    static func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let host = NSHostingController(rootView: AboutView())
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        window.title = "About Inspector"
        window.center()
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct AboutView: View {
    private let artwork = AboutArtwork.image
    private let width: CGFloat = 320

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "0.3"
        let build = info?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? "Version \(short)" : "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let artwork {
                    Image(nsImage: artwork)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                } else {
                    // Slot for the artwork if the image is missing from the bundle.
                    Rectangle()
                        .fill(.quaternary)
                        .overlay(Image(systemName: "photo").font(.largeTitle).foregroundStyle(.secondary))
                }
            }
            .frame(width: width, height: width * AboutArtwork.aspect)
            .clipped()

            VStack(spacing: 6) {
                Text("Inspector")
                    .font(SpaceAgeFont.font(size: 34))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .tracking(SpaceAgeFont.isAvailable ? 0 : 6)
                    .padding(.top, 18)
                Text(version)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("© René Nessler")
                    .font(.callout)
                    .padding(.top, 4)
                    .padding(.bottom, 20)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(width: width)
        .ignoresSafeArea()
    }
}

/// The About artwork (the same picture as Vector's), at Resources/About/AboutArtwork.jpg
/// (640×800 px: sharp at 2x for the 320 pt window).
private enum AboutArtwork {
    static let image: NSImage? = {
        guard let url = AppResources.url(forResource: "AboutArtwork", withExtension: "jpg", subdirectory: "About") else { return nil }
        return NSImage(contentsOf: url)
    }()

    /// Height / width of the artwork (the slot keeps the same shape when the image is missing).
    static var aspect: CGFloat {
        guard let size = image?.size, size.width > 0 else { return 800.0 / 640.0 }
        return size.height / size.width
    }
}

/// Finds the Space Age font: first a copy bundled with the app (registered for this process
/// only), then a copy installed on the Mac. Falls back to a wide system font.
@MainActor
enum SpaceAgeFont {
    private static let names = ["SpaceAge", "Space Age", "SpaceAge-Regular", "Space Age Regular"]

    private static let postScriptName: String? = {
        registerBundledFonts()
        for name in names where NSFont(name: name, size: 12) != nil { return name }
        if let member = NSFontManager.shared.availableMembers(ofFontFamily: "Space Age")?.first,
           let name = member.first as? String {
            return name
        }
        return nil
    }()

    static var isAvailable: Bool { postScriptName != nil }

    static func font(size: CGFloat) -> Font {
        if let postScriptName { return .custom(postScriptName, fixedSize: size) }
        return .system(size: size * 0.8, weight: .heavy, design: .rounded).width(.expanded)
    }

    private static func registerBundledFonts() {
        let extensions = ["ttf", "otf"]
        for ext in extensions {
            let urls = (Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? [])
                + (Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: "Inspector/Fonts") ?? [])
            for url in urls
            where url.lastPathComponent.lowercased().contains("space") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }
}
