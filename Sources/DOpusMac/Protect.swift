import AppKit

/// Amiga-Schutzbits (HSPARWED) auf macOS: R/W/E = Eigentümer-Rechte, D = nicht gesperrt (kein uchg-Flag),
/// H = unsichtbar (hidden-Flag), A = archiviert (nodump-Flag); S (Skript) und P (residentfähig) gibt es am Mac nicht.
enum ProtectBits {
    static let letters = Array("HSPARWED")
    static let names = ["H-Versteckt", "S-Skript", "P-Residentfähig", "A-Archiviert", "R-Lesbar", "W-Schreibbar", "E-Ausführbar", "D-Löschbar"]
    static func bit(_ i: Int) -> Int { 1 << (7 - i) }
    static func text(_ b: Int) -> String { String((0..<8).map { b & bit($0) != 0 ? letters[$0] : "-" }) }

    static func get(_ u: URL) -> Int {
        var st = stat()
        guard stat(u.path, &st) == 0 else { return 0 }
        var b = 0
        if st.st_mode & 0o400 != 0 { b |= bit(4) }
        if st.st_mode & 0o200 != 0 { b |= bit(5) }
        if st.st_mode & 0o100 != 0 { b |= bit(6) }
        if st.st_flags & 0x2 == 0 { b |= bit(7) }
        if st.st_flags & 0x8000 != 0 { b |= bit(0) }
        if st.st_flags & 0x1 != 0 { b |= bit(3) }
        return b
    }
    /// Setzt nur die Bits aus `mask` auf den Wert in `bits`.
    @discardableResult static func apply(_ u: URL, _ bits: Int, mask: Int = 0xFF) -> Bool {
        var st = stat()
        guard stat(u.path, &st) == 0 else { return false }
        var mode = st.st_mode & 0o7777, flags = st.st_flags
        func set(_ i: Int, _ m: mode_t) { if mask & bit(i) != 0 { if bits & bit(i) != 0 { mode |= m } else { mode &= ~m } } }
        set(4, 0o400); set(5, 0o200); set(6, 0o100)
        func flag(_ i: Int, _ f: UInt32, inverted: Bool = false) {
            guard mask & bit(i) != 0 else { return }
            let on = (bits & bit(i) != 0) != inverted
            if on { flags |= f } else { flags &= ~f }
        }
        flag(7, 0x2, inverted: true); flag(0, 0x8000); flag(3, 0x1)
        // uchg zuerst lösen, sonst scheitert chmod
        if flags & 0x2 == 0 { _ = chflags(u.path, flags) }
        let ok = chmod(u.path, mode) == 0
        if flags & 0x2 != 0 { return chflags(u.path, flags) == 0 && ok }
        return ok && chflags(u.path, flags) == 0
    }
}

extension Requester {
    var protectStyle: Bool { bits != nil }
    /// Klick im Schutzbits-Requester (Koordinaten relativ zum Fenster)
    mutating func protectPress(_ px: Int, _ py: Int) {
        guard var b = bits else { return }
        let rx = px - x, ry = py - y
        for i in 0..<8 where rx >= 12 && rx < 35 && ry >= 18 + i * 13 && ry < 28 + i * 13 { b ^= ProtectBits.bit(i) }
        for (k, act) in [0, 1, 2, 3].enumerated() where rx >= 174 && rx < 252 && ry >= 36 + k * 16 && ry < 48 + k * 16 {
            switch act { case 0: b = 0xFF; case 1: b = 0; case 2: b = ~b & 0xFF; default: b = oldBits }
        }
        bits = b
    }
}

extension Renderer {
    func drawProtect(_ r: Requester) {
        guard let b = r.bits else { return }
        let x = r.x, y = r.y
        for i in 0..<8 {
            let by = y + 18 + i * 13
            box(x + 12, by, 23, 10, bg: Pen.grey, raised: true)
            if b & ProtectBits.bit(i) != 0 { for (k, dy) in [5, 6, 7, 6, 5, 4, 3, 2, 1].enumerated() { fill(x + 18 + k, by + dy, 2, 1, Pen.black) } }
            text(ProtectBits.names[i], x + 45, by + 1, fg: Pen.black)
        }
        for (k, t) in ["Alle Bits", "Keine", "Invert.", "Zurück"].enumerated() {
            box(x + 174, y + 36 + k * 16, 78, 12, bg: Pen.grey, raised: true)
            textCentered(t, x + 174, y + 36 + k * 16, 78, 12, fg: Pen.black)
        }
        text("Alt: " + ProtectBits.text(r.oldBits), x + 304, y + 44, fg: Pen.black)
        text("Neu: " + ProtectBits.text(b), x + 304, y + 60, fg: Pen.black)
        text("Maske: " + ProtectBits.text(b ^ r.oldBits), x + 298, y + 76, fg: Pen.black)
    }
}

extension Dialogs {
    /// (neue Bits, Maske der geänderten Bits, „Alle“, abgebrochen)
    static func protect(_ old: Int) -> (Int, Bool, Bool) {
        guard let s = state else { return (old, false, true) }
        var q = Requester(title: "Neue Schutzbits anwählen", lines: [], buttons: ["Weiter", "Alle", "Abbrechen"])
        q.bits = old; q.oldBits = old
        let r = run(s, q)
        return (r.bits ?? old, r.result == 1, r.result != 0 && r.result != 1)
    }
}

extension AppState {
    func protect() {
        let ns = names2()
        guard !ns.isEmpty else { opusError("Nichts ausgewählt"); return }
        var rest: (bits: Int, mask: Int)?
        for n in ns {
            let u = src.url.appendingPathComponent(n), old = ProtectBits.get(u)
            if let r = rest { _ = ProtectBits.apply(u, (old & ~r.mask) | (r.bits & r.mask), mask: 0xFF); continue }
            let (nb, all, cancel) = Dialogs.protect(old)
            if cancel { break }
            if all { rest = (nb, nb ^ old); ProtectBits.apply(u, nb, mask: nb ^ old) } else if !ProtectBits.apply(u, nb) { opusError("Schutzbits für \(n) nicht gesetzt") }
        }
        src.read()
    }
}

enum DateStamp {
    /// Akzeptiert z. B. „13-Apr-21 3:22:04A“, „13-Apr-21 15:22“, „2021-04-13“; leer = jetzt (Aufrufer).
    static func parse(_ s0: String) -> Date? {
        var s = s0.trimmingCharacters(in: .whitespaces)
        var ampm = false
        if let l = s.last, "AaPp".contains(l), s.count > 1, s.dropLast().last?.isNumber == true {
            s = String(s.dropLast()) + (l.lowercased() == "a" ? " AM" : " PM"); ampm = true
        }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        let t = ampm ? ["h:mm:ss a", "h:mm a"] : ["HH:mm:ss", "HH:mm", ""]
        for dfmt in ["dd-MMM-yy", "yy-MM-dd", "MM-dd-yy", "dd-MM-yy", "yyyy-MM-dd", "dd.MM.yyyy"] {
            for tf in t {
                f.dateFormat = tf.isEmpty ? dfmt : dfmt + " " + tf
                if let d = f.date(from: s) { return d }
            }
        }
        return nil
    }
}

extension AppState {
    /// DATESTAMP: Änderungsdatum der markierten Objekte setzen
    func datestamp() {
        let ns = names2()
        guard !ns.isEmpty else { opusError("Nichts ausgewählt"); return }
        var all: Date?, haveAll = false
        for n in ns {
            var d: Date
            if haveAll { d = all ?? Date() } else {
                let (t, forAll, cancel) = Dialogs.askAll("Datum und Zeit eingeben (leer für aktuelles Datum)", "")
                if cancel { break }
                if t.trimmingCharacters(in: .whitespaces).isEmpty { d = Date() }
                else if let p = DateStamp.parse(t) { d = p } else { opusError("Ungültiges Datum: \(t)"); break }
                if forAll { all = t.trimmingCharacters(in: .whitespaces).isEmpty ? nil : d; haveAll = true }
            }
            do { try FileManager.default.setAttributes([.modificationDate: d], ofItemAtPath: src.url.appendingPathComponent(n).path) } catch { osError(error); break }
        }
        src.read()
    }
}
