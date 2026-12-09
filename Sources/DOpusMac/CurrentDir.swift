import Foundation

extension AppState {
    /// Project → Current dir (Screenshot des Nutzers): „Neues aktuelles Verzeichnis eingeben“ mit Lupe (Ordner wählen),
    /// Eingabefeld (vorbelegt mit dem aktuellen Pfad), Weiter / Abbrechen. Wechselt das Verzeichnis des aktiven Listers.
    func currentDirAsk() {
        guard let s = Dialogs.state else { return }
        var q = Requester(lines: ["Neues aktuelles Verzeichnis eingeben"], input: src.url.path, buttons: ["Weiter", "Abbrechen"]); q.browse = true
        let r = Dialogs.run(s, q)
        guard r.result == 0, let t = r.input?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return }
        let u = URL(fileURLWithPath: (t as NSString).expandingTildeInPath)
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue { src.enter(u); updateStatus() }
        else { status = DosError.message(205) }
    }
}
