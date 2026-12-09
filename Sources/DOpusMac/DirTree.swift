import Foundation

extension AppState {
    /// Rechtsklick auf A (Handbuch „DirTree“, Screenshot des Nutzers): „<Verzeichnisbaum>“ – alle Unterverzeichnisse des angezeigten
    /// Verzeichnisses als Baum; ein Klick auf einen Eintrag wechselt dorthin, jeder andere Klick schließt die Ansicht.
    func showDirTree() {
        var rows: [(name: String, url: URL, last: [Bool], first: Bool)] = []
        let fm = FileManager.default
        func walk(_ dir: URL, _ last: [Bool]) {
            guard last.count < 8, rows.count < 600 else { return }
            let kids = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? [])
                .filter { let v = try? $0.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]); return v?.isDirectory == true && v?.isPackage != true }
                .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
            for (i, k) in kids.enumerated() {
                let isLast = i == kids.count - 1
                rows.append((k.lastPathComponent, k, last + [isLast], i == 0))
                walk(k, last + [isLast])
            }
        }
        walk(src.url, [])
        guard !rows.isEmpty else { status = "Keine Unterverzeichnisse"; return }
        BufferList.tree = rows; BufferList.dev = nil; BufferList.title = nil; BufferList.off = nil
        bufListLister = active; bufListItem = nil
    }
}
