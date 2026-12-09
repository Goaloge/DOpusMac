import Foundation

extension AppState {
    /// Check Fit (Screenshot des Nutzers): Statuszeile „Bytes benötigt: … Bytes frei: … Genug für …%“.
    /// Benötigt wird die Größe der Auswahl (ohne Auswahl: alle Einträge) des aktiven Listers, frei ist der Platz am Ziel (anderer Lister).
    func checkFit() {
        let l = src
        let sel = l.selected.isEmpty ? Array(l.entries.indices) : l.selected.sorted()
        let urls = sel.map { l.url.appendingPathComponent(l.entries[$0].name) }
        let target = dst.url
        status = "Berechne Platzbedarf..."
        DispatchQueue.global().async {
            var need: Int64 = 0
            let fm = FileManager.default
            for u in urls {
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: u.path, isDirectory: &isDir) else { continue }
                if !isDir.boolValue { need += Int64((try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0); continue }
                if let en = fm.enumerator(at: u, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) {
                    for case let f as URL in en {
                        let v = try? f.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                        if v?.isRegularFile == true { need += Int64(v?.fileSize ?? 0) }
                    }
                }
            }
            let free = Int64((try? target.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? 0)
            let pct = need > 0 ? min(100.0, Double(free) * 100 / Double(need)) : 100.0
            DispatchQueue.main.async {
                self.status = "Bytes benötigt:  \(need)  Bytes frei:  \(free)  Genug für \(String(format: "%.1f", pct))%"
            }
        }
    }
}
