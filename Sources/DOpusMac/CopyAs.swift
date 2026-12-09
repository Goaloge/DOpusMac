import AppKit

/// Rechtsklick-Befehle der Standard-Knopfbank: Copy As, Move As, Clone, Loop Play, Add Icon (nach Handbuch).
extension AppState {
    /// Copy As / Move As (Ziel = anderes Fenster) und Clone (Ziel = selbes Verzeichnis, Vorschlag „Kopie von …“):
    /// für jeden markierten Eintrag wird ein neuer Name erfragt.
    func copyAs(move: Bool, clone: Bool = false) {
        let fm = FileManager.default
        let ns = names2()
        guard !ns.isEmpty else { opusError("Nichts ausgewählt"); return }
        let destDir = clone ? src.url : dst.url
        var done = 0
        for n in ns {
            let proposal = clone ? "Kopie von " + n : n
            guard let r = Dialogs.ask("", clone ? "Name für den Klon von \(n):" : "Neuer Name für \(n):", proposal) else { break }
            let new = r.trimmingCharacters(in: .whitespaces)
            if new.isEmpty || new.contains("/") { continue }
            let from = src.url.appendingPathComponent(n), to = destDir.appendingPathComponent(new)
            if from == to { continue }
            if fm.fileExists(atPath: to.path) {
                status = "AmigaDOS-Fehler 203 - Objekt existiert bereits"
                if Dialogs.choose(["Datei \"\(new)\" existiert bereits! Ersetzen?"], ["Ersetzen", "Abbrechen"], wide: true) != 0 { continue }
                _ = try? fm.trashItem(at: to, resultingItemURL: nil)
            }
            do {
                if move { try fm.moveItem(at: from, to: to) } else { try fm.copyItem(at: from, to: to) }
                done += 1
            } catch { osError(error); break }
        }
        src.read(); dst.read()
        if done > 0 { status = "\(done) Objekte \(move ? "verschoben" : "kopiert")" }
    }

    /// Loop Play: ausgewählte Audiodateien nacheinander in Endlosschleife (afplay); erneuter Klick beendet die Wiedergabe.
    func loopPlay() {
        if let p = loopProcess, p.isRunning { p.terminate(); loopProcess = nil; status = "Wiedergabe beendet"; return }
        let files = names2().map { src.url.appendingPathComponent($0).path }
        guard !files.isEmpty else { opusError("Nichts ausgewählt"); return }
        let q = files.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined(separator: " ")
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while true; do for f in \(q); do /usr/bin/afplay \"$f\" || exit 1; done; done"]
        do { try p.run(); loopProcess = p; status = "Loop Play: \(files.count) Datei(en) – nochmal klicken zum Beenden" } catch { osError(error) }
    }
}
