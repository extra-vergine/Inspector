import AppKit
import KiCadKit

/// Finds the files that ship with the app (placeholder picture, badge logos, About artwork).
///
/// Xcode copies the files from `Inspector/Resources` (subfolders included) straight into
/// `Contents/Resources`. An older layout kept them in `Contents/Resources/Inspector/<subfolder>`,
/// which is still looked at first.
enum AppResources {
    static func url(forResource name: String, withExtension ext: String, subdirectory: String? = nil) -> URL? {
        if let base = Bundle.main.resourceURL?.appendingPathComponent("Inspector", isDirectory: true) {
            let dir = subdirectory.map { base.appendingPathComponent($0, isDirectory: true) } ?? base
            let url = dir.appendingPathComponent(name).appendingPathExtension(ext)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return Bundle.main.url(forResource: name, withExtension: ext, subdirectory: subdirectory)
            ?? Bundle.main.url(forResource: name, withExtension: ext)
    }
}

/// File access in the sandboxed (App Store) build.
///
/// A sandboxed app may only read the files the user picked. A board needs more than the
/// `.kicad_pcb` itself: the `.kicad_pro` and `.kicad_dru` next to it, and 3D models that
/// are often in a folder beside it. So the first time a board from a folder is opened,
/// the app asks once for that folder, and keeps a security-scoped bookmark of it (and of
/// each recent board), so the access survives a relaunch.
///
/// Outside the sandbox (a build signed without `Support/Inspector.entitlements`) all of this does nothing.
enum SandboxAccess {
    static let isSandboxed = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil

    private static let key = "sandboxBookmarks"
    /// The files and folders this run is accessing, by path.
    private static var accessing: [String: URL] = [:]
    /// Folders the user said no to in this run, so the question is not asked again for each board.
    private static var declined: Set<String> = []
    private static var restored = false

    /// Called once at launch: starts access to every remembered file and folder.
    static func restoreAll() {
        guard isSandboxed, !restored else { return }
        restored = true
        var stored = bookmarks
        for (path, data) in stored {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                     relativeTo: nil, bookmarkDataIsStale: &stale) else {
                stored[path] = nil
                continue
            }
            if url.startAccessingSecurityScopedResource() { accessing[url.path] = url }
            if stale || url.path != path {
                stored[path] = nil
                if let fresh = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) {
                    stored[url.path] = fresh
                }
            }
        }
        bookmarks = stored
    }

    /// Keeps access to a file or folder the user picked, now and after a relaunch.
    static func remember(_ url: URL) {
        guard isSandboxed else { return }
        let url = url.standardizedFileURL
        guard let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        else { return }
        var stored = bookmarks
        stored[url.path] = data
        bookmarks = stored
    }

    /// Forgets a file (for File › Open Recent › Clear Menu). Folders stay remembered.
    static func forget(_ url: URL) {
        guard isSandboxed else { return }
        var stored = bookmarks
        stored[url.standardizedFileURL.path] = nil
        bookmarks = stored
    }

    /// Makes sure the folder that holds `board` can be read, asking the user once if needed.
    /// Returns without asking when the folder (or one above it) is already allowed.
    static func ensureFolderAccess(for board: URL) {
        guard isSandboxed else { return }
        let folder = board.deletingLastPathComponent().standardizedFileURL
        if covers(folder) || declined.contains(folder.path) { return }

        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = folder
        panel.prompt = "Allow"
        panel.message = "Inspector needs access to the folder \"\(folder.lastPathComponent)\" to read the .kicad_pro, .kicad_dru and 3D models next to the board. Click Allow (or choose a folder above it)."
        guard panel.runModal() == .OK, let chosen = panel.url?.standardizedFileURL else {
            declined.insert(folder.path)
            return
        }
        remember(chosen)
        if chosen.startAccessingSecurityScopedResource() { accessing[chosen.path] = chosen }
        if !covers(folder) { declined.insert(folder.path) }
    }

    /// Whether a folder the user allowed is `folder` or one above it.
    private static func covers(_ folder: URL) -> Bool {
        let path = folder.path
        return accessing.keys.contains { allowed in
            path == allowed || path.hasPrefix(allowed.hasSuffix("/") ? allowed : allowed + "/")
        }
    }

    private static var bookmarks: [String: Data] {
        get { UserDefaults.standard.dictionary(forKey: key) as? [String: Data] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
