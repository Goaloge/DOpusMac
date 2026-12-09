import AppKit

/// „Klasse des Dateityps“ (Screenshot des Nutzers): Ereignisse eines Dateityps mit Titelzeile, Befehlszeilen, Optionen.
/// Mac-Abbildung: Befehlsart „Shell“ (zsh, Platzhalter {f} {p} {d} {D}) oder „Opus“ (interne Funktion).
/// Wirkung: Ereignis „Doppelklick“ beim Doppelklick auf Dateien des Typs, „Befehl“-Ereignisse (Read, Show, Play, Print, HexRead)
/// statt der Standardfunktion der Bank-Buttons. Click-M-Click, LoopPlay, AnsiRead, Stack/Priorität/Pause nur gespeichert.
struct FTLine: Codable { var kind = "Shell"; var cmd = "" }
struct FTEvent: Codable {
    var title = ""
    var lines: [FTLine] = []
    var opts = [false, false, false, false, false]
    var stack = 4000, prio = 0, pause = 2
    var defined: Bool { !lines.isEmpty || !title.isEmpty }
}

extension FileTypes {
    static let events: [(kind: String, name: String)] = [("Aktion", "Click-M-Click"), ("Aktion", "Doppelklick"), ("Befehl", "AnsiRead"), ("Befehl", "HexRead"),
                                                         ("Befehl", "LoopPlay"), ("Befehl", "Play"), ("Befehl", "Read"), ("Befehl", "Show"), ("Befehl", "Print")]
    static let optionNames = ["Automatisch verbergen", "CD Ziel", "CD Quelle", "Directory Opus nach vorn", "Mit allen Dateien"]
    static let lineKinds = ["Shell", "Opus"]
    static var actions: [String: [String: FTEvent]] = [:]
    static func saveActions() { if let d = try? JSONEncoder().encode(actions) { UserDefaults.standard.set(d, forKey: "dopus.ftactions") } }
    static func loadActions() {
        if let d = UserDefaults.standard.data(forKey: "dopus.ftactions"), let a = try? JSONDecoder().decode([String: [String: FTEvent]].self, from: d) { actions = a }
    }
    static let defaultExts = ["ZIP": ["zip", "jar"], "TAR": ["tar", "tgz", "gz", "bz2", "xz"], "DMG": ["dmg"], "ICON": ["info"]]
    static func match(_ file: String) -> String? {
        let ext = (file as NSString).pathExtension.lowercased()
        guard !ext.isEmpty else { return nil }
        for t in all where t.id != "DEFAULT" && (defaultExts[t.id] ?? [t.id.lowercased()]).contains(ext) { return t.id }
        return nil
    }
    static func event(for file: String, _ name: String) -> FTEvent? {
        guard let id = match(file), let e = actions[id]?[name], !e.lines.isEmpty else { return nil }
        return e
    }
}

extension ConfigState {
    var classTitle: String { ftSel < ftDraft.count ? "\(ftDraft[ftSel].name) (\(ftDraft[ftSel].id))" : "" }
    var clsName: String { FileTypes.events[max(0, min(FileTypes.events.count - 1, clsEvt))].name }
    var cur: FTEvent { get { clsDraft[clsName] ?? FTEvent() } set { clsDraft[clsName] = newValue } }
}

extension Renderer {
    private func sunkBox(_ x: Int, _ y: Int, _ w: Int, _ h: Int, tan: Bool = false) { box(x, y, w, h, bg: tan ? Pen.tan : Pen.grey, raised: false) }
    private func btn(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ t: String, tan: Bool = false) {
        box(x, y, w, h, bg: tan ? Pen.tan : Pen.grey, raised: true); textCentered(t, x, y, w, h, fg: Pen.black)
    }
    func drawClassEditor(_ c: ConfigState) {
        let ev = c.cur
        text("Ereignisse...", 67, 26, fg: Pen.black)
        sunkBox(176, 25, 291, 50)
        let n = FileTypes.events.count
        for r in 0..<6 where c.clsTop + r < n {
            let i = c.clsTop + r, y = 26 + r * 8, e = FileTypes.events[i]
            let sel = i == c.clsEvt, def = (c.clsDraft[e.name] ?? FTEvent()).defined
            if sel { fill(177, y, 273, 8, Pen.red) }
            if def { text("*", 185, y, fg: sel ? Pen.yellow : Pen.black) }
            text(e.kind, 201, y, fg: sel ? Pen.yellow : Pen.black); text(e.name, 297, y, fg: sel ? Pen.yellow : Pen.black)
        }
        box(450, 25, 16, 34, bg: Pen.grey, raised: false); fill(452, 26, 12, 32 * 6 / max(6, n), Pen.black)
        arrow(450, 59, 16, 8, dir: "u"); arrow(450, 67, 16, 8, dir: "d")
        btn(488, 41, 127, 13, "Klasse ändern")
        text("Titelzeile", 172 - 80, 79, fg: Pen.black)
        sunkBox(176, 78, 438, 12)
        text(ev.title + (c.clsField == 1 ? "_" : ""), 180, 80, fg: Pen.black)
        btn(25, 90, 104, 12, "Neue Zeile")
        let hasLine = c.clsLine >= 0 && c.clsLine < ev.lines.count
        for (k, t) in ["Kopieren", "Tauschen", "Löschen"].enumerated() { btn(25, 104 + k * 13, 104, 12, t, tan: !hasLine) }
        sunkBox(132, 90, 483, 41)
        for (i, l) in ev.lines.prefix(5).enumerated() {
            let y = 91 + i * 8, sel = i == c.clsLine
            if sel { fill(133, y, 466, 8, Pen.black) }
            let kind = (l.kind == "Opus" ? "Opus" : "Shell").padding(toLength: 12, withPad: " ", startingAt: 0)
            text(kind + l.cmd, 135, y, fg: sel ? Pen.white : Pen.black)
        }
        box(600, 90, 15, 41, bg: Pen.grey, raised: false); fill(602, 92, 11, 18, Pen.black)
        arrow(600, 113, 15, 9, dir: "u"); arrow(600, 122, 15, 9, dir: "d")
        sunkBox(132, 134, 123, 13, tan: !hasLine); textCentered(hasLine ? ev.lines[c.clsLine].kind : "......", 132, 134, 123, 13, fg: Pen.black)
        box(259, 134, 25, 13, bg: Pen.grey, raised: true)
        fill(266, 137, 7, 1, Pen.black); fill(265, 138, 1, 5, Pen.black); fill(273, 138, 1, 5, Pen.black); fill(266, 143, 7, 1, Pen.black); fill(272, 144, 4, 1, Pen.black)
        sunkBox(289, 134, 295, 13, tan: true)
        if hasLine { text(String((ev.lines[c.clsLine].cmd + (c.clsField == 2 ? "_" : "")).suffix(35)), 293, 137, fg: Pen.black) }
        box(591, 134, 23, 13, bg: Pen.tan, raised: true)
        text("Optionen...", 40, 151, fg: Pen.black)
        sunkBox(133, 150, 229, 41)
        for (i, name) in FileTypes.optionNames.enumerated() {
            let y = 151 + i * 8
            if ev.opts[i] { for (k, dy) in [5, 6, 7, 6, 5, 4, 3, 2, 1].enumerated() { fill(141 + k, y + dy - 1, 1, 1, Pen.black); fill(142 + k, y + dy - 1, 1, 1, Pen.black) } }
            text(name, 157, y, fg: Pen.black)
        }
        box(362, 150, 15, 41, bg: Pen.grey, raised: false); fill(364, 152, 11, 10, Pen.black)
        arrow(362, 172, 15, 9, dir: "u"); arrow(362, 181, 15, 9, dir: "d")
        for (k, (label, v)) in [("Stackgröße", ev.stack), ("Priorität", ev.prio), ("Pause", ev.pause)].enumerated() {
            let y = 150 + k * 14
            text(label, 524 - Renderer.textWidth(label), y + 2, fg: Pen.black)
            sunkBox(530, y, 84, 12)
            text(String(v) + (c.clsField == 3 + k ? "_" : ""), 534, y + 2, fg: Pen.black)
        }
    }
}

extension AppState {
    func openClassEditor() {
        guard var c = config, c.ftSel < c.ftDraft.count else { return }
        c.clsDraft = FileTypes.actions[c.ftDraft[c.ftSel].id] ?? [:]
        c.clsEvt = 1; c.clsTop = 0; c.clsLine = -1; c.clsField = 0; c.page = 33
        config = c
    }
    func classPress(_ x: Int, _ y: Int) {
        guard var c = config else { return }
        func inR(_ rx: Int, _ ry: Int, _ rw: Int, _ rh: Int) -> Bool { x >= rx && x < rx + rw && y >= ry && y < ry + rh }
        var e = c.cur
        c.clsField = 0
        let n = FileTypes.events.count
        if inR(176, 25, 274, 50) { let i = c.clsTop + (y - 26) / 8; if i < n { c.clsEvt = i; c.clsLine = -1 } }
        else if inR(450, 59, 16, 8) { c.clsTop = max(0, c.clsTop - 1) }
        else if inR(450, 67, 16, 8) { c.clsTop = min(n - 6, c.clsTop + 1) }
        else if inR(488, 41, 127, 13) { config = c; openMatchEditor(); return }
        else if inR(176, 78, 438, 12) { c.clsField = 1 }
        else if inR(25, 90, 104, 12) { e.lines.append(FTLine()); c.clsLine = e.lines.count - 1; c.clsField = 2 }
        else if inR(25, 104, 104, 12), c.clsLine >= 0, c.clsLine < e.lines.count { e.lines.insert(e.lines[c.clsLine], at: c.clsLine + 1); c.clsLine += 1 }
        else if inR(25, 117, 104, 12), c.clsLine >= 0, c.clsLine + 1 < e.lines.count { e.lines.swapAt(c.clsLine, c.clsLine + 1); c.clsLine += 1 }
        else if inR(25, 130, 104, 12), c.clsLine >= 0, c.clsLine < e.lines.count { e.lines.remove(at: c.clsLine); c.clsLine = min(c.clsLine, e.lines.count - 1) }
        else if inR(132, 90, 468, 41) { let i = (y - 91) / 8; if i < e.lines.count { c.clsLine = i } }
        else if inR(132, 134, 123, 13), c.clsLine >= 0, c.clsLine < e.lines.count {
            let k = FileTypes.lineKinds.firstIndex(of: e.lines[c.clsLine].kind) ?? 0
            e.lines[c.clsLine].kind = FileTypes.lineKinds[(k + 1) % FileTypes.lineKinds.count]
        }
        else if inR(289, 134, 295, 13), c.clsLine >= 0 { c.clsField = 2 }
        else if inR(133, 150, 229, 41) { let i = (y - 151) / 8; if i >= 0, i < 5 { e.opts[i].toggle() } }
        else if inR(530, 150, 84, 12) { c.clsField = 3 } else if inR(530, 164, 84, 12) { c.clsField = 4 } else if inR(530, 178, 84, 12) { c.clsField = 5 }
        c.cur = e
        config = c
    }
    func classClick(_ id: String) {
        guard var c = config else { return }
        if id == "Weiter" {
            let tid = c.ftSel < c.ftDraft.count ? c.ftDraft[c.ftSel].id : ""
            if !tid.isEmpty { FileTypes.actions[tid] = c.clsDraft.filter { $0.value.defined }; FileTypes.saveActions() }
        }
        c.page = 12; c.clsField = 0; config = c
    }
    /// Tastatureingabe in den Feldern des Klasseneditors
    func classKey(_ code: UInt16, _ chars: String?) {
        guard var c = config, c.clsField != 0 else { return }
        var e = c.cur
        func edit(_ s: inout String) {
            switch code {
            case 51: if !s.isEmpty { s.removeLast() }
            default: if let ch = chars { s += ch.filter { ($0.unicodeScalars.first?.value ?? 0) >= 32 && ($0.unicodeScalars.first?.value ?? 0) < 0xF700 } }
            }
        }
        if [36, 76, 53].contains(code) { c.clsField = 0; config = c; return }
        switch c.clsField {
        case 1: edit(&e.title)
        case 2: if c.clsLine >= 0, c.clsLine < e.lines.count { edit(&e.lines[c.clsLine].cmd) }
        default:
            var s = String(c.clsField == 3 ? e.stack : c.clsField == 4 ? e.prio : e.pause)
            if code == 51 { if !s.isEmpty { s.removeLast() } } else if let ch = chars { s += ch.filter { $0.isNumber } }
            let v = Int(s.prefix(9)) ?? 0
            if c.clsField == 3 { e.stack = v } else if c.clsField == 4 { e.prio = v } else { e.pause = v }
        }
        c.cur = e; config = c
    }
    static let eventOfButton = ["Read": "Read", "Show": "Show", "Play": "Play", "Print": "Print", "Hex Read": "HexRead"]
    func runEvent(_ e: FTEvent) {
        for l in e.lines where !l.cmd.isEmpty { if l.kind == "Opus" { run(l.cmd) } else { shell(l.cmd) } }
    }
}
