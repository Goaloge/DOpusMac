import AppKit

/// Anzeigefenster für „Read“ und „Hex Read“ (Screenshot des Nutzers): Titelzeile `Datei - "Volume:Name"`,
/// Hexdump (Offset, 4 Gruppen zu 4 Bytes, ASCII) bzw. Text, rechts Rollbalken, unten Name/Zeile/Anzahl/Prozent und die
/// Knöpfe ^ V H R O U S D Q. Belegung: ^ V eine Zeile hoch/runter, O zur ersten Zeile, U ans Ende, H eine Seite hoch, R eine Seite runter, S Suchen, D Drucken, Q schließen.
final class ViewerWin {
    static var current: ViewerWin?
    static let rows = 28, cols = 77, lineY = 13
    let url: URL
    var data = Data()
    var hex: Bool
    var top = 0
    var status = ""
    var ansi = false           // ANSI Read: Escape-Folgen ESC[…m werten Farben und Stile aus
    var cells: [[AnsiCell]] = []
    var lastQuery = ""
    var retitled = false   // nach Suchen/Drucken heißt das Fenster „DirectoryOpus-Textanzeiger“
    var searchOpts = [true, false, false]
    init(url: URL, hex: Bool, ansi: Bool = false) { self.url = url; self.hex = hex; self.ansi = ansi; load() }
    func load() {
        if let h = try? FileHandle(forReadingFrom: url) { data = h.readData(ofLength: 64 << 20); try? h.close() } else { data = Data() }
        if ansi { cells = ViewerWin.parseAnsi(data) }
        top = min(top, max(0, lineCount - ViewerWin.rows))
    }
    /// Text wie im Original: gültiges UTF-8 als Text, sonst jedes Byte als Zeichen (Latin-1/Topaz); Steuerzeichen und NUL als Leerzeichen,
    /// zu lange Zeilen werden umbrochen (Screenshot des Nutzers: Read an einer .info-Datei).
    var textLines: [String] {
        var s = String(data: data, encoding: .utf8) ?? String(data.map { Character(UnicodeScalar($0)) })
        s = s.replacingOccurrences(of: "\r\n", with: "\n")
        var out: [String] = []
        for raw in s.split(separator: "\n", omittingEmptySubsequences: false) {
            var o = ""
            for ch in raw {
                let v = ch.unicodeScalars.first?.value ?? 32
                if ch == "\t" { let tw = max(1, Int(Sys.s["tab"] ?? "8") ?? 8); o += String(repeating: " ", count: tw - o.count % tw) }
                else if v < 32 || v == 127 { o += " " }
                else if v > 255 { o += "?" }
                else { o.append(ch) }
            }
            repeat { out.append(String(o.prefix(ViewerWin.cols))); o = String(o.dropFirst(ViewerWin.cols)) } while !o.isEmpty
        }
        return out
    }
    private var cachedText: [String]?
    var lineCount: Int { ansi ? cells.count : hex ? (data.count + 15) / 16 : (cachedText ?? textLines).count }
    func line(_ i: Int) -> String {
        if ansi { return i < cells.count ? String(cells[i].map { $0.ch }) : "" }
        if !hex {
            if cachedText == nil { cachedText = textLines }
            return i < cachedText!.count ? cachedText![i] : ""
        }
        let off = i * 16
        guard off < data.count else { return "" }
        let chunk = data[off..<min(off + 16, data.count)]
        var s = String(format: "%08X:", off)
        for g in 0..<4 {
            s += " "
            for b in 0..<4 { let k = g * 4 + b; s += k < chunk.count ? String(format: "%02X", chunk[chunk.startIndex + k]) : "  " }
        }
        s += " "
        for b in chunk { s.append(b >= 32 && b < 127 ? Character(UnicodeScalar(b)) : ".") }
        return s
    }
    func reset() { cachedText = nil }

    /// Escape-Folgen ESC[…m: 0 zurück, 1 fett, 3 kursiv, 4 unterstrichen, 7 invertiert, 30–37 / 40–47 Palettenstift 0–7 (Screenshot des Nutzers)
    static func parseAnsi(_ data: Data) -> [[AnsiCell]] {
        var lines: [[AnsiCell]] = [[]]
        var fg = 1, bg = 0, bold = false, ul = false, it = false, inv = false
        var i = 0
        let b = [UInt8](data)
        func put(_ ch: Character) {
            if lines[lines.count - 1].count >= ViewerWin.cols { lines.append([]) }
            lines[lines.count - 1].append(AnsiCell(ch: ch, fg: inv ? bg : fg, bg: inv ? fg : bg, bold: bold, ul: ul, it: it))
        }
        while i < b.count {
            let c = b[i]
            if c == 0x1B, i + 1 < b.count, b[i + 1] == 0x5B {
                var j = i + 2, params = ""
                while j < b.count, (b[j] >= 0x30 && b[j] <= 0x3F) { params.append(Character(UnicodeScalar(b[j]))); j += 1 }
                if j < b.count, b[j] == 0x6D {   // m
                    let ps = params.isEmpty ? [0] : params.split(separator: ";", omittingEmptySubsequences: false).map { Int($0) ?? 0 }
                    for p in ps {
                        switch p {
                        case 0: fg = 1; bg = 0; bold = false; ul = false; it = false; inv = false
                        case 1: bold = true
                        case 3: it = true
                        case 4: ul = true
                        case 7: inv = true
                        case 22: bold = false
                        case 23: it = false
                        case 24: ul = false
                        case 27: inv = false
                        case 30...37: fg = p - 30
                        case 39: fg = 1
                        case 40...47: bg = p - 40
                        case 49: bg = 0
                        default: break
                        }
                    }
                }
                i = j + 1; continue
            }
            switch c {
            case 0x0A: lines.append([])
            case 0x09: let n = 8 - (lines[lines.count - 1].count % 8); for _ in 0..<n { put(" ") }
            case 0x0D: break
            case 0..<32, 127: put(" ")
            default: put(Character(UnicodeScalar(c)))
            }
            i += 1
        }
        if lines.count > 1, lines[lines.count - 1].isEmpty { lines.removeLast() }   // Zeilenende am Dateiende zählt keine Extrazeile
        return lines
    }
    func scroll(_ d: Int) { top = max(0, min(max(0, lineCount - ViewerWin.rows), top + d)) }
    func toggleHex() { hex.toggle(); reset(); top = 0 }
    func search(_ q: String) {
        guard !q.isEmpty else { return }
        let ci = searchOpts[0], whole = searchOpts[2]
        let needle = Data(q.utf8)
        let start = hex ? (top + 1) * 16 : 0
        if hex {
            if let r = data.range(of: needle, in: min(start, data.count)..<data.count) ?? data.range(of: needle) { top = min(r.lowerBound / 16, max(0, lineCount - ViewerWin.rows)); status = "" }
            else { status = "Nicht gefunden" }
        } else {
            let n = lineCount
            for k in 1...max(1, n) { let i = (top + k) % n; if ViewerWin.matches(line(i), q, ci, searchOpts[1], whole) { top = min(i, max(0, n - ViewerWin.rows)); status = ""; return } }
            status = "Nicht gefunden"
        }
    }
    /// Treffer in einer Zeile: Groß/Klein ignorieren, `?` als Joker, nur ganze Worte
    static func matches(_ line: String, _ q: String, _ ci: Bool, _ joker: Bool, _ whole: Bool) -> Bool {
        let l = ci ? Array(line.lowercased()) : Array(line), p = ci ? Array(q.lowercased()) : Array(q)
        guard !p.isEmpty, l.count >= p.count else { return false }
        func isW(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" }
        for s in 0...(l.count - p.count) {
            if (0..<p.count).allSatisfy({ (joker && p[$0] == "?") || l[s + $0] == p[$0] }) {
                if whole, (s > 0 && isW(l[s - 1])) || (s + p.count < l.count && isW(l[s + p.count])) { continue }
                return true
            }
        }
        return false
    }
    func close() { ViewerWin.current = nil }

    static let buttons = ["^", "V", "H", "R", "O", "U", "S", "D", "Q"]
    static func buttonAt(_ x: Int, _ y: Int) -> Int? {
        guard y >= 254, y < 266, x >= 496, x < 640 else { return nil }
        return (x - 496) / 16
    }
    func press(_ i: Int, state: AppState) {
        if ["S", "D"].contains(ViewerWin.buttons[i]) { retitled = true }
        switch ViewerWin.buttons[i] {
        case "^": scroll(-1)
        case "V": scroll(1)
        case "O": top = 0
        case "H": scroll(-ViewerWin.rows + 1)
        case "R": scroll(ViewerWin.rows - 1)
        case "U": top = max(0, lineCount - ViewerWin.rows)
        case "D":
            guard let s = Dialogs.state else { return }
            if Dialogs.run(s, Requester(lines: ["Bitte Drucker bereitmachen und WEITER anklicken."], buttons: ["Weiter", "Abbrechen"])).result == 0 {
                let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/lpr")
                p.arguments = [url.path]
                let e = Pipe(); p.standardError = e
                do { try p.run(); p.waitUntilExit(); status = p.terminationStatus == 0 ? "Gedruckt" : "Druckfehler" } catch { status = "Druckfehler" }
            }
        case "S": if let (q, o) = Dialogs.search(lastQuery, searchOpts) { lastQuery = q; searchOpts = o; search(q) }
        case "Q": close()
        default: status = "Noch nicht umgesetzt"
        }
    }
}

extension Renderer {
    func drawViewer(_ v: ViewerWin, state: AppState) {
        let W = 640
        fill(0, 0, W, L.height, Pen.black)
        fill(1, 11, W - 2, 254, Pen.grey)
        fill(0, 0, W, 11, Pen.white); fill(0, 10, W, 1, Pen.black)
        let vol = (try? v.url.resourceValues(forKeys: [.volumeNameKey]))?.volumeName ?? ""
        text(v.retitled ? "DirectoryOpus-Textanzeiger" : "Datei - \"\(vol):\(v.url.lastPathComponent)\"", 8, 1, fg: Pen.black)
        box(W - 14, 1, 12, 8, bg: Pen.white)
        // Rollbalken
        let total = max(1, v.lineCount), vis = ViewerWin.rows
        fill(W - 15, 11, 1, 243, Pen.black)
        let track = 241, kh = max(8, track * min(vis, total) / total)
        let ky = 12 + (total > vis ? (track - kh) * v.top / (total - vis) : 0)
        fill(W - 14, 12, 13, track, Pen.grey); fill(W - 13, ky, 11, kh, Pen.white)
        // Zeilen
        for r in 0..<vis {
            let idx = v.top + r
            if v.ansi { if idx < v.cells.count { for (k, c) in v.cells[idx].enumerated() { ansiGlyph(c, 5 + k * L.font, ViewerWin.lineY + r * 8) } } }
            else { text(v.line(idx), 5, ViewerWin.lineY + r * 8, fg: Pen.black) }
        }
        // Statuszeile
        fill(0, 254, W, 1, Pen.black); fill(0, 255, W, 11, Pen.grey)
        text(String(v.url.lastPathComponent.prefix(24)), 4, 256, fg: Pen.black)
        if !v.status.isEmpty { text(v.status, 220, 256, fg: Pen.red) }
        else {
            let pct = total > vis ? min(100, v.top * 100 / (total - vis)) : 100
            text(String(format: "%7d", v.top), 200, 256, fg: Pen.black)
            text("> \(min(vis, total))", 260, 256, fg: Pen.black)
            text(String(format: "/ %d", total), 330, 256, fg: Pen.black)
            text(String(format: "%3d %%", pct), 430, 256, fg: Pen.black)
        }
        for (i, b) in ViewerWin.buttons.enumerated() {
            box(496 + i * 16, 255, 16, 11, bg: Pen.grey)
            textCentered(b, 496 + i * 16, 255, 16, 11, fg: Pen.black)
        }
    }
}

struct AnsiCell { var ch: Character; var fg: Int; var bg: Int; var bold: Bool; var ul: Bool; var it: Bool }

extension Renderer {
    /// Ein Zeichen mit Hintergrund, fett (doppelt versetzt), kursiv (Scherung) und unterstrichen
    func ansiGlyph(_ c: AnsiCell, _ x: Int, _ y: Int) {
        if c.bg != 0 { fill(x, y, L.font, L.font, c.bg) }
        ctx.setFillColor(Pen.colors[c.fg])
        let code = Int(c.ch.unicodeScalars.first?.value ?? 32)
        let glyph = topaz8[code < 256 ? code : 63]
        for row in 0..<8 {
            let bits = glyph[row]
            if bits == 0 { continue }
            let shift = c.it ? (7 - row) / 4 : 0
            for col in 0..<8 where (bits >> UInt8(col)) & 1 == 1 {
                ctx.fill(CGRect(x: x + col + shift, y: y + row, width: 1, height: 1))
                if c.bold { ctx.fill(CGRect(x: x + col + shift + 1, y: y + row, width: 1, height: 1)) }
            }
        }
        if c.ul { ctx.fill(CGRect(x: x, y: y + 7, width: L.font, height: 1)) }
    }
}
