import AppKit

/// Verzeichnispuffer (bis zu 100 je Lister) – Pfeile im Pfadfeld, Alt+links/rechts, Tiny-Button P (Bufferlist / RMB ClearBuffers).
struct Buf { var url: URL; var top: Int; var sel: Set<String>; var cache: [Entry]? = nil }

extension Lister {
    func storeCurrent() {
        guard bi < buffers.count else { return }
        buffers[bi] = Buf(url: url, top: top, sel: Set(selected.compactMap { $0 < entries.count ? entries[$0].name : nil }), cache: entries)
    }
    func loadCurrent() {
        let b = buffers[bi]
        url = b.url
        if !Sys.on("reread"), let c = b.cache { entries = c } else { read() }
        selected = Set(entries.indices.filter { b.sel.contains(entries[$0].name) })
        top = min(b.top, max(0, entries.count - L.lines))
    }
    /// `viaBuffers`: false = Puffer nicht benutzen (Einstellung „Springen ...“), der aktuelle Puffer wird ersetzt
    func enter(_ path: URL, viaBuffers: Bool = true) {
        storeCurrent()
        let maxBuf = max(1, min(100, Int(Sys.s["buf"] ?? "") ?? 10))
        if viaBuffers, let k = buffers.firstIndex(where: { $0.url == path }) { bi = k }
        else if !viaBuffers || !Sys.on("emptybuf") { buffers[bi] = Buf(url: path, top: 0, sel: []) }
        else {
            buffers.insert(Buf(url: path, top: 0, sel: []), at: bi + 1); bi += 1
            while buffers.count > maxBuf { buffers.removeFirst(); bi = max(0, bi - 1) }
        }
        loadCurrent()
    }
    /// Vorheriger (-1) / nächster (+1) Puffer, zyklisch
    func goBuffer(_ d: Int) {
        guard buffers.count > 1 else { return }
        storeCurrent()
        bi = (bi + d + buffers.count) % buffers.count
        loadCurrent()
    }
    func jumpBuffer(_ i: Int) {
        guard i >= 0, i < buffers.count else { return }
        storeCurrent(); bi = i; loadCurrent()
    }
    func clearBuffers() {
        storeCurrent()
        buffers = [buffers[bi]]; bi = 0
    }
    /// Auswahl vor der letzten Operation wieder herstellen (R = Reselect)
    func reselect() {
        selected = Set(entries.indices.filter { lastSel.contains(entries[$0].name) })
    }
}

/// Pufferliste (Tiny-Button P; Screenshot des Nutzers): Der Lister zeigt statt der Dateien die Puffer als blaue Pfadzeilen
/// („RAM:DOpus/s/“) unter der Kopfzeile „<Verzeichnis-Puffer>“; ein Klick springt in den Puffer, jeder andere Klick schließt die Liste.
enum BufferList {
    static let itemH = L.font
    static var maxRows: Int { L.lines }
    static func x(_ lister: Int) -> Int { L.listerX(lister) }
    static var width: Int { L.listerW }
    /// Geräteliste (Rechtsklick auf S, GetDevices): (Name, Art, Ziel, Assign?) – solange gesetzt, zeigt die Liste diese Zeilen statt der Puffer
    static var title: String?      // eigene Kopfzeile (z. B. Elternverzeichnisse)
    static var dev: [(name: String, tag: String, url: URL, assign: Bool)]?
    /// Verzeichnisbaum (Rechtsklick auf A, DirTree): je Zeile Name, Ziel, Tiefe und je Ebene „letztes Kind?“
    static var tree: [(name: String, url: URL, last: [Bool], first: Bool)]?
    static func count(_ l: Lister) -> Int { tree?.count ?? dev?.count ?? l.buffers.count }
    static var off: Int?        // Scrollstand der offenen Liste (nil = um den aktuellen Puffer zentriert)
    static func first(_ l: Lister) -> Int { max(0, min(count(l) - maxRows, off ?? ((dev != nil || tree != nil ? 0 : l.bi) - maxRows / 2))) }
    static func scroll(_ l: Lister, _ d: Int) { off = max(0, min(count(l) - maxRows, first(l) + d)) }
    static func rowCount(_ l: Lister) -> Int { min(maxRows, count(l)) }
    static func itemAt(_ lister: Int, _ l: Lister, _ px: Int, _ py: Int) -> Int? {
        guard px >= x(lister), px < x(lister) + width, py >= L.listY else { return nil }
        let r = (py - L.listY) / itemH
        return r < rowCount(l) ? first(l) + r : nil
    }
    /// „Volume:Pfad/“ wie im Amiga-Original
    static func label(_ u: URL) -> String {
        let mount = (try? u.resourceValues(forKeys: [.volumeURLKey]))?.volume?.path ?? "/"
        let name = (try? u.resourceValues(forKeys: [.volumeNameKey]))?.volumeName ?? "Disk"
        let rel = u.path.hasPrefix(mount) ? String(u.path.dropFirst(mount.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/")) : u.path
        return name + ":" + (rel.isEmpty ? "" : rel + "/")
    }
}

extension Renderer {
    func drawBufferList(_ s: AppState) {
        guard let li = s.bufListLister else { return }
        let l = s.listers[li]
        let x0 = BufferList.x(li), w = BufferList.width
        // Kopfzeile
        let dcol = Sys.col(s.active == li ? 1 : 2)
        let hx = li == 0 ? 0 : L.midX + L.sliderW + 2, hw = li == 0 ? L.midX + L.sliderW : L.width - hx
        fill(hx, L.diskY, hw, L.diskH, dcol.bg)
        text(BufferList.title ?? (BufferList.tree != nil ? "<Verzeichnisbaum>" : BufferList.dev != nil ? "<Laufwerke>" : "<Verzeichnis-Puffer>"), hx + 2, L.diskY, fg: dcol.fg)
        // Liste
        fill(x0, L.listY, w, L.listH, Pen.grey)
        let f = BufferList.first(l)
        clipped(x0, L.listY, w, L.listH) {
            for r in 0..<BufferList.rowCount(l) {
                let idx = f + r, y = L.listY + r * BufferList.itemH
                let hot = s.bufListItem == idx
                if let tr = BufferList.tree {
                    let n = tr[idx], d = n.last.count - 1
                    let rc = Sys.col(hot ? 3 : 4)
                    if hot { fill(x0, y, w, BufferList.itemH, rc.bg) }
                    let ink = hot ? Pen.white : rc.fg
                    // Linien 2 px breit (Original); jeder Ast beginnt am Zeilenanfang (auch der erste Eintrag; nur der letzte Eintrag endet als Winkel in der Zeilenmitte)
                    for k in 0..<d where !n.last[k] { fill(x0 + 6 + 24 * k, y, 2, BufferList.itemH, ink) }
                    let cx = x0 + 6 + 24 * d
                    let top = 0
                    fill(cx, y + top, 2, (n.last[d] ? 5 : BufferList.itemH) - top, ink)
                    fill(cx, y + 4, 19, 1, ink)
                    text(n.name, cx + 20, y, fg: rc.fg)
                    continue
                }
                if let d = BufferList.dev {
                    let rc = Sys.col(hot ? (d[idx].assign ? 3 : 5) : (d[idx].assign ? 4 : 6))
                    if hot { fill(x0, y, w, BufferList.itemH, rc.bg) }
                    text(d[idx].name, x0 + 4, y, fg: rc.fg)
                    text(d[idx].tag, x0 + w - 4 - Renderer.textWidth(d[idx].tag), y, fg: rc.fg)
                    continue
                }
                let rc = Sys.col(hot ? 3 : 4)
                if hot { fill(x0, y, w, BufferList.itemH, rc.bg) }
                text(BufferList.label(l.buffers[idx].url), x0 + 4, y, fg: rc.fg)
            }
        }
    }
}
