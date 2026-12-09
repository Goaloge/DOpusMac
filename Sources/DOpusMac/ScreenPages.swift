import AppKit

/// Bildschirm/Farben (30), Bildschirm/Modus (31), Bildschirm/Rollbalken (32) – Vorlagen: Screenshots des Nutzers.
extension Sys {
    static let colNames = ["Titelzeile", "Angewählte Disk", "Nicht angewählte Disk", "Angewähltes Verzeichnis", "Verzeichnis",
                           "Angewählte Datei", "Datei", "Pfadname", "Angewählter Pfadname", "Fußzeile", "3D Boxen", "Dialogfenster"]
    static let colDef: [(Int, Int)] = [(1, 0), (2, 7), (1, 0), (2, 3), (3, 0), (2, 1), (1, 0), (1, 0), (1, 4), (1, 0), (1, 0), (1, 0)]
    static func col(_ i: Int) -> (fg: Int, bg: Int) { (v["cf\(i)"] ?? colDef[i].0, v["cb\(i)"] ?? colDef[i].1) }

    static let modes = ["NTSC:LowRes", "NTSC:HighRes", "NTSC:HighRes Interlace", "NTSC:SuperHighRes", "NTSC:SuperHighRes Interlace",
                        "PAL:LowRes", "PAL:HighRes", "PAL:HighRes Interlace", "PAL:SuperHighRes", "PAL:SuperHighRes Interlace",
                        "Workbench:Benutzen", "Workbench:Klonen"]
    static let colorSteps = [2, 4, 8, 16, 32, 64, 128, 256]
    static func modeSize(_ i: Int) -> (Int, Int) {
        let n = modes[max(0, min(modes.count - 1, i))]
        if n.hasPrefix("Workbench") { return (640, 256) }
        let w = n.contains("SuperHighRes") ? 1280 : n.contains("HighRes") ? 640 : 320
        var h = n.hasPrefix("PAL") ? 256 : 200
        if n.hasSuffix("Interlace") { h *= 2 }
        return (w, h)
    }
}

extension Renderer {
    func cycleGadget(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ label: String) {
        box(x, y, w, h, bg: Pen.grey, raised: true)
        box(x + 4, y + 2, 9, h - 4, bg: Pen.grey, raised: true)
        fill(x + 7, y + 4, 3, 1, Pen.black); fill(x + 6, y + 5, 5, 1, Pen.black); fill(x + 7, y + 6, 3, 1, Pen.black)
        textCentered(label, x + 14, y, w - 14, h, fg: Pen.black)
    }
    func checkBox(_ x: Int, _ y: Int, _ on: Bool, bg: Int = Pen.grey) {
        box(x, y, 23, 10, bg: bg, raised: true)
        if on { for (k, dy) in [5, 6, 7, 6, 5, 4, 3, 2, 1].enumerated() { fill(x + 6 + k, y + dy, 2, 1, Pen.black) } }
    }
    func drawScreenPage(_ c: ConfigState) {
        switch c.page {
        case 29: drawArrows(c)
        case 30: drawColors()
        case 31: drawMode()
        default: drawScrollbars()
        }
    }

    // MARK: Farben
    private func drawColors() {
        let sel = Sys.v["cEl"] ?? 0
        let cur = Sys.col(sel)
        cycleGadget(253, 27, 243, 12, Sys.colNames[sel])
        text("Vordergrund", 207, 45, fg: Pen.black); text("Hintergrund", 455, 45, fg: Pen.black)
        for (bx, cp, ring) in [(208, cur.fg, Pen.yellow), (456, cur.bg, Pen.red)] {
            box(bx, 54, 86, 24, bg: Pen.grey, raised: false)
            for p in 0..<8 {
                let cx = bx + 1 + (p % 4) * 21, cy = 55 + (p / 4) * 11
                fill(cx, cy, 21, 11, p)
                if p == cp {
                    fill(cx + 3, cy + 1, 15, 1, ring); fill(cx + 3, cy + 9, 15, 1, ring)
                    fill(cx + 3, cy + 1, 1, 9, ring); fill(cx + 17, cy + 1, 1, 9, ring)
                }
            }
        }
        box(302, 44, 146, 35, bg: Pen.grey, raised: false)
        box(311, 56, 128, 11, bg: cur.bg, raised: true)
        textCentered("Beispiel", 311, 56, 128, 11, fg: cur.fg)
        box(141, 82, 497, 124, bg: Pen.grey, raised: true)
        func bar(_ i: Int, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ label: String, centered: Bool = false) {
            let c = Sys.col(i)
            fill(x, y, w, h, c.bg)
            if centered { textCentered(label, x, y, w, h, fg: c.fg) } else { text(label, x + 1, y + (h - 8) / 2, fg: c.fg) }
        }
        box(151, 90, 448, 10, bg: Sys.col(0).bg, raised: true); textCentered("Titelzeile", 151, 90, 448, 10, fg: Sys.col(0).fg)
        bar(1, 151, 100, 223, 10, "Angewählte Disk"); bar(2, 376, 100, 223, 10, "Nicht angewählte Disk")
        box(151, 110, 205, 42, bg: Pen.grey, raised: false); box(393, 110, 206, 42, bg: Pen.grey, raised: false)
        bar(3, 152, 111, 203, 8, "Angewähltes Verzeichnis"); bar(4, 152, 119, 203, 8, "Verzeichnis")
        bar(5, 152, 127, 203, 8, "Angewählte Datei"); bar(6, 152, 135, 203, 8, "Datei")
        for x in [359, 377] {
            box(x, 110, 14, 26, bg: Pen.grey, raised: false); fill(x + 2, 111, 10, 24, Pen.black)
            arrow(x, 136, 14, 8, dir: "u"); arrow(x, 144, 14, 8, dir: "d")
        }
        // Zeile A
        box(151, 153, 168, 10, bg: Pen.grey, raised: false); fill(153, 154, 108, 8, Pen.black)
        box(432, 153, 167, 10, bg: Pen.grey, raised: false); fill(434, 154, 108, 8, Pen.black)
        for (x, t) in [(359, "P"), (377, "R")] { box(x, 153, 14, 10, bg: Pen.grey); textCentered(t, x, 153, 14, 10, fg: Pen.black) }
        // Zeile B
        bar(7, 151, 164, 168, 11, "Pfadname"); bar(8, 432, 164, 167, 11, "Angewählter Pfadname")
        for (x, t) in [(359, "S"), (377, "A")] { box(x, 164, 14, 11, bg: Pen.grey); textCentered(t, x, 164, 14, 11, fg: Pen.black) }
        for y in [153, 164] {
            let h = y == 153 ? 10 : 11
            arrow(321, y, 17, h, dir: "l"); arrow(338, y, 17, h, dir: "r"); arrow(395, y, 17, h, dir: "l"); arrow(412, y, 17, h, dir: "r")
        }
        // Fußzeile + Tiny-Buttons
        bar(9, 151, 176, 337, 10, "Fußzeile", centered: true)
        for (i, t) in ["?", "D", "F", "K", "I", "Q"].enumerated() { box(491 + i * 18, 176, 18, 10, bg: Pen.grey); textCentered(t, 491 + i * 18, 176, 18, 10, fg: Pen.black) }
        box(162, 189, 210, 12, bg: Sys.col(10).bg); textCentered("3D Boxen", 162, 189, 210, 12, fg: Sys.col(10).fg)
        box(377, 189, 211, 12, bg: Sys.col(11).bg); textCentered("Dialogfenster", 377, 189, 211, 12, fg: Sys.col(11).fg)
    }

    // MARK: Modus
    private func drawMode() {
        let msel = Sys.v["modeSel", default: 11], top = Sys.v["modeTop", default: 7]
        text("Anzeigemodus...", 244, 30, fg: Pen.black)
        box(243, 38, 259, 42, bg: Pen.grey, raised: false)
        for r in 0..<5 where top + r < Sys.modes.count {
            let i = top + r, y = 40 + r * 8
            if i == msel { fill(244, y, 257, 8, Pen.red); text(Sys.modes[i], 245, y, fg: Pen.yellow) }
            else { text(Sys.modes[i], 245, y, fg: Pen.black) }
        }
        let n = Sys.modes.count
        box(502, 38, 16, 26, bg: Pen.grey, raised: false)
        let kh = max(6, 22 * 5 / n), ky = 39 + (22 - kh) * top / max(1, n - 5)
        fill(504, ky, 12, kh, Pen.black)
        arrow(502, 64, 16, 8, dir: "u"); arrow(502, 72, 16, 8, dir: "d")
        let (w, h) = Sys.modeSize(msel)
        for (label, y, key, val) in [("Breite", 89, "modeStdW", w), ("Höhe", 104, "modeStdH", h)] {
            text(label, 304 - 8 - Renderer.textWidth(label), y + 1, fg: Pen.black)
            box(304, y, 64, 11, bg: Pen.tan, raised: false)
            text(String(Sys.v[key + "V"] ?? val), 308, y + 1, fg: Pen.black)
            checkBox(386, y, Sys.v[key, default: 1] != 0, bg: Pen.tan)
            text("Standardwert", 421, y + 1, fg: Pen.black)
        }
        let cols = Sys.colorSteps[max(0, min(7, Sys.v["modeCols", default: 2]))]
        text("Farben", 304 - 8 - Renderer.textWidth("Farben"), 119, fg: Pen.black)
        box(304, 118, 38, 11, bg: Pen.grey, raised: false); text(String(cols), 307, 119, fg: Pen.black)
        box(345, 118, 172, 11, bg: Pen.grey, raised: true)
        let kx = 347 + (168 - 24) * Sys.v["modeCols", default: 2] / 7
        fill(kx, 120, 24, 7, Pen.black)
        checkBox(304, 134, Sys.v["modeHalf", default: 0] != 0)
        text("halbhoher Bildschirm", 339, 135, fg: Pen.black)
        text("Moduseigenschaften...", 244, 153, fg: Pen.black)
        box(243, 161, 275, 42, bg: Pen.grey, raised: false)
        let lines = ["Minimale Größe  : \(w) x \(h)", "Maximale Größe  : \(w) x \(h)", "Normale Größe   : \(w) x \(h)", "Max Anz. Farben : 256"]
        for (i, l) in lines.enumerated() { text(l, 245, 163 + i * 8, fg: Pen.black) }
    }

    // MARK: Rollbalken
    private func drawScrollbars() {
        for (i, x) in [235, 426].enumerated() { cycleGadget(x, 34, 95, 12, (Sys.v["sbSide\(i)", default: 1 - i]) == 1 ? "Rechts" : "Links") }
        box(185, 53, 382, 126, bg: Pen.grey, raised: false)
        for x in [357, 378] {
            box(x, 55, 19, 94, bg: Pen.grey, raised: false); fill(x + 2, 56, 15, 92, Pen.black)
            arrow(x, 150, 19, 13, dir: "u"); arrow(x, 165, 19, 13, dir: "d")
        }
    }
}

extension AppState {
    func screenPress(_ x: Int, _ y: Int) {
        guard let c = config else { return }
        func inR(_ rx: Int, _ ry: Int, _ rw: Int, _ rh: Int) -> Bool { x >= rx && x < rx + rw && y >= ry && y < ry + rh }
        switch c.page {
        case 30:
            if inR(253, 27, 243, 12) { Sys.v["cEl"] = ((Sys.v["cEl"] ?? 0) + 1) % 12 }
            let sel = Sys.v["cEl"] ?? 0
            for (bx, key) in [(209, "cf"), (457, "cb")] where inR(bx, 55, 84, 22) { Sys.v[key + String(sel)] = ((y - 55) / 11) * 4 + (x - bx) / 21 }
            let rects: [(Int, Int, Int, Int, Int)] = [(151, 90, 448, 10, 0), (151, 100, 223, 10, 1), (376, 100, 223, 10, 2), (152, 111, 203, 8, 3), (152, 119, 203, 8, 4),
                                                      (152, 127, 203, 8, 5), (152, 135, 203, 8, 6), (151, 164, 168, 11, 7), (432, 164, 167, 11, 8), (151, 176, 337, 10, 9),
                                                      (162, 189, 210, 12, 10), (377, 189, 211, 12, 11)]
            for r in rects where inR(r.0, r.1, r.2, r.3) { Sys.v["cEl"] = r.4 }
        case 31:
            let n = Sys.modes.count, top = Sys.v["modeTop", default: 7]
            if inR(243, 40, 258, 40) { let i = top + (y - 40) / 8; if i < n { Sys.v["modeSel"] = i } }
            if inR(502, 64, 16, 8) { Sys.v["modeTop"] = max(0, top - 1) }
            if inR(502, 72, 16, 8) { Sys.v["modeTop"] = min(n - 5, top + 1) }
            if inR(386, 89, 23, 10) { Sys.v["modeStdW"] = Sys.v["modeStdW", default: 1] == 0 ? 1 : 0 }
            if inR(386, 104, 23, 10) { Sys.v["modeStdH"] = Sys.v["modeStdH", default: 1] == 0 ? 1 : 0 }
            if inR(304, 118, 38, 11) { Sys.v["modeCols"] = (Sys.v["modeCols", default: 2] + 1) % 8 }
            if inR(345, 118, 172, 11) { Sys.v["modeCols"] = max(0, min(7, (x - 347) * 8 / 168)) }
            if inR(304, 134, 23, 10) { Sys.v["modeHalf"] = Sys.v["modeHalf", default: 0] == 0 ? 1 : 0 }
        case 32:
            for (i, bx) in [235, 426].enumerated() where inR(bx, 34, 95, 12) { Sys.v["sbSide\(i)"] = Sys.v["sbSide\(i)", default: 1 - i] == 1 ? 0 : 1 }
        default: arrowsPress(x, y)
        }
    }
}
