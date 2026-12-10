import AppKit

/// Schalter für Funktionen, die erst nach einer Sicherheitsabfrage laufen. Eine Merkdatei statt der Einstellungen:
/// so schaltet auch ein Import fremder Einstellungen nichts davon ein.
enum EnSwitch: String, CaseIterable {
    case automation = "automatisierung-an", admin = "administrator-an"
    var title: String { self == .admin ? "Administratorrechte erlauben" : "Automatisierung (Ordner-Überwachung) erlauben" }
    var warning: String {
        self == .admin
            ? "DOpusMac darf dann auf deine Anweisung Dateien mit Administratorrechten kopieren, verschieben und in den Papierkorb legen – auch solche, die dir sonst verwehrt sind. Ein Versehen kann Programme oder das System beschädigen. Vor jeder Aktion fragt DOpusMac nach, danach verlangt macOS dein Passwort."
            : "Die angelegten Regeln bearbeiten dann neue Dateien von selbst, ohne Rückfrage: verschieben, kopieren, umbenennen oder an einen Kurzbefehl geben. Schalte das nur ein, wenn du deine Regeln kennst."
    }
    private var file: URL { EnStore.dir.appendingPathComponent(rawValue) }
    var on: Bool { FileManager.default.fileExists(atPath: file.path) }
    func set(_ v: Bool) {
        if v { try? FileManager.default.createDirectory(at: EnStore.dir, withIntermediateDirectories: true); FileManager.default.createFile(atPath: file.path, contents: nil) }
        else { try? FileManager.default.removeItem(at: file) }
        if self == .automation { EnWatcher.shared.start() }
    }
    /// Einschalten nur nach Bestätigung, Ausschalten sofort. Gibt den neuen Stand zurück.
    @discardableResult func ask(_ v: Bool) -> Bool {
        if v && !on {
            let a = NSAlert(); a.alertStyle = .critical; a.messageText = title + "?"; a.informativeText = warning
            a.addCancel(); a.addButton(withTitle: "Einschalten")
            if a.runModal() != .alertSecondButtonReturn { return false }
        }
        set(v)
        return v
    }
}

enum EnAdmin {
    enum Action: String { case copy, move, trash }

    /// Eigentliche Systemordner und die obersten Ordner selbst bleiben tabu.
    static func forbidden(_ u: URL) -> Bool {
        let p = path(u), home = NSHomeDirectory()
        if p == home || p.split(separator: "/").count < 2 { return true }
        let system = ["/system", "/bin", "/sbin", "/usr", "/etc", "/var/db", "/var/root", "/library/apple", "/dev", "/cores"]
        // macOS nennt /private/etc auch /etc, und die Schreibweise ist egal
        var low = p.lowercased(); if low.hasPrefix("/private/") { low.removeFirst("/private".count) }
        return system.contains { low == $0 || low.hasPrefix($0 + "/") } && !low.hasPrefix("/usr/local/")
    }
    /// Verknüpfungen im Weg auflösen, die Datei selbst aber nicht.
    static func path(_ u: URL) -> String {
        u.deletingLastPathComponent().resolvingSymlinksInPath().appendingPathComponent(u.lastPathComponent).standardizedFileURL.path
    }
    static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// Der Shell-Befehl für alle Dateien; wirft, wenn eine davon nicht erlaubt ist. Überschrieben wird nie.
    static func command(_ action: Action, _ files: [URL], to dir: URL?) throws -> String {
        func fail(_ s: String) -> NSError { NSError(domain: "DOpusMac", code: 1, userInfo: [NSLocalizedDescriptionKey: s]) }
        var taken = Set<String>(), parts: [String] = []
        for f in files {
            if EnArchive.contains(f) { throw fail("Archive sind nur lesbar") }
            if action != .copy && forbidden(f) { throw fail("Geschützt: \(f.path)") }
            let target: URL
            if action == .trash { target = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash") }
            else { guard let d = dir else { throw fail("Kein Ziel") }; target = d.resolvingSymlinksInPath() }
            var to = target.appendingPathComponent(f.lastPathComponent)
            if action != .trash && forbidden(to) { throw fail("Geschütztes Ziel: \(to.path)") }
            if (path(to) + "/").hasPrefix(path(f) + "/") { throw fail("Ziel liegt in der Quelle oder ist sie selbst") }
            var n = 2
            while (try? FileManager.default.attributesOfItem(atPath: to.path)) != nil || taken.contains(to.path.lowercased()) {
                if action != .trash { throw fail("Gibt es schon: \(to.lastPathComponent)") }
                let e = f.pathExtension, b = f.deletingPathExtension().lastPathComponent
                to = target.appendingPathComponent(e.isEmpty ? "\(b) \(n)" : "\(b) \(n).\(e)"); n += 1
            }
            taken.insert(to.path.lowercased())
            let tool = action == .copy ? "/bin/cp -R -p -n" : "/bin/mv -n"
            parts.append("[ ! -e \(quote(to.path)) ] && \(tool) -- \(quote(path(f))) \(quote(to.path))")
        }
        guard !parts.isEmpty else { throw fail("Nichts markiert") }
        return parts.joined(separator: " && ")
    }

    /// Führt den Befehl aus; das Passwort fragt macOS selbst ab, das Programm sieht es nie.
    static func run(_ command: String, _ done: @escaping (String?) -> Void) {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "on run argv", "-e", "do shell script (item 1 of argv) with prompt \"DOpusMac möchte Dateien mit Administratorrechten bearbeiten.\" with administrator privileges", "-e", "end run", command]
        let err = Pipe(); p.standardError = err; p.standardOutput = FileHandle.nullDevice
        do { try p.run() } catch { done(error.localizedDescription); return }
        DispatchQueue.global().async {
            let text = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            p.waitUntilExit()
            DispatchQueue.main.async { done(p.terminationStatus == 0 ? nil : text.contains("-128") ? "Abgebrochen" : text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
    }
}
