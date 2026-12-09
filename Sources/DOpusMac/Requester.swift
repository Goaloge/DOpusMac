import AppKit

/// Requester im Stil von Directory Opus 4: eigenes Fenster mit blauer Titelleiste ("DirectoryOpus Anfrage..."),
/// zentrierter Text, optionalem Eingabefeld und Buttons. Gemessen an Screenshot 0002 (Info-Requester, Button "Continue").
struct Requester {
    var title = "DirectoryOpus Anfrage..."
    var lines: [String]
    var input: String?
    var fresh = false        // Vorschlag im Eingabefeld: die erste Eingabe ersetzt ihn
    var bar: Double?          // Fortschritt Datei 0...1 (Copy/Move); mit bar2 = Gesamtfortschritt
    var bar2: Double?
    var buttons: [String]
    var result = -1
    var pressed: Int?
    var hot: Int?
    var wide = false          // Original-Anfrage: volle Breite, direkt unter der Dateiliste (Screenshot Datei-existiert-Anfrage)

    // Geometrie (logische Pixel)
    static let titleH = 10, lineH = 9, pad = 16, btnH = 12, btnPad = 18, border = 3
    var textW: Int { (lines.map { $0.count }.max() ?? 0) * L.font }
    /// Eingabe-Anfrage im Original-Stil (Screenshot Makedir): 360 breit, ein Textzeile, tanfarbenes Feld, Weiter/Abbrechen
    var bits: Int?            // Schutzbits-Requester (Screenshot Protect)
    var oldBits = 0
    var infoHead = ""         // Icon-Info-Fenster (Screenshot Icon Info)
    var infoDate = ""
    var infoLines: [String] = []
    var infoDir = false
    var ibits = 0
    var iold = 0
    var leftAlign = false     // Versions-Anfrage: Zeilen linksbündig (feste Spalten)
    var prog: Double?         // Search-Fortschritt (Screenshot des Nutzers): ein Balken 0–100 %
    var opts: [Bool]?         // Suchen-Anfrage (Screenshot Textanzeiger): Groß/Klein, Joker, ganze Worte
    var cyc: [[String]]?      // Auswahl-Anfrage (Select): zwei Umschalt-Knöpfe
    var cycI = [0, 0]
    var browseFiles = false   // Lupe wählt eine Datei statt eines Ordners
    var browse = false        // Lupe links vom Eingabefeld: Verzeichnis wählen (Current dir)
    var secret = false        // Passwortfeld: Eingabe wird nicht angezeigt
    var oldName: String?      // Umbenennen-Anfrage (Screenshot Rename): alter Name im Feld darüber
    var renameStyle: Bool { oldName != nil }
    var inputStyle: Bool { input != nil && bar == nil && !wide }
    var pad: Int { inputStyle ? 13 : Requester.btnPad }
    var btnWidths: [Int] { cyc != nil ? [83, 83] : prog != nil ? [96] : opts != nil ? [76, 76] : iconStyle ? [100, 99, 100] : protectStyle ? [97, 98, 97] : renameStyle ? buttons.map { _ in 97 } : inputStyle && buttons.count == 3 ? buttons.map { _ in 99 + (w - 360) / 30 } : inputStyle ? buttons.map { $0.count * L.font + 2 * 13 } : wide ? buttons.map { _ in 120 } : bar != nil ? [104] : buttons.map { $0.count * L.font + 2 * Requester.btnPad } }
    var w: Int {
        if wide { return L.width }
        if prog != nil { return 410 }
        if opts != nil { return 366 }
        if iconStyle { return 546 }
        if protectStyle { return 440 }
        if renameStyle { return 352 }
        if inputStyle { return cyc != nil ? 360 : max(360, textW + 20) }
        if bar != nil { return 456 }
        let inputW = (input != nil || bar != nil) ? 36 * L.font + 8 : 0
        let btnW = btnWidths.reduce(0, +) + (buttons.count - 1) * 16
        return min(L.width - 8, max(textW, inputW, btnW, 200) + 2 * Requester.pad + 2 * Requester.border)
    }
    var inputY: Int { if opts != nil { return 25 }; if renameStyle { return 46 }; if inputStyle { return 28 }; return Requester.titleH + 8 + lines.count * Requester.lineH + 6 }
    var btnY: Int {
        if wide { return 32 }
        if prog != nil { return 53 }
        if opts != nil { return 82 }
        if iconStyle { return 190 }
        if protectStyle { return 127 }
        if renameStyle { return 63 }
        if inputStyle { return 43 }
        if bar != nil { return 80 }
        return Requester.titleH + 8 + lines.count * Requester.lineH + ((input != nil || bar != nil) ? 6 + 12 : 0) + 8
    }
    var h: Int { if prog != nil { return 69 }; if opts != nil { return 98 }; if wide { return 46 }; if iconStyle { return 207 }; if protectStyle { return 147 }; if renameStyle { return 81 }; if inputStyle { return 61 }; if bar != nil { return 99 }; return btnY + Requester.btnH + 8 + Requester.border }
    var x: Int { (L.width - w) / 2 }
    var y: Int { if prog != nil { return 84 }; if opts != nil { return 70 }; if iconStyle { return 30 }; if protectStyle { return 61 }; if wide || inputStyle { return 107 }; if renameStyle { return 93 }; return max(1, (L.height - h) / 2) }
    /// x-Positionen der Buttons relativ zum Fenster
    func btnX(_ i: Int) -> Int {
        if prog != nil { return 157 }
        if cyc != nil { return i == 0 ? 12 : 265 }
        if opts != nil { return [15, 275][i] }
        if wide { return 7 + 125 * i }
        if iconStyle { return [47, 228, 407][i] }
        if protectStyle { return [11, 168, 326][i] }
        if renameStyle { return 10 + 116 * i }
        if inputStyle && buttons.count == 3 { let bw = btnWidths[0], gap = (w - 3 * bw) / 4; return gap + i * (bw + gap) }
        if inputStyle { return i == 0 ? 55 : w - 54 - btnWidths[i] }
        let ws = btnWidths, inner = w - 2 * Requester.pad - 2 * Requester.border
        let left = Requester.pad + Requester.border
        if ws.count == 1 { return left + (inner - ws[0]) / 2 }
        if i == 0 { return left }
        if i == ws.count - 1 { return left + inner - ws[i] }
        let free = inner - ws.reduce(0, +), gap = free / (ws.count - 1)
        return left + ws[0..<i].reduce(0, +) + gap * i
    }
    func buttonAt(_ px: Int, _ py: Int) -> Int? {
        for i in buttons.indices {
            let bx = x + btnX(i), by = y + btnY
            if px >= bx, px < bx + btnWidths[i], py >= by, py < by + Requester.btnH { return i }
        }
        return nil
    }
    func padFor(_ i: Int) -> Int { cyc != nil || prog != nil || opts != nil || renameStyle || protectStyle || iconStyle || (inputStyle && buttons.count == 3) ? (btnWidths[i] - buttons[i].count * L.font) / 2 : pad }
    func hotkeyButton(_ c: Character) -> Int? {
        buttons.firstIndex { $0.lowercased().first == Character(c.lowercased()) }
    }
}

extension Renderer {
    private func edge(_ x: Int, _ y: Int, _ w: Int, _ h: Int, raised: Bool) {
        let tl = raised ? Pen.white : Pen.black, br = raised ? Pen.black : Pen.white
        fill(x, y, w, h, Pen.grey)
        fill(x, y, w - 2, 1, tl); fill(x, y, 2, h - 1, tl)
        fill(x, y + h - 1, w, 1, br); fill(x + w - 2, y, 2, h, br)
    }

    /// Kopier-/Verschiebe-Requester nach datagubbe.se/dopus/ed/file_copy.png (Farben dort anders: Opus ist frei konfigurierbar).
    /// Maße (Fenster 456 x 99): Rahmen außen weiß/schwarz erhaben, 2 px blauer Rand, innen schwarz/weiß eingedrückt.
    private func drawProgress(_ r: Requester) {
        let x0 = r.x, y0 = r.y, w = r.w, h = r.h
        fill(x0, y0, w, h, Pen.blue)
        fill(x0, y0, w, 1, Pen.white); fill(x0, y0, 1, h, Pen.white)          // außen oben/links
        fill(x0 + w - 1, y0, 1, h, Pen.black); fill(x0, y0 + h - 1, w, 1, Pen.black)
        fill(x0 + 3, y0 + 10, w - 6, h - 11, Pen.grey)                          // Körper
        fill(x0 + 3, y0 + 10, w - 6, 1, Pen.black); fill(x0 + 3, y0 + 10, 1, h - 11, Pen.black)   // innen oben/links
        fill(x0 + w - 4, y0 + 10, 1, h - 11, Pen.white); fill(x0 + 4, y0 + h - 2, w - 8, 1, Pen.white)
        text(r.title, x0 + 6, y0 + 1, fg: Pen.black)
        // Tiefengadget rechts
        fill(x0 + 432, y0 + 1, 1, 9, Pen.black); fill(x0 + 433, y0 + 1, 1, 9, Pen.white)
        for (bx, by, bw, bh, c) in [(x0 + 435, y0 + 2, 9, 5, Pen.blue), (x0 + 441, y0 + 4, 11, 5, Pen.white)] {
            fill(bx, by, bw, bh, c)
            fill(bx, by, bw, 1, Pen.black); fill(bx, by + bh - 1, bw, 1, Pen.black)
            fill(bx, by, 1, bh, Pen.black); fill(bx + bw - 1, by, 1, bh, Pen.black)
        }
        // Gruppenrahmen (eingedrückt)
        func sunk(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
            fill(x, y, w, 1, Pen.black); fill(x, y, 2, h, Pen.black)
            fill(x + 2, y + h - 1, w - 2, 1, Pen.white); fill(x + w - 2, y + 1, 2, h - 1, Pen.white)
        }
        sunk(x0 + 30, y0 + 17, 396, 58)
        for (frac, by) in [(r.bar ?? 0, y0 + 22), (r.bar2 ?? 0, y0 + 49)] {
            text("0%", x0 + 43, by + 1, fg: Pen.black)
            text("100%", x0 + 383, by + 1, fg: Pen.black)
            sunk(x0 + 68, by, 304, 10)
            let fw = Int(300.0 * max(0, min(1, frac)))
            fill(x0 + 70, by + 1, fw, 8, Pen.blue)
            fill(x0 + 70 + fw, by + 1, 300 - fw, 8, Pen.grey)
        }
        for (i, ln) in r.lines.prefix(2).enumerated() {
            let tw = Renderer.textWidth(ln)
            text(ln, x0 + 228 - tw / 2, y0 + (i == 0 ? 36 : 62), fg: Pen.black)
        }
        let bx = x0 + r.btnX(0), by = y0 + r.btnY, bw = r.btnWidths[0]
        let down = r.pressed == 0 && r.hot == 0
        edge(bx, by, bw, Requester.btnH, raised: !down)
        text(r.buttons[0], bx + (bw - Renderer.textWidth(r.buttons[0])) / 2, by + 2 + (down ? 1 : 0), fg: Pen.black)
    }

    func drawRequester(_ s: AppState) {
        guard let r = s.requester else { return }
        if r.bar != nil { drawProgress(r); return }
        if let p = r.prog { drawSearchProgress(r, p); return }
        let x = r.x, y = r.y, w = r.w, h = r.h
        // Fensterrahmen blau, innen schwarze Linie, Körper grau
        fill(x, y, w, h, Pen.blue)
        fill(x + 2, y + Requester.titleH, w - 4, h - Requester.titleH - 2, Pen.black)
        fill(x + 3, y + Requester.titleH, w - 6, h - Requester.titleH - 3, Pen.grey)
        // Titelleiste: Text schwarz, Gadgets rechts (Zoom, Tiefe)
        fill(x, y + 9, w, 1, Pen.black)
        text(r.title, x + (r.iconStyle ? 29 : 4), y, fg: Pen.black)
        // ein Tiefengadget (zwei überlappende Rechtecke), links davon eine weiße Trennlinie (Screenshot DiskInfo)
        fill(x + w - 19, y, 1, 9, Pen.white)
        for (bx, by, bw, bh, c) in [(x + w - 15, y + 1, 9, 5, Pen.grey), (x + w - 11, y + 3, 9, 4, Pen.white)] {
            fill(bx, by, bw, bh, c)
            fill(bx, by, bw, 1, Pen.black); fill(bx, by + bh - 1, bw, 1, Pen.black)
            fill(bx, by, 1, bh, Pen.black); fill(bx + bw - 1, by, 1, bh, Pen.black)
        }
        // Text zentriert
        for (i, ln) in r.lines.enumerated() {
            let tw = Renderer.textWidth(ln)
            let ly = r.opts != nil ? 13 : r.renameStyle ? (i == 0 ? 16 : 38) : (r.wide || r.inputStyle ? 17 : Requester.titleH + 8) + i * Requester.lineH
            text(ln, r.leftAlign ? x + 18 : x + (w - tw) / 2, y + ly, fg: Pen.black)
        }
        drawProtect(r)
        drawSearchOpts(r)
        if r.iconStyle { drawIconInfo(r) }
        // Eingabefeld
        if let old = r.oldName {
            edge(x + 11, y + 24, 327, 12, raised: false); text(old, x + 15, y + 26, fg: Pen.black)
        }
        if let inp0 = r.input, !r.iconStyle {
            let inp = r.secret ? "" : inp0
            var fw = r.renameStyle ? 327 : r.inputStyle ? r.w - 34 : 36 * L.font + 8, fx = x + (w - fw) / 2
            let fy = y + r.inputY
            if r.cyc != nil { fx = x + 91; fw = 257 }
            if r.browse { fx += 26; fw -= 26; drawBrowse(x + 17, fy) }
            edge(fx, fy, fw, 12, raised: false)
            if r.inputStyle || r.renameStyle { fill(fx + 2, fy + 1, fw - 4, 10, Pen.tan) }
            let maxc = (fw - 8) / L.font
            let shown = inp.count >= maxc ? String(inp.suffix(maxc - 1)) : inp
            text(shown, fx + 4, fy + 2, fg: Pen.black)
            fill(fx + 4 + shown.count * L.font, fy + 2, L.font, L.font, Pen.black)
        }
        // Buttons: Hotkey (erster Buchstabe) unterstrichen
        for (i, b) in r.buttons.enumerated() {
            let bx = x + r.btnX(i), by = y + r.btnY, bw = r.btnWidths[i]
            let down = r.pressed == i && r.hot == i
            edge(bx, by, bw, Requester.btnH, raised: !down)
            let ty = by + 2 + (down ? 1 : 0)
            text(b, bx + r.padFor(i), ty, fg: Pen.black)
            fill(bx + r.padFor(i), by + 10 + (down ? 1 : 0), L.font, 1, Pen.black)
        }
        if let c = r.cyc {
            for k in 0..<2 {
                let (cx, cy, cw) = k == 0 ? (12, r.inputY, 73) : (110, r.btnY, 138)
                drawCycle(x + cx, y + cy, cw, c[k][r.cycI[k] % c[k].count])
            }
        }
    }

    /// Umschaltknopf (Cycle-Gadget): Pfeilsymbol, senkrechter Strich, aktueller Wert
    func drawCycle(_ x: Int, _ y: Int, _ w: Int, _ label: String) {
        edge(x, y, w, 12, raised: true)
        fill(x + 5, y + 3, 1, 5, Pen.black); fill(x + 5, y + 7, 3, 1, Pen.black); fill(x + 7, y + 6, 1, 3, Pen.black); fill(x + 6, y + 3, 3, 1, Pen.black)
        fill(x + 14, y + 1, 1, 10, Pen.black)
        text(label, x + 18, y + 2, fg: Pen.black)
    }
}

extension Requester {
    mutating func cyclePress(_ px: Int, _ py: Int) {
        guard let c = cyc else { return }
        let rx = px - x, ry = py - y
        for k in 0..<2 {
            let (cx, cy, cw) = k == 0 ? (12, inputY, 73) : (110, btnY, 138)
            if rx >= cx, rx < cx + cw, ry >= cy, ry < cy + 12 { cycI[k] = (cycI[k] + 1) % c[k].count }
        }
    }
}

extension Renderer {
    /// Lupen-Knopf neben dem Eingabefeld (Current dir, Print dir)
    func drawBrowse(_ bx: Int, _ by: Int) {
        box(bx, by, 24, 12, bg: Pen.grey, raised: true)
        fill(bx + 8, by + 2, 6, 1, Pen.black); fill(bx + 7, by + 3, 1, 3, Pen.black); fill(bx + 14, by + 3, 1, 3, Pen.black); fill(bx + 8, by + 6, 6, 1, Pen.black)
        fill(bx + 14, by + 7, 3, 2, Pen.black)
    }
}

extension Requester {
    /// Klick auf die Lupe: Ordner wählen und ins Feld übernehmen
    mutating func browsePress(_ px: Int, _ py: Int) {
        guard browse, input != nil, px - x >= 17, px - x < 41, py - y >= inputY, py - y < inputY + 12 else { return }
        if browseFiles {
            let p = NSOpenPanel(); p.canChooseFiles = true; p.canChooseDirectories = false; p.allowsMultipleSelection = false
            if p.runModal() == .OK, let u = p.url { input = u.path }
        } else if let s = Dialogs.state, let p = DirReq.pick(s, start: input ?? "") { input = p }
    }
}

enum Dialogs {
    static weak var view: NSView?

    /// Modal in einer eigenen Ereignisschleife; liefert den Button-Index (-1 = abgebrochen).
    static func run(_ state: AppState, _ r: Requester) -> Requester {
        state.requester = r
        state.menuOpen = nil; state.bufListLister = nil
        view?.needsDisplay = true
        while state.requester != nil {
            guard let ev = NSApp.nextEvent(matching: .any, until: .distantFuture, inMode: .default, dequeue: true) else { break }
            NSApp.sendEvent(ev)
            view?.needsDisplay = true
        }
        return lastResult
    }
    static var lastResult = Requester(lines: [], buttons: [])
    static var state: AppState?

    static func wrapLines(_ t: String) -> [String] { wrap(t, 70) }
    private static func wrap(_ text: String, _ maxc: Int = 60) -> [String] {
        var out: [String] = []
        for para in text.components(separatedBy: "\n") {
            var line = ""
            for word in para.split(separator: " ", omittingEmptySubsequences: false) {
                if !line.isEmpty && line.count + 1 + word.count > maxc { out.append(line); line = String(word) }
                else { line += (line.isEmpty ? "" : " ") + word }
            }
            out.append(line)
        }
        return out
    }

    static func info(_ title: String, _ text: String) {
        guard let s = state else { return }
        _ = run(s, Requester(lines: [title, ""] + wrap(text), buttons: ["Continue"]))
    }

    static func confirm(_ text: String) -> Bool {
        guard let s = state else { return false }
        return run(s, Requester(lines: wrap(text), buttons: ["Okay", "Cancel"])).result == 0
    }

    /// Auswahl-Requester (z. B. Replace / All / Skip / Abort); liefert den Button-Index, -1 = Esc
    static func choose(_ lines: [String], _ buttons: [String], wide: Bool = false) -> Int {
        guard let s = state else { return buttons.count - 1 }
        var r = Requester(lines: lines, buttons: buttons); r.wide = wide
        return run(s, r).result
    }

    /// Fortschritt: zeigt den Requester ohne zu blockieren, verarbeitet Ereignisse (Abort). false = abgebrochen.
    /// Mehrere Objekte: Fenster „Copy...“ mit Dateiname, zwei Balken (Datei, gesamt), „n of m items“ und Abort (Vorlage datagubbe.se/dopus/ed/file_copy.png)
    static func progress(_ title: String, _ name: String, _ i: Int, _ n: Int, _ frac: Double) -> Bool {
        guard let s = state else { return true }
        s.requester = Requester(title: title, lines: [name, "\(i + 1) of \(n) items"], bar: frac,
                                bar2: (Double(i) + frac) / Double(max(n, 1)), buttons: ["Abort"])
        view?.display()
        while let ev = NSApp.nextEvent(matching: .any, until: .distantPast, inMode: .default, dequeue: true) {
            NSApp.sendEvent(ev)
            if s.requester == nil { return false }
        }
        return s.requester != nil
    }


    /// Umbenennen-Anfrage; liefert (neuer Name, überspringen)
    static func rename(_ old: String) -> (String?, Bool) {
        guard let s = state else { return (nil, false) }
        var q = Requester(title: "Neuen Namen eingeben für", lines: ["Der Neue Name für", "ist"], input: old, buttons: ["Weiter", "überspr.", "Abbrechen"])
        q.oldName = old
        let r = run(s, q)
        return (r.result == 0 ? r.input : nil, r.result == 1)
    }

    /// Kommentar-Anfrage; (Text, übernehmen für alle, abgebrochen)
    static func comment(_ initial: String) -> (String, Bool, Bool) { askAll("Kommentar eingeben", initial) }
    static func askAll(_ prompt: String, _ initial: String) -> (String, Bool, Bool) {
        guard let s = state else { return ("", false, true) }
        let r = run(s, Requester(lines: [prompt], input: initial, buttons: ["Weiter", "Alle", "Abbrechen"]))
        return (r.input ?? "", r.result == 1, r.result != 0 && r.result != 1)
    }

    /// Search-Fortschritt: zeigt den Requester, verarbeitet Ereignisse; false = abgebrochen (Abbrechen)
    static func searchProgress(_ i: Int, _ n: Int, _ frac: Double) -> Bool {
        guard let s = state else { return true }
        var r = Requester(title: "Search...", lines: ["\(i + 1) von \(n) Einträgen"], buttons: ["Abbrechen"])
        r.prog = (Double(i) + frac) / Double(max(n, 1))
        s.requester = r
        view?.display()
        while let ev = NSApp.nextEvent(matching: .any, until: .distantPast, inMode: .default, dequeue: true) {
            NSApp.sendEvent(ev)
            if s.requester == nil { return false }
        }
        return s.requester != nil
    }

    /// Suchen-Anfrage des Textanzeigers; liefert Text und die drei Optionen
    static func search(_ initial: String, _ opts: [Bool]) -> (String, [Bool])? {
        guard let s = state else { return nil }
        let r = run(s, Requester(title: "Suchzeichenkette eingeben", lines: ["Suchzeichenkette eingeben"], input: initial, buttons: ["Weiter", "Abbrechen"], opts: opts))
        return r.result == 0 ? (r.input ?? "", r.opts ?? opts) : nil
    }
    static func ask(_ title: String, _ text: String, _ initial: String) -> String? {
        guard let s = state else { return nil }
        let r = run(s, Requester(lines: [text], input: initial, buttons: ["Weiter", "Abbrechen"]))
        return r.result == 0 ? r.input : nil
    }
}

extension AppState {
    func finishRequester(_ idx: Int) {
        guard var r = requester else { return }
        r.result = idx
        Dialogs.lastResult = r
        requester = nil
    }
}
