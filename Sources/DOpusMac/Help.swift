import AppKit

/// Hilfe-Modus (Screenshot des Nutzers): „?“ bzw. Project → Help! → Statuszeile fordert zur Funktionswahl auf;
/// ein Klick auf einen Bank-Knopf zeigt „Kurzbefehl:…“ und eine Erklärung (auch zum Rechtsklick-Befehl, markiert mit **).
enum HelpText {
    static let prompt = "Funktion anwählen zu der du Hilfe benötigst.  Nochmals Hilfe zum Abbrechen."
    static let texts: [String: String] = [
        "All": "Wählt alle Dateien und Verzeichnisse im aktiven Lister aus.",
        "None": "Hebt die Auswahl im aktiven Lister vollständig auf.",
        "Toggle": "Kehrt die Auswahl um: Gewählte werden abgewählt und umgekehrt.",
        "Parent": "Wechselt im aktiven Lister in das übergeordnete Verzeichnis.",
        "Root": "Wechselt im aktiven Lister in die oberste Ebene des Laufwerks.",
        "Copy": "Kopiert die ausgewählten Dateien und Verzeichnisse in das Verzeichnis des anderen Listers. Existiert eine Datei schon, werden Sie gefragt, was geschehen soll.",
        "Move": "Verschiebt die ausgewählten Einträge in das Verzeichnis des anderen Listers.",
        "Copy As": "Kopiert die ausgewählten Einträge unter einem neuen Namen, den Sie für jede Datei eingeben.",
        "Move As": "Verschiebt die ausgewählten Einträge und fragt dabei für jeden nach einem neuen Namen.",
        "Clone": "Legt eine Kopie der Auswahl im selben Verzeichnis an.",
        "Rename": "Benennt die ausgewählten Einträge um. Für jeden Eintrag erscheint eine Namensabfrage.",
        "Makedir": "Legt im aktiven Lister ein neues Verzeichnis an. Der Name wird abgefragt.",
        "DELETE": "Legt die ausgewählten Einträge nach Bestätigung in den Papierkorb.",
        "Comment": "Setzt oder ändert den Kommentar der ausgewählten Dateien.",
        "Datestamp": "Ändert das Datum der ausgewählten Dateien. Bleibt die Eingabe leer, wird das aktuelle Datum benutzt.",
        "Protect": "Ändert die Schutzbits (Lesen, Schreiben, Ausführen, Löschen, Versteckt, Archiviert) der ausgewählten Einträge.",
        "Icon Info": "Zeigt Informationen zum Eintrag samt Kommentar und Schutzbits und erlaubt, sie zu ändern.",
        "Extract": "Entpackt ausgewählte Archive (zip, tar) in das Verzeichnis des anderen Listers. Die Ausgabe erscheint in einem eigenen Fenster.",
        "Read": "Zeigt die ausgewählten Textdateien nacheinander an.",
        "ANSI Read": "Zeigt Textdateien mit Farb- und Steuerzeichen an.",
        "Hex Read": "Zeigt die ausgewählten Dateien als Hexdump an.",
        "Show": "Zeigt die ausgewählten Bilddateien nacheinander an.",
        "Play": "Spielt die ausgewählten Audio- oder Videodateien ab.",
        "Loop Play": "Spielt die ausgewählten Audiodateien fortlaufend in einer Schleife ab.",
        "Edit": "Öffnet die ausgewählten Dateien im eingestellten Editor.",
        "Print": "Druckt die ausgewählten Dateien.",
        "Run": "Startet die ausgewählten Dateien, eine nach der anderen. Für jede Datei können Sie vorher Parameter eingeben.",
        "Hunt": "Sucht nach einer Datei in den Verzeichnissen unterhalb des aktiven Listers.",
        "Search": "Durchsucht alle gewählten Dateien und Verzeichnisse nach einer Zeichenkette, die auch Jokerzeichen enthalten darf.",
        "Assign": "Verwaltet die Laufwerkskürzel (Gerätenamen) und ihre Pfade.",
        "Check Fit": "Prüft, ob die Auswahl auf das Zielvolume passt, und meldet freien Platz und Größe.",
        "GetSizes": "Ermittelt die Größe der ausgewählten Verzeichnisse und zeigt sie in der Liste an.",
        "ClearSizes": "Entfernt die mit GetSizes ermittelten Verzeichnisgrößen wieder.",
        "Add Icon": "Legt zu den ausgewählten Dateien ein Piktogramm an.",
        "New File": "Legt eine neue, leere Datei im aktiven Lister an.",
    ]
}

extension AppState {
    func toggleHelp() {
        helpMode.toggle()
        if helpMode { status = HelpText.prompt } else { updateStatus() }
    }
    /// Hilfe zu einem Bank-Knopf (Slot 0..<42)
    func showHelp(slot: Int) {
        helpMode = false; updateStatus()
        let l = DefaultBank.lmb[slot], r = DefaultBank.rmb[slot]
        guard !l.isEmpty || !r.isEmpty else { return }
        var lines: [String] = []
        let key = DefaultBank.lmbKey[slot]
        if !key.isEmpty { lines.append("Kurzbefehl:" + Hotkeys.display(key)); lines.append("") }
        if !l.isEmpty { lines += Dialogs.wrapLines(HelpText.texts[l] ?? "Eigener Befehl: " + DefaultBank.lmbCmd[slot]) }
        if !r.isEmpty { lines.append("**" + r); lines += Dialogs.wrapLines(HelpText.texts[r] ?? "Eigener Befehl: " + DefaultBank.rmbCmd[slot]) }
        lines.append("")
        lines += Dialogs.wrapLines("Für weitere Informationen sehen Sie bitte im Handbuch nach.")
        let req = Requester(lines: lines, buttons: ["Weiter"])
        _ = Dialogs.run(self, req)
    }
}
