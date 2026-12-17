import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Finds the files that ship with KiCadKit (the fab profiles).
///
/// In the built app (`scripts/mac.sh`) they sit in `Contents/Resources/KiCadKit`, which is
/// where macOS code signing and the App Store want them. With `swift run` and `swift test`
/// they come from SwiftPM's own resource bundle.
public enum KiCadKitResources {
    public static func url(forResource name: String, withExtension ext: String, subdirectory: String? = nil) -> URL? {
        if let base = Bundle.main.resourceURL?.appendingPathComponent("KiCadKit", isDirectory: true) {
            let dir = subdirectory.map { base.appendingPathComponent($0, isDirectory: true) } ?? base
            let url = dir.appendingPathComponent(name).appendingPathExtension(ext)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return Bundle.module.url(forResource: name, withExtension: ext, subdirectory: subdirectory)
            ?? Bundle.module.url(forResource: name, withExtension: ext)
    }

    /// The user's real home folder. In a sandboxed app `NSHomeDirectory()` is the app's
    /// container, so KiCad's own settings and libraries would not be found under it.
    public static var realHomeDirectory: String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return String(cString: dir)
        }
        return NSHomeDirectory()
    }

    /// Expands a leading `~` to the real home folder (see `realHomeDirectory`).
    public static func expandingTilde(_ path: String) -> String {
        if path == "~" { return realHomeDirectory }
        if path.hasPrefix("~/") { return realHomeDirectory + path.dropFirst() }
        return (path as NSString).expandingTildeInPath
    }
}
