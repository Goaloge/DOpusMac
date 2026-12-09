import AppKit

/// Sortierung eines Listers (Popup-Menü auf dem Disknamen: RMB halten, wie in Opus 4).
extension Entry {
    var ext: String { isDir ? "" : (name as NSString).pathExtension.lowercased() }
}

extension Lister {
    static func hexValue(_ s: String) -> Int? {
        let d = s.prefix { $0.isHexDigit }
        return d.isEmpty ? nil : Int(d, radix: 16)
    }

    func cmpName(_ a: String, _ b: String) -> Int {
        let r: ComparisonResult
        switch nameMode {
        case 1: r = a.compare(b, options: [.caseInsensitive, .numeric])
        case 2:
            if let x = Lister.hexValue(a), let y = Lister.hexValue(b), x != y { return x < y ? -1 : 1 }
            r = a.localizedCaseInsensitiveCompare(b)
        default: r = a.localizedCaseInsensitiveCompare(b)
        }
        return r == .orderedAscending ? -1 : (r == .orderedSame ? 0 : 1)
    }

    func sortEntries() {
        func sgn<T: Comparable>(_ a: T, _ b: T) -> Int { a < b ? -1 : (a == b ? 0 : 1) }
        entries.sort { a, b in
            if separation != 0 && a.isDir != b.isDir { return separation == 1 ? a.isDir : !a.isDir }
            var c: Int
            switch sortKey {
            case 1: c = sgn(a.size, b.size)
            case 2, 6: c = sgn(a.ext, b.ext)
            case 3: c = sgn(a.perm, b.perm)
            case 4: c = sgn(a.date, b.date)
            default: c = 0                     // Name; Kommentar (am Mac nicht geführt) ebenfalls nach Name
            }
            if c == 0 { c = cmpName(a.name, b.name) }
            return reverse ? c > 0 : c < 0
        }
    }

    /// Neu sortieren, Auswahl bleibt erhalten.
    func resort() {
        let names = Set(selected.map { entries[$0].name })
        sortEntries()
        selected = Set(entries.indices.filter { names.contains(entries[$0].name) })
    }
}
