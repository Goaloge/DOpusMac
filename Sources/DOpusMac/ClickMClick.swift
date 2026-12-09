import AppKit

extension AppState {
    /// Click-M-Click / Click-Drag-Release: der Eintrag im Fenster `from` wird auf das andere Fenster „gelegt“.
    /// Verzeichnis: wird im anderen Fenster gelesen (das dann aktiv wird). Datei: Ereignis „Click-M-Click“ der Dateityp-Einstellung
    /// (z. B. Archiv entpacken); ohne Ereignis passiert nichts. Liefert true, wenn etwas ausgeführt wurde.
    @discardableResult
    func clickMClick(from: Int, row: Int) -> Bool {
        guard from >= 0, from < 2, listers.indices.contains(1 - from) else { return false }
        let src = listers[from], dst = listers[1 - from]
        guard row >= 0, row < src.entries.count else { return false }
        let e = src.entries[row]
        let u = src.url.appendingPathComponent(e.name)
        if e.isDir {
            dst.enter(u); active = 1 - from; status = "Click-M-Click: \(e.name)"
            updateStatus(); return true
        }
        if let ev = FileTypes.event(for: e.name, "Click-M-Click") {
            active = from; src.selected = [row]; runEvent(ev); return true
        }
        return false
    }
}

extension AppState {
    /// Click-M-Click von Disknamen: swap = false: das Fenster `from` wird ins andere kopiert (das andere liest dasselbe Verzeichnis),
    /// swap = true: beide Fenster tauschen ihre Plätze.
    func mirrorWindows(from: Int, swap: Bool) {
        guard from >= 0, from < 2, listers.count >= 2 else { return }
        if swap {
            listers.swapAt(0, 1); active = 1 - active
        } else {
            listers[1 - from].enter(listers[from].url)
        }
        updateStatus()
        status = swap ? "Fenster getauscht" : "Fenster kopiert"
    }
}
