# DOpusMac

<img src="docs/icon.png" width="128" align="right" alt="DOpusMac-Icon">

**Ein pixelgenauer Nachbau des Amiga-Dateimanagers „Directory Opus 4“ für macOS** – in Swift/AppKit, ohne Fremdbibliotheken. Das Programm sieht aus wie das Original (Topaz-8-Schrift, Amiga-Palette, 4:3-Seitenverhältnis, Knopfbank, zwei Lister) und bildet die Funktionen auf den Mac ab: Papierkorb statt Löschen, Terminal statt Shell, AppleScript statt ARexx, `diskutil` statt Format/Relabel.

![Hauptfenster von DOpusMac](docs/screenshots/01-hauptfenster.png)

> **Hinweis:** DOpusMac ist ein **inoffizieller, unabhängiger Nachbau**. Es ist nicht mit GPSoftware (Hersteller von „Directory Opus“) oder den Autoren des Amiga-Programms verbunden und wird von ihnen nicht unterstützt. „Directory Opus“ ist eine Marke ihrer Inhaber. Das Amiga-Programm *Directory Opus 4* (Jonathan Potter, später GPL-Version von Jacek Rzeuski u. a.) war Vorbild für Aussehen und Bedienung.

Dazu kommt seit Version 0.3.0 ein zweites, modernes Fenster: der [Enhanced-Modus](#enhanced-modus).

*English summary: DOpusMac is an unofficial, pixel-faithful recreation of the Amiga file manager Directory Opus 4 for macOS (Swift/AppKit, no dependencies, GPL v3). It reproduces the original look (Topaz 8 font, Amiga palette, two-lister layout, button bank, requesters) and maps the classic functions to macOS equivalents. This README is in German; screenshots are self-explanatory.*

---

## Inhalt

1. [Idee und Stand](#idee-und-stand)
1. [Enhanced-Modus](#enhanced-modus)
2. [Installieren und starten](#installieren-und-starten)
3. [Das Hauptfenster](#das-hauptfenster)
4. [Bedienung](#bedienung)
5. [Funktionen im Einzelnen](#funktionen-im-einzelnen)
6. [Konfiguration](#konfiguration)
7. [Amiga → Mac: Was wurde wie umgesetzt?](#amiga--mac-was-wurde-wie-umgesetzt)
8. [Einstellungen mit und ohne Wirkung](#einstellungen-mit-und-ohne-wirkung)
9. [Aus dem Quelltext erzeugte Screenshots](#screenshots-erzeugen)
10. [Tests](#tests)
11. [Projektaufbau](#projektaufbau)
12. [Bekannte Lücken](#bekannte-lücken)
13. [Lizenz und Danksagung](#lizenz-und-danksagung)

---

## Idee und Stand

Directory Opus 4 war einer der beliebtesten Dateimanager für den Commodore Amiga: zwei Verzeichnisfenster nebeneinander, eine Knopfbank mit frei belegbaren Befehlen, Laufwerks-Knöpfe, alles per Maus. DOpusMac überträgt dieses Konzept auf den Mac:

* **Aussehen ist Programm:** Alle Elemente werden selbst gezeichnet (kein NSButton, kein NSTableView). Die Zeichnung läuft auf einem logischen Raster von 640 × 266 Punkten mit der 8×8-Schrift *Topaz Unicode* und der Amiga-Palette und wird stufenlos auf die Fenstergröße skaliert.
* **Funktionen übersetzt statt kopiert:** Wo der Amiga etwas Veraltetes tut (Diskette formatieren, ARexx, LHA/ARC/Zoo), tritt ein Mac-Gegenstück an (Disk Utility, AppleScript, ZIP/Keka).
* **Dokumentiert und getestet:** Rund 160 Prüfungen im Selbsttest (`--selftest`) und ein Bildgenerator (`--snapshot`), der jede Ansicht ohne Fenster in eine PNG-Datei rendert – daher stammen auch alle Screenshots in diesem Repository.

Der Stand ist ein **funktionsfähiger Prototyp (Version 0.3.0)**: Das Hauptfenster, die meisten Funktionen der Knopfbank, die Menüs *Project* und *Function* sowie große Teile der Konfiguration sind umgesetzt. Offenes siehe [Bekannte Lücken](#bekannte-lücken).

## Enhanced-Modus

Ein zweites, modernes Fenster neben dem Retro-Programm: Menü **Enhanced → Enhanced-Fenster öffnen** (Cmd+E) oder Knopf **Enhanced** in der Konfiguration. Zwei Lister mit Tabs, Ordnerbaum, Vorschau, Filter, Details oder Symbole, Drag-and-drop mit dem Finder, Kopieren/Verschieben im Hintergrund, Rückgängig für Verschieben und Umbenennen. Unter **Anpassen** lassen sich Knöpfe (Befehl, eigenes Icon, Farbe), Farbthemen, Ansicht und Favoriten ändern sowie die Einstellungen exportieren. Befehle: `Copy`, `Move`, `Go PATH=…`, `Run CMD="…"` u. a.

![Enhanced-Fenster mit zwei Listern, Metadaten und Datei-Stack](docs/screenshots/enhanced-fenster.png)

### Fenster und Ansichten

Es lassen sich mehrere Fenster öffnen (Cmd+N); der Fensteraufbau samt Tabs und Größe kann als benanntes Layout gespeichert (Cmd+Shift+S) und über das Menü „Layouts“ oder einen Knopf (`LoadLayout NAME="…"`) geladen werden.

Unter **Fenster zusammensetzen** wählst du die Module (Ordnerbaum, Vorschau, Metadaten, Datei-Stack, Leisten), ihre Seite und Breite und speicherst das Ganze als Layout. Dazu kommen fünf Zusatzmodule: **Attribute und Rechte**, **Git** (nur lesend), **Papierkorb**, **Programme** und eine einfache **Befehlszeile**.

Umschaltbar sind Baum (gemeinsam oder je Lister), ein oder zwei Lister, übereinander, Vorschau (F7), Metadaten mit Tags (F9) und der untere Bereich mit Suche, Protokoll und Rückgängig-Liste. Neuer Ordner liegt auf Cmd+Shift+N.

Zu den Ansichten gehören die flache Ansicht aller Unterordner (Cmd+Shift+F), eine je Ordner gemerkte Ansicht aus Spalten, Sortierung und Symbolen (Cmd+Shift+M), Miniaturen für Bilder, Videos und PDF sowie die Farbmarken des Finders (Rechtsklick auf eine Zeile).

![Symbolansicht mit Miniaturen links, Spaltenansicht rechts](docs/screenshots/enhanced-ansichten.png)

![Zusatzmodule: Attribute und Rechte, Git, Befehlszeile](docs/screenshots/enhanced-module.png)

### Dateien bearbeiten

Kopieren und Verschieben laufen in einer Warteschlange: Aufträge lassen sich anhalten, abbrechen und entfernen (Werkzeugbereich „Aufträge“, Cmd+J). Beim Kopieren greift die Pause auch mitten in Ordnern, beim Verschieben zwischen den markierten Objekten. Ist eine Datei schon vorhanden, zeigt ein Fenster beide nebeneinander mit Größe, Datum und Inhaltsvergleich.

Der **Datei-Stack** ist ein großes Feld rechts im Fenster: Dateien und Ordner aus beliebigen Orten (auch aus dem Finder) darauf ziehen und dann gemeinsam verschieben oder kopieren – per Knopf oder indem man den Stapel an „⠿ Stapel ziehen“ herauszieht. Sie bleibt über Neustarts erhalten.

Unter „Extras“ gibt es Mehrfach-Umbenennen mit Vorschau (Cmd+Shift+R), Ordner synchronisieren (Cmd+Shift+A) und Duplikate finden (Cmd+Shift+D). Gelöschtes und Ersetztes landet im Papierkorb.

Beim **Abgleichen** stellt ein Doppelklick beide Fassungen gegenüber: Größe und Datum, bei Textdateien die geänderten Zeilen, bei Bildern beide nebeneinander.

**Ordnergrößen** lassen sich in der Liste einblenden, Archive entpacken und ZIP-Archive ergänzen. Neue Datei, Alias, Symlink, **Prüfsummen** mit Vergleich, eine **Spaltenansicht** wie im Finder (Ctrl+Cmd+L), Teilen und AirDrop gibt es unter „Extras“ und per Rechtsklick.

Dazu kommen: Auswählen nach Name, Typ, Größe und Alter, eine Speicherplatz-Ansicht mit den größten Ordnern und Dateien, „Terminal hier öffnen“, Favoriten per Rechtsklick, macOS-Kurzbefehle (auch als Knopf in der Leiste) und eine farbige Quelltext-Vorschau.

Archive (zip, tar, gz, bz2, xz, 7z) öffnen sich per Doppelklick wie ein Ordner; darin wird nur gelesen. „Extras → Server“ (Cmd+K) verbindet mit SFTP (Anmeldung mit SSH-Schlüssel) oder FTP/FTPS: blättern, herunterladen, hochladen, umbenennen, löschen. Passwörter werden nicht gespeichert.

### Fotos, Musik und Metadaten

„Extras → Metadaten (EXIF)“ (Ctrl+Cmd+M) zeigt alle Angaben der markierten Dateien (EXIF, IPTC, GPS, PDF, Musik und Video) – geschrieben auch in MP3, FLAC, WAV, AIFF, M4A, MP4 und MOV, macht daraus Finder-Tags, schreibt Titel, Autor, Stichwörter, Copyright und Aufnahmedatum in JPEG, PNG, TIFF, PSD und PDF und entfernt Aufnahmeort oder alle Metadaten. Bilddaten werden dabei nicht neu komprimiert, ersetzte Originale landen im Papierkorb.

**Bilder bearbeiten** ändert viele Bilder auf einmal: Größe, Format (JPEG, PNG, HEIC, TIFF) und Drehung, mit Vorschau der Ergebnisse. Ohne Häkchen entstehen neue Dateien mit dem Zusatz „bearbeitet“; mit Häkchen kommen die Originale in den Papierkorb.

**Audio-Tags** pflegt viele Musikdateien auf einmal: Titelnummern hochzählen, Tags aus dem Dateinamen lesen (Muster wie `{track} - {artist} - {title}`) und Dateien nach ihren Tags umbenennen, jeweils mit Vorschau.

Das **Mehrfach-Umbenennen** kennt auch Aufnahmedatum `{taken}`, Uhrzeit `{time}` und Kamera `{camera}` aus Fotos und Videos.

### Anpassen und automatisieren

Unter „Anpassen“ lassen sich neben den Knöpfen auch das Rechtsklick-Menü, ein eigenes Menü, die Tastenkürzel und eigene zsh-Skripte einstellen. Skripte bekommen die markierten Dateien als `"$@"` und die beiden Ordner als `$SOURCE` und `$DEST`; ihre Ausgabe steht im Protokoll.

Die **Ordner-Überwachung** bearbeitet neu hinzukommende Dateien von selbst: verschieben, kopieren, umbenennen oder an einen Kurzbefehl geben. Sie wird erst nach einer Sicherheitsabfrage eingeschaltet und läuft, solange das Programm läuft; vorhandene Dateien bleiben unberührt und nichts wird überschrieben.

**Administratorrechte** sind von Haus aus aus. Unter Anpassen → Ansicht nach einer Sicherheitsabfrage eingeschaltet, lassen sich Dateien als Administrator kopieren, verschieben oder in den Papierkorb legen; macOS fragt dabei das Passwort ab. Systemordner bleiben tabu.

## Installieren und starten

### Fertige App herunterladen

Unter [Releases](https://github.com/Goaloge/DOpusMac/releases/latest) liegt `DOpusMac-macOS.zip` (Apple Silicon, macOS 13+), gebaut von GitHub Actions aus dem Quelltext. Die App ist **nicht notarisiert**. Nach dem Entpacken einmal per Rechtsklick auf `DOpusMac.app` → „Öffnen“ starten, oder im Terminal:

```bash
xattr -dr com.apple.quarantine DOpusMac.app
```

Die Prüfsumme steht in `DOpusMac-macOS.zip.sha256` (`shasum -a 256 DOpusMac-macOS.zip`).

### Selbst bauen

**Voraussetzungen:** macOS 13 oder neuer, Xcode 15 oder die Swift-Kommandozeilenwerkzeuge (Swift 5.9+). Keine weiteren Abhängigkeiten.

```bash
git clone https://github.com/Goaloge/DOpusMac.git
cd DOpusMac

swift build                      # Debug-Build
.build/debug/DOpusMac            # Programm starten

./make-app.sh                    # Release-Build als App-Paket: build/DOpusMac.app
open build/DOpusMac.app
```

Die App ist nur **ad-hoc signiert** (nicht notarisiert). Auf dem eigenen Mac läuft sie nach `make-app.sh` ohne Weiteres; wird die fertige App an andere weitergegeben, blockiert Gatekeeper sie, bis man sie per Rechtsklick → „Öffnen“ freigibt.

**Wichtig:** Einige Funktionen greifen in dein System ein (Papierkorb, Datenträger umbenennen, Disk Utility, Programme installieren, Symlinks in `~/Assigns`). Probiere sie zuerst mit Testdateien aus.

## Das Hauptfenster

Von oben nach unten:

| Bereich | Bedeutung |
|---|---|
| Bildschirmleiste `DOPUS.1` | Fenstertitel des Amiga-Bildschirms, rechts Tiefen-Gadget |
| Titelzeile (grau) | Statuszeile: Meldungen, Fehlertexte („AmigaDOS-Fehler 205 …“), Zähler `Verz.: 003/006 Dateien: 000/001 Bytes: …` |
| Datenträgerzeile | Name des Datenträgers und freier Platz; der aktive Lister ist rot |
| Zwei Lister | Dateiliste mit Spalten (Name, Größe, Schutzbits, Datum, Kommentar, Dateityp), Verzeichnisse blau |
| Mitte | Zwei senkrechte Rollbalken und die Tiny-Buttons **P R S A** |
| Pfadfeld | Pfad des Listers (anklicken zum Bearbeiten) mit Pufferpfeilen links und rechts |
| Laufwerks-Knöpfe (links unten) | Sechs Orte (Home, Desktop, Dokumente, Downloads, Programme, Root) mit Blättern |
| Knopfbank (6 × 7) | Frei belegbare Befehle, Eselsohr = zweiter Befehl auf der rechten Maustaste |
| Fußzeile | Freier Speicher, Datum, Uhrzeit und die Tiny-Buttons **? D F K I Q** |

Mehrfachauswahl, Spaltenformat und Sortierung entsprechen dem Original. Die Ansicht skaliert stufenlos; `Cmd+1` bis `Cmd+4` setzen die Fenstergröße auf 1× bis 4×.

![Aufgeklapptes Menü Function](docs/screenshots/03-menue-function.png)

## Bedienung

| Aktion | Wirkung |
|---|---|
| Linksklick auf einen Eintrag | Auswählen / Abwählen; mit gedrückter Taste über mehrere Zeilen ziehen = Bereich |
| Doppelklick auf ein Verzeichnis | Hineinwechseln (über die Puffer, wenn eingeschaltet) |
| Doppelklick auf eine Datei | Ereignis „Doppelklick“ des Dateityps, sonst Öffnen mit dem Standardprogramm |
| Tab / Leertaste | aktiven Lister wechseln |
| Klick auf den Pfad | Pfad bearbeiten (Eingabe, Return übernimmt, Esc bricht ab) |
| Klick auf Disknamen des aktiven, dann des anderen Listers | **Click-M-Click:** das aktive Fenster ins andere kopieren |
| dasselbe mit der **rechten** Taste | Fenster tauschen |
| Doppelklick auf den Disknamen | Liste aller übergeordneten Verzeichnisse |
| Eintrag waagerecht ins andere Fenster ziehen | **Click-Drag-Release:** Verzeichnis dort einlesen / Dateityp-Ereignis „Click-M-Click“ ausführen |
| Mittlere Maustaste auf einen Lister | aktiviert ihn |
| Rechtsklick auf die Titelzeile (gedrückt halten) | Menüs *Project* und *Function* |
| Rechtsklick auf einen Knopf | zweiter Befehl des Knopfes |
| Rechtsklick auf einen Laufwerks-Knopf | blättert zu den nächsten sechs Laufwerken |
| `?` (Tiny-Button) | Hilfe-Modus: der nächste Knopf wird erklärt statt ausgeführt |
| `Cmd+1…4` | Fenstergröße 1× bis 4× |

## Funktionen im Einzelnen

### Knopfbank

Die Bank enthält 6 × 7 Knöpfe. Ein Knopf hat einen Linksklick- und optional einen Rechtsklick-Befehl (Eselsohr). Die Vorbelegung entspricht dem Original.

| Knopf | Funktion |
|---|---|
| **All / None / Toggle (rechts)** | alle Einträge auswählen / Auswahl aufheben / Auswahl umkehren |
| **Parent / Root** | ins Elternverzeichnis / ins Wurzelverzeichnis |
| **Copy / Move** | ausgewählte Einträge ins andere Fenster kopieren bzw. verschieben; zeigt das Fortschrittsfenster (siehe unten) und fragt bei Namenskonflikten (Ersetzen, Alle, überspr., alle überspr., Abbrechen) |
| **Makedir / Rename** | Ordner anlegen / Einträge umbenennen (mit „Neuer Name für … ist“-Anfrage) |
| **DELETE** | in den **Papierkorb** legen (nicht endgültig löschen) |
| **Comment** | Dateikommentar setzen (als Finder-Kommentar gespeichert) |
| **Datestamp** | Datum und Uhrzeit setzen |
| **Protect** | Schutzbits (Amiga `hsparwed`) auf Mac-Rechte abgebildet |
| **Icon Info** | Informationsfenster zum Eintrag |
| **Extract / Arc Ext** | Archive entpacken (ZIP, TAR u. a.; Archiv-Werkzeuge des Mac) |
| **Encrypt** | Datei mit Passwort verschlüsseln |
| **Read / Hex Read / ANSI Read** | Textanzeige, Hex-Ansicht und ANSI-Anzeige im eigenen Viewer |
| **Show / Play / Edit / Print** | Bild anzeigen, Klang abspielen, Datei bearbeiten, drucken (über die Standardprogramme des Mac) |
| **Copy As / Move As / Clone** (rechte Taste) | Kopieren/Verschieben unter neuem Namen bzw. Kopie im selben Verzeichnis; der Name wird je Eintrag erfragt |
| **New File** (rechte Taste auf Edit) | neue leere Datei anlegen und im Texteditor öffnen |
| **Loop Play** (rechte Taste) | Audiodateien in Endlosschleife abspielen (`afplay`), nochmal klicken beendet |
| **Search** | Dateien nach Namen und Inhalt durchsuchen, mit Fortschrittsfenster |
| **Hunt** | Datei per Muster im ganzen Verzeichnisbaum suchen, pro Treffer „Dorthin springen?“ |
| **Assign** | aktuelles Verzeichnis unter einem kurzen Laufwerksnamen verfügbar machen (Symlink in `~/Assigns`); ein zweites Assign entfernt es wieder |
| **Check Fit** | prüft, ob die Auswahl auf den Zieldatenträger passt |
| **GetSizes** | berechnet Verzeichnisgrößen |
| **Run** | Programm/Befehl starten |

Das App-Icon stammt von Michael Braun.

Die Knöpfe lassen sich unter *Konfiguration → Knöpfe* frei umbelegen.

### Kopieren und Verschieben

![Kopier-Fortschritt](docs/screenshots/06-copy-fortschritt.png)

Beim Kopieren, Verschieben und Löschen erscheint das Fenster „Copy...“ mit dem Dateinamen, einem Balken für die aktuelle Datei, einem Balken für die gesamte Arbeit und dem Zähler „n of m items“. **Abort** (oder Esc) bricht ab. Die Einstellung *Prozentanzeige* in *Funktion → Refresh* schaltet das Fenster ein oder aus.

![Datei existiert bereits](docs/screenshots/07-datei-existiert.png)

Existiert das Ziel schon, fragt eine Anfrage nach: Ersetzen, Alle, überspr., alle überspr. oder Abbrechen. Ersetzte Dateien landen im Papierkorb.

### Die Tiny-Buttons zwischen den Listern

| Taste | Linksklick | Rechtsklick |
|---|---|---|
| **P** | Pufferliste des Listers | Puffer leeren (ClearBuffers) |
| **R** | Reselect: letzte Auswahl wiederherstellen | Rescan: Lister neu einlesen |
| **S** | **Select:** Auswahl nach Muster | Geräteliste |
| **A** | **AppleScript** starten (Ersatz für ARexx) | Verzeichnisbaum |

![Pufferliste](docs/screenshots/17-pufferliste.png)

**Pufferliste:** Jeder Lister merkt sich bis zu 100 besuchte Verzeichnisse. Die Liste „<Verzeichnis-Puffer>“ zeigt sie als `Volume:Pfad/`; ein Klick springt dorthin.

![Geräteliste](docs/screenshots/18-geraeteliste.png)

**Geräteliste (S, rechts):** zeigt alle Laufwerke und Datenträger. `<DEV>` = physisches Gerät (interne SSD, USB-Stick, SD-Karte, CD/DVD), `<VOL>` = eingehängter Datenträger, `<ASN>` = Assign, `<DFR>` = Assign, dessen Ziel gerade fehlt. Klick springt zum Datenträger.

![Verzeichnisbaum](docs/screenshots/19-verzeichnisbaum.png)

**Verzeichnisbaum (A, rechts):** alle Unterverzeichnisse als Baum mit Ästen; ein Klick wechselt dorthin (bis 8 Ebenen, 600 Zeilen, ohne versteckte Ordner und Pakete).

![Auswahl nach Muster](docs/screenshots/13-select-muster.png)

**Select (S, links):** wählt Einträge nach einem Muster. Das erste Gadget wählt das Kriterium: *Name* (Platzhalter `*` `?`), *Datum* (`15-Jan-20`, `heute`, `gestern`, Bereiche `von > bis`), *Schutzbits* (`hsparwed`, `-` davor = darf nicht gesetzt sein) oder *Kommentar*. Das zweite Gadget begrenzt auf *Alle Einträge*, *Nur Dateien* oder *Nur Verzeichnisse*.

### Die Tiny-Buttons in der Fußzeile

| Taste | Funktion |
|---|---|
| **?** | Hilfe-Modus: der nächste Knopf wird erklärt statt ausgeführt |
| **D** | Fehlerhilfe: erklärt die zuletzt aufgetretene Fehlermeldung |
| **F** | Filter: Anfrage „Muster für Filter:“, zeigt nur passende Einträge; leer hebt den Filter auf |
| **K** | Konfiguration |
| **I** | Iconify: Fenster zu einem Streifen verkleinern |
| **Q** | Programm beenden (mit Rückfrage) |

### Menü *Project*

Aufgeklappt per Rechtsklick auf die Titelzeile.

![Menü Project](docs/screenshots/02-menue-project.png)

| Eintrag | Funktion |
|---|---|
| **About** | Credits, Lizenzhinweis und Autoren des Originals |
| **Version** | Programm-, Bibliotheks- und Systemversionen |
| **Iconify / Button Iconify** | Fenster zu einem Streifen bzw. zu einer Knopfleiste verkleinern |
| **Help!** | Hilfe-Modus |
| **Error help** | erklärt die zuletzt aufgetretene Fehlermeldung (Amiga-Fehlernummern) |
| **Configure** | Konfigurationsprogramm |
| **Current dir** | aktuelles Verzeichnis per Eingabe oder Auswahl setzen |
| **Quit** | beenden |

![About](docs/screenshots/08-about.png)
![Version](docs/screenshots/09-version.png)

### Menü *Function*

| Eintrag | Funktion am Mac |
|---|---|
| **Disk copy** | erstellt ein Abbild des Datenträgers als `.dmg` (`hdiutil`) |
| **Format** | zeigt eine Warnung und öffnet das Festplattendienstprogramm |
| **Install** | installiert Programme: `.app` → `/Applications`, `.pkg` öffnen, `.dmg` einhängen |
| **Relabel** | Datenträger umbenennen (`diskutil rename`) |
| **Print dir** | Verzeichnisliste drucken oder in eine Datei schreiben |
| **Disk info** | Datenträger-Informationen (siehe unten) |
| **ZIP packen / Keka packen** | Auswahl als ZIP packen bzw. mit Keka |
| **New Shell** | öffnet ein neues Terminalfenster im aktuellen Verzeichnis |

![Disk info](docs/screenshots/10-diskinfo.png)

**Disk info** zeigt Laufwerk, Name, Kapazität, Belegt, Frei, Prozentual, Blockgröße, Fehler, Status, Datum und Dateisystem (APFS u. a.), in Bytes, Blöcken und Größe.

![Print dir](docs/screenshots/16-print-dir.png)

**Print dir:** Optionen *Größe, Datum, Dateityp, Schutzbits, Kommentar*; Ausgabe auf den Drucker (`lpr`) oder in eine Datei; die Lupe öffnet die Verzeichnisauswahl.

### Weitere Anfragen und Fenster

![Verzeichnis wählen](docs/screenshots/14-verzeichnis-waehlen.png)

**Verzeichnis-Auswahl** (Lupe in jeder Pfadanfrage): Liste der Datenträger mit Belegung in Prozent und der Assigns, Pfadfeld und die Knöpfe Ok, Laufw., Mutterv., Abbruch.

![Assign](docs/screenshots/11-assign.png)
![Hunt](docs/screenshots/12-hunt-treffer.png)

**Assign** fragt nach dem Laufwerksnamen; **Hunt** meldet jeden Treffer und fragt, ob dorthin gesprungen werden soll.

![Schutzbits](docs/screenshots/15-schutzbits.png)

**Protect** zeigt die Schutzbits als Gadgetreihe zum Umschalten.

![Text-Viewer](docs/screenshots/21-viewer-text.png)
![Hex-Viewer](docs/screenshots/22-viewer-hex.png)

**Viewer:** Text und Hex im Topaz-Raster mit Rollbalken, Suchen und Tastatursteuerung (Pfeile, Bild auf/ab, Pos1/Ende, Esc/Q schließt).

![Pfad bearbeiten](docs/screenshots/23-pfad-bearbeiten.png)

### Waagerechtes Scrollen

![Spalten und waagerechtes Scrollen](docs/screenshots/20-horizontal-scrollen.png)

Ist die Zeile breiter als der Lister (viele Spalten), schiebt der Slider unter dem Lister die Liste nach links und rechts.

### Systemweite Hotkeys

Die Hotkeys aus *Konfiguration → Hotkeys*, die Tastenkürzel der Knopfbank und das „Directory Opus-Tastenkürzel“ gelten **systemweit** (Carbon `RegisterEventHotKey`, keine Bedienungshilfen-Freigabe nötig). Voraussetzung ist mindestens eine Zusatztaste (Ctrl, Alt, Cmd, Umschalt). Schalter: *System → DOpus-Hotkey → „Hotkeys systemweit aktiv“*. Von macOS oder anderen Programmen belegte Kürzel meldet die Statuszeile. Optional holt ein Mittelklick in einem anderen Programm DOpusMac nach vorn („Mittlere Maustaste abfragen“).

### Auto-Disklader und Auto-Diskwechsler

Aktivierbar unter *System → Verzeichnisse*. Beim Einhängen eines Datenträgers fragt das Programm, in welches Fenster er gelesen werden soll; Fenster auf diesem Datenträger werden neu gelesen, beim Auswerfen springt das Fenster nach `/`.

## Konfiguration

Das Konfigurationsprogramm („ConfigOpus“) ist als Vollbild-Oberfläche im Stil des Originals nachgebaut. Es wird über das Menü *Project → Configure* oder den Tiny-Button **K** geöffnet.

![Konfiguration, Hauptseite](docs/screenshots/config-0.png)

| Bereich | Inhalt | Screenshot |
|---|---|---|
| **Knöpfe** | Knopfbank bearbeiten: Beschriftung, Farben, Befehle, Flags, Stack/Priorität | ![](docs/screenshots/config-4.png) |
| **Laufwerke** | Laufwerks-Knöpfe (bis 30) mit Name und Pfad | ![](docs/screenshots/config-6.png) |
| **Menüs** | Menüs *Project* und *Function* bearbeiten | ![](docs/screenshots/config-7.png) |
| **Dateitypen** | Dateitypen mit Erkennungsmuster und Aktionen (Doppelklick, Click-M-Click, Show, Play …) | ![](docs/screenshots/config-12.png) |
| **Hotkeys** | Globale Kurzbefehle mit Befehlsliste | ![](docs/screenshots/config-13.png) |
| **Funktion** | Kopieren, Löschen, List-Format, Datumsformat, Dialogfenster, Handhabung, Piktogramme, Refresh | ![](docs/screenshots/config-14.png) |
| **Bildschirm** | Pfeile, Farben, Schriftart, Aussehen, Palette, Modus, Rollbalken | ![](docs/screenshots/config-11.png) |
| **System** | AmigaDOS, Uhren, Verzeichnisse, DOpus-Hotkey, Piktogramme, Module, Muster, Startwerte, Bilder/Sounds | ![](docs/screenshots/config-8.png) |

Weitere Seiten, jeweils als Screenshot unter [`docs/screenshots/`](docs/screenshots):

* Funktion: `config-21` Kopieren, `config-22` Löschen, `config-23` List-Format, `config-24` Datumsformat, `config-25` Dialogfenster, `config-26` Handhabung, `config-27` Piktogramme, `config-28` Refresh
* System: `config-9` Uhren, `config-10` Bilder/Sounds, `config-15` AmigaDOS, `config-16` DOpus-Hotkey, `config-17` Piktogramme, `config-18` Module, `config-19` Muster, `config-20` Startwerte
* Bildschirm: `config-1` Schriftart, `config-2` Palette, `config-3` Aussehen, `config-29` Pfeile, `config-30` Farben, `config-31` Modus, `config-32` Rollbalken
* Editoren: `config-5` Knopf-Editor, `config-33` Klassen-Editor, `config-34` Dateityp-Erkennung, `config-35` Hotkey-Editor

![Funktion / List-Format](docs/screenshots/config-23.png)

Mit **Speichern** werden alle Einstellungen dauerhaft abgelegt (UserDefaults, Domain der App); **Weiter** übernimmt sie nur für die laufende Sitzung; **Abbrechen** verwirft sie.

## Amiga → Mac: Was wurde wie umgesetzt?

| Amiga | DOpusMac |
|---|---|
| Datenträger `DF0:`, `DH0:` | Drive-Knöpfe auf Orte (Home, Desktop, …), Geräteliste für echte Laufwerke |
| Assign | Symlink in `~/Assigns/NAME` plus Laufwerks-Knopf |
| Löschen | Papierkorb |
| Format, Relabel, Disk copy | Festplattendienstprogramm, `diskutil`, `hdiutil` |
| Install | `.app` kopieren, `.pkg` und `.dmg` öffnen |
| New Shell | neues Terminalfenster |
| ARexx | AppleScript (Tiny-Button **A**) |
| LHA / ARC / Zoo | ZIP, TAR und Keka |
| Schutzbits `hsparwed` | Mac-Rechte (Lesen, Schreiben, Ausführen) |
| Dateikommentar | Finder-Kommentar |
| Diskette einlegen | Datenträger einhängen (Auto-Disklader) |
| ILBM / 8SVX | Bilder und Klänge über die Standardfunktionen des Mac |

## Einstellungen mit und ohne Wirkung

Nicht alle Optionen des Originals haben am Mac ein Gegenstück.

**Mit Wirkung:** Prozentanzeige, Datums-/Zeitformat (12/24 h, Stil, Namen wie „Heute“), List-Format (Spalten, Sortierung, Trennung Dateien/Verzeichnisse), Puffer benutzen, Doppelklick-Verhalten, Dateiattribute anzeigen, Pfade ausschreiben (löst Symlinks auf), Auto-Disklader/-wechsler, systemweite Hotkeys, Bildpause, Einblenddauer, Tabweite, Aktivieren durch Rollbalken, Ziehen statt Click-M-Click.

**Ohne Wirkung am Mac:** Audiofilter, StartNotify, „Viertelseite neuzeichnen“, Rollbalken-Refresh, CHIP/FAST-Anzeige, Archivbit. Die Option *ExAll() benutzen* ist laut Handbuch des Originals auch dort wirkungslos.

## Screenshots erzeugen

Alle Bilder entstehen ohne Fenster direkt aus dem Quelltext:

```bash
swift build
# Demo-Ordner mit harmlosen Dateien verwenden (keine privaten Daten im Bild):
export DOPUS_SNAP_DIR=/tmp/DOpusDemo DOPUS_SNAP_SCALE=2

.build/debug/DOpusMac --snapshot hauptfenster.png --select --cols
.build/debug/DOpusMac --snapshot menu.png --menu 1          # Menü Function
.build/debug/DOpusMac --snapshot copy.png --requester 3     # Kopierfenster
.build/debug/DOpusMac --snapshot config.png --config 23     # Konfigurationsseite
```

Schalter: `--select`, `--cols`, `--hx N`, `--edit`, `--tree`, `--devices`, `--buffers`, `--menu N`, `--requester N`, `--config N`. Umgebungsvariablen: `DOPUS_SNAP_SCALE` (Skalierung), `DOPUS_SNAP_DIR` (Startverzeichnis beider Lister).

## Tests

```bash
swift build
.build/debug/DOpusMac --selftest      # erwartet am Ende: ALLE OK
```

Der Selbsttest prüft Geometrie, Palette, Auswahl, Sortierung, Konfigurationsseiten, Requester, Select-Muster (Datum, Schutzbits), Click-M-Click, Fenster kopieren/tauschen, Elternverzeichnisse und vieles mehr ohne Fenster.

## Projektaufbau

```
Package.swift                  Swift-Paket (ausführbares Ziel DOpusMac, keine Abhängigkeiten)
make-app.sh                    baut build/DOpusMac.app
Sources/DOpusMac/
  main.swift                   Start, Fenster, --snapshot und --selftest
  Theme.swift, Renderer.swift  Palette, Geometrie, alle Zeichenroutinen
  Font8x8.swift                Topaz Unicode als 8×8-Tabelle
  Model.swift, MainView.swift  Zustand, Befehle, Maus und Tastatur
  Menus.swift                  Menüs Project/Function und ihre Aktionen
  Requester.swift, DirReq.swift  Anfragefenster, Verzeichnisauswahl
  Buffers.swift, Devices.swift, DirTree.swift  Pufferliste, Geräteliste, Verzeichnisbaum
  Config*.swift, SysConfig.swift, ScreenPages.swift  Konfigurationsprogramm
  Hunt.swift, Assign.swift, CheckFit.swift, SelectPattern.swift  einzelne Befehle
  GlobalHotkeys.swift, DiskWatch.swift, ClickMClick.swift  Systemintegration
  Viewer.swift, Show.swift, PrintDir.swift  Anzeige und Druck
docs/screenshots/              Screenshots dieser Dokumentation
```

## Bekannte Lücken

* Die **Menüs** außer *Project* und *Function* (die Vorlage hat weitere) sind nicht gebaut.
* **Install, Relabel, Disk copy, Format, ZIP/Keka packen, New Shell, Print dir, Button Iconify** sind umgesetzt, aber noch kaum im Alltag erprobt; die letzten vier greifen in dein System ein.
* Die systemweiten Hotkeys und der Mittelklick sind nur in Teilen im echten Betrieb geprüft.
* Das Original bietet mehr Konfigurationsseiten und Optionen; nicht umgesetzte Seiten melden „noch nicht umgesetzt“.
* Die App ist weder notarisiert noch für die Weitergabe als Binärdatei vorbereitet.

Fehler und Wünsche gern als Issue melden.

## Lizenz und Danksagung

Copyright (C) 2026 Michael Braun

**DOpusMac steht unter der [GNU General Public License Version 3](LICENSE) (GPL v3).** Der Quelltext darf unter den Bedingungen dieser Lizenz verwendet, verändert und weitergegeben werden; es gibt keine Gewährleistung. Dieses Programm ist freie Software: Du kannst es unter den Bedingungen der GNU General Public License, wie von der Free Software Foundation veröffentlicht, weitergeben und/oder verändern, entweder gemäß Version 3 der Lizenz oder (nach deiner Wahl) jeder späteren Version.

* **Vorbild:** *Directory Opus 4* von Jonathan Potter (Copyright 1993–2000), die GPL-Release-Version 4.12 und ihre Weiterentwicklung 4.16 von Jacek Rzeuski und weiteren Mitwirkenden. Der Quelltext des Amiga-Programms steht unter der GPL.
* **Schrift:** *Topaz Unicode* von Screwtapello (ISC-Lizenz, siehe [FONT-LICENSE.txt](FONT-LICENSE.txt)), zu einer 8×8-Bitmaptabelle umgerechnet.
* **Marken:** „Directory Opus“ und „Amiga“ sind Marken ihrer jeweiligen Inhaber. DOpusMac ist ein unabhängiges Projekt und mit keinem dieser Inhaber verbunden.
