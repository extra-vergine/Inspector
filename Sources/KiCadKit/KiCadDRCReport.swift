import Foundation

/// Reads the JSON report written by `kicad-cli pcb drc --format json`, or saved from
/// KiCad's Design Rules Checker window (Save… as a .json file), so KiCad's own DRC can be
/// shown next to this app's checks as a cross-check.
public enum KiCadDRCReport {
    public struct ParseError: Error, CustomStringConvertible {
        public var description: String
    }

    /// The arguments for `kicad-cli` that write the report to `output`.
    public static func arguments(board: URL, output: URL) -> [String] {
        ["pcb", "drc", "--format", "json", "--severity-all", "--units", "mm", "-o", output.path, board.path]
    }

    /// Converts the report into findings on `board`. Items are matched to
    /// board items by their UUID where possible.
    public static func findings(from data: Data, board: Board) throws -> [Finding] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ParseError(description: "not a KiCad DRC report")
        }
        // kicad-cli is asked for mm; a report saved from KiCad's window uses the units shown there.
        let unitName = root["coordinate_units"] as? String ?? "mm"
        guard let scale = unitScale[unitName.lowercased()] else {
            throw ParseError(description: "the report uses unknown units \"\(unitName)\"")
        }
        let items = board.itemsByUUID
        let version = root["kicad_version"] as? String
        var out: [Finding] = []
        let sections: [(String, CheckKind)] = [("violations", .drcViolation), ("unconnected_items", .drcUnconnected), ("schematic_parity", .drcParity)]
        for (key, kind) in sections {
            for v in (root[key] as? [[String: Any]]) ?? [] {
                let type = v["type"] as? String ?? key
                let description = v["description"] as? String ?? type
                let severity: FindingSeverity
                switch (v["severity"] as? String ?? "error").lowercased() {
                case "error": severity = .error
                case "warning": severity = .warning
                default: severity = .info
                }
                var points: [Point] = []
                var names: [String] = []
                var found: [BoardItem] = []
                for it in (v["items"] as? [[String: Any]]) ?? [] {
                    if let pos = it["pos"] as? [String: Any], let x = number(pos["x"]), let y = number(pos["y"]) {
                        points.append(Point(x * scale, y * scale))
                    }
                    if let d = it["description"] as? String { names.append(d) }
                    if let u = it["uuid"] as? String, let item = items[u] { found.append(item) }
                }
                let at = points.first ?? board.outlineBounds?.center ?? Point(0, 0)
                var area = Rect.enclosing(points) ?? Rect(minX: at.x, minY: at.y, maxX: at.x, maxY: at.y)
                area = Rect(minX: area.minX - 0.5, minY: area.minY - 0.5, maxX: area.maxX + 0.5, maxY: area.maxY + 0.5)
                let message = ([description] + names).joined(separator: "\n  ")
                out.append(Finding(id: 0, suite: .kicadDRC, kind: kind, severity: severity, message: message,
                                   rule: RuleReference(title: "KiCad DRC: \(type)",
                                                       detail: version.map { "kicad-cli pcb drc, KiCad \($0)" } ?? "kicad-cli pcb drc",
                                                       url: nil, verified: true),
                                   location: at, area: area, layer: nil, items: found))
            }
        }
        return out
    }

    /// Millimeters per unit, by the names KiCad writes in `coordinate_units`.
    static let unitScale: [String: Double] = ["mm": 1, "mils": 0.0254, "mil": 0.0254, "in": 25.4, "um": 0.001, "µm": 0.001]

    /// What a report says about itself: the board file it was made from and when.
    public struct Header: Sendable {
        public var source: String?
        public var date: String?
        public var kicadVersion: String?
    }

    public static func header(from data: Data) -> Header? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["violations"] != nil || root["unconnected_items"] != nil else { return nil }
        return Header(source: root["source"] as? String, date: root["date"] as? String,
                      kicadVersion: root["kicad_version"] as? String)
    }

    /// DRC reports saved next to `board`, newest first: `DRC.json` (the name KiCad's
    /// Design Rules Checker suggests) and any other `.json` with "drc" in its name.
    /// A report that names a different board file as its source is left out.
    public static func reports(nextTo board: URL) -> [URL] {
        let fm = FileManager.default
        let folder = board.deletingLastPathComponent()
        let names = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
        let boardName = board.lastPathComponent
        var found: [(URL, Date)] = []
        for name in names where name.lowercased().hasSuffix(".json") && name.lowercased().contains("drc") {
            let url = folder.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: url), let h = header(from: data) else { continue }
            if let source = h.source, !source.isEmpty,
               (source as NSString).lastPathComponent != boardName { continue }
            let date = (try? fm.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
            found.append((url, date))
        }
        return found.sorted { $0.1 > $1.1 }.map { $0.0 }
    }

    private static func number(_ v: Any?) -> Double? {
        switch v {
        case let d as Double: return d
        case let i as Int: return Double(i)
        case let n as NSNumber: return n.doubleValue
        default: return nil
        }
    }
}

public extension Board {
    /// Board items by their KiCad UUID.
    var itemsByUUID: [String: BoardItem] {
        var m: [String: BoardItem] = [:]
        for (i, t) in tracks.enumerated() { if let u = t.uuid { m[u] = .track(i) } }
        for (i, v) in vias.enumerated() { if let u = v.uuid { m[u] = .via(i) } }
        for (i, z) in zones.enumerated() { if let u = z.uuid { m[u] = .zone(i) } }
        for (f, fp) in footprints.enumerated() {
            if let u = fp.uuid { m[u] = .footprint(f) }
            for (p, pad) in fp.pads.enumerated() { if let u = pad.uuid { m[u] = .pad(footprint: f, pad: p) } }
        }
        return m
    }
}
