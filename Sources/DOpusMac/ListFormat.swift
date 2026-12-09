import AppKit

/// „Funktion/List-Format“: Spalten, Längen, Größe als K/M/G und Reihenfolge je Lister (links = 0, rechts = 1).
enum Fmt {
    static let all = ["Dateiname", "Größe", "Schutzbits", "Datumsstempel", "Kommentar", "Dateityp"]
    static let sortKey = ["Dateiname": 0, "Größe": 1, "Schutzbits": 3, "Datumsstempel": 4, "Kommentar": 5, "Dateityp": 6]
    static let orders = ["Verzeichnisse zuerst", "Dateien zuerst", "Gemischt"]      // separation 1, 2, 0
    static func orderIndex(_ sep: Int) -> Int { sep == 1 ? 0 : sep == 2 ? 1 : 2 }
    static func sepOf(_ order: Int) -> Int { order == 0 ? 1 : order == 1 ? 2 : 0 }

    struct Snap { var shown: [[String]]; var sortAttr: [String]; var lens: [Int]; var kmg: [Bool]; var sep: [Int]; var rev: [Bool] }
    static var shown: [[String]] = [Fmt.all, Fmt.all]        // Vorgabe wie im Original: alle Attribute (der Name wird per waagerechtem Rollbalken sichtbar)
    static var sortAttr = ["Dateiname", "Dateiname"]
    static var lens = [28, 80, 40]            // Dateiname, Dateikommentar, Dateityp
    static var kmg = [false, false]
    static var sep = [1, 1]
    static var rev = [false, false]

    static func snapshot() -> Snap { Snap(shown: shown, sortAttr: sortAttr, lens: lens, kmg: kmg, sep: sep, rev: rev) }
    static func restore(_ s: Snap) { shown = s.shown; sortAttr = s.sortAttr; lens = s.lens; kmg = s.kmg; sep = s.sep; rev = s.rev }
    static func reset(side: Int) { shown[side] = Fmt.all; sortAttr[side] = "Dateiname"; kmg[side] = false }

    static func apply(_ l: Lister, side: Int) {
        l.sortKey = sortKey[sortAttr[side]] ?? 0
        l.separation = sep[side]; l.reverse = rev[side]
        l.resort()
    }
    static func applyAll(_ s: AppState) { for i in 0..<min(2, s.listers.count) { apply(s.listers[i], side: i) } }

    static func save() {
        UserDefaults.standard.set(["shown": shown, "sortAttr": sortAttr, "lens": lens, "kmg": kmg, "sep": sep, "rev": rev] as [String: Any], forKey: "dopus.format")
    }
    static func load() {
        // Version 2: neue Voreinstellung „alle Spalten“ – ein altes gespeichertes Format (nur Namen) wird einmalig verworfen
        if !UserDefaults.standard.bool(forKey: "dopus.format.v2") { UserDefaults.standard.set(true, forKey: "dopus.format.v2"); UserDefaults.standard.removeObject(forKey: "dopus.format"); return }
        guard let d = UserDefaults.standard.dictionary(forKey: "dopus.format"),
              let a = d["shown"] as? [[String]], let b = d["sortAttr"] as? [String], let c = d["lens"] as? [Int],
              let e = d["kmg"] as? [Bool], let f = d["sep"] as? [Int], let g = d["rev"] as? [Bool],
              a.count == 2, b.count == 2, c.count == 3, e.count == 2, f.count == 2, g.count == 2 else { return }
        shown = a; sortAttr = b; lens = c; kmg = e; sep = f; rev = g
    }

    /// Gesamtbreite des Zeilen-Inhalts in Pixeln: Dateiname-Spalte (lens[0]) + weitere Spalten
    static func contentWidth(side: Int) -> Int {
        let cols = shown[min(side, 1)].filter { $0 != "Dateiname" }
        return 2 + lens[0] * L.font + L.font + cols.reduce(0) { $0 + width($1) * L.font + L.font }
    }
    static func maxScroll(side: Int) -> Int { max(0, contentWidth(side: side) - L.listerW) }
    /// Knauf des waagerechten Sliders: (Versatz, Breite) innerhalb der Spur
    static func knob(side: Int, hx: Int) -> (Int, Int) {
        let tw = L.listerW - 32 - 2 * L.edgeW - 3, c = max(contentWidth(side: side), L.listerW)
        let kw = max(12, min(tw, tw * L.listerW / c))
        let ms = max(1, c - L.listerW)
        return ((tw - kw) * max(0, min(hx, ms)) / ms, kw)
    }

    // Spaltenbreiten (Zeichen) im Verzeichnisfenster
    static func width(_ attr: String) -> Int {
        switch attr {
        case "Größe": return 7
        case "Schutzbits": return 9
        case "Datumsstempel": return 16
        case "Kommentar": return min(lens[1], 12)
        case "Dateityp": return min(lens[2], 10)
        default: return 0
        }
    }
    // Einstellungen aus „Funktion/Datumsformat“
    static func dateText(_ d: Date, names: Bool) -> String {
        if names, Sys.on("dateNames") {
            if Calendar.current.isDateInToday(d) { return "Heute" }
            if Calendar.current.isDateInYesterday(d) { return "Gestern" }
        }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = ["dd-MMM-yy", "yy-MM-dd", "MM-dd-yy", "dd-MM-yy"][max(0, min(3, Sys.v["dateStyle"] ?? 0))]
        return f.string(from: d)
    }
    static func timeText(_ d: Date, seconds: Bool) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        let hm = Sys.on("date12") ? "h:mm" : "HH:mm"
        f.dateFormat = seconds ? hm + ":ss" : hm
        let s = f.string(from: d)
        return Sys.on("date12") ? s + (Calendar.current.component(.hour, from: d) < 12 ? "A" : "P") : s
    }
    static func text(_ attr: String, _ e: Entry, side: Int, dir: URL? = nil) -> String {
        switch attr {
        case "Kommentar": return dir.map { FileComment.get($0.appendingPathComponent(e.name)) } ?? ""
        case "Größe": return e.isDir ? (e.sized && e.size > 0 ? (kmg[side] ? Lister.formatK(e.size) : String(e.size)) : "") : (kmg[side] ? Lister.formatK(e.size) : String(e.size))
        case "Schutzbits":
            let p = e.perm
            let letters: [Character] = Array("rwxrwxrwx")
            var bits = ""
            for i in 0..<9 { bits.append(((p >> (8 - i)) & 1) == 1 ? letters[i] : "-") }
            return bits
        case "Datumsstempel": return dateText(e.date, names: true) + " " + timeText(e.date, seconds: false)
        case "Dateityp": return e.isDir ? "Dir" : (e.ext.isEmpty ? "File" : e.ext.uppercased())
        default: return ""
        }
    }
}

extension Renderer {
    private func sunk(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        fill(x, y, w, h, Pen.grey)
        fill(x, y, w, 1, Pen.black); fill(x, y, 2, h, Pen.black)
        fill(x + 2, y + h - 1, w - 2, 1, Pen.white); fill(x + w - 2, y + 1, 2, h - 1, Pen.white)
    }
    private func cycle(_ x: Int, _ y: Int, _ w: Int, _ label: String) {
        box(x, y, w, 12, bg: Pen.grey, raised: true)
        box(x + 4, y + 2, 9, 8, bg: Pen.grey, raised: true)
        fill(x + 7, y + 4, 3, 1, Pen.black); fill(x + 6, y + 5, 5, 1, Pen.black); fill(x + 7, y + 6, 3, 1, Pen.black)
        text(label, x + 20, y + 2, fg: Pen.black)
    }
    private func check(_ x: Int, _ y: Int, _ on: Bool) {
        box(x, y, 23, 10, bg: Pen.grey, raised: true)
        if on { for (k, dy) in [5, 6, 7, 6, 5, 4, 3, 2, 1].enumerated() { fill(x + 6 + k, y + dy, 2, 1, Pen.black) } }
    }
    private func list(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        sunk(x, y, w, h)
        box(x + w - 16, y, 16, h, bg: Pen.grey); fill(x + w - 13, y + 3, 10, h - 28, Pen.black)
        arrow(x + w - 16, y + h - 16, 16, 8, dir: "u"); arrow(x + w - 16, y + h - 8, 16, 8, dir: "d")
    }

    func drawFormat(_ c: ConfigState) {
        for b in Cfg.buttons(23) {
            let on = Sys.pageOf(b.id, from: 23) == 23
            let down = (c.pressed == b.id && c.hot == b.id) || on
            box(b.x, b.y, b.w, b.h, bg: Pen.grey, raised: !down)
            textCentered(b.label, b.x, b.y + (down ? 1 : 0), b.w, b.h, fg: Pen.black)
        }
        let s = c.fmtSide
        text("List-Format im", 150, 32, fg: Pen.black)
        cycle(371, 30, 148, s == 0 ? "linken Fenster" : "rechten Fenster")
        text("Verfügbare Dateiattribute...", 163, 50, fg: Pen.black)
        list(185, 60, 215, 56)
        for (i, a) in Fmt.all.enumerated() { text(a, 189, 61 + i * 8, fg: Pen.black) }
        text("Angezeigte Dateiattribute...", 163, 124, fg: Pen.black)
        list(185, 134, 215, 56)
        for (i, a) in Fmt.shown[s].enumerated() {
            if a == Fmt.sortAttr[s] { for (k, dy) in [4, 5, 6, 5, 4, 3, 2, 1].enumerated() { fill(190 + k, 135 + i * 8 + dy - 1, 2, 1, Pen.black) } }
            text(a, 211, 135 + i * 8, fg: Pen.black)
        }
        text("(", 167, 195, fg: Pen.black)
        for (k, dy) in [4, 5, 6, 5, 4, 3, 2, 1].enumerated() { fill(176 + k, 195 + dy - 1, 2, 1, Pen.black) }
        text("zeigt Sortierattribut an)", 191, 195, fg: Pen.black)
        text("Angezeigte Länge...", 436, 50, fg: Pen.black)
        for (i, (l, v)) in [("Dateiname", Fmt.lens[0]), ("Dateikommentar", Fmt.lens[1]), ("Dateityp", Fmt.lens[2])].enumerated() {
            text(l, 548 - l.count * 8, 62 + i * 13, fg: Pen.black)
            let y = 61 + i * 13, active = c.fmtField == i + 1
            fill(554, y, 37, 12, active ? Pen.tan : Pen.grey)
            fill(554, y, 37, 1, Pen.black); fill(554, y, 2, 12, Pen.black)
            fill(556, y + 11, 35, 1, Pen.white); fill(589, y + 1, 2, 11, Pen.white)
            text(String(v), 558, y + 2, fg: Pen.black)
            if active { fill(558 + String(v).count * 8, y + 2, 8, 8, Pen.blue) }
        }
        check(422, 135, Fmt.kmg[s]); text("Größe als K/M/G", 457, 136, fg: Pen.black)
        for (x, w, l) in [(422, 101, "Standard"), (526, 103, "Löschen")] {
            box(x, 148, w, 12, bg: Pen.grey, raised: true); textCentered(l, x, 148, w, 12, fg: Pen.black)
        }
        text("Reihenfolge...", 422, 169, fg: Pen.black)
        cycle(422, 178, 206, Fmt.orders[Fmt.orderIndex(Fmt.sep[s])])
        check(422, 194, Fmt.rev[s]); text("umgekehrt sortieren", 457, 195, fg: Pen.black)
    }
}

extension AppState {
    func formatPress(_ x: Int, _ y: Int) {
        guard var c = config else { return }
        let s = c.fmtSide
        c.fmtField = 0
        func inR(_ rx: Int, _ ry: Int, _ rw: Int, _ rh: Int) -> Bool { x >= rx && x < rx + rw && y >= ry && y < ry + rh }
        if inR(371, 30, 148, 12) { c.fmtSide = 1 - s }
        else if inR(185, 60, 199, 56) {                              // verfügbar: Attribut hinzufügen
            let i = (y - 61) / 8
            if i >= 0, i < Fmt.all.count, !Fmt.shown[s].contains(Fmt.all[i]) { Fmt.shown[s].append(Fmt.all[i]) }
        } else if inR(185, 134, 199, 56) {                            // angezeigt: Sortierattribut wählen
            let i = (y - 135) / 8
            if i >= 0, i < Fmt.shown[s].count {
                c.fmtSel = i; Fmt.sortAttr[s] = Fmt.shown[s][i]; Fmt.apply(listers[s], side: s)
            }
        } else if inR(554, 61, 37, 12) { c.fmtField = 1 }
        else if inR(554, 74, 37, 12) { c.fmtField = 2 }
        else if inR(554, 87, 37, 12) { c.fmtField = 3 }
        else if inR(422, 135, 23, 10) { Fmt.kmg[s].toggle() }
        else if inR(422, 148, 101, 12) { Fmt.reset(side: s); c.fmtSel = 0; Fmt.apply(listers[s], side: s) }
        else if inR(526, 148, 103, 12) {                              // Löschen: markiertes (Sortier-)Attribut entfernen
            if Fmt.shown[s].count > 1, let k = Fmt.shown[s].firstIndex(of: Fmt.sortAttr[s]) {
                Fmt.shown[s].remove(at: k)
                Fmt.sortAttr[s] = Fmt.shown[s].contains("Dateiname") ? "Dateiname" : Fmt.shown[s][0]
                Fmt.apply(listers[s], side: s)
            }
        } else if inR(422, 178, 206, 12) {
            Fmt.sep[s] = Fmt.sepOf((Fmt.orderIndex(Fmt.sep[s]) + 1) % 3); Fmt.apply(listers[s], side: s)
        } else if inR(422, 194, 23, 10) { Fmt.rev[s].toggle(); Fmt.apply(listers[s], side: s) }
        config = c
    }
    func formatClick(_ id: String) {
        guard var c = config else { return }
        c.fmtField = 0
        switch id {
        case "Weiter": c.page = 14
        case "Abbrechen": Fmt.restore(c.fmtBackup); Fmt.applyAll(self); c.page = 14
        default:
            if let p = Sys.pageOf(id, from: 23) { c.page = p; c.sysBackup = (Sys.v, Sys.s) } else { Dialogs.info(id, "noch nicht umgesetzt") }
        }
        config = c
    }
}
