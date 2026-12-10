import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

// Ansichten: flache Ansicht, Ansicht je Ordner, Miniaturen, Farbmarken.

struct EnFolderView: Codable, Equatable {
    var columns: [String]
    var sortKey = "name"
    var ascending = true
    var icons = false
}

enum EnFlat {
    static let limit = 20000
    /// Alle Dateien unterhalb von `root` (Pakete als eine Datei, Verknüpfungen nicht verfolgt). `cut` = bei `limit` abgebrochen.
    static func scan(_ root: URL, hidden: Bool, cancelled: () -> Bool = { false }) -> (paths: [String], cut: Bool) {
        var options: FileManager.DirectoryEnumerationOptions = [.skipsPackageDescendants, .producesRelativePathURLs]
        if !hidden { options.insert(.skipsHiddenFiles) }
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey]
        guard let e = FileManager.default.enumerator(at: root.resolvingSymlinksInPath(), includingPropertiesForKeys: keys, options: options) else { return ([], false) }
        var out: [String] = []
        while let u = e.nextObject() as? URL {
            if cancelled() { break }
            let v = try? u.resourceValues(forKeys: Set(keys))
            if v?.isDirectory == true && v?.isPackage != true { continue }
            if out.count == limit { return (out, true) }
            out.append(u.relativePath)
        }
        return (out, false)
    }
}

/// Farbmarken sind die des Finders (labelNumber), also auch dort sichtbar.
enum EnLabel {
    static let all: [(name: String, number: Int, color: NSColor)] = [
        ("Rot", 6, .systemRed), ("Orange", 7, .systemOrange), ("Gelb", 5, .systemYellow), ("Grün", 2, .systemGreen),
        ("Blau", 4, .systemBlue), ("Lila", 3, .systemPurple), ("Grau", 1, .systemGray)]
    static func number(_ name: String) -> Int? { name.lowercased() == "keine" ? 0 : all.first { $0.name.lowercased() == name.lowercased() }?.number }
    static func color(_ number: Int) -> NSColor? { all.first { $0.number == number }?.color }
    static func get(_ u: URL) -> Int {
        var fresh = u; fresh.removeAllCachedResourceValues()
        return (try? fresh.resourceValues(forKeys: [.labelNumberKey]))?.labelNumber ?? 0
    }
    static func set(_ number: Int, _ u: URL) throws {
        var v = URLResourceValues(); v.labelNumber = number
        var url = u; try url.setResourceValues(v)
    }
}

enum EnThumbs {
    private static let cache: NSCache<NSString, NSImage> = { let c = NSCache<NSString, NSImage>(); c.countLimit = 800; return c }()
    static func key(_ i: EnItem, _ size: CGFloat) -> String { "\(i.url.path)|\(i.date.timeIntervalSince1970)|\(i.size)|\(Int(size))" }
    /// Zeigt erst das Dateisymbol und ersetzt es, sobald die Miniatur fertig ist.
    static func load(_ i: EnItem, size: CGFloat, into cell: EnCell) {
        let k = key(i, size)
        cell.thumbKey = k
        if let img = cache.object(forKey: k as NSString) { cell.imageView?.image = img; return }
        cell.imageView?.image = NSWorkspace.shared.icon(forFile: i.url.path)
        // nur dort, wo die Miniatur mehr zeigt als das Symbol
        guard !i.isDir, let t = UTType(filenameExtension: i.url.pathExtension), [UTType.image, .movie, .pdf].contains(where: { t.conforms(to: $0) }) else { return }
        let r = QLThumbnailGenerator.Request(fileAt: i.url, size: CGSize(width: size, height: size), scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: r) { [weak cell] rep, _ in
            guard let img = rep?.nsImage else { return }
            DispatchQueue.main.async { cache.setObject(img, forKey: k as NSString); if cell?.thumbKey == k { cell?.imageView?.image = img } }
        }
    }
}
