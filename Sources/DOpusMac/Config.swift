import AppKit

/// Konfigurationsprogramm "ConfigOpus" (eigener Bildschirm). Aufbau nach Screenshots 0006 (Hauptsektion)
/// und 0018 (Bildschirm/Schriftart), Maße in logischen Pixeln (SPEC.md Abschnitt 24).
struct ConfigState {
    var page = 0                 // 0 Hauptsektion, 1 Bildschirm/Schriftart
    var element = 0              // gewähltes Bildschirm-Element
    var pressed: String?
    var hot: String?
    var pen = 1                  // gewählter Pen in der Palette
    var drag: Int?               // Regler (0 R, 1 G, 2 B) beim Ziehen
    var backup: [UInt16] = Pen.rgb4
    var backupOpts: [Bool] = Options.flags
    var field = ""                // Textfeld der Knopfbank-Seite
    var backupBank = DefaultBank.snapshot()
    // Knopf-Funktionseditor (Seite 5)
    var edSlot = 0, edRMB = false
    var edName = "", edCmd = ""
    var edFg = 6, edBg = 3
    var edField = 0              // 0 keins, 1 Name, 2 Befehl
    var edOpts = [false, false, false, false, false]
    var edLines: [FTLine] = []
    var edLine = -1, edKey = "", edRec = false
    var edNum = [4000, 0, 2]
    // Sektion Laufwerke (Seite 6)
    var drvNames: [String] = [], drvPaths: [String] = [], drvSel = 0, drvField = 0
    var menuCol = -1, menuRow = -1     // Sektion Menüs (Seite 7)
    var menuDraft: [MenuDef] = Menus.all
    var menuField = false
    var ftDraft: [(name: String, id: String)] = FileTypes.all
    var ftSel = 0, ftField = false
    var clsDraft: [String: FTEvent] = [:]
    var mchName = "", mchID = "", mchOldID = "", mchLines: [FTLine] = [], mchLine = -1, mchField = 0
    var hexName = "", hexData = Data(), hexTop = 0, hexDec = true
    var clsEvt = 1, clsTop = 0, clsLine = -1, clsField = 0
    var hkDefs: [HotkeyDef] = Hotkeys.defs
    var hkDraft: [String] {
        get { hkDefs.map { $0.name } }
        set { for (i, n) in newValue.enumerated() where i < hkDefs.count { hkDefs[i].name = n } }
    }
    var hkNew = false, hkEd = HotkeyDef(), hkEdIdx = 0, hkEdLine = -1, hkEdField = 0, hkRec = false
    var hkSel = -1, hkField = false
    var sysField = ""
    var sysRec = false
    var fmtSide = 0, fmtSel = 0, fmtField = 0
    var fmtBackup = Fmt.snapshot()
    var sysBackup: ([String: Int], [String: String]) = (Sys.v, Sys.s)
}

/// Schalter der Seite „Aussehen“ (Reihenfolge wie im Original, Vorgaben nach Screenshot 0019).
enum Options {
    static let labels = ["Kleine Knöpfe unten rechts", "Rollbalken für Knopfbänke", "OS2.0-Rahmen, wenn auf eigenem Bildschirm",
                         "Statustext in Titelzeile anzeigen", "Verschiebbare Dialogfenster",
                         "Eselsohren für Knöpfe mit RMB Funktion", "OS2.0-Rollbalken"]
    static let defaults = [true, false, true, false, true, true, false]
    static var flags = defaults
    static var tinyButtons: Bool { flags[0] }
    static var statusInTitle: Bool { flags[3] }
    static var dogEars: Bool { flags[5] }
    static func save() { UserDefaults.standard.set(flags, forKey: "dopus.options") }
    static func load() {
        if let a = UserDefaults.standard.array(forKey: "dopus.options") as? [Bool], a.count == defaults.count { flags = a }
    }
}

enum Cfg {
    struct Btn { let label: String; let id: String; let x: Int, y: Int, w: Int, h: Int }
    static let pageName = ["", "Schriftart", "Palette", "Aussehen"]
    static let bx = 12, bw = 112, bh = 12, pitch = 14, firstY = 26
    static let elements = ["Fußzeile (Uhr/RAM)", "Knöpfe", "Menüs", "Disknamen", "Verzeichnisfenster",
                           "Allgemein (8 pt)", "Wenn Knopfleiste", "Pfadfelder"]
    static let previewLines = ["abcdefghijklmnopqrstuvwxyz0123456789;:<=>?@abcdefghijklmno",
                               "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789;:<=>?@abcdefghijklmno"]

    // Knopfbank-Editor (Seite 4, Referenz datagubbe.se buttons_all.png): Raster ab x=42, 80 x 10
    static let gridX = 42, lmbY = 26, rmbY = 100, bankW = 80, bankH = 10
    static let bankRow1 = ["Nächste Bank", "Neue Bank", "Kopiere Bank", "Tausche Bank", "Lösche Bank"]
    static let bankRow2 = ["Kopieren", "Vertauschen", "Löschen", "Weiter", "Abbrechen"]
    static let bankX = [29, 149, 268, 388, 508]

    static func buttons(_ page: Int) -> [Btn] {
        var out: [Btn] = []
        if page == 14 || (page >= 21 && page < 29) {
            for (i, l) in ["Kopieren", "Datumsformat", "Löschen", "Dialogfenster", "Handhabung", "Piktogramme", "List-Format", "Refresh"].enumerated() {
                out.append(Btn(label: l, id: l, x: 14, y: 26 + i * 14, w: 110, h: 12)) }
            out.append(Btn(label: "Weiter", id: "Weiter", x: 14, y: 181, w: 110, h: 12))
            out.append(Btn(label: "Abbrechen", id: "Abbrechen", x: 14, y: 195, w: 110, h: 12))
            return out
        }
        if page == 13 {
            for (i, l) in ["Neu", "Löschen", "Kopieren"].enumerated() { out.append(Btn(label: l, id: l, x: [27, 267, 507][i], y: 180, w: 104, h: 12)) }
            for (i, l) in ["Weiter", "Tauschen", "Abbrechen"].enumerated() { out.append(Btn(label: l, id: l, x: [27, 267, 507][i], y: 194, w: 104, h: 12)) }
            return out
        }
        if page == 12 {
            for (i, l) in ["Neu", "Tauschen", "Löschen"].enumerated() { out.append(Btn(label: l, id: l, x: [27, 267, 505][i], y: 180, w: 104, h: 12)) }
            out.append(Btn(label: "Weiter", id: "Weiter", x: 27, y: 194, w: 104, h: 12))
            out.append(Btn(label: "Abbrechen", id: "Abbrechen", x: 505, y: 194, w: 104, h: 12))
            return out
        }
        if (page >= 8 && page <= 10) || (page >= 15 && page < 29) {
            for (i, l) in Sys.left.enumerated() { out.append(Btn(label: l, id: l, x: 14, y: 26 + i * 14, w: 110, h: 12)) }
            out.append(Btn(label: "Weiter", id: "Weiter", x: 14, y: 181, w: 110, h: 12))
            out.append(Btn(label: "Abbrechen", id: "Abbrechen", x: 14, y: 195, w: 110, h: 12))
            return out
        }
        if page == 7 {
            for (i, l) in ["Kopiere Menü", "Tausche Menü", "Lösche Menü", "Sortieren", "Einfügen"].enumerated() { out.append(Btn(label: l, id: l, x: bankX[i], y: 180, w: 104, h: 12)) }
            for (i, l) in bankRow2.enumerated() { out.append(Btn(label: l, id: l, x: bankX[i], y: 194, w: 104, h: 12)) }
            return out
        }
        if page == 6 {
            for (i, l) in ["Alle Geräte", "Kopiere Bank", "Tausche Bank", "Lösche Bank", "Sortieren"].enumerated() { out.append(Btn(label: l, id: l, x: bankX[i], y: 180, w: 104, h: 12)) }
            for (i, l) in bankRow2.enumerated() { out.append(Btn(label: l, id: l, x: bankX[i], y: 194, w: 104, h: 12)) }
            return out
        }
        if page == 5 {
            out.append(Btn(label: "Neue Zeile", id: "Neue Zeile", x: 23, y: 91, w: 104, h: 12))
            for (i, l) in ["Kopieren", "Tauschen", "Löschen"].enumerated() { out.append(Btn(label: l, id: l, x: 23, y: 104 + i * 13, w: 104, h: 12)) }
            out.append(Btn(label: "Aufnehmen", id: "Aufnehmen", x: 511, y: 76, w: 102, h: 12))
            out.append(Btn(label: "Weiter", id: "Weiter", x: 26, y: 195, w: 104, h: 12))
            out.append(Btn(label: "Abbrechen", id: "Abbrechen", x: 508, y: 195, w: 104, h: 12))
            return out
        }
        if page == 35 {
            out.append(Btn(label: "Weiter", id: "Weiter", x: 26, y: 195, w: 104, h: 12))
            out.append(Btn(label: "Abbrechen", id: "Abbrechen", x: 508, y: 195, w: 104, h: 12))
            return out
        }
        if page == 34 {
            out.append(Btn(label: "Weiter", id: "Weiter", x: 26, y: 195, w: 104, h: 12))
            out.append(Btn(label: "Abbrechen", id: "Abbrechen", x: 506, y: 195, w: 104, h: 12))
            return out
        }
        if page == 33 {
            out.append(Btn(label: "Weiter", id: "Weiter", x: 28, y: 194, w: 104, h: 12))
            out.append(Btn(label: "Abbrechen", id: "Abbrechen", x: 506, y: 194, w: 104, h: 12))
            return out
        }
        if page == 4 {
            for (i, l) in bankRow1.enumerated() { out.append(Btn(label: l, id: l, x: bankX[i], y: 180, w: 104, h: 12)) }
            for (i, l) in bankRow2.enumerated() { out.append(Btn(label: l, id: l, x: bankX[i], y: 194, w: 104, h: 12)) }
            return out
        }
        let top = page == 0 ? ["Knöpfe", "Laufwerke", "Dateitypen", "Hotkeys", "Menüs", "Funktion", "Bildschirm", "System"]
                            : ["Pfeile", "Farben", "Schriftart", "Aussehen", "Palette", "Modus", "Rollbalken"]
        for (i, t) in top.enumerated() { out.append(Btn(label: t, id: t, x: bx, y: firstY + i * pitch, w: bw, h: bh)) }
        if page == 0 { out.append(Btn(label: "Enhanced", id: "Enhanced", x: bx, y: firstY + top.count * pitch, w: bw, h: bh)) }
        let bottom = page == 0 ? ["Speichern", "Weiter", "Abbrechen"] : ["Weiter", "Abbrechen"]
        for (i, t) in bottom.enumerated() {
            out.append(Btn(label: t, id: t, x: bx, y: 195 - (bottom.count - 1 - i) * 14, w: bw, h: bh))
        }
        return out
    }
    static func buttonAt(_ page: Int, _ x: Int, _ y: Int) -> String? {
        buttons(page).first { x >= $0.x && x < $0.x + $0.w && y >= $0.y && y < $0.y + $0.h }?.id
    }
    // Seite Palette (Screenshot 0020)
    static let swX = 256, swY = 55, swW = 38, swH = 14
    static let stripX = 299, stripW = 224, cellW = 28
    static let sliderY = [73, 87, 101], trackX = 299, trackW = 224, trackH = 12
    static let presets = ["Zurücksetzen", "Directory Opus-Standard", "Workbench-Standard"]
    static let presetX = 256, presetY = 115, presetW = 250, presetH = 58
    static func comp(_ pen: Int, _ ch: Int) -> Int { Int(Pen.rgb4[pen] >> UInt16(8 - 4 * ch)) & 15 }
    static func value(at x: Int) -> Int { max(0, min(15, (x - trackX - 4) * 16 / (trackW - 8))) }

    // Seite Aussehen (Screenshot 0019): Schalter ab y=68, Raster 13
    static let optX = 162, optW = 24, optH = 11, optY0 = 68, optPitch = 13, optTextX = 196
    static func optionAt(_ x: Int, _ y: Int) -> Int? {
        guard x >= optX, y >= optY0 else { return nil }
        let i = (y - optY0) / optPitch
        guard i < Options.labels.count, (y - optY0) % optPitch < optH else { return nil }
        return x < optTextX + Options.labels[i].count * 8 ? i : nil
    }

    static let listX = 149, listY = 39, listW = 178, listH = 66
    static func elementAt(_ x: Int, _ y: Int) -> Int? {
        guard x >= listX + 2, x < listX + listW - 2, y >= listY + 1 else { return nil }
        let r = (y - listY - 1) / 8
        return r < elements.count ? r : nil
    }
}

extension Renderer {
    private func sunk(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        fill(x, y, w, 1, Pen.black); fill(x, y, 2, h, Pen.black)
        fill(x + 2, y + h - 1, w - 2, 1, Pen.white); fill(x + w - 2, y + 1, 2, h - 1, Pen.white)
    }

    private func vslider(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        let ah = 8, th = h - 2 * ah
        box(x, y, w, th, bg: Pen.grey)
        fill(x + 4, y + 2, w - 9, th - 4, Pen.black)
        arrow(x, y + th, w, ah, dir: "u")
        arrow(x, y + th + ah, w, ah, dir: "d")
    }

    private func list(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ items: [String], selected: Int?) {
        box(x, y, w, h, bg: Pen.grey)
        clipped(x + 2, y + 1, w - 4, h - 2) {
            for (i, it) in items.enumerated() {
                let ry = y + 1 + i * 8
                if i == selected { fill(x + 2, ry, w - 4, 8, Pen.red) }
                text(it, x + 4, ry, fg: i == selected ? Pen.yellow : Pen.black)
            }
        }
    }

    func drawConfig(_ s: AppState) {
        guard let c = s.config else { return }
        fill(0, 0, L.width, L.height, Pen.grey)
        // Bildschirmleiste
        fill(0, 0, L.width, 10, Pen.white); fill(0, 10, L.width, 1, Pen.black); fill(0, 11, L.width, 1, Pen.white)
        text("ConfigOpus 4.14h", 7, 1, fg: Pen.black)
        // Fenster 640 x 198 ab Zeile 12
        let y0 = 12, w = L.width, h = 198
        fill(0, y0, w, h, Pen.blue)
        fill(0, y0, w, 1, Pen.white); fill(0, y0, 1, h, Pen.white)
        fill(w - 1, y0, 1, h, Pen.black); fill(0, y0 + h - 1, w, 1, Pen.black)
        fill(3, y0 + 9, w - 6, h - 10, Pen.grey)
        fill(3, y0 + 9, w - 6, 1, Pen.black); fill(3, y0 + 9, 1, h - 10, Pen.black)
        fill(w - 4, y0 + 9, 1, h - 10, Pen.white); fill(4, y0 + h - 2, w - 8, 1, Pen.white)
        text(["Konfigurations-Hauptsektion", "Bildschirm/Schriftart", "Bildschirm/Palette", "Bildschirm/Aussehen", "Knopf-Bank Nummer 1", "Knopf-Funktionseditor", "Sektion Laufwerke", "Sektion Menüs", "System/Verzeichnisse", "System/Uhren", "System/Bilder,Sounds", "Sektion Bildschirm", "Sektion Dateitypen", "Sektion Hotkeys", "Sektion Funktion", "System/AmigaDOS", "System/DOpus-Hotkey", "System/Piktogramme", "System/Module", "System/Muster", "System/Startwerte", "Funktion/Kopieren", "Funktion/Löschen", "Funktion/List-Format", "Funktion/Datumsformat", "Funktion/Dialogfenster", "Funktion/Handhabung", "Funktion/Piktogramme", "Funktion/Refresh", "Bildschirm/Pfeile", "Bildschirm/Farben", "Bildschirm/Modus", "Bildschirm/Rollbalken", "Klasse des Dateityps : " + c.classTitle, "Dateiklassen Editor", "Hotkey-Funktionseditor"][c.page], 6, y0, fg: Pen.black)
        fill(w - 24, y0, 1, 9, Pen.black); fill(w - 23, y0, 1, 9, Pen.white)
        for (bx, by, bw, bh, col) in [(w - 21, y0 + 1, 9, 5, Pen.blue), (w - 15, y0 + 3, 11, 5, Pen.white)] {
            fill(bx, by, bw, bh, col)
            fill(bx, by, bw, 1, Pen.black); fill(bx, by + bh - 1, bw, 1, Pen.black)
            fill(bx, by, 1, bh, Pen.black); fill(bx + bw - 1, by, 1, bh, Pen.black)
        }
        // Buttons
        for b in Cfg.buttons(c.page) {
            if c.page >= 4 && c.page != 11 && c.page != 14 && c.page < 21 && c.page < 29 { break }
            let down = (c.pressed == b.id && c.hot == b.id) || (c.page > 0 && c.page < 4 && b.id == Cfg.pageName[c.page]) || (c.page >= 29 && c.page <= 32 && b.id == ["Pfeile", "Farben", "Modus", "Rollbalken"][c.page - 29])
            box(b.x, b.y, b.w, b.h, bg: Pen.grey, raised: !down)
            textCentered(b.label, b.x, b.y + (down ? 1 : 0), b.w, b.h, fg: Pen.black)
        }
        if c.page == 35 { drawHotkeyEditor(c); return }
        if c.page == 34 { drawMatchEditor(c); return }
        if c.page == 33 { drawClassEditor(c); return }
        if c.page >= 29 { drawScreenPage(c); return }
        if c.page == 4 { drawBankEditor(c); return }
        if c.page == 5 { drawButtonEditor(c); return }
        if c.page == 6 { drawDriveEditor(c); return }
        if c.page == 7 { drawMenuEditor(c); return }
        if c.page == 23 { drawFormat(c); return }
        if (c.page >= 8 && c.page <= 10) || c.page >= 15 { drawSystem(c); return }
        if c.page == 12 { drawFileTypes(c); return }
        if c.page == 13 { drawHotkeys(c); return }
        if c.page == 2 { drawPalette(c); return }
        if c.page == 3 { drawOptions(); return }
        guard c.page == 1 else { return }
        // Seite Bildschirm/Schriftart
        text("Bildschirm-Element...", 151, 30, fg: Pen.black)
        text("Schriftart...", 366, 30, fg: Pen.black)
        text("Größe", 573, 30, fg: Pen.black)
        list(Cfg.listX, Cfg.listY, Cfg.listW, Cfg.listH, Cfg.elements, selected: c.element)
        vslider(Cfg.listX + Cfg.listW + 2, Cfg.listY, 17, Cfg.listH)
        list(364, 39, 180, 66, ["topaz"], selected: 0)
        vslider(546, 39, 17, 66)
        list(573, 39, 35, 54, ["8"], selected: 0)
        vslider(608, 39, 16, 54)
        sunk(573, 93, 51, 12)
        text("8", 577, 95, fg: Pen.black)
        // Vorschau (eingedrückt)
        sunk(150, 115, 473, 77)
        clipped(152, 116, 469, 75) {
            for i in 0..<9 { text(Cfg.previewLines[i % 2], 154, 117 + i * 8, fg: Pen.black) }
        }
    }
}

extension Renderer {
    func drawBankEditor(_ c: ConfigState) {
        for r in 0..<L.rows {
            for col in 0..<7 {
                let b = DefaultBank.button(r * 7 + col)
                let x = Cfg.gridX + col * Cfg.bankW
                let y = Cfg.lmbY + r * Cfg.bankH
                box(x, y, Cfg.bankW, Cfg.bankH, bg: b.name.isEmpty ? Pen.grey : b.bg)
                if !b.name.isEmpty { textCentered(b.name, x, y, Cfg.bankW, Cfg.bankH, fg: b.fg) }
                let ry = Cfg.rmbY + r * Cfg.bankH
                box(x, ry, Cfg.bankW, Cfg.bankH, bg: Pen.grey)
                if !b.rmbName.isEmpty { textCentered(b.rmbName, x, ry, Cfg.bankW, Cfg.bankH, fg: Pen.black) }
            }
        }
        text("Linke Maustaste", Cfg.gridX, 88, fg: Pen.black)
        for r in 0..<4 { fill(Cfg.gridX + 15 * 8 + 14 - r, 88 + 1 + r * 1 + 1, 1 + 2 * r, 1, Pen.black) }      // ▲
        text("Rechte Maustaste", Cfg.gridX + 7 * Cfg.bankW - 17 * 8, 92, fg: Pen.black)
        for r in 0..<4 { fill(Cfg.gridX + 7 * Cfg.bankW - 17 * 8 - 14 + r, 92 + 1 + r, 7 - 2 * r, 1, Pen.black) }   // ▼
        // Textfeld (eingedrückt)
        fill(28, 165, 586, 12, Pen.grey)
        fill(28, 165, 586, 1, Pen.black); fill(28, 165, 2, 12, Pen.black)
        fill(30, 176, 584, 1, Pen.white); fill(612, 166, 2, 11, Pen.white)
        text(c.field, 33, 167, fg: Pen.black)
        for b in Cfg.buttons(4) {
            let down = c.pressed == b.id && c.hot == b.id
            box(b.x, b.y, b.w, b.h, bg: Pen.grey, raised: !down)
            textCentered(b.label, b.x, b.y + (down ? 1 : 0), b.w, b.h, fg: Pen.black)
            if b.id == "Nächste Bank" || b.id == "Neue Bank", Options.dogEars {
                let x0 = b.x + b.w - 8, y0 = b.y + 1
                for r in 0..<4 {
                    fill(x0, y0 + r, 1, 1, Pen.black); fill(x0 + 1, y0 + r, r + 1, 1, Pen.white); fill(x0 + 2 + r, y0 + r, 1, 1, Pen.black)
                }
                fill(x0, y0 + 4, 5, 1, Pen.black)
            }
        }
    }

    func drawOptions() {
        for (i, label) in Options.labels.enumerated() {
            let y = Cfg.optY0 + i * Cfg.optPitch
            box(Cfg.optX, y, Cfg.optW, Cfg.optH, bg: Pen.grey)
            if Options.flags[i] {
                for (k, dy) in [5, 6, 7, 6, 5, 4, 3, 2, 1, 0].enumerated() { fill(Cfg.optX + 6 + k, y + 1 + dy, 2, 1, Pen.black) }
            }
            text(label, Cfg.optTextX, y + 2, fg: Pen.black)
        }
    }

    func drawPalette(_ c: ConfigState) {
        let pen = c.pen
        sunk2(Cfg.swX, Cfg.swY, Cfg.swW, Cfg.swH, fillPen: pen)
        box(Cfg.stripX, Cfg.swY, Cfg.stripW, Cfg.swH, bg: Pen.grey)
        for p in 0..<8 {
            let cx = Cfg.stripX + 2 + p * Cfg.cellW, cw = Cfg.cellW - (p == 7 ? 4 : 0)
            fill(cx + 2, Cfg.swY + 2, cw - 4, Cfg.swH - 4, p)
            if p == pen {                                   // Auswahlring: schwarz außen, gelb innen
                fill(cx, Cfg.swY + 1, cw, Cfg.swH - 2, Pen.black)
                fill(cx + 2, Cfg.swY + 2, cw - 4, Cfg.swH - 4, Pen.yellow)
                fill(cx + 4, Cfg.swY + 3, cw - 8, Cfg.swH - 6, p)
            }
        }
        for (i, name) in ["Rot", "Grün", "Blau"].enumerated() {
            let y = Cfg.sliderY[i]
            text(name, 248 - Renderer.textWidth(name), y + 2, fg: Pen.black)
            fill(248 - Renderer.textWidth(name), y + 10, 8, 1, Pen.black)      // Hotkey unterstrichen
            sunk2(Cfg.swX, y, Cfg.swW, Cfg.trackH, fillPen: Pen.grey)
            let v = String(Cfg.comp(pen, i))
            text(v, Cfg.swX + Cfg.swW - 4 - Renderer.textWidth(v), y + 2, fg: Pen.black)
            box(Cfg.trackX, y, Cfg.trackW, Cfg.trackH, bg: Pen.grey)
            let kx = Cfg.trackX + 4 + Cfg.comp(pen, i) * (Cfg.trackW - 8 - 6) / 15
            fill(kx, y + 2, 6, Cfg.trackH - 4, Pen.black)
        }
        text("Vorgaben..", 168, 116, fg: Pen.black)
        box(Cfg.presetX, Cfg.presetY, Cfg.presetW, Cfg.presetH, bg: Pen.grey)
        for (i, n) in Cfg.presets.enumerated() { text(n, Cfg.presetX + 4, Cfg.presetY + 1 + i * 8, fg: Pen.black) }
        let sx = Cfg.presetX + Cfg.presetW + 2
        box(sx, Cfg.presetY, 16, Cfg.presetH - 16, bg: Pen.grey)
        fill(sx + 4, Cfg.presetY + 2, 7, Cfg.presetH - 20, Pen.black)
        arrow(sx, Cfg.presetY + Cfg.presetH - 16, 16, 8, dir: "u")
        arrow(sx, Cfg.presetY + Cfg.presetH - 8, 16, 8, dir: "d")
    }

    private func sunk2(_ x: Int, _ y: Int, _ w: Int, _ h: Int, fillPen: Int) {
        fill(x, y, w, h, fillPen)
        fill(x, y, w, 1, Pen.black); fill(x, y, 2, h, Pen.black)
        fill(x + 2, y + h - 1, w - 2, 1, Pen.white); fill(x + w - 2, y + 1, 2, h - 1, Pen.white)
    }
}

extension AppState {
    /// Mausdruck/-zug auf der Palettenseite
    func configPress(_ x: Int, _ y: Int, drag: Bool = false) {
        if let c = config, c.page == 3, !drag, let i = Cfg.optionAt(x, y) { Options.flags[i].toggle(); return }
        if let c = config, c.page == 4, !drag, x >= Cfg.gridX, x < Cfg.gridX + 7 * Cfg.bankW {
            let col = (x - Cfg.gridX) / Cfg.bankW
            for (base, rmb) in [(Cfg.lmbY, false), (Cfg.rmbY, true)] where y >= base && y < base + 6 * Cfg.bankH {
                openButtonEditor(slot: (y - base) / Cfg.bankH * 7 + col, rmb: rmb)
            }
            _ = c
            return
        }
        if let c = config, c.page == 13, !drag { hotkeysPress(x, y); _ = c; return }
        if let c = config, c.page == 12, !drag { fileTypesPress(x, y); _ = c; return }
        if let c = config, c.page == 35, !drag { hotkeyEdPress(x, y); _ = c; return }
        if let c = config, c.page == 34, !drag { matchPress(x, y); _ = c; return }
        if let c = config, c.page == 33, !drag { classPress(x, y); _ = c; return }
        if let c = config, c.page >= 29, !drag { screenPress(x, y); _ = c; return }
        if let c = config, c.page == 23, !drag { formatPress(x, y); _ = c; return }
        if let c = config, (c.page >= 8 && c.page <= 10) || c.page >= 15, !drag { sysPress(x, y); _ = c; return }
        if var c = config, c.page == 7, !drag {
            let oc = c.menuCol, orow = c.menuRow
            c.menuCol = -1; c.menuRow = -1; c.menuField = false
            if x >= 14, (x - 14) % 121 < 116, (x - 14) / 121 < c.menuDraft.count {
                let col = (x - 14) / 121
                if y >= 29, y < 39 { c.menuCol = col }
                else if y >= 42, y < 156 {
                    let r = (y - 43) / 8
                    c.menuCol = col; c.menuRow = r < c.menuDraft[col].items.count ? r : -1
                }
            }
            if y >= 165, y < 177, x >= 29, x < 614, oc >= 0 { c.menuCol = oc; c.menuRow = orow; c.menuField = true }
            config = c
            return
        }
        if var c = config, c.page == 6, !drag {
            if x >= 80, y >= 25, y < 85 {
                let col = (x - 80) / 101, i = col * 6 + (y - 25) / 10
                if col < 5, (x - 80) % 101 < 80 {
                    if i >= c.drvNames.count, i < 30 { c.drvNames.append("NEU:"); c.drvPaths.append(NSHomeDirectory()); c.drvSel = c.drvNames.count - 1 }
                    else if i < c.drvNames.count { c.drvSel = i }
                    c.drvField = 0; config = c; return
                }
            }
            c.drvField = 0
            if x >= 249, x < 395, y >= 123, y < 134 { c.drvField = 1 }
            if x >= 185, x < 490, y >= 136, y < 148 { c.drvField = 2 }
            config = c
            return
        }
        if var c = config, c.page == 5, !drag {
            c.edField = 0
            let inRect = { (rx: Int, ry: Int, rw: Int, rh: Int) in x >= rx && x < rx + rw && y >= ry && y < ry + rh }
            c.edRec = false
            if inRect(190, 63, 298, 12) { c.edField = 1 }
            else if inRect(287, 134, 294, 13), c.edLine >= 0 { c.edField = 3 }
            else if inRect(131, 91, 466, 41) { let i = (y - 92) / 8; if i < c.edLines.count { c.edLine = i } }
            else if inRect(528, 150, 84, 12) { c.edField = 4 } else if inRect(528, 164, 84, 12) { c.edField = 5 } else if inRect(528, 178, 84, 12) { c.edField = 6 }
            else if !c.edRMB {
                for p in 0..<8 {
                    if inRect(154 + (p % 4) * 21, 38 + (p / 4) * 10, 21, 10) { c.edFg = p }
                    if inRect(404 + (p % 4) * 21, 38 + (p / 4) * 10, 21, 10) { c.edBg = p }
                }
            }
            if inRect(132, 151, 230, 41) { let i = (y - 152) / 8; if i >= 0, i < 5 { c.edOpts[i].toggle() } }
            config = c
            return
        }
        guard var c = config, c.page == 2 else { return }
        if !drag {
            if y >= Cfg.swY, y < Cfg.swY + Cfg.swH, x >= Cfg.stripX + 2, x < Cfg.stripX + Cfg.stripW {
                c.pen = max(0, min(7, (x - Cfg.stripX - 2) / Cfg.cellW))
            }
            c.drag = Cfg.sliderY.firstIndex { y >= $0 && y < $0 + Cfg.trackH && x >= Cfg.trackX && x < Cfg.trackX + Cfg.trackW }
            if x >= Cfg.presetX, x < Cfg.presetX + Cfg.presetW, y >= Cfg.presetY + 1 {
                let i = (y - Cfg.presetY - 1) / 8
                switch i < Cfg.presets.count ? i : -1 {
                case 0: Pen.set(c.backup)
                case 1: Pen.set(Pen.defaultRGB4)
                case 2: Pen.set([0xaaa, 0x000, 0xfff, 0x68b] + Pen.defaultRGB4[4...])   // WB-Pens 0-3, Rest Opus
                default: break
                }
            }
        }
        if let ch = c.drag {
            var v = Pen.rgb4[c.pen]
            let shift = UInt16(8 - 4 * ch)
            v = (v & ~(0xF << shift)) | (UInt16(Cfg.value(at: x)) << shift)
            Pen.rgb4[c.pen] = v; Pen.set(Pen.rgb4)
        }
        config = c
    }

    func configClick(_ id: String) {
        guard var c = config else { return }
        if c.page == 0 {
            switch id {
            case "Bildschirm": c.page = 11; config = c
            case "Funktion": c.page = 14; config = c
            case "Hotkeys": c.page = 13; c.hkDefs = Hotkeys.defs; c.hkSel = -1; c.hkField = false; config = c
            case "Dateitypen": c.page = 12; c.ftDraft = FileTypes.all; c.ftSel = 0; c.ftField = false; config = c
            case "System": c.page = 8; c.sysBackup = (Sys.v, Sys.s); c.sysField = ""; config = c
            case "Knöpfe": c.page = 4; config = c
            case "Menüs": c.page = 7; c.menuCol = -1; c.menuRow = -1; c.menuDraft = Menus.all; c.menuField = false; config = c
            case "Laufwerke":
                c.page = 6; c.drvNames = drives.map { $0.label }; c.drvPaths = drives.map { $0.url.path }; c.drvSel = 0; config = c
            case "Speichern": Pen.save(); Options.save(); DefaultBank.save(); saveDrives(); Menus.save(); Sys.save(); Fmt.save(); FileTypes.save(); Hotkeys.save(); config = nil
            case "Weiter": config = nil
            case "Enhanced": config = nil; DispatchQueue.main.async { EnController.show() }
            case "Abbrechen": Pen.set(c.backup); Options.flags = c.backupOpts; DefaultBank.restore(c.backupBank); config = nil
            default: Dialogs.info(id, "noch nicht umgesetzt")
            }
            return
        }
        if c.page == 23 { formatClick(id); return }
        if (c.page >= 8 && c.page <= 10) || (c.page >= 15 && c.page < 29) { sysClick(id); return }
        if c.page == 35 { hotkeyEdClick(id); return }
        if c.page == 34 { matchClick(id); return }
        if c.page == 33 { classClick(id); return }
        if c.page == 12 { fileTypesClick(id); return }
        if c.page == 13 { hotkeysClick(id); return }
        if c.page == 14 {
            if id == "Weiter" || id == "Abbrechen" { c.page = 0; config = c }
            else if id == "Kopieren" { c.page = 21; c.sysBackup = (Sys.v, Sys.s); config = c }
            else if id == "Löschen" { c.page = 22; c.sysBackup = (Sys.v, Sys.s); config = c }
            else if id == "Dialogfenster" { c.page = 25; c.sysBackup = (Sys.v, Sys.s); config = c }
            else if id == "Handhabung" { c.page = 26; c.sysBackup = (Sys.v, Sys.s); config = c }
            else if id == "Piktogramme" { c.page = 27; c.sysBackup = (Sys.v, Sys.s); config = c }
            else if id == "Refresh" { c.page = 28; c.sysBackup = (Sys.v, Sys.s); config = c }
            else if id == "Datumsformat" { c.page = 24; c.sysBackup = (Sys.v, Sys.s); config = c }
            else if id == "List-Format" { c.page = 23; c.fmtBackup = Fmt.snapshot(); config = c }
            else { Dialogs.info(id, "noch nicht umgesetzt") }
            return
        }
        if c.page == 7 {
            let col = c.menuCol, row = c.menuRow
            var m = c.menuDraft
            switch id {
            case "Weiter": Menus.all = m; c.page = 0; c.menuField = false
            case "Abbrechen": c.page = 0; c.menuField = false
            case "Einfügen":
                let n = Menus.item("Neu", "")
                if col >= 0, col < m.count {
                    var it = m[col].items; it.insert(n, at: row >= 0 ? row + 1 : it.count)
                    m[col] = MenuDef(title: m[col].title, items: it); c.menuRow = row >= 0 ? row + 1 : it.count - 1
                } else if m.count < 5 { m.append(MenuDef(title: "Neu", items: [])); c.menuCol = m.count - 1; c.menuRow = -1 }
            case "Kopieren":
                if col >= 0, row >= 0 { var it = m[col].items; it.insert(it[row], at: row + 1); m[col] = MenuDef(title: m[col].title, items: it); c.menuRow = row + 1 }
            case "Löschen":
                if col >= 0, row >= 0 { var it = m[col].items; it.remove(at: row); m[col] = MenuDef(title: m[col].title, items: it); c.menuRow = min(row, it.count - 1) }
            case "Vertauschen":
                if col >= 0, row >= 0, row + 1 < m[col].items.count { var it = m[col].items; it.swapAt(row, row + 1); m[col] = MenuDef(title: m[col].title, items: it); c.menuRow = row + 1 }
            case "Sortieren":
                if col >= 0 { m[col] = MenuDef(title: m[col].title, items: m[col].items.sorted { $0.name < $1.name }); c.menuRow = -1 }
            case "Kopiere Menü": if col >= 0, m.count < 5 { m.insert(m[col], at: col + 1); c.menuCol = col + 1; c.menuRow = -1 }
            case "Tausche Menü": if col >= 0, col + 1 < m.count { m.swapAt(col, col + 1); c.menuCol = col + 1 }
            case "Lösche Menü": if col >= 0 { m.remove(at: col); c.menuCol = -1; c.menuRow = -1 }
            default: break
            }
            c.menuDraft = m; config = c
            return
        }
        if c.page == 6 {
            let i = c.drvSel, n = c.drvNames.count
            switch id {
            case "Weiter":
                drives = zip(c.drvNames, c.drvPaths).map { ($0, URL(fileURLWithPath: ($1 as NSString).expandingTildeInPath)) }
                driveScroll = 0; c.page = 0; c.drvField = 0
            case "Abbrechen": c.page = 0; c.drvField = 0
            case "Löschen": if i < n { c.drvNames.remove(at: i); c.drvPaths.remove(at: i); c.drvSel = max(0, min(i, n - 2)) }
            case "Kopieren": if i < n { c.drvNames.insert(c.drvNames[i], at: i + 1); c.drvPaths.insert(c.drvPaths[i], at: i + 1); c.drvSel = i + 1 }
            case "Vertauschen": if i + 1 < n { c.drvNames.swapAt(i, i + 1); c.drvPaths.swapAt(i, i + 1); c.drvSel = i + 1 }
            case "Sortieren": let o = zip(c.drvNames, c.drvPaths).sorted { $0.0 < $1.0 }; c.drvNames = o.map { $0.0 }; c.drvPaths = o.map { $0.1 }
            case "Alle Geräte":
                buildDrives(); c.drvNames = drives.map { $0.label }; c.drvPaths = drives.map { $0.url.path }; c.drvSel = 0
            case "Lösche Bank": c.drvNames = []; c.drvPaths = []; c.drvSel = 0
            default: Dialogs.info(id, "noch nicht umgesetzt")
            }
            config = c
            return
        }
        if c.page == 5 {
            switch id {
            case "Weiter":
                let i = c.edSlot
                let cmd = c.edLines.map { $0.cmd }.filter { !$0.isEmpty }.joined(separator: "\n")
                if c.edRMB { DefaultBank.rmb[i] = c.edName; DefaultBank.rmbCmd[i] = cmd; DefaultBank.rmbKey[i] = c.edKey }
                else { DefaultBank.lmb[i] = c.edName; DefaultBank.lmbCmd[i] = cmd; DefaultBank.pens[i] = (c.edFg, c.edBg); DefaultBank.lmbKey[i] = c.edKey }
                c.page = 4; c.edField = 0; c.edRec = false; config = c
            case "Abbrechen": c.page = 4; c.edField = 0; c.edRec = false; config = c
            case "Aufnehmen": c.edRec = true; c.edField = 0; config = c
            case "Neue Zeile": c.edLines.append(FTLine(kind: "Shell", cmd: "")); c.edLine = c.edLines.count - 1; c.edField = 3; config = c
            case "Kopieren": if c.edLine >= 0, c.edLine < c.edLines.count { c.edLines.insert(c.edLines[c.edLine], at: c.edLine + 1); c.edLine += 1 }; config = c
            case "Tauschen": if c.edLine >= 0, c.edLine + 1 < c.edLines.count { c.edLines.swapAt(c.edLine, c.edLine + 1); c.edLine += 1 }; config = c
            case "Löschen": if c.edLine >= 0, c.edLine < c.edLines.count { c.edLines.remove(at: c.edLine); c.edLine = min(c.edLine, c.edLines.count - 1) }; config = c
            default: Dialogs.info(id, "noch nicht umgesetzt")
            }
            return
        }
        if c.page == 4 {
            switch id {
            case "Weiter", "Abbrechen": c.page = 0; c.field = ""; config = c
            default: Dialogs.info(id, "noch nicht umgesetzt")
            }
            return
        }
        let hub = c.page == 11
        switch id {
        case "Weiter": c.page = hub ? 0 : 11; config = c
        case "Abbrechen":
            if hub { Pen.set(c.backup); Options.flags = c.backupOpts; DefaultBank.restore(c.backupBank); c.page = 0 }
            else { c.page = 11 }
            config = c
        case "Pfeile": c.page = 29; config = c
        case "Farben": c.page = 30; config = c
        case "Modus": c.page = 31; config = c
        case "Rollbalken": c.page = 32; config = c
        case "Schriftart": c.page = 1; config = c
        case "Palette": c.page = 2; config = c
        case "Aussehen": c.page = 3; config = c
        default: Dialogs.info(id, "noch nicht umgesetzt")
        }
    }
}

extension AppState {
    func openButtonEditor(slot: Int, rmb: Bool) {
        guard var c = config else { return }
        c.page = 5; c.edSlot = slot; c.edRMB = rmb; c.edField = 0
        c.edName = rmb ? DefaultBank.rmb[slot] : DefaultBank.lmb[slot]
        c.edCmd = rmb ? DefaultBank.rmbCmd[slot] : DefaultBank.lmbCmd[slot]
        c.edLines = c.edCmd.split(separator: "\n", omittingEmptySubsequences: true).map { FTLine(kind: DefaultBank.isInternal(String($0)) ? "Opus" : "Shell", cmd: String($0)) }
        c.edLine = -1; c.edRec = false; c.edKey = rmb ? DefaultBank.rmbKey[slot] : DefaultBank.lmbKey[slot]
        (c.edFg, c.edBg) = DefaultBank.pens[slot]
        config = c
    }
}

extension Renderer {
    private func sunkField(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ s: String, active: Bool) {
        fill(x, y, w, h, Pen.grey)
        fill(x, y, w, 1, Pen.black); fill(x, y, 2, h, Pen.black)
        fill(x + 2, y + h - 1, w - 2, 1, Pen.white); fill(x + w - 2, y + 1, 2, h - 1, Pen.white)
        let maxc = (w - 8) / 8
        let shown = s.count >= maxc ? String(s.suffix(maxc - 1)) : s
        text(shown, x + 4, y + 2, fg: Pen.black)
        if active { fill(x + 4 + shown.count * 8, y + 2, 8, 8, Pen.black) }
    }

    private func colorBox(_ x: Int, _ sel: Int, dim: Bool) {
        box(x, 36, 89, 24, bg: Pen.grey, raised: false)
        for p in 0..<8 {
            let cx = x + 2 + (p % 4) * 21, cy = 38 + (p / 4) * 10
            fill(cx, cy, 21, 10, p)
            if p == sel && !dim {
                fill(cx + 2, cy + 1, 17, 8, Pen.black); fill(cx + 4, cy + 2, 13, 6, Pen.yellow); fill(cx + 6, cy + 3, 9, 4, p)
            }
        }
    }

    func drawButtonEditor(_ c: ConfigState) {
        text("Vordergrund", 152, 27, fg: Pen.black); text("Hintergrund", 402, 27, fg: Pen.black)
        colorBox(152, c.edFg, dim: c.edRMB); colorBox(402, c.edBg, dim: c.edRMB)
        // Vorschau
        fill(247, 27, 148, 35, Pen.grey)
        fill(247, 27, 148, 1, Pen.black); fill(247, 27, 2, 35, Pen.black)
        fill(249, 61, 146, 1, Pen.white); fill(393, 28, 2, 34, Pen.white)
        let (pf, pb) = c.edRMB ? (Pen.black, Pen.grey) : (c.edFg, c.edBg)
        box(258, 39, 126, 11, bg: pb)
        textCentered(c.edName, 258, 39, 126, 11, fg: pf)
        text("Name", 150, 65, fg: Pen.black)
        sunkField(190, 63, 298, 12, c.edName, active: c.edField == 1)
        text("Tastenkürzel", 30, 79, fg: Pen.black)
        sunkField(131, 77, 376, 12, c.edRec ? "Taste drücken..." : (c.edKey.isEmpty ? "" : Hotkeys.display(c.edKey)), active: false)
        // Funktionsliste
        box(131, 91, 482, 41, bg: Pen.grey, raised: false)
        for (i, l) in c.edLines.prefix(5).enumerated() {
            let y = 92 + i * 8, sel = i == c.edLine
            if sel { fill(132, y, 465, 8, Pen.black) }
            text((DefaultBank.isInternal(l.cmd) ? "Befehl" : "Shell").padding(toLength: 12, withPad: " ", startingAt: 0) + l.cmd, 134, y, fg: sel ? Pen.white : Pen.black)
        }
        box(598, 91, 15, 41, bg: Pen.grey, raised: false); fill(600, 93, 11, 18, Pen.black)
        arrow(598, 114, 15, 9, dir: "u"); arrow(598, 123, 15, 9, dir: "d")
        let has = c.edLine >= 0 && c.edLine < c.edLines.count
        for b in Cfg.buttons(5) {
            let down = c.pressed == b.id && c.hot == b.id
            let tan = has == false && ["Kopieren", "Tauschen", "Löschen"].contains(b.id)
            box(b.x, b.y, b.w, b.h, bg: tan ? Pen.tan : Pen.grey, raised: !down)
            textCentered(b.label, b.x, b.y + (down ? 1 : 0), b.w, b.h, fg: Pen.black)
        }
        fill(609, 76, 4, 1, Pen.white); fill(612, 76, 1, 4, Pen.black)
        box(131, 134, 121, 13, bg: has ? Pen.grey : Pen.tan, raised: false)
        textCentered(has ? (DefaultBank.isInternal(c.edLines[c.edLine].cmd) ? "Befehl" : "Shell") : "......", 131, 134, 121, 13, fg: Pen.black)
        box(256, 134, 26, 13, bg: Pen.grey)
        fill(264, 137, 7, 1, Pen.black); fill(263, 138, 1, 5, Pen.black); fill(271, 138, 1, 5, Pen.black); fill(264, 143, 7, 1, Pen.black); fill(270, 144, 4, 1, Pen.black)
        box(287, 134, 294, 13, bg: Pen.tan, raised: false)
        if has { text(String((c.edLines[c.edLine].cmd + (c.edField == 3 ? "_" : "")).suffix(35)), 291, 137, fg: Pen.black) }
        box(588, 134, 24, 13, bg: Pen.tan)
        text("Optionen...", 40, 152, fg: Pen.black)
        box(132, 151, 247, 41, bg: Pen.grey)
        let opts = ["Automatisch verbergen", "CD Ziel", "CD Quelle", "Directory Opus nach vorn", "Mit allen Dateien"]
        for (i, o) in opts.enumerated() {
            if c.edOpts[i] { for (k, dy) in [3, 4, 5, 4, 3, 2, 1, 0].enumerated() { fill(134 + k, 153 + i * 8 + dy, 2, 1, Pen.black) } }
            text(o, 148, 152 + i * 8, fg: Pen.black)
        }
        box(362, 151, 17, 25, bg: Pen.grey); fill(366, 153, 9, 21, Pen.black)
        arrow(362, 176, 17, 8, dir: "u"); arrow(362, 184, 17, 8, dir: "d")
        for (i, l) in ["Stackgröße", "Priorität", "Pause"].enumerated() {
            text(l, 522 - l.count * 8, 152 + i * 14, fg: Pen.black)
            sunkField(528, 150 + i * 14, 84, 12, String(c.edNum[i]), active: c.edField == 4 + i)
        }
    }
}

extension Renderer {
    func drawDriveEditor(_ c: ConfigState) {
        for col in 0..<5 {
            for r in 0..<6 {
                let i = col * 6 + r
                let x = 80 + col * 101, y = 25 + r * 10
                let has = i < c.drvNames.count
                box(x, y, 80, 10, bg: Pen.grey, raised: !(has && i == c.drvSel))
                if has { textCentered(c.drvNames[i], x, y, 80, 10, fg: Pen.black) }
            }
        }
        let sel = c.drvSel < c.drvNames.count
        let name = sel ? c.drvNames[c.drvSel] : "", path = sel ? c.drvPaths[c.drvSel] : ""
        text("Vordergrund", 152, 88, fg: Pen.black); text("Hintergrund", 402, 88, fg: Pen.black)
        fill(249, 87, 146, 34, Pen.grey)
        fill(249, 87, 146, 1, Pen.black); fill(249, 87, 2, 34, Pen.black)
        fill(251, 120, 144, 1, Pen.white); fill(393, 88, 2, 33, Pen.white)
        box(262, 99, 120, 10, bg: Pen.grey); textCentered(name, 262, 102, 120, 10, fg: Pen.black)
        for (x0, selp) in [(154, Pen.black), (402, Pen.grey)] {
            box(x0, 98, 87, 24, bg: Pen.grey, raised: false)
            for p in 0..<8 { fill(x0 + 2 + (p % 4) * 21, 100 + (p / 4) * 10, 21, 10, p) }
            _ = selp
        }
        text("Name", 213, 125, fg: Pen.black)
        sunkField2(249, 123, 146, 11, name + (c.drvField == 1 ? "_" : ""))
        text("Pfad", 112, 138, fg: Pen.black)
        box(154, 136, 26, 12, bg: Pen.grey)
        fill(162, 139, 6, 1, Pen.black); fill(161, 140, 1, 4, Pen.black); fill(168, 140, 1, 4, Pen.black); fill(162, 144, 6, 1, Pen.black)
        sunkField2(185, 136, 305, 12, path + (c.drvField == 2 ? "_" : ""))
        text("Tastenkürzel", 30, 153, fg: Pen.black)
        sunkField2(154, 151, 336, 11, "")
        box(494, 150, 101, 12, bg: Pen.grey); textCentered("Aufnehmen", 494, 150, 101, 12, fg: Pen.black)
        sunkField2(29, 165, 585, 12, "")
        for b in Cfg.buttons(6) {
            let down = c.pressed == b.id && c.hot == b.id
            box(b.x, b.y, b.w, b.h, bg: Pen.grey, raised: !down)
            textCentered(b.label, b.x, b.y + (down ? 1 : 0), b.w, b.h, fg: Pen.black)
        }
    }
    private func sunkField2(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ s: String) {
        fill(x, y, w, h, Pen.grey)
        fill(x, y, w, 1, Pen.black); fill(x, y, 2, h, Pen.black)
        fill(x + 2, y + h - 1, w - 2, 1, Pen.white); fill(x + w - 2, y + 1, 2, h - 1, Pen.white)
        let maxc = (w - 8) / 8
        text(s.count > maxc ? String(s.suffix(maxc)) : s, x + 4, y + 2, fg: Pen.black)
    }
}

extension Renderer {
    func drawMenuEditor(_ c: ConfigState) {
        for col in 0..<5 {
            let x = 14 + col * 121
            let has = col < c.menuDraft.count
            let hdrSel = c.menuCol == col && c.menuRow < 0
            box(x, 29, 116, 10, bg: hdrSel ? Pen.black : Pen.grey)
            if has { text(c.menuDraft[col].title, x + 4, 30, fg: hdrSel ? Pen.white : Pen.black) }
            box(x, 42, 116, 114, bg: Pen.grey, raised: false)
            if has {
                for (r, it) in c.menuDraft[col].items.enumerated() {
                    let y = 43 + r * 8
                    let sel = c.menuCol == col && c.menuRow == r
                    if sel { fill(x + 2, y, 112, 8, Pen.black) }
                    text(it.name + (it.sep ? "~" : ""), x + 4, y, fg: sel ? Pen.white : Pen.black)
                }
            }
        }
        box(618, 42, 14, 114, bg: Pen.grey); fill(621, 45, 8, 94, Pen.black)
        arrow(618, 141, 14, 8, dir: "u"); arrow(618, 149, 14, 8, dir: "d")
        fill(29, 165, 585, 12, Pen.grey)
        fill(29, 165, 585, 1, Pen.black); fill(29, 165, 2, 12, Pen.black)
        fill(31, 176, 583, 1, Pen.white); fill(612, 166, 2, 11, Pen.white)
        if c.menuCol >= 0, c.menuCol < c.menuDraft.count {
            let s = c.menuRow >= 0 ? Menus.text(c.menuDraft[c.menuCol].items[c.menuRow]) : c.menuDraft[c.menuCol].title
            let sh = s.count > 71 ? String(s.suffix(71)) : s
            text(sh + (c.menuField ? "_" : ""), 35, 167, fg: Pen.black)
        }
        for b in Cfg.buttons(7) {
            let down = c.pressed == b.id && c.hot == b.id
            box(b.x, b.y, b.w, b.h, bg: Pen.grey, raised: !down)
            textCentered(b.label, b.x, b.y + (down ? 1 : 0), b.w, b.h, fg: Pen.black)
        }
    }
}
