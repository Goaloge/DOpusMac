import Foundation

extension AppState {
    /// Hunt (Handbuch, Kap. Hunt): fragt nach einem Dateimuster (Wildcards), durchsucht die markierten Verzeichnisse samt Unterverzeichnissen
    /// (ohne Markierung alle Verzeichnisse des aktiven Listers); bei einem Treffer: Verzeichnis betreten (dort werden alle passenden
    /// Einträge ausgewählt) oder weitersuchen.
    func hunt() {
        let l = src
        guard let q = Dialogs.ask("Hunt", "Muster für gesuchten Dateinamen eingeben", huntPattern), !q.isEmpty else { return }
        huntPattern = q
        let tops = (l.selected.isEmpty ? Array(l.entries.indices) : l.selected.sorted()).filter { l.entries[$0].isDir }
        guard !tops.isEmpty else { status = "Hunt: kein Verzeichnis ausgewählt"; return }
        let fm = FileManager.default
        func match(_ name: String) -> Bool { fnmatch(q, name, FNM_CASEFOLD) == 0 }
        var queue = tops.map { l.url.appendingPathComponent(l.entries[$0].name) }
        var checked = 0
        while !queue.isEmpty {
            let dir = queue.removeFirst()
            let kids = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
            checked += 1
            if checked % 20 == 0 { let r0 = dir.path.hasPrefix(l.url.path) ? String(dir.path.dropFirst(l.url.path.count)).drop(while: { $0 == "/" }) : Substring(dir.path)
                status = l.volumeName + ":" + r0; Dialogs.view?.display() }
            let hits = kids.filter { match($0.lastPathComponent) }.map { $0.lastPathComponent }
            for k in kids where (try? k.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true { queue.append(k) }
            guard !hits.isEmpty else { continue }
            let root = l.url.path
            let rel = dir.path.hasPrefix(root) ? String(dir.path.dropFirst(root.count)).drop(while: { $0 == "/" }) : Substring(dir.path)
            let shown = l.volumeName + ":" + rel + (rel.isEmpty ? "" : "/")
            for h in hits {
                let c = Dialogs.choose(["Habe die Datei \"\(h)\" gefunden.", "Verzeichnis \"\(shown)\"", "Dorthin springen?"], ["Weiter", "überspr.", "Abbrechen"])
                if c == 0 {
                    l.enter(dir)
                    l.selected = Set(l.entries.indices.filter { hits.contains(l.entries[$0].name) })
                    updateStatus(); return
                }
                if c != 1 { status = "Hunt abgebrochen"; return }
            }
        }
        if let s = Dialogs.state { _ = Dialogs.run(s, Requester(lines: ["Datei leider nicht gefunden!"], buttons: ["Weiter"])) }
        status = "AmigaDOS-Fehler 205 - Objekt nicht gefunden"
    }
}
