import AppKit

/// Verzeichnis-Requester „Select directory“ (Screenshot des Nutzers): Laufwerksliste mit Füllstand und Assigns, Feld „Schublade“,
/// Knöpfe Ok / Laufw. / Mutterv. / Abbruch. Gilt für jede Lupe im Programm (Current dir, Print dir).
/// Einfachklick wählt einen Eintrag (Pfad im Feld), Doppelklick öffnet ihn.
final class DirReq {
    struct Row { var name: String; var mid: String; var right: String; var path: String; var assign: Bool }
    static var current: DirReq?
    static let x = 160, y = 29, w = 320, h = 210
    static let list = (x: 7, y: 13, w: 288, h: 151), rows = 16
    static let field = (x: 113, y: 169, w: 198, h: 12)
    static let btns: [(String, Int, Int)] = [("Ok", 8, 71), ("Laufw.", 84, 71), ("Mutterv.", 160, 76), ("Abbruch", 242, 66)]
    static let btnY = 185

    var rows: [Row] = []
    var inDrives = true
    var dirPath = ""
    var sel: Int?
    var top = 0
    var path: String
    var fieldFresh = true            // erste Eingabe ersetzt das vorbelegte Feld
    var pressed: Int?
    var result: String?
    var finished = false
    let assigns: [(label: String, url: URL)]

    init(start: String, assigns: [(label: String, url: URL)]) {
        path = start; self.assigns = assigns
        showDrives()
    }

    // MARK: Inhalte
    func showDrives() {
        inDrives = true; sel = nil; top = 0
        var r: [Row] = []
        var vols: [URL] = [URL(fileURLWithPath: "/")]
        vols += ((try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: "/Volumes"), includingPropertiesForKeys: nil)) ?? [])
            .filter { (try? $0.resolvingSymlinksInPath().path) != "/" }
        for v in vols {
            let k = try? v.resourceValues(forKeys: [.volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey])
            let name = v.path == "/" ? (k?.volumeName ?? "Macintosh HD") : v.lastPathComponent
            let total = Double(k?.volumeTotalCapacity ?? 0), free = Double(k?.volumeAvailableCapacity ?? 0)
            let pct = total > 0 ? Int(((total - free) * 100 / total).rounded()) : 0
            let short = v.path == "/" ? "SYS" : String(name.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(4))
            r.append(Row(name: name, mid: "(\(short))", right: "\(pct) % voll,", path: v.path, assign: false))
        }
        for a in assigns { r.append(Row(name: a.label, mid: "", right: "Assign", path: a.url.path, assign: true)) }
        rows = r
    }

    func showDir(_ p: String) {
        let u = URL(fileURLWithPath: p)
        let kids = ((try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? [])
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
        inDrives = false; dirPath = p; sel = nil; top = 0
        rows = kids.map { Row(name: $0.lastPathComponent, mid: "", right: "", path: $0.path, assign: false) }
        path = p; fieldFresh = true
    }

    // MARK: Bedienung
    func scroll(_ d: Int) { top = max(0, min(max(0, rows.count - DirReq.rows), top + d)) }

    func click(_ px: Int, _ py: Int, clicks: Int) {
        let rx = px - DirReq.x, ry = py - DirReq.y
        // Knöpfe
        for (i, b) in DirReq.btns.enumerated() where rx >= b.1 && rx < b.1 + b.2 && ry >= DirReq.btnY && ry < DirReq.btnY + 12 { press(i); return }
        // Liste
        let L0 = DirReq.list
        if rx >= L0.x, rx < L0.x + L0.w, ry >= L0.y, ry < L0.y + L0.h {
            let i = top + (ry - L0.y - 2) / 9
            guard i >= 0, i < rows.count else { return }
            sel = i; path = rows[i].path; fieldFresh = true
            if clicks >= 2 { showDir(rows[i].path) }
            return
        }
        // Rollbalken: Pfeile und Spur
        if rx >= 298, rx < 312, ry >= 13, ry < 165 {
            if ry >= 156 { scroll(1) } else if ry >= 147 { scroll(-1) } else { scroll(ry < 80 ? -DirReq.rows : DirReq.rows) }
            return
        }
    }

    func press(_ i: Int) {
        switch i {
        case 0: result = path; finished = true
        case 1: showDrives()
        case 2:
            guard !inDrives else { return }
            let parent = (dirPath as NSString).deletingLastPathComponent
            if dirPath == "/" || parent.isEmpty { showDrives() } else { showDir(parent) }
        default: result = nil; finished = true
        }
    }

    func key(_ e: NSEvent) {
        switch e.keyCode {
        case 53: result = nil; finished = true
        case 36, 76: result = path; finished = true
        case 51: if fieldFresh { path = "" ; fieldFresh = false } else if !path.isEmpty { path.removeLast() }
        default:
            if let c = e.characters, !c.isEmpty, c.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 && !(0xF700...0xF8FF).contains($0.value) }) {
                if fieldFresh { path = ""; fieldFresh = false }
                path += c
            }
        }
    }

    /// Blockierend wie die anderen Anfragen: verarbeitet Ereignisse bis Ok / Abbruch
    static func pick(_ state: AppState, start: String) -> String? {
        let d = DirReq(start: start, assigns: state.drives)
        current = d
        Dialogs.view?.needsDisplay = true
        while !d.finished {
            guard let ev = NSApp.nextEvent(matching: .any, until: .distantFuture, inMode: .default, dequeue: true) else { break }
            NSApp.sendEvent(ev)
            Dialogs.view?.needsDisplay = true
        }
        current = nil
        Dialogs.view?.needsDisplay = true
        return d.result
    }
}

extension Renderer {
    func drawDirReq(_ d: DirReq) {
        let x = DirReq.x, y = DirReq.y, w = DirReq.w, h = DirReq.h
        fill(x, y, w, h, Pen.blue)
        fill(x + 2, y + 10, w - 4, h - 12, Pen.black)
        fill(x + 3, y + 10, w - 6, h - 13, Pen.grey)
        fill(x, y + 9, w, 1, Pen.black)
        // Titelleiste: Schließgadget links, Text, zwei Gadgets rechts, Größengadget unten rechts
        box(x + 2, y + 1, 8, 7, bg: Pen.grey)
        text("Select directory", x + 29, y, fg: Pen.black)
        fill(x + w - 42, y, 2, 9, Pen.black); fill(x + w - 20, y, 2, 9, Pen.black)
        box(x + w - 38, y + 2, 14, 6, bg: Pen.grey); box(x + w - 16, y + 2, 14, 6, bg: Pen.grey)
        box(x + w - 14, y + h - 9, 10, 7, bg: Pen.grey)
        // Liste
        let L0 = DirReq.list
        box(x + L0.x, y + L0.y, L0.w, L0.h, bg: Pen.grey, raised: false)
        clipped(x + L0.x + 2, y + L0.y + 2, L0.w - 4, L0.h - 4) {
            for k in 0..<DirReq.rows {
                let i = d.top + k
                guard i < d.rows.count else { break }
                let r = d.rows[i], ty = y + L0.y + 2 + k * 9
                let on = d.sel == i
                if on { fill(x + L0.x + 2, ty, L0.w - 4, 9, Pen.black) }
                let fg = on ? Pen.white : Pen.black
                text(String(r.name.prefix(16)), x + 11, ty, fg: fg)
                if r.assign { text(r.right, x + 132, ty, fg: fg) }
                else { text(r.mid, x + 140, ty, fg: fg); text(r.right, x + 204, ty, fg: fg) }
            }
        }
        // Rollbalken
        let sx = x + 298
        box(sx, y + 13, 14, 134, bg: Pen.grey, raised: false)
        let total = max(1, d.rows.count), vis = DirReq.rows
        if total > vis {
            let th = max(8, 130 * vis / total), tp = 132 * d.top / total
            box(sx + 1, y + 14 + tp, 12, th, bg: Pen.grey)
        }
        arrow(sx, y + 147, 14, 9, dir: "u"); arrow(sx, y + 156, 14, 9, dir: "d")
        // Schublade
        box(x + 7, y + 169, 16, 11, bg: Pen.grey, raised: false)
        text("Schublade", x + 31, y + 170, fg: Pen.black)
        let f = DirReq.field
        box(x + f.x, y + f.y, f.w, f.h, bg: Pen.grey, raised: false)
        let maxc = (f.w - 8) / L.font
        let shown = d.path.count > maxc ? String(d.path.suffix(maxc)) : d.path
        if d.fieldFresh && !shown.isEmpty { fill(x + f.x + 3, y + f.y + 2, Renderer.textWidth(String(shown.prefix(1))), L.font, Pen.tan) }
        text(shown, x + f.x + 3, y + f.y + 2, fg: Pen.black)
        if !d.fieldFresh { fill(x + f.x + 3 + shown.count * L.font, y + f.y + 2, L.font, L.font, Pen.black) }
        // Knöpfe
        for (i, b) in DirReq.btns.enumerated() {
            box(x + b.1, y + DirReq.btnY, b.2, 12, bg: Pen.grey, raised: d.pressed != i)
            textCentered(b.0, x + b.1, y + DirReq.btnY, b.2, 12, fg: Pen.black)
        }
    }
}
