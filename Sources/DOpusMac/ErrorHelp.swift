import AppKit

/// Tiny-Button „D“ / Project → Error help (Screenshot des Nutzers): fragt eine AmigaDOS-Fehlernummer ab und
/// zeigt den Text in der Statuszeile wie bei echten Fehlern („AmigaDOS-Fehler 203 - Objekt existiert bereits“).
enum DosError {
    static let texts: [Int: String] = [
        103: "Nicht genug freier Speicher", 105: "Task-Tabelle voll", 120: "Argumentzeile ungültig oder zu lang",
        121: "Datei ist kein Objektmodul", 122: "Ungültige residente Bibliothek",
        202: "Objekt in Benutzung", 203: "Objekt existiert bereits", 204: "Verzeichnis nicht gefunden",
        205: "Objekt nicht gefunden", 206: "Ungültige Fensterbeschreibung", 209: "Paketanforderung unbekannt",
        210: "Objektname ungültig", 211: "Ungültiger Objekt-Lock", 212: "Objekt hat nicht den benötigten Typ",
        213: "Disk nicht validiert", 214: "Disk schreibgeschützt", 215: "Umbenennen über Laufwerke hinweg",
        216: "Verzeichnis nicht leer", 217: "Zu viele Ebenen", 218: "Gerät nicht eingebunden", 219: "Suchfehler",
        220: "Kommentar zu lang", 221: "Disk voll", 222: "Objekt vor Löschen geschützt",
        223: "Datei schreibgeschützt", 224: "Datei lesegeschützt", 225: "Keine gültige DOS-Disk",
        226: "Keine Disk im Laufwerk", 232: "Keine weiteren Einträge im Verzeichnis",
    ]
    static func message(_ n: Int) -> String {
        "AmigaDOS-Fehler \(n) - " + (texts[n] ?? "unbekannte Fehlernummer")
    }
}

extension AppState {
    func errorHelp() {
        guard let s = Dialogs.ask("", "AmigaDOS-Fehlernummer eingeben", "") else { return }
        if let n = Int(s.trimmingCharacters(in: .whitespaces)) { status = DosError.message(n) }
        else { status = "Keine gültige Fehlernummer" }
    }
}

extension AppState {
    /// Tiny-Button „F“: Anfrage „Muster für Filter:“; leer = Filter aufheben
    func filterPattern() {
        guard let p = Dialogs.ask("", "Muster für Filter:", src.filter) else { return }
        src.filter = p.trimmingCharacters(in: .whitespaces)
        src.read(); updateStatus()
    }
}
