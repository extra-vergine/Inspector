import SwiftUI
import AppKit
import CoreText

/// Inspector's own About window (Inspector › About Inspector), the same as in René's Vector app, replacing the standard About panel:
/// René's artwork with the magnifying-glass emblem, "Inspector" set in the Space Age display font, the version, the Capricorn Labs
/// logo and the copyright.
@MainActor
enum AboutWindow {
    private static var window: NSWindow?

    static func show() {
        if let window {
            centerOnScreen(window)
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
        window.setContentSize(host.view.fittingSize)
        centerOnScreen(window)
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Puts the About box exactly in the middle of the screen the user is working on (the one with the
    /// Inspector window, otherwise the main screen), every time it opens. `NSWindow.center()` puts a window
    /// a little above the middle, and only the first time.
    private static func centerOnScreen(_ window: NSWindow) {
        guard let screen = NSApp.keyWindow?.screen ?? NSApp.mainWindow?.screen ?? NSScreen.main ?? window.screen else {
            window.center()
            return
        }
        let area = screen.visibleFrame
        let size = window.frame.size
        window.setFrameOrigin(NSPoint(x: (area.midX - size.width / 2).rounded(),
                                      y: (area.midY - size.height / 2).rounded()))
    }
}

/// The app's version, as in the About box and the PDF report: "1.0 (12)", or "1.0" without a build number.
enum AppVersion {
    static var text: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? short : "\(short) (\(build))"
    }
}

private struct AboutView: View {
    private let artwork = AboutArtwork.image
    private let width: CGFloat = 320

    private var version: String { "Version " + AppVersion.text }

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
            // Inspector's emblem, sitting on the lower edge of the artwork (as in Convertor).
            .overlay(alignment: .bottom) {
                Image(systemName: "rectangle.and.text.magnifyingglass")
                    .font(.system(size: 30, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(.black.opacity(0.55)))
                    .overlay(Circle().strokeBorder(.white.opacity(0.85), lineWidth: 2))
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                    .offset(y: 32)
            }
            .zIndex(1)

            VStack(spacing: 6) {
                Text("Inspector")
                    .font(SpaceAgeFont.font(size: 34))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .tracking(SpaceAgeFont.isAvailable ? 0 : 6)
                    .padding(.top, 44)
                Text(version)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                CompanyLockup(markHeight: 40)
                    .padding(.top, 18)
                Text(Company.copyright)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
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

/// Finds the Space Age font: the copy that ships with the app (Resources/Fonts, registered for
/// this process only), else a copy installed on the Mac. Falls back to a wide system font.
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
        if let url = AppResources.url(forResource: "SpaceAge", withExtension: "ttf", subdirectory: "Fonts") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}
