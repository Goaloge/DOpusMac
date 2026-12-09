import AppKit

/// „Hotkey-Funktionseditor“ (Screenshot des Nutzers): Name, Tastenkürzel (Aufnehmen), Befehlszeilen, Optionen.
/// Wirkung: Die Tastenkombination (mit Control, Option oder Command) löst im Hauptfenster die Zeilen aus (systemweit noch nicht).
/// „Keine Anführungszeichen“ ersetzt {f} usw. ungequotet; „Ausgabe in ein Fenster“ zeigt die Ausgabe im Ausgabefenster.
/// Nur gespeichert: Startup-Optionen, Ausgabe in eine Datei, Stack, Priorität, Pause.
extension Renderer {
    private func sunk(_ x: Int, _ y: Int, _ w: Int, _ h: Int, tan: Bool = false) { box(x, y, w, h, bg: tan ? Pen.tan : Pen.grey, raised: false) }
    private func btn(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ t: String, tan: Bool = false) { box(x, y, w, h, bg: tan ? Pen.tan : Pen.grey, raised: true); textCentered(t, x, y, w, h, fg: Pen.black) }
    func drawHotkeyEditor(_ c: ConfigState) {
        let e = c.hkEd
        text("Name", 93, 44, fg: Pen.black); fill(93, 51, 8, 1, Pen.black)
        sunk(132, 43, 325, 12); text(e.name + (c.hkEdField == 1 ? "_" : ""), 136, 45, fg: Pen.black)
        text("Tastenkürzel", 27, 78, fg: Pen.black); fill(75, 85, 8, 1, Pen.black)
        sunk(131, 77, 376, 12); text(c.hkRec ? "Taste drücken..." : Hotkeys.display(e.key), 135, 79, fg: Pen.black)
        btn(511, 76, 102, 12, "Aufnehmen"); fill(609, 76, 4, 1, Pen.white); fill(612, 76, 1, 4, Pen.black)
        btn(23, 91, 104, 12, "Neue Zeile")
        let has = c.hkEdLine >= 0 && c.hkEdLine < e.lines.count
        for (k, t) in ["Kopieren", "Tauschen", "Löschen"].enumerated() { btn(23, 104 + k * 13, 104, 12, t, tan: !has) }
        sunk(131, 91, 482, 41)
        for (i, l) in e.lines.prefix(5).enumerated() {
            let y = 92 + i * 8, sel = i == c.hkEdLine
            if sel { fill(132, y, 465, 8, Pen.black) }
            text((l.kind == "Opus" ? "Opus" : "Shell").padding(toLength: 12, withPad: " ", startingAt: 0) + l.cmd, 134, y, fg: sel ? Pen.white : Pen.black)
        }
        box(598, 91, 15, 41, bg: Pen.grey, raised: false); fill(600, 93, 11, 18, Pen.black)
        arrow(598, 114, 15, 9, dir: "u"); arrow(598, 123, 15, 9, dir: "d")
        sunk(131, 134, 121, 13, tan: !has); textCentered(has ? e.lines[c.hkEdLine].kind : "......", 131, 134, 121, 13, fg: Pen.black)
        box(256, 134, 26, 13, bg: Pen.grey, raised: true)
        fill(264, 137, 7, 1, Pen.black); fill(263, 138, 1, 5, Pen.black); fill(271, 138, 1, 5, Pen.black); fill(264, 143, 7, 1, Pen.black); fill(270, 144, 4, 1, Pen.black)
        sunk(287, 134, 294, 13, tan: true)
        if has { text(String((e.lines[c.hkEdLine].cmd + (c.hkEdField == 3 ? "_" : "")).suffix(35)), 291, 137, fg: Pen.black) }
        box(588, 134, 24, 13, bg: Pen.tan, raised: true)
        text("Optionen...", 38, 152, fg: Pen.black)
        sunk(131, 151, 229, 41)
        for (i, name) in Hotkeys.optionNames.enumerated() {
            let y = 152 + i * 8
            if e.opts[i] { for (k, dy) in [5, 6, 7, 6, 5, 4, 3, 2, 1].enumerated() { fill(137 + k, y + dy - 1, 1, 1, Pen.black); fill(138 + k, y + dy - 1, 1, 1, Pen.black) } }
            text(name, 155, y, fg: Pen.black)
            if i == 3 {   // „Ausgabe in eine Datei“ ist im Original ausgegraut (gerastert)
                for yy in y..<(y + 8) { for xx in stride(from: 155 + (yy % 2), to: 155 + Renderer.textWidth(name), by: 2) { fill(xx, yy, 1, 1, Pen.grey) } }
            }
        }
        box(360, 151, 15, 41, bg: Pen.grey, raised: false); fill(362, 153, 11, 10, Pen.black)
        arrow(362, 173, 13, 9, dir: "u"); arrow(362, 182, 13, 9, dir: "d")
        for (k, (label, v)) in [("Stackgröße", e.stack), ("Priorität", e.prio), ("Pause", e.pause)].enumerated() {
            let y = 150 + k * 14
            text(label, 522 - Renderer.textWidth(label), y + 2, fg: Pen.black)
            sunk(528, y, 84, 12); text(String(v) + (c.hkEdField == 4 + k ? "_" : ""), 532, y + 2, fg: Pen.black)
        }
    }
}

extension AppState {
    func openHotkeyEditor() {
        guard var c = config, c.hkSel >= 0, c.hkSel < c.hkDefs.count else { return }
        c.hkEd = c.hkDefs[c.hkSel]; c.hkEdIdx = c.hkSel; c.hkEdLine = -1; c.hkEdField = c.hkNew ? 1 : 0; c.hkRec = false; c.page = 35
        config = c
    }
    func hotkeyEdPress(_ x: Int, _ y: Int) {
        guard var c = config else { return }
        func inR(_ rx: Int, _ ry: Int, _ rw: Int, _ rh: Int) -> Bool { x >= rx && x < rx + rw && y >= ry && y < ry + rh }
        c.hkEdField = 0; c.hkRec = false
        var e = c.hkEd
        if inR(132, 43, 325, 12) { c.hkEdField = 1 }
        else if inR(511, 76, 102, 12) { c.hkRec = true }
        else if inR(23, 91, 104, 12) { e.lines.append(FTLine()); c.hkEdLine = e.lines.count - 1; c.hkEdField = 3 }
        else if inR(23, 104, 104, 12), c.hkEdLine >= 0, c.hkEdLine < e.lines.count { e.lines.insert(e.lines[c.hkEdLine], at: c.hkEdLine + 1); c.hkEdLine += 1 }
        else if inR(23, 117, 104, 12), c.hkEdLine >= 0, c.hkEdLine + 1 < e.lines.count { e.lines.swapAt(c.hkEdLine, c.hkEdLine + 1); c.hkEdLine += 1 }
        else if inR(23, 130, 104, 12), c.hkEdLine >= 0, c.hkEdLine < e.lines.count { e.lines.remove(at: c.hkEdLine); c.hkEdLine = min(c.hkEdLine, e.lines.count - 1) }
        else if inR(131, 91, 466, 41) { let i = (y - 92) / 8; if i < e.lines.count { c.hkEdLine = i } }
        else if inR(131, 134, 121, 13), c.hkEdLine >= 0, c.hkEdLine < e.lines.count {
            let k = FileTypes.lineKinds.firstIndex(of: e.lines[c.hkEdLine].kind) ?? 0
            e.lines[c.hkEdLine].kind = FileTypes.lineKinds[(k + 1) % FileTypes.lineKinds.count]
        }
        else if inR(287, 134, 294, 13), c.hkEdLine >= 0 { c.hkEdField = 3 }
        else if inR(131, 151, 229, 41) { let i = (y - 152) / 8; if i >= 0, i < 5, i != 3 { e.opts[i].toggle() } }
        else if inR(528, 150, 84, 12) { c.hkEdField = 4 } else if inR(528, 164, 84, 12) { c.hkEdField = 5 } else if inR(528, 178, 84, 12) { c.hkEdField = 6 }
        c.hkEd = e; config = c
    }
    func hotkeyEdClick(_ id: String) {
        guard var c = config else { return }
        if id == "Weiter", c.hkEdIdx < c.hkDefs.count { c.hkDefs[c.hkEdIdx] = c.hkEd }
        else if id == "Abbrechen", c.hkNew, c.hkEdIdx < c.hkDefs.count { c.hkDefs.remove(at: c.hkEdIdx); c.hkSel = min(c.hkSel, c.hkDefs.count - 1) }
        c.page = 13; c.hkEdField = 0; c.hkRec = false; c.hkNew = false; config = c
    }
    func hotkeyEdKey(_ ev: NSEvent) {
        guard var c = config else { return }
        if c.hkRec {
            if ev.keyCode != 53, let k = Hotkeys.combo(ev) { c.hkEd.key = k }
            c.hkRec = false; config = c; return
        }
        let code = ev.keyCode, chars = ev.modifierFlags.contains(.command) ? nil : ev.characters
        if [36, 76, 53].contains(code) { c.hkEdField = 0; config = c; return }
        func edit(_ s: inout String) {
            if code == 51 { if !s.isEmpty { s.removeLast() } }
            else if let ch = chars { s += ch.filter { ($0.unicodeScalars.first?.value ?? 0) >= 32 && ($0.unicodeScalars.first?.value ?? 0) < 0xF700 } }
        }
        switch c.hkEdField {
        case 1: edit(&c.hkEd.name)
        case 3: if c.hkEdLine >= 0, c.hkEdLine < c.hkEd.lines.count { edit(&c.hkEd.lines[c.hkEdLine].cmd) }
        default:
            var s = String(c.hkEdField == 4 ? c.hkEd.stack : c.hkEdField == 5 ? c.hkEd.prio : c.hkEd.pause)
            if code == 51 { if !s.isEmpty { s.removeLast() } } else if let ch = chars { s += ch.filter { $0.isNumber } }
            let v = Int(s.prefix(9)) ?? 0
            if c.hkEdField == 4 { c.hkEd.stack = v } else if c.hkEdField == 5 { c.hkEd.prio = v } else { c.hkEd.pause = v }
        }
        config = c
    }
    func runHotkey(_ h: HotkeyDef) {
        for l in h.lines where !l.cmd.isEmpty {
            if l.kind == "Opus" { run(l.cmd) }
            else if h.opts[4] { shellWindow(expandCmd(l.cmd, quoted: !h.opts[2]), cwd: src.url) }
            else { shell(l.cmd, quoted: !h.opts[2]) }
        }
    }
    /// Shell-Befehl mit Live-Ausgabe im Ausgabefenster
    func shellWindow(_ cmd: String, cwd: URL) {
        let w = OutputWin(); w.running = true; w.add("Directory Opus Output"); w.add(""); w.add("> " + cmd); w.add("")
        OutputWin.current = w
        DispatchQueue.global().async {
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/zsh"); p.arguments = ["-c", cmd]; p.currentDirectoryURL = cwd
            let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
            do { try p.run() } catch { DispatchQueue.main.async { w.add(error.localizedDescription); w.running = false }; return }
            DispatchQueue.main.async { w.proc = p }
            var buf = Data()
            while true {
                let chunk = pipe.fileHandleForReading.availableData
                if chunk.isEmpty { break }
                buf.append(chunk)
                while let r = buf.firstIndex(of: 10) {
                    let line = String(decoding: buf[buf.startIndex..<r], as: UTF8.self); buf.removeSubrange(buf.startIndex...r)
                    DispatchQueue.main.async { w.add(line); Dialogs.view?.needsDisplay = true }
                }
            }
            if !buf.isEmpty { let t = String(decoding: buf, as: UTF8.self); DispatchQueue.main.async { w.add(t) } }
            p.waitUntilExit()
            DispatchQueue.main.async { w.running = false; w.add(""); w.add("Fertig (Ende \(p.terminationStatus)). Return schließt das Fenster."); self.src.read(); Dialogs.view?.needsDisplay = true }
        }
    }
}

extension AppState {
    /// Knopf-Befehl: mehrere Zeilen nacheinander (jede ein interner Befehl oder Shell-Befehl)
    func runBank(_ cmd: String) {
        for line in cmd.split(separator: "\n") where !line.isEmpty { run(String(line)) }
    }
}
