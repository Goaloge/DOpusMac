import AppKit

// ---- System-Seiten (Seite 8 Verzeichnisse, 9 Uhren, 10 Bilder,Sounds) – Layout aus OSSC 0010-0012
struct SysItem { let kind: String; let key: String; let idx: Int; let label: String; let x: Int; let y: Int; let a: Int }

enum Sys {
    static let pages = ["Verzeichnisse", "Uhren", "Bilder,Sounds"]
    static let left = ["AmigaDOS", "Uhren", "Verzeichnisse", "DOpus-Hotkey", "Piktogramme", "Module", "Muster", "Startwerte", "Bilder,Sounds"]
    static let sysPages: [String: Int] = ["AmigaDOS": 15, "Verzeichnisse": 8, "Uhren": 9, "Bilder,Sounds": 10, "DOpus-Hotkey": 16, "Piktogramme": 17, "Module": 18, "Muster": 19, "Startwerte": 20]
    static let funcPages: [String: Int] = ["Kopieren": 21, "Löschen": 22, "List-Format": 23, "Datumsformat": 24, "Dialogfenster": 25, "Handhabung": 26, "Piktogramme": 27, "Refresh": 28]
    /// Zielseite eines Buttons der linken Spalte; die Spalten von System (8-20) und Funktion (21+) teilen sich Namen („Piktogramme“)
    static func pageOf(_ id: String, from page: Int) -> Int? { page >= 21 ? funcPages[id] : sysPages[id] }
    static let modNames = ["ConfigOpus", "Diskcopy, Format, Install", "IconInfo", "Print, Printdir"]
    static let pikNames = ["Ordner", "Programm", "Dokument", "ZIP archive", "TAR archive", "DMG image", "Icon"]
    static func real(_ k: String) -> String { (k == "pikIcon" || k == "pikProg") ? k + String(v["pikSel"] ?? 0) : k }
    static let textKeys: Set<String> = ["startL", "startR", "startRun", "startOpen", "startCfg", "patShow", "patHide", "shell", "window", "script", "hotkey", "pikIcon", "pikProg"]
    static let items: [Int: [SysItem]] = [
        28: [SysItem(kind: "t", key: "", idx: 0, label: "Fortschrittsanzeige...", x: 159, y: 33, a: 0),
             SysItem(kind: "c", key: "refPct", idx: 0, label: "Prozentanzeige einschalten.", x: 236, y: 45, a: 272),
             SysItem(kind: "c", key: "refEach", idx: 0, label: "Prozentanzeige für jedes File (Copy)", x: 236, y: 58, a: 272),
             SysItem(kind: "t", key: "", idx: 0, label: "Beim Bearbeiten von Dateien...", x: 159, y: 84, a: 0),
             SysItem(kind: "c", key: "refTitle", idx: 0, label: "Dateinamen in der Titelzeile linksjustieren.", x: 236, y: 97, a: 272),
             SysItem(kind: "c", key: "refRoll", idx: 0, label: "Verzeichnisfenster mitrollen.", x: 236, y: 110, a: 272),
             SysItem(kind: "c", key: "refFree", idx: 0, label: "freien Diskspeicher refreshen.", x: 236, y: 123, a: 272),
             SysItem(kind: "t", key: "", idx: 0, label: "Sonstige Optionen...", x: 159, y: 149, a: 0),
             SysItem(kind: "c", key: "refNotify", idx: 0, label: "Verzeichnis-Refresh mit StartNotify().", x: 236, y: 162, a: 272),
             SysItem(kind: "c", key: "refQuarter", idx: 0, label: "Mehr als eine Viertelseite neuzeichnen.", x: 236, y: 175, a: 272),
             SysItem(kind: "c", key: "refScan", idx: 0, label: "Rollbalken beim Scannen refreshen", x: 236, y: 188, a: 272)],
        27: [SysItem(kind: "t", key: "", idx: 0, label: "Sonstige Optionen...", x: 169, y: 88, a: 0),
             SysItem(kind: "c", key: "icoDir", idx: 0, label: "Piktogramme für Verzeichnisse erzeugen.", x: 248, y: 102, a: 283),
             SysItem(kind: "c", key: "icoAll", idx: 0, label: "Alle Operationen auch auf Piktogramme.", x: 248, y: 115, a: 283),
             SysItem(kind: "c", key: "icoAuto", idx: 0, label: "Piktogramme automatisch anwählen.", x: 248, y: 128, a: 283)],
        26: [SysItem(kind: "t", key: "", idx: 0, label: "Sonstige Optionen...", x: 160, y: 69, a: 0),
             SysItem(kind: "c", key: "hdlDrag", idx: 0, label: "Ziehen statt Click-M-Click.", x: 248, y: 82, a: 282),
             SysItem(kind: "c", key: "hdlAttr", idx: 0, label: "Dateiattribute anzeigen.", x: 248, y: 95, a: 282),
             SysItem(kind: "c", key: "hdlDbl", idx: 0, label: "Datei Doppelklicks.", x: 248, y: 108, a: 282),
             SysItem(kind: "c", key: "hdlScroll", idx: 0, label: "Aktivieren durch Rollbalken.", x: 248, y: 121, a: 282)],
        25: [SysItem(kind: "t", key: "", idx: 0, label: "Anzeigen von...", x: 169, y: 85, a: 0),
             SysItem(kind: "c", key: "dlgDos", idx: 0, label: "AmigaDOS-Dialogfenstern.", x: 247, y: 98, a: 283),
             SysItem(kind: "c", key: "dlgOpus", idx: 0, label: "DirOpus Fehler-Dialogfenstern.", x: 247, y: 111, a: 283)],
        24: [SysItem(kind: "t", key: "", idx: 0, label: "Datumsformat...", x: 170, y: 58, a: 0),
             SysItem(kind: "r", key: "dateStyle", idx: 0, label: "TT-MMM-JJ    (23-Jan-93)", x: 249, y: 69, a: 273),
             SysItem(kind: "r", key: "dateStyle", idx: 1, label: "JJ-MM-TT     (93-01-23)", x: 249, y: 79, a: 273),
             SysItem(kind: "r", key: "dateStyle", idx: 2, label: "MM-TT-JJ     (01-23-93)", x: 249, y: 89, a: 273),
             SysItem(kind: "r", key: "dateStyle", idx: 3, label: "TT-MM-JJ     (23-01-93)", x: 249, y: 99, a: 273),
             SysItem(kind: "t", key: "", idx: 0, label: "Sonstige Optionen...", x: 170, y: 123, a: 0),
             SysItem(kind: "c", key: "dateNames", idx: 0, label: "Namen einsetzen (Heute, Gestern, etc.)", x: 249, y: 137, a: 283),
             SysItem(kind: "c", key: "date12", idx: 0, label: "12 Stunden Anzeige", x: 249, y: 150, a: 283)],
        22: [SysItem(kind: "t", key: "", idx: 0, label: "Dialogfenster beim Löschen...", x: 169, y: 59, a: 0),
             SysItem(kind: "c", key: "delStart", idx: 0, label: "zu Anfang.", x: 247, y: 72, a: 283),
             SysItem(kind: "c", key: "delFile", idx: 0, label: "beim Löschen von Dateien.", x: 247, y: 85, a: 283),
             SysItem(kind: "c", key: "delDir", idx: 0, label: "beim Löschen nichtleerer Verzeichnisse.", x: 247, y: 98, a: 283),
             SysItem(kind: "t", key: "", idx: 0, label: "Sonstige Optionen...", x: 169, y: 123, a: 0),
             SysItem(kind: "c", key: "delProt", idx: 0, label: "Schutzbit gegen Löschen ignorieren.", x: 247, y: 137, a: 283)],
        21: [SysItem(kind: "t", key: "", idx: 0, label: "Beim Kopieren von Dateien und Verzeichnissen...", x: 169, y: 34, a: 0),
             SysItem(kind: "c", key: "copySpace", idx: 0, label: "Platzbedarf auf dem Ziellaufwerk prüfen.", x: 196, y: 46, a: 231),
             SysItem(kind: "c", key: "copyArch", idx: 0, label: "Archivbit bei Quelldateien setzen.", x: 196, y: 60, a: 231),
             SysItem(kind: "t", key: "", idx: 0, label: "Von der Quelle übernehmen...", x: 169, y: 85, a: 0),
             SysItem(kind: "c", key: "copyDate", idx: 0, label: "Datumsstempel", x: 247, y: 98, a: 282),
             SysItem(kind: "c", key: "copyProt", idx: 0, label: "Schutzbits", x: 247, y: 111, a: 282),
             SysItem(kind: "c", key: "copyCmt", idx: 0, label: "Kommentar", x: 247, y: 124, a: 282),
             SysItem(kind: "t", key: "", idx: 0, label: "Wenn eine Datei bereits existiert...", x: 169, y: 151, a: 0),
             SysItem(kind: "r", key: "copyRule", idx: 0, label: "Datei immer ersetzen.", x: 247, y: 160, a: 272),
             SysItem(kind: "r", key: "copyRule", idx: 1, label: "Datei nicht ersetzen.", x: 247, y: 170, a: 272),
             SysItem(kind: "r", key: "copyRule", idx: 2, label: "Nur ältere Dateien ersetzen.", x: 247, y: 180, a: 272),
             SysItem(kind: "r", key: "copyRule", idx: 3, label: "Dialogfenster anzeigen.", x: 247, y: 190, a: 272)],
        20: [SysItem(kind: "t", key: "", idx: 0, label: "Verzeichnisse die beim Starten eingelesen werden...", x: 150, y: 63, a: 0),
             SysItem(kind: "l", key: "", idx: 0, label: "Links", x: 0, y: 79, a: 0), SysItem(kind: "b", key: "", idx: 0, label: "", x: 229, y: 77, a: 0), SysItem(kind: "f", key: "startL", idx: 0, label: "", x: 261, y: 77, a: 350),
             SysItem(kind: "l", key: "", idx: 0, label: "Rechts", x: 0, y: 94, a: 0), SysItem(kind: "b", key: "", idx: 0, label: "", x: 229, y: 92, a: 0), SysItem(kind: "f", key: "startR", idx: 0, label: "", x: 261, y: 92, a: 350),
             SysItem(kind: "t", key: "", idx: 0, label: "ARexx-Skripte die ausgeführt werden nach dem...", x: 150, y: 115, a: 0),
             SysItem(kind: "l", key: "", idx: 0, label: "Starten", x: 0, y: 132, a: 0), SysItem(kind: "b", key: "", idx: 0, label: "", x: 229, y: 130, a: 0), SysItem(kind: "f", key: "startRun", idx: 0, label: "", x: 261, y: 130, a: 350),
             SysItem(kind: "l", key: "", idx: 0, label: "Aufklappen", x: 0, y: 148, a: 0), SysItem(kind: "b", key: "", idx: 0, label: "", x: 229, y: 146, a: 0), SysItem(kind: "f", key: "startOpen", idx: 0, label: "", x: 261, y: 146, a: 350),
             SysItem(kind: "l", key: "", idx: 0, label: "Konfig.", x: 0, y: 164, a: 0), SysItem(kind: "b", key: "", idx: 0, label: "", x: 229, y: 162, a: 0), SysItem(kind: "f", key: "startCfg", idx: 0, label: "", x: 261, y: 162, a: 350)],
        19: [SysItem(kind: "t", key: "", idx: 0, label: "Muster für die Verzeichnisfenster...", x: 169, y: 95, a: 0),
             SysItem(kind: "c", key: "hflag", idx: 0, label: "Dateien mit H-Flag verstecken.", x: 249, y: 106, a: 285),
             SysItem(kind: "l", key: "", idx: 0, label: "Anzeigen", x: 0, y: 122, a: 0), SysItem(kind: "f", key: "patShow", idx: 0, label: "", x: 251, y: 120, a: 360),
             SysItem(kind: "l", key: "", idx: 0, label: "Verstecken", x: 0, y: 136, a: 0), SysItem(kind: "f", key: "patHide", idx: 0, label: "", x: 251, y: 134, a: 360)],
        18: [SysItem(kind: "t", key: "", idx: 0, label: "Externe Programm-Module...", x: 202, y: 31, a: 0),
             SysItem(kind: "M", key: "", idx: 0, label: "", x: 201, y: 40, a: 356),
             SysItem(kind: "t", key: "", idx: 0, label: "(\u{20}zeigt an, da\u{DF} das Modul immer geladen wird)", x: 202, y: 99, a: 0),
             SysItem(kind: "v", key: "", idx: 0, label: "", x: 210, y: 99, a: 0)],
        17: [SysItem(kind: "t", key: "", idx: 0, label: "Standard-Piktogramme", x: 142, y: 31, a: 0),
             SysItem(kind: "P", key: "", idx: 0, label: "", x: 140, y: 40, a: 472),
             SysItem(kind: "b", key: "", idx: 0, label: "", x: 140, y: 148, a: 0), SysItem(kind: "f", key: "pikIcon", idx: 0, label: "", x: 172, y: 148, a: 283),
             SysItem(kind: "t", key: "", idx: 0, label: "Standardprogramm...", x: 174, y: 166, a: 0),
             SysItem(kind: "b", key: "", idx: 0, label: "", x: 140, y: 176, a: 0), SysItem(kind: "f", key: "pikProg", idx: 0, label: "", x: 172, y: 176, a: 283),
             SysItem(kind: "Q", key: "", idx: 0, label: "", x: 459, y: 148, a: 153)],
        16: [SysItem(kind: "t", key: "", idx: 0, label: "Directory Opus-Tastenkürzel", x: 138, y: 80, a: 0),
             SysItem(kind: "f", key: "hotkey", idx: 0, label: "", x: 138, y: 92, a: 363),
             SysItem(kind: "k", key: "", idx: 0, label: "Aufnehmen", x: 515, y: 92, a: 102),
             SysItem(kind: "c", key: "midmouse", idx: 0, label: "Mittlere Maustaste abfragen.", x: 138, y: 108, a: 173),
             SysItem(kind: "c", key: "hkGlobal", idx: 0, label: "Hotkeys systemweit aktiv.", x: 138, y: 123, a: 173)],
        15: [SysItem(kind: "t", key: "", idx: 0, label: "Starten von AmigaDOS Programmen...", x: 169, y: 79, a: 0),
             SysItem(kind: "l", key: "", idx: 0, label: "Shell-Befehl", x: 0, y: 94, a: 0),
             SysItem(kind: "b", key: "", idx: 0, label: "", x: 249, y: 92, a: 0), SysItem(kind: "f", key: "shell", idx: 0, label: "", x: 279, y: 92, a: 332),
             SysItem(kind: "l", key: "", idx: 0, label: "Fenster", x: 0, y: 109, a: 0), SysItem(kind: "f", key: "window", idx: 0, label: "", x: 249, y: 107, a: 362),
             SysItem(kind: "l", key: "", idx: 0, label: "Start-Skript", x: 0, y: 124, a: 0),
             SysItem(kind: "b", key: "", idx: 0, label: "", x: 249, y: 122, a: 0), SysItem(kind: "f", key: "script", idx: 0, label: "", x: 279, y: 122, a: 332),
             SysItem(kind: "l", key: "", idx: 0, label: "Opus-Priorität", x: 0, y: 139, a: 0), SysItem(kind: "f", key: "prio", idx: 0, label: "", x: 249, y: 137, a: 86)],
        8: [
        SysItem(kind: "t", key: "", idx: 0, label: "Puffer für die Verzeichnisfenster...", x: 162, y: 32, a: 0),
        SysItem(kind: "t", key: "", idx: 0, label: "Puffer pro Seite", x: 209, y: 46, a: 0),
        SysItem(kind: "f", key: "buf", idx: 0, label: "", x: 343, y: 45, a: 85),
        SysItem(kind: "c", key: "emptybuf", idx: 0, label: "Immer einen leeren Puffer nehmen.", x: 194, y: 60, a: 230),
        SysItem(kind: "c", key: "reread", idx: 0, label: "Geänderte Puffer neu einlesen.", x: 194, y: 72, a: 230),
        SysItem(kind: "t", key: "", idx: 0, label: "Puffer benutzen bei...", x: 162, y: 93, a: 0),
        SysItem(kind: "c", key: "jumpparent", idx: 0, label: "Springen ins Mutter-/Hauptverzeichnis.", x: 194, y: 105, a: 230),
        SysItem(kind: "c", key: "jumpdbl", idx: 0, label: "Springen mit Doppelklick/Click-M-Click.", x: 194, y: 118, a: 230),
        SysItem(kind: "t", key: "", idx: 0, label: "Sonstige Optionen...", x: 162, y: 140, a: 0),
        SysItem(kind: "c", key: "autochg", idx: 0, label: "Auto-Diskwechsler", x: 194, y: 153, a: 230),
        SysItem(kind: "c", key: "autoload", idx: 0, label: "Auto-Disklader", x: 194, y: 166, a: 230),
        SysItem(kind: "c", key: "fullpath", idx: 0, label: "Pfade ausschreiben", x: 194, y: 179, a: 230),
        SysItem(kind: "c", key: "exall", idx: 0, label: "ExAll() benutzen", x: 194, y: 192, a: 230),
        SysItem(kind: "t", key: "", idx: 0, label: "Speicher anzeigen als...", x: 382, y: 152, a: 0),
        SysItem(kind: "r", key: "memfmt", idx: 0, label: "freie Bytes", x: 394, y: 162, a: 420),
        SysItem(kind: "r", key: "memfmt", idx: 1, label: "frei Kilo/Megabytes", x: 394, y: 172, a: 420),
        SysItem(kind: "r", key: "memfmt", idx: 2, label: "freie Blöcke", x: 394, y: 182, a: 420),
        SysItem(kind: "r", key: "memfmt", idx: 3, label: "% frei", x: 394, y: 192, a: 420)],
        9: [
        SysItem(kind: "t", key: "", idx: 0, label: "DirOpus Fußzeile...", x: 173, y: 30, a: 0),
        SysItem(kind: "c", key: "foot0", idx: 0, label: "Speicher-Monitor", x: 233, y: 43, a: 267),
        SysItem(kind: "c", key: "foot1", idx: 0, label: "CPU-Monitor", x: 233, y: 55, a: 267),
        SysItem(kind: "c", key: "foot2", idx: 0, label: "Datum", x: 233, y: 67, a: 267),
        SysItem(kind: "c", key: "foot3", idx: 0, label: "Uhrzeit", x: 233, y: 79, a: 267),
        SysItem(kind: "t", key: "", idx: 0, label: "Im ikonifizierten Zustand...", x: 173, y: 109, a: 0),
        SysItem(kind: "r", key: "icon", idx: 0, label: "Fenster", x: 230, y: 119, a: 253),
        SysItem(kind: "c", key: "ico0", idx: 0, label: "Speicher-Monitor", x: 262, y: 133, a: 296),
        SysItem(kind: "c", key: "ico1", idx: 0, label: "CPU-Monitor", x: 262, y: 145, a: 296),
        SysItem(kind: "c", key: "ico2", idx: 0, label: "Datum", x: 262, y: 157, a: 296),
        SysItem(kind: "c", key: "ico3", idx: 0, label: "Uhrzeit", x: 262, y: 169, a: 296),
        SysItem(kind: "r", key: "icon", idx: 1, label: "Kein Fenster", x: 230, y: 181, a: 253),
        SysItem(kind: "r", key: "icon", idx: 2, label: "AppIcon", x: 230, y: 191, a: 253),
        SysItem(kind: "t", key: "", idx: 0, label: "Speicher anzeigen als...", x: 428, y: 30, a: 0),
        SysItem(kind: "t", key: "", idx: 0, label: "Anzeigeformat...", x: 428, y: 62, a: 0),
        SysItem(kind: "r", key: "mem0", idx: 0, label: "freie Bytes", x: 439, y: 40, a: 462),
        SysItem(kind: "r", key: "mem0", idx: 1, label: "freie Kilobytes", x: 439, y: 50, a: 462),
        SysItem(kind: "r", key: "fmt0", idx: 0, label: "CHIP: und FAST:", x: 439, y: 79, a: 462),
        SysItem(kind: "r", key: "fmt0", idx: 1, label: "C: und F:", x: 439, y: 89, a: 462),
        SysItem(kind: "t", key: "", idx: 0, label: "Speicher anzeigen als...", x: 428, y: 120, a: 0),
        SysItem(kind: "t", key: "", idx: 0, label: "Anzeigeformat...", x: 428, y: 152, a: 0),
        SysItem(kind: "r", key: "mem1", idx: 0, label: "freie Bytes", x: 439, y: 130, a: 462),
        SysItem(kind: "r", key: "mem1", idx: 1, label: "freie Kilobytes", x: 439, y: 140, a: 462),
        SysItem(kind: "r", key: "fmt1", idx: 0, label: "CHIP: und FAST:", x: 439, y: 169, a: 462),
        SysItem(kind: "r", key: "fmt1", idx: 1, label: "C: und F:", x: 439, y: 179, a: 462)],
        10: [
        SysItem(kind: "t", key: "", idx: 0, label: "Anzeigen von Bildern/Animationen (ILBM/ANIM)...", x: 173, y: 26, a: 0),
        SysItem(kind: "c", key: "pic0", idx: 0, label: "Bildschirm schwarz zwischen Bildern.", x: 254, y: 38, a: 288),
        SysItem(kind: "c", key: "pic1", idx: 0, label: "Animationen nicht sofort starten.", x: 254, y: 51, a: 288),
        SysItem(kind: "c", key: "pic2", idx: 0, label: "24-Bit Farbwerte", x: 254, y: 64, a: 288),
        SysItem(kind: "c", key: "pic3", idx: 0, label: "Besten Anzeige-Modus wählen", x: 254, y: 77, a: 288),
        SysItem(kind: "t", key: "", idx: 0, label: "Bildpause", x: 175, y: 91, a: 0),
        SysItem(kind: "f", key: "pause", idx: 0, label: "", x: 253, y: 90, a: 84),
        SysItem(kind: "t", key: "", idx: 0, label: "Einblenddauer", x: 353, y: 91, a: 0),
        SysItem(kind: "f", key: "fade", idx: 0, label: "", x: 464, y: 90, a: 86),
        SysItem(kind: "t", key: "", idx: 0, label: "Abspielen von Sounds (8SVX)...", x: 173, y: 111, a: 0),
        SysItem(kind: "c", key: "snd0", idx: 0, label: "Audiofilter ausschalten.", x: 254, y: 123, a: 288),
        SysItem(kind: "c", key: "snd1", idx: 0, label: "Bei Doppelklick endlos spielen.", x: 254, y: 135, a: 288),
        SysItem(kind: "t", key: "", idx: 0, label: "Anzeigen von Texten...", x: 173, y: 156, a: 0),
        SysItem(kind: "c", key: "txtscroll", idx: 0, label: "mit Rollbalken", x: 254, y: 167, a: 288),
        SysItem(kind: "c", key: "txtwin", idx: 0, label: "Anzeige im Fenster", x: 454, y: 167, a: 488),
        SysItem(kind: "t", key: "", idx: 0, label: "Tabweite", x: 183, y: 181, a: 0),
        SysItem(kind: "f", key: "tab", idx: 0, label: "", x: 253, y: 180, a: 84),
        SysItem(kind: "t", key: "", idx: 0, label: "Links X", x: 391, y: 181, a: 0),
        SysItem(kind: "f", key: "tx", idx: 0, label: "", x: 454, y: 180, a: 44),
        SysItem(kind: "t", key: "", idx: 0, label: "Oben Y", x: 508, y: 181, a: 0),
        SysItem(kind: "f", key: "ty", idx: 0, label: "", x: 562, y: 180, a: 46),
        SysItem(kind: "t", key: "", idx: 0, label: "Breite", x: 401, y: 195, a: 0),
        SysItem(kind: "f", key: "tw", idx: 0, label: "", x: 454, y: 194, a: 44),
        SysItem(kind: "t", key: "", idx: 0, label: "Höhe", x: 518, y: 195, a: 0),
        SysItem(kind: "f", key: "th", idx: 0, label: "", x: 562, y: 194, a: 46)]]
    static var v: [String: Int] = defaults
    static var s: [String: String] = ["buf": "10", "pause": "0", "fade": "2", "tab": "8", "tx": "0", "ty": "0", "tw": "0", "th": "0",
                                         "hotkey": "CONTROL + LSHIFT + LALT", "shell": "Terminal", "window": "CON:20/10/600/180/Directory Opus Output", "script": "Shell-Startup", "prio": "0"]
    static let defaults: [String: Int] = ["emptybuf": 1, "reread": 1, "jumpparent": 1, "jumpdbl": 1, "autochg": 1, "autoload": 1, "memfmt": 1,
        "hflag": 1, "copyDate": 1, "copyProt": 1, "copyCmt": 1, "copyRule": 3, "delStart": 1, "arrowBox": 0, "arrowSide": 2, "refPct": 1, "refTitle": 1, "refRoll": 1, "refFree": 1, "refQuarter": 1, "icoDir": 1, "icoAll": 1, "hdlDrag": 1, "hdlDbl": 1, "hdlScroll": 1, "dlgDos": 1, "dlgOpus": 1, "dateStyle": 0, "dateNames": 1, "date12": 1, "foot0": 1, "foot2": 1, "foot3": 1, "icon": 0, "ico0": 1, "ico2": 1, "ico3": 1, "mem0": 1, "fmt0": 0, "mem1": 1, "fmt1": 0, "pic0": 1, "txtscroll": 1, "hkGlobal": 1]
    static func on(_ k: String) -> Bool { (v[k] ?? defaults[k] ?? 0) != 0 }
    /// Muster aus „System/Muster“: Anzeigen = nur passende Dateien (Ordner bleiben), Verstecken = passende nie. Muster durch Leerzeichen getrennt, `#?` wie `*`.
    static func visible(_ e: Entry) -> Bool {
        func match(_ list: String) -> Bool {
            list.split(separator: " ").contains { p in
                fnmatch(p.replacingOccurrences(of: "#?", with: "*").lowercased(), e.name.lowercased(), 0) == 0
            }
        }
        if let h = s["patHide"], !h.isEmpty, match(h) { return false }
        if let sh = s["patShow"], !sh.isEmpty, !e.isDir, !match(sh) { return false }
        return true
    }
    static func save() { UserDefaults.standard.set(["v": v, "s": s], forKey: "dopus.sys") }
    static func load() {
        guard let d = UserDefaults.standard.dictionary(forKey: "dopus.sys") else { return }
        if let a = d["v"] as? [String: Int] { v = a }
        if let b = d["s"] as? [String: String] { s = b }
    }
}

extension Renderer {
    func drawSystem(_ c: ConfigState) {
        for b in Cfg.buttons(c.page) {
            let on = Sys.pageOf(b.id, from: c.page) == c.page
            let down = (c.pressed == b.id && c.hot == b.id) || on
            box(b.x, b.y, b.w, b.h, bg: Pen.grey, raised: !down)
            textCentered(b.label, b.x, b.y + (down ? 1 : 0), b.w, b.h, fg: Pen.black)
        }
        for it in Sys.items[c.page] ?? [] {
            switch it.kind {
            case "t": text(it.label, it.x, it.y, fg: Pen.black)
            case "l": text(it.label, (c.page == 19 ? 243 : c.page == 20 ? 220 : 240) - it.label.count * 8, it.y, fg: Pen.black)
            case "k":
                let down = c.sysRec
                box(it.x, it.y, it.a, 12, bg: Pen.grey, raised: !down)
                textCentered(it.label, it.x, it.y + (down ? 1 : 0), it.a, 12, fg: Pen.black)
                let x0 = it.x + it.a - 10, y0 = it.y + 1
                for r in 0..<4 { fill(x0, y0 + r, 1, 1, Pen.black); fill(x0 + 1, y0 + r, r + 1, 1, Pen.white); fill(x0 + 2 + r, y0 + r, 1, 1, Pen.black) }
                fill(x0, y0 + 4, 5, 1, Pen.black)
            case "P":
                let x = it.x, y = it.y, w = it.a, h = 107
                fill(x, y, w, h, Pen.grey)
                fill(x, y, w, 1, Pen.black); fill(x, y, 2, h, Pen.black)
                fill(x + 2, y + h - 1, w - 2, 1, Pen.white); fill(x + w - 2, y + 1, 2, h - 1, Pen.white)
                let sel = Sys.v["pikSel"] ?? 0
                for (i, n) in Sys.pikNames.enumerated() {
                    let ry = 41 + i * 8
                    if i == sel { fill(x + 3, ry, w - 22, 8, Pen.black) }
                    text(n, 168, ry, fg: i == sel ? Pen.white : Pen.black)
                }
                box(x + w - 16, y, 16, h, bg: Pen.grey); fill(x + w - 13, y + 3, 10, 82, Pen.black)
                arrow(x + w - 16, y + 91, 16, 8, dir: "u"); arrow(x + w - 16, y + 99, 16, 8, dir: "d")
            case "M":
                let x = it.x, y = it.y, w = it.a, h = 58
                fill(x, y, w, h, Pen.grey)
                fill(x, y, w, 1, Pen.black); fill(x, y, 2, h, Pen.black)
                fill(x + 2, y + h - 1, w - 2, 1, Pen.white); fill(x + w - 2, y + 1, 2, h - 1, Pen.white)
                for (i, n) in Sys.modNames.enumerated() {
                    let ry = 41 + i * 8
                    if (Sys.v["mod\(i)"] ?? 0) != 0 { for (k, dy) in [4, 5, 6, 5, 4, 3, 2, 1].enumerated() { fill(x + 6 + k, ry + dy - 1, 2, 1, Pen.black) } }
                    text(n, 225, ry, fg: Pen.black)
                }
                box(x + w - 16, y, 16, h, bg: Pen.grey); fill(x + w - 13, y + 3, 10, 34, Pen.black)
                arrow(x + w - 16, y + 42, 16, 8, dir: "u"); arrow(x + w - 16, y + 50, 16, 8, dir: "d")
            case "v": for (k, dy) in [4, 5, 6, 5, 4, 3, 2, 1].enumerated() { fill(it.x + k, it.y + dy, 2, 1, Pen.black) }
            case "Q":
                fill(it.x, it.y, it.a, 41, Pen.grey)
                fill(it.x, it.y, it.a, 1, Pen.black); fill(it.x, it.y, 2, 41, Pen.black)
                fill(it.x + 2, it.y + 40, it.a - 2, 1, Pen.white); fill(it.x + it.a - 2, it.y + 1, 2, 40, Pen.white)
            case "b":
                box(it.x, it.y, 26, 12, bg: Pen.grey, raised: true)
                fill(it.x + 9, it.y + 3, 6, 1, Pen.black); fill(it.x + 8, it.y + 4, 1, 3, Pen.black); fill(it.x + 15, it.y + 4, 1, 3, Pen.black)
                fill(it.x + 9, it.y + 7, 6, 1, Pen.black); fill(it.x + 15, it.y + 8, 3, 2, Pen.black)
            case "c":
                let on = (Sys.v[it.key] ?? 0) != 0
                box(it.x, it.y, 23, 10, bg: Pen.grey, raised: true)
                if on { for (k, dy) in [5, 6, 7, 6, 5, 4, 3, 2, 1].enumerated() { fill(it.x + 6 + k, it.y + dy, 2, 1, Pen.black) } }
                text(it.label, it.a, it.y + 1, fg: Pen.black)
            case "r":
                let on = (Sys.v[it.key] ?? 0) == it.idx
                box(it.x, it.y, 16, 10, bg: Pen.grey, raised: !on)
                if on { fill(it.x + 5, it.y + 3, 6, 4, Pen.blue) }
                text(it.label, it.a, it.y + 1, fg: Pen.black)
            default:
                let active = c.sysField == it.key
                let s = Sys.s[Sys.real(it.key)] ?? ""
                let fh = (c.page >= 15) ? 12 : 10
                fill(it.x, it.y, it.a, fh, active ? Pen.tan : Pen.grey)
                fill(it.x, it.y, it.a, 1, Pen.black); fill(it.x, it.y, 2, fh, Pen.black)
                fill(it.x + 2, it.y + fh - 1, it.a - 2, 1, Pen.white); fill(it.x + it.a - 2, it.y + 1, 2, fh - 1, Pen.white)
                text(c.sysRec && it.key == "hotkey" ? "Taste drücken..." : s, it.x + 4, it.y + 1 + (fh - 10) / 2, fg: Pen.black)
                if active { fill(it.x + 4 + s.count * 8, it.y + 1 + (fh - 10) / 2, 8, 8, Pen.blue) }
            }
        }
    }
}

extension AppState {
    func sysPress(_ x: Int, _ y: Int) {
        guard var c = config else { return }
        c.sysField = ""; c.sysRec = false
        let pikN = Sys.pikNames.count
        for it in Sys.items[c.page] ?? [] {
            switch it.kind {
            case "M":
                if x >= it.x, x < it.x + it.a - 16, y >= 41, y < 41 + 8 * Sys.modNames.count { let k = "mod\((y - 41) / 8)"; Sys.v[k] = (Sys.v[k] ?? 0) == 0 ? 1 : 0 }
            case "P":
                if x >= it.x, x < it.x + it.a - 16, y >= 41, y < 41 + 8 * pikN { Sys.v["pikSel"] = (y - 41) / 8 }
            case "c": if x >= it.x, x < it.x + 23, y >= it.y, y < it.y + 10 { Sys.v[it.key] = (Sys.v[it.key] ?? 0) == 0 ? 1 : 0 }
            case "r": if x >= it.x, x < it.x + 16, y >= it.y, y < it.y + 10 { Sys.v[it.key] = it.idx }
            case "f": if x >= it.x, x < it.x + it.a, y >= it.y, y < it.y + ((c.page >= 15) ? 12 : 10) { c.sysField = it.key }
            case "k": if x >= it.x, x < it.x + it.a, y >= it.y, y < it.y + 12 { c.sysRec = true }
            default: break
            }
        }
        config = c
    }
    func sysClick(_ id: String) {
        guard var c = config else { return }
        c.sysField = ""
        switch id {
        case "Weiter": c.page = c.page >= 21 ? 14 : 0; for l in listers { l.read() }
        case "Abbrechen": Sys.v = c.sysBackup.0; Sys.s = c.sysBackup.1; c.page = c.page >= 21 ? 14 : 0
        default:
            if let p = Sys.pageOf(id, from: c.page) { c.page = p } else { Dialogs.info(id, "noch nicht umgesetzt") }
        }
        config = c
    }
}

import Darwin

enum CPUMonitor {
    private static var last: (UInt32, UInt32)? = nil     // (aktiv, gesamt)
    static func percent() -> Int {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return 0 }
        let t = info.cpu_ticks
        let idle = t.2, total = t.0 &+ t.1 &+ t.2 &+ t.3
        let active = total &- idle
        defer { last = (active, total) }
        guard let l = last, total != l.1 else { return 0 }
        return Int(Double(active &- l.0) / Double(total &- l.1) * 100)
    }
}

extension Lister {
    /// Freier Platz im Disk-Namen-Balken, je nach Einstellung „Speicher anzeigen als...“ (System/Verzeichnisse)
    var freeText: String {
        let v = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        guard let cap = v?.volumeAvailableCapacityForImportantUsage else { return "" }
        let total = v?.volumeTotalCapacity ?? 0
        switch Sys.v["memfmt"] ?? 1 {
        case 0: return "\(cap)"
        case 2: return "\(cap / 4096)"
        case 3: return total > 0 ? "\(Int(cap) * 100 / total)%" : ""
        default: return Lister.formatK(Int(cap))
        }
    }
}
