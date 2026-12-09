import AppKit

/// „Dateiklassen Editor“ (Screenshot des Nutzers, per „Klasse ändern“): Name, ID-Code und Erkennungszeilen eines Dateityps,
/// dazu ein Hex-Viewer. Wirkung: Zeilen „MatchName“ mit Muster (`*`, `?`, `#?`, `(a|b)`) erkennen Dateien am Namen.
/// „Match“ (Byte-Muster), Position und Abstand nur gespeichert.
extension FileTypes {
    static var matches: [String: [FTLine]] = [:]
    static let matchKinds = ["MatchName", "Match"]
    static func saveMatches() { if let d = try? JSONEncoder().encode(matches) { UserDefaults.standard.set(d, forKey: "dopus.ftmatches") } }
    static func loadMatches() {
        if let d = UserDefaults.standard.data(forKey: "dopus.ftmatches"), let m = try? JSONDecoder().decode([String: [FTLine]].self, from: d) { matches = m }
    }
    static func matchLines(_ id: String) -> [FTLine] {
        if let m = matches[id] { return m }
        let ex = defaultExts[id] ?? [id.lowercased()]
        return [FTLine(kind: "MatchName", cmd: "*." + (ex.count == 1 ? ex[0] : "(" + ex.joined(separator: "|") + ")"))]
    }
    /// Amiga-Muster → regulärer Ausdruck, ohne Groß-/Kleinschreibung
    static func regex(_ p: String) -> NSRegularExpression? {
        var s = "^", i = p.startIndex
        while i < p.endIndex {
            let c = p[i]
            if c == "#", p.index(after: i) < p.endIndex, p[p.index(after: i)] == "?" { s += ".*"; i = p.index(i, offsetBy: 2); continue }
            switch c {
            case "*": s += ".*"
            case "?": s += "."
            case "(", ")", "|": s.append(c)
            default: s += NSRegularExpression.escapedPattern(for: String(c))
            }
            i = p.index(after: i)
        }
        return try? NSRegularExpression(pattern: s + "$", options: [.caseInsensitive])
    }
    static func matchesName(_ file: String, _ pattern: String) -> Bool {
        guard let r = regex(pattern) else { return false }
        return r.firstMatch(in: file, range: NSRange(file.startIndex..., in: file)) != nil
    }
}

extension ConfigState {
    var hexRows: Int { (hexData.count + 11) / 12 }
}

extension Renderer {
    private func glyph(_ x: Int, _ y: Int) {
        fill(x + 1, y, 7, 1, Pen.black); fill(x, y + 1, 1, 5, Pen.black); fill(x + 8, y + 1, 1, 5, Pen.black); fill(x + 1, y + 6, 7, 1, Pen.black); fill(x + 7, y + 7, 4, 1, Pen.black)
    }
    func drawMatchEditor(_ c: ConfigState) {
        text("Hex-Viewer", 16, 31, fg: Pen.black); fill(40, 38, 8, 1, Pen.black)
        box(105, 28, 26, 12, bg: Pen.grey, raised: true); glyph(112, 31)
        box(136, 28, 394, 12, bg: Pen.grey, raised: false); text(c.hexName, 140, 30, fg: Pen.black)
        box(536, 28, 90, 12, bg: Pen.grey, raised: true); box(539, 30, 9, 8, bg: Pen.grey, raised: true)
        textCentered(c.hexDec ? "Dezimal" : "Hexadezimal", 548, 28, 78, 12, fg: Pen.black)
        box(7, 43, 508, 48, bg: Pen.grey, raised: false)
        for r in 0..<6 where c.hexTop + r < c.hexRows {
            let off = (c.hexTop + r) * 12, y = 44 + r * 8
            var line = c.hexDec ? String(format: "%06d ", off) : String(format: "%06X ", off)
            var asc = ""
            for k in 0..<12 where off + k < c.hexData.count {
                let b = c.hexData[off + k]
                line += String(format: "%02X ", b); asc.append(b >= 32 && b < 127 ? Character(UnicodeScalar(b)) : ".")
            }
            text(line.padding(toLength: 7 + 36, withPad: " ", startingAt: 0) + asc, 10, y, fg: Pen.black)
        }
        box(517, 43, 14, 31, bg: Pen.grey, raised: false); fill(519, 44, 10, 28, Pen.black)
        arrow(517, 75, 14, 8, dir: "u"); arrow(517, 83, 14, 8, dir: "d")
        text("Position", 537, 43, fg: Pen.black); box(534, 53, 94, 13, bg: Pen.grey, raised: false)
        text(String(c.hexTop * 12), 538, 56, fg: Pen.black)
        text("Abstand", 537, 69, fg: Pen.black); box(534, 79, 94, 13, bg: Pen.grey, raised: false)
        text("Klasse", 38, 98, fg: Pen.black)
        box(93, 96, 356, 12, bg: Pen.tan, raised: false)
        text(c.mchName + (c.mchField == 1 ? "_" : ""), 97, 98, fg: Pen.black)
        text("ID-Code", 459, 98, fg: Pen.black); fill(459, 105, 8, 1, Pen.black)
        box(535, 96, 93, 12, bg: Pen.grey, raised: false); text(c.mchID + (c.mchField == 2 ? "_" : ""), 539, 98, fg: Pen.black)
        box(7, 110, 621, 49, bg: Pen.grey, raised: false)
        for (i, l) in c.mchLines.prefix(6).enumerated() {
            let y = 111 + i * 8, sel = i == c.mchLine
            if sel { fill(9, y, 603, 8, Pen.black) }
            text(l.kind.padding(toLength: 14, withPad: " ", startingAt: 0) + l.cmd, 10, y, fg: sel ? Pen.white : Pen.black)
        }
        box(614, 110, 14, 33, bg: Pen.grey, raised: false); fill(616, 111, 10, 22, Pen.black)
        arrow(614, 143, 14, 8, dir: "u"); arrow(614, 151, 14, 8, dir: "d")
        let has = c.mchLine >= 0 && c.mchLine < c.mchLines.count
        box(8, 162, 23, 13, bg: Pen.tan, raised: true); glyph(14, 165)
        box(39, 162, 117, 13, bg: has ? Pen.grey : Pen.tan, raised: false)
        textCentered(has ? c.mchLines[c.mchLine].kind : "----", 39, 162, 117, 13, fg: Pen.black)
        box(161, 162, 466, 13, bg: Pen.tan, raised: false)
        if has { text(String((c.mchLines[c.mchLine].cmd + (c.mchField == 3 ? "_" : "")).suffix(57)), 165, 165, fg: Pen.black) }
        func b(_ x: Int, _ y: Int, _ w: Int, _ t: String, tan: Bool = false) { box(x, y, w, 12, bg: tan ? Pen.tan : Pen.grey, raised: true); textCentered(t, x, y, w, 12, fg: Pen.black) }
        b(26, 180, 104, "Neue Zeile")
        for (x, t) in [(187, "Kopieren"), (347, "Tauschen"), (506, "Löschen")] { b(x, 180, 103, t, tan: !has) }
    }
}

extension AppState {
    func openMatchEditor() {
        guard var c = config, c.ftSel < c.ftDraft.count else { return }
        c.mchName = c.ftDraft[c.ftSel].name; c.mchID = c.ftDraft[c.ftSel].id; c.mchOldID = c.mchID
        c.mchLines = FileTypes.matchLines(c.mchID); c.mchLine = c.mchLines.isEmpty ? -1 : 0; c.mchField = 0
        c.hexName = ""; c.hexData = Data(); c.hexTop = 0
        c.page = 34; config = c
    }
    func matchPress(_ x: Int, _ y: Int) {
        guard var c = config else { return }
        func inR(_ rx: Int, _ ry: Int, _ rw: Int, _ rh: Int) -> Bool { x >= rx && x < rx + rw && y >= ry && y < ry + rh }
        c.mchField = 0
        if inR(105, 28, 26, 12) {
            let p = NSOpenPanel(); p.canChooseDirectories = false
            if p.runModal() == .OK, let u = p.url, let h = try? FileHandle(forReadingFrom: u) {
                c.hexData = h.readData(ofLength: 65536); c.hexName = u.path; c.hexTop = 0
            }
        }
        else if inR(536, 28, 90, 12) { c.hexDec.toggle() }
        else if inR(517, 75, 14, 8) { c.hexTop = max(0, c.hexTop - 1) }
        else if inR(517, 83, 14, 8) { c.hexTop = max(0, min(c.hexRows - 6, c.hexTop + 1)) }
        else if inR(93, 96, 356, 12) { c.mchField = 1 }
        else if inR(535, 96, 93, 12) { c.mchField = 2 }
        else if inR(26, 180, 104, 12) { c.mchLines.append(FTLine(kind: "MatchName", cmd: "")); c.mchLine = c.mchLines.count - 1; c.mchField = 3 }
        else if inR(187, 180, 103, 12), c.mchLine >= 0, c.mchLine < c.mchLines.count { c.mchLines.insert(c.mchLines[c.mchLine], at: c.mchLine + 1); c.mchLine += 1 }
        else if inR(347, 180, 103, 12), c.mchLine >= 0, c.mchLine + 1 < c.mchLines.count { c.mchLines.swapAt(c.mchLine, c.mchLine + 1); c.mchLine += 1 }
        else if inR(506, 180, 103, 12), c.mchLine >= 0, c.mchLine < c.mchLines.count { c.mchLines.remove(at: c.mchLine); c.mchLine = min(c.mchLine, c.mchLines.count - 1) }
        else if inR(7, 110, 606, 49) { let i = (y - 111) / 8; if i < c.mchLines.count { c.mchLine = i } }
        else if inR(39, 162, 117, 13), c.mchLine >= 0, c.mchLine < c.mchLines.count {
            let k = FileTypes.matchKinds.firstIndex(of: c.mchLines[c.mchLine].kind) ?? 0
            c.mchLines[c.mchLine].kind = FileTypes.matchKinds[(k + 1) % FileTypes.matchKinds.count]
        }
        else if inR(161, 162, 466, 13), c.mchLine >= 0 { c.mchField = 3 }
        config = c
    }
    func matchClick(_ id: String) {
        guard var c = config else { return }
        if id == "Weiter", c.ftSel < c.ftDraft.count {
            let nid = c.mchID.isEmpty ? c.mchOldID : c.mchID
            c.ftDraft[c.ftSel] = (c.mchName, nid)
            FileTypes.matches[nid] = c.mchLines; FileTypes.saveMatches()
            if nid != c.mchOldID {
                if let a = FileTypes.actions.removeValue(forKey: c.mchOldID) { FileTypes.actions[nid] = a; FileTypes.saveActions() }
                FileTypes.matches.removeValue(forKey: c.mchOldID)
            }
        }
        c.page = 33; c.mchField = 0; config = c
    }
    func matchKey(_ code: UInt16, _ chars: String?) {
        guard var c = config, c.mchField != 0 else { return }
        if [36, 76, 53].contains(code) { c.mchField = 0; config = c; return }
        func edit(_ s: inout String) {
            if code == 51 { if !s.isEmpty { s.removeLast() } }
            else if let ch = chars { s += ch.filter { ($0.unicodeScalars.first?.value ?? 0) >= 32 && ($0.unicodeScalars.first?.value ?? 0) < 0xF700 } }
        }
        switch c.mchField {
        case 1: edit(&c.mchName)
        case 2: edit(&c.mchID); c.mchID = String(c.mchID.uppercased().prefix(12))
        default: if c.mchLine >= 0, c.mchLine < c.mchLines.count { edit(&c.mchLines[c.mchLine].cmd) }
        }
        config = c
    }
}
