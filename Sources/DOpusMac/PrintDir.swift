import AppKit

/// Project → Function → Print dir (Screenshot des Nutzers): Fenster „Verzeichnisdruck“ mit den Spalten Größe, Schutzbits, Datum,
/// Kommentar, Dateityp und der Ausgabe an Drucker oder Datei. Mac: Drucker über `lpr`, Datei als Textdatei.
final class PrintWin {
    static var current: PrintWin?
    static let x = 133, y = 75, w = 372, h = 124
    var opts = [false, false, true, false, true]       // Größe, Datum, Dateityp, Schutzbits, Kommentar (Original-Voreinstellung)
    var toFile = false
    var path = ""
    var fieldActive = false
    var pressed: Int?
    let lister: Lister
    let state: AppState
    init(state: AppState) { self.state = state; self.lister = state.src; path = NSHomeDirectory() + "/Verzeichnis.txt" }

    // Checkboxen: Index → (Spalte, Zeile): 0 Größe, 1 Datum, 2 Dateityp, 3 Schutzbits, 4 Kommentar
    static let names = ["Größe", "Datum", "Dateityp", "Schutzbits", "Kommentar"]
    static func boxRect(_ i: Int) -> (Int, Int, Int, Int) {
        let col = i < 3 ? 36 : 168, row = i < 3 ? i : i - 3
        return (col, 26 + row * 13, 25, 10)
    }
    static let radio = [(36, 79), (36, 92)]
    static let magnifier = (126, 91, 22, 11), field = (153, 91, 202, 11)
    static let buttons = [(17, 107, 95, 12, "Drucken"), (261, 107, 96, 12, "Ende")]

    func hit(_ px: Int, _ py: Int) -> (kind: Int, idx: Int)? {   // kind 0 Box, 1 Radio, 2 Lupe, 3 Feld, 4 Knopf
        let rx = px - PrintWin.x, ry = py - PrintWin.y
        for i in 0..<5 { let (bx, by, bw, bh) = PrintWin.boxRect(i); if rx >= bx, rx < bx + bw + 90, ry >= by, ry < by + bh { return (0, i) } }
        for (i, r) in PrintWin.radio.enumerated() where rx >= r.0 && rx < r.0 + 90 && ry >= r.1 && ry < r.1 + 10 { return (1, i) }
        let m = PrintWin.magnifier; if rx >= m.0, rx < m.0 + m.2, ry >= m.1, ry < m.1 + m.3 { return (2, 0) }
        let f = PrintWin.field; if rx >= f.0, rx < f.0 + f.2, ry >= f.1, ry < f.1 + f.3 { return (3, 0) }
        for (i, b) in PrintWin.buttons.enumerated() where rx >= b.0 && rx < b.0 + b.2 && ry >= b.1 && ry < b.1 + b.3 { return (4, i) }
        return nil
    }

    func click(_ px: Int, _ py: Int) {
        fieldActive = false
        guard let h = hit(px, py) else { return }
        switch h.kind {
        case 0: opts[h.idx].toggle()
        case 1: toFile = h.idx == 1
        case 2:
            if let p = DirReq.pick(state, start: (path as NSString).deletingLastPathComponent) {
                path = (p as NSString).appendingPathComponent((path as NSString).lastPathComponent); toFile = true
            }
        case 3: fieldActive = true; toFile = true
        default: if h.idx == 0 { run() } else { PrintWin.current = nil; state.updateStatus() }
        }
    }

    func key(_ e: NSEvent) {
        if e.keyCode == 53 { PrintWin.current = nil; state.updateStatus(); return }
        if fieldActive {
            switch e.keyCode {
            case 36, 76: fieldActive = false
            case 51: if !path.isEmpty { path.removeLast() }
            default: if let c = e.characters, !c.isEmpty, c.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 }) { path += c }
            }
        } else if e.keyCode == 36 { run() }
    }

    /// Listentext nach den gewählten Spalten
    func text() -> String {
        let attrs: [(Int, String)] = [(0, "Größe"), (3, "Schutzbits"), (1, "Datumsstempel"), (4, "Kommentar"), (2, "Dateityp")]
        var out = ""
        for e in lister.entries {
            var l = e.name.padding(toLength: max(20, e.name.count + 1), withPad: " ", startingAt: 0)
            for (oi, a) in attrs where opts[oi] {
                let v = Fmt.text(a, e, side: 0, dir: lister.url)
                l += " " + (a == "Größe" ? String(repeating: " ", count: max(0, 9 - v.count)) + v : v)
            }
            out += l.trimmingCharacters(in: .whitespaces) + "\n"
        }
        return out
    }

    func run() {
        let t = text()
        if toFile {
            do { try t.write(toFile: path, atomically: true, encoding: .utf8); state.status = "Verzeichnis geschrieben: " + path }
            catch { state.status = "Drucken in Datei fehlgeschlagen: " + error.localizedDescription }
        } else {
            let tmp = NSTemporaryDirectory() + "dopus-printdir.txt"
            try? t.write(toFile: tmp, atomically: true, encoding: .utf8)
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/lpr"); p.arguments = [tmp]
            p.standardError = Pipe()
            do { try p.run(); p.waitUntilExit(); state.status = p.terminationStatus == 0 ? "Verzeichnis gedruckt" : "Druckfehler (kein Standarddrucker?)" }
            catch { state.status = "Druckfehler" }
        }
        PrintWin.current = nil
    }
}

extension AppState {
    func printDir() {
        status = "Starte Druck-Modul..."
        PrintWin.current = PrintWin(state: self)
    }
}

extension Renderer {
    func drawPrintDir(_ p: PrintWin) {
        let x = PrintWin.x, y = PrintWin.y, w = PrintWin.w, h = PrintWin.h
        fill(x, y, w, h, Pen.black)
        fill(x + 1, y + 1, w - 2, h - 2, Pen.grey)
        // Titelzeile mit Schließ- und Tiefengadget
        fill(x, y + 10, w, 1, Pen.black)
        fill(x + 6, y + 3, 6, 5, Pen.white); fill(x + 6, y + 3, 6, 1, Pen.black); fill(x + 6, y + 7, 6, 1, Pen.black)
        fill(x + 6, y + 3, 1, 5, Pen.black); fill(x + 11, y + 3, 1, 5, Pen.black)
        fill(x + 18, y, 2, 10, Pen.black)
        text("Verzeichnisdruck", x + 29, y + 1, fg: Pen.black)
        fill(x + w - 22, y, 2, 10, Pen.black)
        fill(x + w - 17, y + 2, 11, 6, Pen.white)
        fill(x + w - 17, y + 2, 11, 1, Pen.black); fill(x + w - 17, y + 7, 11, 1, Pen.black); fill(x + w - 17, y + 2, 1, 6, Pen.black); fill(x + w - 7, y + 2, 1, 6, Pen.black)
        text("Drucke...", x + 9, y + 15, fg: Pen.black)
        for i in 0..<5 {
            let (bx, by, bw, bh) = PrintWin.boxRect(i)
            box(x + bx, y + by, bw, bh, bg: Pen.grey, raised: true)
            if p.opts[i] { for (k, dy) in [5, 6, 7, 6, 5, 4, 3, 2, 1].enumerated() { fill(x + bx + 7 + k, y + by + dy, 2, 1, Pen.black) } }
            text(PrintWin.names[i], x + bx + bw + 9, y + by + 1, fg: Pen.black)
        }
        text("Ausgabe an...", x + 9, y + 66, fg: Pen.black)
        for (i, r) in PrintWin.radio.enumerated() {
            let cx = x + r.0, cy = y + r.1
            box(cx, cy, 16, 10, bg: Pen.grey, raised: false)
            if (i == 1) == p.toFile { fill(cx + 5, cy + 2, 6, 6, Pen.black) }
            text(i == 0 ? "Drucker" : "Datei", cx + 26, cy + 1, fg: Pen.black)
        }
        let m = PrintWin.magnifier
        box(x + m.0, y + m.1, m.2, m.3, bg: Pen.grey, raised: true)
        fill(x + m.0 + 7, y + m.1 + 2, 6, 1, Pen.black); fill(x + m.0 + 6, y + m.1 + 3, 1, 3, Pen.black); fill(x + m.0 + 13, y + m.1 + 3, 1, 3, Pen.black); fill(x + m.0 + 7, y + m.1 + 6, 6, 1, Pen.black)
        fill(x + m.0 + 13, y + m.1 + 7, 3, 2, Pen.black)
        let f = PrintWin.field
        box(x + f.0, y + f.1, f.2, f.3, bg: Pen.grey, raised: false)
        let maxc = (f.2 - 8) / L.font
        let shown = p.path.count > maxc ? String(p.path.suffix(maxc)) : p.path
        text(shown, x + f.0 + 4, y + f.1 + 1, fg: Pen.black)
        if p.fieldActive { fill(x + f.0 + 4 + shown.count * L.font, y + f.1 + 1, L.font, L.font, Pen.black) }
        for b in PrintWin.buttons {
            box(x + b.0, y + b.1, b.2, b.3, bg: Pen.grey, raised: true)
            textCentered(b.4, x + b.0, y + b.1, b.2, b.3, fg: Pen.black)
        }
    }
}
