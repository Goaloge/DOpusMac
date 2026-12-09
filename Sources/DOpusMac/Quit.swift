import AppKit

extension AppState {
    /// Quit (Menü Project und Tiny-Button „Q“; Screenshot des Nutzers): Anfrage „DirectoryOpus wirklich verlassen?“ mit Quit / Abbrechen
    func quitAsk() {
        guard let s = Dialogs.state else { NSApp.terminate(nil); return }
        if Dialogs.run(s, Requester(lines: ["DirectoryOpus wirklich verlassen?"], buttons: ["Quit", "Abbrechen"])).result == 0 { NSApp.terminate(nil) }
    }
}
