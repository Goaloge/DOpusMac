import Foundation

extension AppState {
    /// Anzeigename eines Laufwerks (z. B. „Samsung T7“) per `diskutil info`; Fallback: BSD-Name
    static func deviceName(_ bsd: String) -> String {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil"); p.arguments = ["info", "-plist", "/dev/" + bsd]
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = Pipe()
        guard (try? p.run()) != nil else { return bsd }
        let data = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        guard let d = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { return bsd }
        for k in ["MediaName", "IORegistryEntryName"] {
            if let n = (d[k] as? String)?.trimmingCharacters(in: .whitespaces), !n.isEmpty, n != "Untitled" { return n }
        }
        return bsd
    }

    /// Rechtsklick auf S (Handbuch „GetDevices“, Screenshot des Nutzers): der aktive Lister zeigt statt der Dateien die Liste aller
    /// Datenträger („<VOL>“) und der Laufwerksknöpfe/Assigns („<ASN>“, blau); ein Klick wechselt dorthin.
    func showDevices() {
        var rows: [(name: String, tag: String, url: URL, assign: Bool)] = []
        var vols: [URL] = [URL(fileURLWithPath: "/")]
        vols += ((try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: "/Volumes"), includingPropertiesForKeys: nil)) ?? [])
            .filter { (try? $0.resolvingSymlinksInPath().path) != "/" }
        // Geräte (<DEV>): je physischem Laufwerk (Festplatte, USB-Stick, SD-Karte, CD/DVD) ein Eintrag „diskN:“, Ziel = erster Datenträger darauf
        var seen = Set<String>()
        for v in vols {
            var st = statfs()
            guard statfs(v.path, &st) == 0 else { continue }
            let from = withUnsafePointer(to: &st.f_mntfromname) { $0.withMemoryRebound(to: CChar.self, capacity: 1024) { String(cString: $0) } }
            guard from.hasPrefix("/dev/disk") else { continue }
            let digits = from.dropFirst(9).prefix { $0.isNumber }
            let whole = "disk" + digits
            if seen.insert(whole).inserted { rows.append((AppState.deviceName(whole) + ":", "<DEV>", v, false)) }
        }
        for v in vols {
            let name = v.path == "/" ? ((try? v.resourceValues(forKeys: [.volumeNameKey]))?.volumeName ?? "Macintosh HD") : v.lastPathComponent
            rows.append((name + ":", "<VOL>", v, false))
        }
        // <DFR> = „Late“-Assign (Ziel noch nicht vorhanden, wird erst beim Zugriff aufgelöst – Quelltext DLT_LATE): hier ein Knopf, dessen Ordner/Datenträger gerade fehlt
        for d in drives { rows.append((d.label, FileManager.default.fileExists(atPath: d.url.path) ? "<ASN>" : "<DFR>", d.url, true)) }
        BufferList.dev = rows; BufferList.tree = nil; BufferList.title = nil; BufferList.off = nil
        bufListLister = active; bufListItem = nil
    }
}

extension AppState {
    /// Doppelklick auf den Disknamen (Handbuch 1.5.3): Liste aller übergeordneten Verzeichnisse des angezeigten Verzeichnisses;
    /// ein Klick auf einen Eintrag springt dorthin. Oben der Datenträger, unten das aktuelle Verzeichnis.
    func showParents() {
        let l = src
        let vol = l.volumeName
        let parts = l.url.standardizedFileURL.pathComponents.filter { $0 != "/" }
        var comps: [URL] = [URL(fileURLWithPath: "/")]
        for p in parts { comps.append(comps.last!.appendingPathComponent(p)) }
        var rows: [(name: String, tag: String, url: URL, assign: Bool)] = []
        for (i, c) in comps.enumerated() {
            let rel = i == 0 ? "" : comps[1...i].map { $0.lastPathComponent }.joined(separator: "/") + "/"
            rows.append((vol + ":" + rel, i == comps.count - 1 ? "<AKT>" : "<DIR>", c, false))
        }
        BufferList.title = "<Elternverzeichnisse>"
        BufferList.dev = rows; BufferList.tree = nil; BufferList.off = nil
        bufListLister = active; bufListItem = nil
    }
}
