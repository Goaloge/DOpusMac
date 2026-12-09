import AppKit

/// „Sektion Hotkeys“ – globale Tastatur-Kurzbefehle (nur Liste; systemweite Tasten sind am Mac noch nicht angebunden).
struct HotkeyDef: Codable {
    var name = "Neuer Hotkey"
    var key = ""
    var lines: [FTLine] = []
    var opts = [false, false, false, false, false]
    var stack = 4000, prio = 0, pause = 2
}

enum Hotkeys {
    static var defs: [HotkeyDef] = []
    static var all: [String] { defs.map { $0.name } }
    static let optionNames = ["Mit DOpus-Startup", "Mit Shell-Startup", "Keine Anführungszeichen", "Ausgabe in eine Datei", "Ausgabe in ein Fenster"]
    static func save() { if let d = try? JSONEncoder().encode(defs) { UserDefaults.standard.set(d, forKey: "dopus.hotkeydefs") } }
    static func load() {
        if let d = UserDefaults.standard.data(forKey: "dopus.hotkeydefs"), let a = try? JSONDecoder().decode([HotkeyDef].self, from: d) { defs = a }
        else { defs = (UserDefaults.standard.stringArray(forKey: "dopus.hotkeys") ?? []).map { HotkeyDef(name: $0) } }
    }
    /// Anzeige im Feld „Tastenkürzel“: die Zeichentaste steht in Apostrophen (Screenshot: 'O'), Modifikatoren davor
    static func display(_ key: String) -> String {
        guard !key.isEmpty else { return "''" }
        var parts = key.components(separatedBy: " + ")
        parts[parts.count - 1] = "'" + parts[parts.count - 1] + "'"
        return parts.joined(separator: " + ")
    }
    /// Tastenkombination eines Ereignisses als Text („CONTROL + LALT + F“); nil ohne Zeichentaste
    static func combo(_ e: NSEvent) -> String? {
        let m = e.modifierFlags
        var parts: [String] = []
        if m.contains(.control) { parts.append("CONTROL") }
        if m.contains(.shift) { parts.append("LSHIFT") }
        if m.contains(.option) { parts.append("LALT") }
        if m.contains(.command) { parts.append("LAMIGA") }
        guard let k = e.charactersIgnoringModifiers?.uppercased(), let f = k.unicodeScalars.first, f.value >= 33, f.value < 0xF700 else { return nil }
        parts.append(k)
        return parts.joined(separator: " + ")
    }
}

extension Renderer {
    func drawHotkeys(_ c: ConfigState) {
        text("Globale Tastatur-Kurzbefehle...", 15, 26, fg: Pen.black)
        let x = FileTypes.listX, y = FileTypes.listY, w = FileTypes.listW, h = FileTypes.listH
        fill(x, y, w, h, Pen.grey)
        fill(x, y, w, 1, Pen.black); fill(x, y, 2, h, Pen.black)
        fill(x + 2, y + h - 1, w - 2, 1, Pen.white); fill(x + w - 2, y + 1, 2, h - 1, Pen.white)
        for (i, t) in c.hkDraft.enumerated() where i < 14 {
            let ry = FileTypes.rowY + i * FileTypes.rowH
            let sel = i == c.hkSel
            if sel { fill(x + 3, ry, w - 22, FileTypes.rowH, Pen.black) }
            text(t, 17, ry, fg: sel ? Pen.white : Pen.black)
        }
        box(614, 36, 14, 121, bg: Pen.grey); fill(617, 39, 8, 98, Pen.black)
        arrow(614, 141, 14, 8, dir: "u"); arrow(614, 149, 14, 8, dir: "d")
        fill(27, 165, 583, 12, Pen.grey)
        fill(27, 165, 583, 1, Pen.black); fill(27, 165, 2, 12, Pen.black)
        fill(29, 176, 581, 1, Pen.white); fill(608, 166, 2, 11, Pen.white)
        if c.hkSel >= 0, c.hkSel < c.hkDraft.count { text(c.hkDraft[c.hkSel] + (c.hkField ? "_" : ""), 33, 167, fg: Pen.black) }
        for b in Cfg.buttons(13) {
            let down = c.pressed == b.id && c.hot == b.id
            box(b.x, b.y, b.w, b.h, bg: Pen.grey, raised: !down)
            textCentered(b.label, b.x, b.y + (down ? 1 : 0), b.w, b.h, fg: Pen.black)
        }
    }
}

extension AppState {
    func hotkeysPress(_ x: Int, _ y: Int) {
        guard var c = config else { return }
        c.hkField = false
        if x >= FileTypes.listX, x < FileTypes.listX + FileTypes.listW - 16, y >= FileTypes.rowY, y < FileTypes.rowY + 14 * FileTypes.rowH {
            let i = (y - FileTypes.rowY) / FileTypes.rowH
            c.hkSel = i < c.hkDraft.count ? i : -1
            if c.hkSel >= 0 { c.hkNew = false; config = c; openHotkeyEditor(); return }
        } else if y >= 165, y < 177, x >= 27, x < 610, c.hkSel >= 0, c.hkSel < c.hkDraft.count { c.hkField = true }
        config = c
    }
    func hotkeysClick(_ id: String) {
        guard var c = config else { return }
        let i = c.hkSel, n = c.hkDraft.count
        c.hkField = false
        switch id {
        case "Neu": c.hkDefs.append(HotkeyDef()); c.hkSel = n; c.hkNew = true; config = c; openHotkeyEditor(); return
        case "Löschen": if i >= 0, i < n { c.hkDefs.remove(at: i); c.hkSel = min(i, n - 2) }
        case "Kopieren": if i >= 0, i < n { c.hkDefs.insert(c.hkDefs[i], at: i + 1); c.hkSel = i + 1 }
        case "Tauschen": if i >= 0, i + 1 < n { c.hkDefs.swapAt(i, i + 1); c.hkSel = i + 1 }
        case "Weiter": Hotkeys.defs = c.hkDefs; c.page = 0
        case "Abbrechen": c.page = 0
        default: break
        }
        config = c
    }
}
