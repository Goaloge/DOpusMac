import AppKit

/// Bekannte Dateitypen (ConfigOpus „Sektion Dateitypen“). Mac-Vorgabe statt LHA/ARC/ZOO.
enum FileTypes {
    static var all: [(name: String, id: String)] = defaults
    static let defaults: [(name: String, id: String)] = [("ZIP archive", "ZIP"), ("TAR archive", "TAR"), ("DMG image", "DMG"), ("Icon", "ICON"), ("Default", "DEFAULT")]
    static func save() { UserDefaults.standard.set(all.map { [$0.name, $0.id] }, forKey: "dopus.filetypes") }
    static func load() {
        guard let d = UserDefaults.standard.array(forKey: "dopus.filetypes") as? [[String]], !d.isEmpty else { return }
        all = d.compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil }
    }
    // Geometrie (Screenshot des Nutzers, ConfigOpus 4.14h)
    static let listX = 13, listY = 36, listW = 615, listH = 121, rowY = 37, rowH = 8
}

extension Renderer {
    func drawFileTypes(_ c: ConfigState) {
        text("Bekannte Dateitypen...", 15, 26, fg: Pen.black)
        let x = FileTypes.listX, y = FileTypes.listY, w = FileTypes.listW, h = FileTypes.listH
        fill(x, y, w, h, Pen.grey)
        fill(x, y, w, 1, Pen.black); fill(x, y, 2, h, Pen.black)
        fill(x + 2, y + h - 1, w - 2, 1, Pen.white); fill(x + w - 2, y + 1, 2, h - 1, Pen.white)
        for (i, t) in c.ftDraft.enumerated() where i < 14 {
            let ry = FileTypes.rowY + i * FileTypes.rowH
            let sel = i == c.ftSel
            if sel { fill(x + 3, ry, w - 22, FileTypes.rowH, Pen.black) }
            text(t.name, 17, ry, fg: sel ? Pen.white : Pen.black)
            text(t.id, 417, ry, fg: sel ? Pen.white : Pen.black)
        }
        box(614, 36, 14, 121, bg: Pen.grey); fill(617, 39, 8, 98, Pen.black)
        arrow(614, 141, 14, 8, dir: "u"); arrow(614, 149, 14, 8, dir: "d")
        fill(27, 165, 583, 12, Pen.grey)
        fill(27, 165, 583, 1, Pen.black); fill(27, 165, 2, 12, Pen.black)
        fill(29, 176, 581, 1, Pen.white); fill(608, 166, 2, 11, Pen.white)
        if c.ftSel < c.ftDraft.count { text(c.ftDraft[c.ftSel].name + (c.ftField ? "_" : ""), 33, 167, fg: Pen.black) }
        for b in Cfg.buttons(12) {
            let down = c.pressed == b.id && c.hot == b.id
            box(b.x, b.y, b.w, b.h, bg: Pen.grey, raised: !down)
            textCentered(b.label, b.x, b.y + (down ? 1 : 0), b.w, b.h, fg: Pen.black)
        }
    }
}

extension AppState {
    func fileTypesPress(_ x: Int, _ y: Int) {
        guard var c = config else { return }
        c.ftField = false
        if x >= FileTypes.listX, x < FileTypes.listX + FileTypes.listW - 16, y >= FileTypes.rowY, y < FileTypes.rowY + 14 * FileTypes.rowH {
            let i = (y - FileTypes.rowY) / FileTypes.rowH
            if i < c.ftDraft.count { c.ftSel = i; config = c; openClassEditor(); return }
        } else if y >= 165, y < 177, x >= 27, x < 610, c.ftSel < c.ftDraft.count { c.ftField = true }
        config = c
    }
    func fileTypesClick(_ id: String) {
        guard var c = config else { return }
        let i = c.ftSel, n = c.ftDraft.count
        c.ftField = false
        switch id {
        case "Neu": c.ftDraft.append(("Neuer Typ", "NEU")); c.ftSel = n
        case "Löschen": if i < n { c.ftDraft.remove(at: i); c.ftSel = max(0, min(i, n - 2)) }
        case "Tauschen": if i + 1 < n { c.ftDraft.swapAt(i, i + 1); c.ftSel = i + 1 }
        case "Weiter": FileTypes.all = c.ftDraft; c.page = 0
        case "Abbrechen": c.page = 0
        default: break
        }
        config = c
    }
}
