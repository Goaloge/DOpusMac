import AppKit

// Gegenüberstellung zweier Fassungen einer Datei: Angaben, bei Text die geänderten Zeilen, bei Bildern beide nebeneinander.

struct EnDiffLine: Equatable {
    enum Kind { case same, source, dest, gap }      // nur in der Quelle, nur im Ziel, ausgelassen
    let kind: Kind, text: String
    var sourceLine: Int? = nil, destLine: Int? = nil
}

enum EnCompare {
    static let byteLimit = 1_000_000, lineLimit = 5_000

    /// Zeilen einer Textdatei; nil, wenn es kein Text ist oder er zu groß ist.
    static func lines(_ u: URL) -> [String]? {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? Int, size <= byteLimit,
              let d = try? Data(contentsOf: u), !d.contains(0),
              let s = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) else { return nil }
        var out = s.split(separator: "\n", omittingEmptySubsequences: false).map { $0.utf8.last == 13 ? String($0.dropLast()) : String($0) }
        // Windows-Zeilenenden fasst Swift zu einem Zeichen zusammen
        if out.count == 1 && s.contains("\r\n") { out = s.components(separatedBy: "\r\n") }
        if out.last == "" { out.removeLast() }
        return out.count <= lineLimit ? out : nil
    }

    /// Geänderte Zeilen mit `context` Zeilen drumherum; der Rest wird zusammengefasst.
    static func diff(source: [String], dest: [String], context: Int = 3) -> [EnDiffLine] {
        var gone = Set<Int>(), added = Set<Int>()
        for c in source.difference(from: dest) {
            switch c { case .remove(let o, _, _): gone.insert(o); case .insert(let o, _, _): added.insert(o) }
        }
        var all: [EnDiffLine] = [], i = 0, j = 0
        while i < dest.count || j < source.count {
            if i < dest.count && gone.contains(i) { all.append(EnDiffLine(kind: .dest, text: dest[i], destLine: i + 1)); i += 1 }
            else if j < source.count && added.contains(j) { all.append(EnDiffLine(kind: .source, text: source[j], sourceLine: j + 1)); j += 1 }
            else if i < dest.count && j < source.count { all.append(EnDiffLine(kind: .same, text: source[j], sourceLine: j + 1, destLine: i + 1)); i += 1; j += 1 }
            else { break }
        }
        var keep = [Bool](repeating: false, count: all.count)
        for (k, l) in all.enumerated() where l.kind != .same { for n in max(0, k - context)...min(all.count - 1, k + context) { keep[n] = true } }
        var out: [EnDiffLine] = [], skipped = 0
        func gap() { if skipped > 0 { out.append(EnDiffLine(kind: .gap, text: "… \(skipped) gleiche \(skipped == 1 ? "Zeile" : "Zeilen") …")); skipped = 0 } }
        for (k, l) in all.enumerated() { if keep[k] { gap(); out.append(l) } else { skipped += 1 } }
        gap()
        return out
    }

    /// Ein Satz dazu, ob und worin sich die beiden unterscheiden, dazu die Zeilen für die Anzeige.
    static func result(source: URL, dest: URL) -> (summary: String, lines: [EnDiffLine]) {
        let fm = FileManager.default
        var srcDir: ObjCBool = false, dstDir: ObjCBool = false
        let hasSrc = fm.fileExists(atPath: source.path, isDirectory: &srcDir), hasDst = fm.fileExists(atPath: dest.path, isDirectory: &dstDir)
        if !hasSrc && !hasDst { return ("Beide Fassungen sind nicht mehr da.", []) }
        if !hasSrc || !hasDst {
            let u = hasSrc ? source : dest, only = hasSrc ? "Nur in der Quelle vorhanden." : "Nur im Ziel vorhanden."
            if (hasSrc ? srcDir : dstDir).boolValue { return (only + " Es ist ein Ordner.", []) }
            let l = lines(u) ?? []
            return (only, l.prefix(500).enumerated().map { EnDiffLine(kind: hasSrc ? .source : .dest, text: $1, sourceLine: hasSrc ? $0 + 1 : nil, destLine: hasSrc ? nil : $0 + 1) })
        }
        if srcDir.boolValue || dstDir.boolValue { return ("Ordner und Datei bzw. zwei Ordner: hier gibt es nichts gegenüberzustellen.", []) }
        if fm.contentsEqual(atPath: source.path, andPath: dest.path) { return ("Der Inhalt ist gleich, nur Angaben wie das Datum weichen ab.", []) }
        guard let a = lines(source), let b = lines(dest) else { return ("Der Inhalt ist verschieden. Zeilenweise geht das nur bei Textdateien bis 1 MB und 5000 Zeilen.", []) }
        let d = diff(source: a, dest: b)
        if d.allSatisfy({ $0.kind == .same || $0.kind == .gap }) { return ("Gleicher Text, nur Zeilenenden oder Zeichenkodierung sind verschieden.", []) }
        let n = d.filter { $0.kind == .source }.count, m = d.filter { $0.kind == .dest }.count
        func z(_ k: Int) -> String { "\(k) \(k == 1 ? "Zeile" : "Zeilen")" }
        return ("+ \(z(n)) nur in der Quelle (grün), − \(z(m)) nur im Ziel (rot).", d)
    }
}

final class EnCompareWindow: NSObject {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)

    init(source: URL, dest: URL, name: String) {
        super.init()
        window.title = "Vergleich: \(name)"; window.isReleasedWhenClosed = false; window.contentMinSize = NSSize(width: 640, height: 400)
        let df = DateFormatter(); df.dateStyle = .medium; df.timeStyle = .medium
        func side(_ title: String, _ u: URL) -> NSView {
            let a = try? FileManager.default.attributesOfItem(atPath: u.path)
            var info = "nicht vorhanden"
            if let a = a {
                info = (a[.type] as? FileAttributeType == .typeDirectory ? "Ordner" : ByteCountFormatter.string(fromByteCount: (a[.size] as? Int64) ?? 0, countStyle: .file))
                    + " · " + ((a[.modificationDate] as? Date).map { df.string(from: $0) } ?? "?")
            }
            let head = NSTextField(labelWithString: title); head.font = .boldSystemFont(ofSize: 13)
            let path = NSTextField(labelWithString: (u.path as NSString).abbreviatingWithTildeInPath); path.lineBreakMode = .byTruncatingMiddle; path.toolTip = u.path
            path.textColor = .secondaryLabelColor; path.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            let s = NSStackView(views: [head, NSTextField(labelWithString: info), path]); s.orientation = .vertical; s.alignment = .leading; s.spacing = 2
            return s
        }
        let heads = NSStackView(views: [side("Quelle", source), side("Ziel", dest)]); heads.distribution = .fillEqually; heads.alignment = .top
        let r = EnCompare.result(source: source, dest: dest)
        let summary = NSTextField(wrappingLabelWithString: r.summary)

        let body: NSView
        let pictures = [source, dest].map { u in EnImageJob.handles(u) ? NSImage(contentsOf: u) : nil }
        if pictures.contains(where: { $0 != nil }) {
            let views = pictures.map { img -> NSImageView in
                let v = NSImageView(); v.image = img; v.imageScaling = .scaleProportionallyUpOrDown; v.imageFrameStyle = .grayBezel
                for o in [NSLayoutConstraint.Orientation.horizontal, .vertical] { v.setContentCompressionResistancePriority(.init(1), for: o); v.setContentHuggingPriority(.init(1), for: o) }
                return v
            }
            let s = NSStackView(views: views); s.distribution = .fillEqually; body = s
        } else {
            let text = NSTextView(); text.isEditable = false
            text.isVerticallyResizable = true; text.isHorizontallyResizable = true
            text.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            text.textContainer?.widthTracksTextView = false; text.textContainer?.containerSize = text.maxSize
            let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular), out = NSMutableAttributedString()
            func no(_ n: Int?) -> String { n.map { String(format: "%5d", $0) } ?? "     " }
            for l in r.lines {
                var attr: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: l.kind == .gap ? NSColor.secondaryLabelColor : .textColor]
                if l.kind == .source { attr[.backgroundColor] = NSColor.systemGreen.withAlphaComponent(0.25) }
                if l.kind == .dest { attr[.backgroundColor] = NSColor.systemRed.withAlphaComponent(0.25) }
                let mark = l.kind == .source ? "+" : l.kind == .dest ? "−" : " "
                out.append(NSAttributedString(string: l.kind == .gap ? "            \(l.text)\n" : "\(no(l.destLine))\(no(l.sourceLine)) \(mark) \(l.text)\n", attributes: attr))
            }
            text.textStorage?.setAttributedString(out)
            let sc = NSScrollView(); sc.documentView = text; sc.hasVerticalScroller = true; sc.hasHorizontalScroller = true; sc.borderType = .bezelBorder
            body = sc
        }
        let v = NSStackView(views: [heads, summary, body]); v.orientation = .vertical; v.alignment = .leading
        v.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10); v.translatesAutoresizingMaskIntoConstraints = false
        body.setContentHuggingPriority(.init(1), for: .vertical)
        let content = NSView(); content.addSubview(v); window.contentView = content
        NSLayoutConstraint.activate([v.topAnchor.constraint(equalTo: content.topAnchor), v.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: content.leadingAnchor), v.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            heads.widthAnchor.constraint(equalTo: v.widthAnchor, constant: -20), body.widthAnchor.constraint(equalTo: v.widthAnchor, constant: -20)])
        window.center()
    }
}
