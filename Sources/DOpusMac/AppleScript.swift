import Foundation

extension AppState {
    /// Linksklick auf A (Original: ARexx – Skript starten oder Befehl ausführen): am Mac AppleScript. Eingabe = Pfad einer
    /// Skriptdatei (.scpt/.applescript) oder ein einzeiliger AppleScript-Befehl; das Ergebnis erscheint in der Statuszeile.
    func appleScript() {
        guard let s = Dialogs.state else { return }
        var q = Requester(lines: ["AppleScript-Datei oder -Befehl eingeben"], input: lastAppleScript, buttons: ["Weiter", "Abbrechen"])
        q.browse = true; q.browseFiles = true
        let r = Dialogs.run(s, q)
        guard r.result == 0, let t = r.input?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return }
        lastAppleScript = t
        let path = (t as NSString).expandingTildeInPath
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = FileManager.default.fileExists(atPath: path) ? [path] : ["-e", t]
        let out = Pipe(), err = Pipe(); p.standardOutput = out; p.standardError = err
        do {
            try p.run(); p.waitUntilExit()
            let o = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let e = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if p.terminationStatus == 0 { status = o.isEmpty ? "AppleScript fertig" : "AppleScript: " + (o.components(separatedBy: "\n").first ?? o) }
            else { status = "AppleScript-Fehler: " + (e.components(separatedBy: "\n").first ?? e) }
        } catch { status = error.localizedDescription }
        let msg = status
        DispatchQueue.main.async { self.status = msg; Dialogs.view?.needsDisplay = true }
    }
}
