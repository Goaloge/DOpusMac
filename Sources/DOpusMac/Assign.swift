import Foundation

extension AppState {
    /// Assign (Screenshot des Nutzers): „Welchen Laufwerksnamen soll das Verzeichnis tragen?“ – legt für das aktuelle Verzeichnis
    /// einen eigenen Laufwerksknopf (NAME:) an; gleicher Name ersetzt den bisherigen Pfad. Gespeichert wie die Laufwerkseinstellung.
    func assignDrive() {
        let u = src.url
        // Ist dieses Verzeichnis schon per Assign verknüpft (Symlink ~/Assigns/NAME zeigt hierher), hebt ein erneutes Assign es wieder auf
        let fm0 = FileManager.default
        let adir = fm0.homeDirectoryForCurrentUser.appendingPathComponent("Assigns")
        var removed: [String] = []
        for name in (try? fm0.contentsOfDirectory(atPath: adir.path)) ?? [] {
            let link = adir.appendingPathComponent(name)
            guard let dest = try? fm0.destinationOfSymbolicLink(atPath: link.path),
                  URL(fileURLWithPath: dest).standardizedFileURL.path == u.standardizedFileURL.path else { continue }
            try? fm0.removeItem(at: link)
            drives.removeAll { $0.label.caseInsensitiveCompare(name + ":") == .orderedSame && $0.url.standardizedFileURL.path == u.standardizedFileURL.path }
            removed.append(name + ":")
        }
        if !removed.isEmpty {
            saveDrives(); driveScroll = 0
            status = "Assign entfernt: " + removed.joined(separator: ", ")
            return
        }
        let guess = String((u.lastPathComponent.isEmpty ? "ROOT" : u.lastPathComponent).prefix(8)).uppercased()
        guard let s = Dialogs.state else { return }
        let r = Dialogs.run(s, Requester(lines: ["Welchen Laufwerksnamen soll das Verzeichnis tragen?"], input: guess, fresh: true, buttons: ["Weiter", "Abbrechen"]))
        guard r.result == 0, var n = r.input?.trimmingCharacters(in: .whitespaces), !n.isEmpty else { return }
        if n.hasSuffix(":") { n.removeLast() }
        n = String(n.prefix(8)) + ":"
        if let i = drives.firstIndex(where: { $0.label.caseInsensitiveCompare(n) == .orderedSame }) { drives[i].url = u }
        else { drives.append((n, u)) }
        saveDrives()
        // zusätzlich echter Symlink ~/Assigns/NAME -> Verzeichnis (auch im Terminal und in anderen Programmen nutzbar)
        let fm = FileManager.default
        let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Assigns")
        let link = dir.appendingPathComponent(String(n.dropLast()))
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if (try? fm.destinationOfSymbolicLink(atPath: link.path)) != nil { try? fm.removeItem(at: link) }
        let linked = (try? fm.createSymbolicLink(at: link, withDestinationURL: u)) != nil
        driveScroll = max(0, ((drives.count - 1) / L.rows) * L.rows)
        status = "\(n) = \(u.path)" + (linked ? "  (~/Assigns/\(n.dropLast()))" : "")
    }
}
