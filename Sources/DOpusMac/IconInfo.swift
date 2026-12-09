import AppKit

/// „Icon Info“ (Screenshot des Nutzers): Informationsfenster zu einem Objekt – Schutzbits, Kommentar, Merkmale.
/// Mac-Abbildung: Piktogramm = Objekt selbst; Merkmale = schreibgeschützte Liste (Art, Größe, Pfad, Besitzer);
/// „Neu“, „Löschen“ und „Neue Farben“ ohne Mac-Pendant.
extension Requester {
    var iconStyle: Bool { !infoHead.isEmpty }
    static let iconRows: [(String, Int)] = [("Skript", 1), ("Archiviert", 3), ("Lesbar", 4), ("Schreibbar", 5), ("Ausführbar", 6), ("Löschbar", 7)]
    mutating func iconPress(_ px: Int, _ py: Int) {
        let rx = px - x, ry = py - y
        for (k, row) in Requester.iconRows.enumerated() where rx >= 415 && rx < 438 && ry >= 26 + k * 12 && ry < 36 + k * 12 { ibits ^= ProtectBits.bit(row.1) }
    }
}

extension Renderer {
    func drawIconInfo(_ r: Requester) {
        let x = r.x, y = r.y
        // Schließgadget links in der Titelleiste
        fill(x + 5, y + 2, 9, 6, Pen.white)
        fill(x + 5, y + 2, 9, 1, Pen.black); fill(x + 5, y + 7, 9, 1, Pen.black); fill(x + 5, y + 2, 1, 6, Pen.black); fill(x + 13, y + 2, 1, 6, Pen.black)
        textCentered(r.infoHead, x, y + 16, 556, 8, fg: Pen.black)
        // Piktogramm
        box(x + 177, y + 26, 202, 70, bg: Pen.grey, raised: false)
        if r.infoDir {
            fill(x + 259, y + 53, 36, 6, Pen.blue); fill(x + 259, y + 59, 36, 18, Pen.blue)
            fill(x + 259, y + 77, 36, 2, Pen.purple); fill(x + 293, y + 59, 2, 18, Pen.purple)
            fill(x + 259, y + 53, 36, 1, Pen.white); fill(x + 271, y + 67, 12, 3, Pen.white)
        } else {
            fill(x + 266, y + 51, 22, 28, Pen.white)
            fill(x + 266, y + 51, 22, 1, Pen.black); fill(x + 266, y + 78, 22, 1, Pen.black); fill(x + 266, y + 51, 1, 28, Pen.black); fill(x + 287, y + 51, 1, 28, Pen.black)
            for i in 0..<5 { fill(x + 270, y + 57 + i * 4, 14, 1, Pen.black) }
        }
        // Schutzbits
        for (k, row) in Requester.iconRows.enumerated() {
            let by = y + 26 + k * 12
            box(x + 415, by, 23, 10, bg: Pen.grey, raised: true)
            if r.ibits & ProtectBits.bit(row.1) != 0 { for (j, dy) in [5, 6, 7, 6, 5, 4, 3, 2, 1].enumerated() { fill(x + 421 + j, by + dy, 2, 1, Pen.black) } }
            text(row.0, x + 449, by + 1, fg: Pen.black)
        }
        box(x + 415, y + 102, 113, 12, bg: Pen.grey, raised: true); textCentered("Neue Farben", x + 415, y + 102, 113, 12, fg: Pen.black)
        text("Letzte änd.: " + r.infoDate, x + 21, y + 105, fg: Pen.black)
        // Kommentar
        text("Kommentar:", x + 117 - Renderer.textWidth("Kommentar:") - 4, y + 119, fg: Pen.black)
        box(x + 122, y + 117, 405, 12, bg: Pen.grey, raised: false)
        let inp = r.input ?? ""
        let maxc = (405 - 8) / L.font
        let shown = inp.count >= maxc ? String(inp.suffix(maxc - 1)) : inp
        text(shown, x + 126, y + 119, fg: Pen.black)
        fill(x + 126 + shown.count * L.font, y + 119, L.font, L.font, Pen.black)
        // Merkmale
        text("Merkmale:", x + 117 - Renderer.textWidth("Merkmale:") - 4, y + 133, fg: Pen.black)
        box(x + 122, y + 130, 390, 42, bg: Pen.grey, raised: false)
        for (i, l) in r.infoLines.prefix(5).enumerated() { text(String(l.prefix(47)), x + 126, y + 132 + i * 8, fg: Pen.black) }
        box(x + 514, y + 130, 14, 27, bg: Pen.grey, raised: false); fill(x + 516, y + 131, 10, 25, Pen.black)
        arrow(x + 514, y + 157, 14, 8, dir: "u"); arrow(x + 514, y + 165, 14, 8, dir: "d")
        // Neu / Löschen / Feld (ohne Mac-Pendant)
        box(x + 16, y + 160, 99, 12, bg: Pen.grey, raised: true); textCentered("Neu", x + 16, y + 160, 99, 12, fg: Pen.black)
        box(x + 16, y + 174, 99, 12, bg: Pen.tan, raised: true); textCentered("Löschen", x + 16, y + 174, 99, 12, fg: Pen.black)
        box(x + 122, y + 174, 405, 12, bg: Pen.tan, raised: false)
    }
}

extension Dialogs {
    /// (Ergebnis 0 Speichern / 1 überspringen / 2 Abbrechen, neue Bits, Kommentar)
    static func iconInfo(_ q: Requester) -> (Int, Int, String) {
        guard let s = state else { return (2, q.ibits, "") }
        let r = run(s, q)
        return (r.result < 0 ? 2 : r.result, r.ibits, r.input ?? "")
    }
}

extension AppState {
    func iconInfo() {
        let ns = names2()
        guard !ns.isEmpty else { opusError("Nichts ausgewählt"); return }
        for n in ns {
            let u = src.url.appendingPathComponent(n)
            let attrs = (try? FileManager.default.attributesOfItem(atPath: u.path)) ?? [:]
            let isDir = (attrs[.type] as? FileAttributeType) == .typeDirectory
            let size = (attrs[.size] as? Int) ?? 0, date = (attrs[.modificationDate] as? Date) ?? Date()
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "dd-MMM-yy HH:mm:ss"
            var q = Requester(title: n, lines: [], input: FileComment.get(u), buttons: ["Speichern", "überspr.", "Abbrechen"])
            q.infoHead = "\(n) (\(isDir ? "Schublade" : "Datei"))"
            q.infoDir = isDir
            q.infoDate = f.string(from: date)
            q.ibits = ProtectBits.get(u); q.iold = q.ibits
            q.infoLines = ["ART=\(isDir ? "Schublade" : (u.pathExtension.isEmpty ? "Datei" : u.pathExtension.uppercased()))",
                           isDir ? "GROESSE=-" : "GROESSE=\(size)", "BESITZER=\(attrs[.ownerAccountName] as? String ?? "?")", "PFAD=\(src.url.path)"]
            let (res, bits, cmt) = Dialogs.iconInfo(q)
            if res == 2 { break }
            if res == 1 { continue }
            if bits != q.iold { ProtectBits.apply(u, bits, mask: bits ^ q.iold) }
            if cmt != FileComment.get(u) { FileComment.set(u, cmt) }
        }
        src.read()
    }
}
