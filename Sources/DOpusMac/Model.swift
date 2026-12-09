import AppKit

struct Entry {
    var name: String
    var isDir: Bool
    var size: Int
    var date: Date
    var perm: Int = 0
    var sized = false        // Verzeichnisgröße per GetSizes ermittelt
}

/// Ein Verzeichnisfenster ("Lister").
final class Lister {
    var url: URL
    var entries: [Entry] = []
    var selected = Set<Int>()
    var top = 0
    var hx = 0               // waagerechter Rollversatz in Pixeln (List-Format mit mehreren Spalten)
    var error: String?
    var buffers: [Buf] = []
    var bi = 0
    var lastSel = Set<String>()
    var sortKey = 0          // 0 Name, 1 Größe, 2 Endung, 3 Rechte, 4 Datum, 5 Kommentar, 6 Typ
    var reverse = false
    var separation = 1       // 0 mischen, 1 Verzeichnisse zuerst, 2 Dateien zuerst
    var nameMode = 0         // 0 alphanumerisch, 1 Dezimal, 2 Hex

    init(url: URL) {
        self.url = url
        read()
        buffers = [Buf(url: url, top: 0, sel: [])]
    }

    var filter = ""            // Dateimuster-Filter (Tiny-Button F)

    func read() {
        error = nil
        selected.removeAll()
        entries.removeAll()
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey, .isHiddenKey]
        do {
            let urls = try FileManager.default.contentsOfDirectory(
                at: url, includingPropertiesForKeys: keys, options: Sys.on("hflag") ? [.skipsHiddenFiles] : [])
            entries = urls.map { u in
                let v = try? u.resourceValues(forKeys: Set(keys))
                return Entry(name: u.lastPathComponent, isDir: v?.isDirectory ?? false,
                             size: v?.fileSize ?? 0, date: v?.contentModificationDate ?? Date(),
                             perm: ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.posixPermissions] as? Int) ?? 0)
            }
            entries = entries.filter { Sys.visible($0) }
            if !filter.isEmpty {   // Tiny-Button F: nur passende Dateien (Verzeichnisse bleiben sichtbar)
                let pat = filter.replacingOccurrences(of: "#?", with: "*").lowercased()
                entries = entries.filter { $0.isDir || fnmatch(pat, $0.name.lowercased(), 0) == 0 }
            }
            sortEntries()
        } catch {
            self.error = error.localizedDescription
        }
        top = min(top, max(0, entries.count - L.lines))
        if top < 0 { top = 0 }
    }

    func parent() {
        enter(url.deletingLastPathComponent(), viaBuffers: Sys.on("jumpparent"))
    }

    var volumeName: String {
        if let v = try? url.resourceValues(forKeys: [.volumeNameKey]), let n = v.volumeName { return n }
        return url.lastPathComponent
    }

    var freeSpace: String {
        let v = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let cap = v?.volumeAvailableCapacityForImportantUsage else { return "" }
        return Lister.formatK(Int(cap))
    }

    var totalSpace: String {
        let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey])
        return Lister.formatK(v?.volumeTotalCapacity ?? 0)
    }

    static func formatK(_ bytes: Int) -> String {
        let b = Double(bytes)
        if b >= 1_073_741_824 { return String(format: "%.1fG", b / 1_073_741_824) }
        if b >= 1_048_576 { return String(format: "%.1fM", b / 1_048_576) }
        if b >= 1024 { return String(format: "%.0fK", b / 1024) }
        return "\(bytes)"
    }

    var selectedCount: Int { selected.count }
    var selectedBytes: Int { selected.reduce(0) { $0 + entries[$1].size } }
    var totalBytes: Int { entries.reduce(0) { $0 + $1.size } }
}

/// Anwendungszustand: zwei Lister, aktiver Lister, Statuszeile.
final class AppState {
    var listers: [Lister]
    var active = 0
    var status = "Willkommen!"
    var driveScroll = 0
    var menuOpen: Int?        // offenes Menü (Index in Menus.all)
    var menuItem: Int?        // markierter Eintrag
    var menuSticky = false
    var config: ConfigState?    // Konfigurationsbildschirm offen
    var requester: Requester?   // offener Requester (modal)
    var bufListLister: Int?   // Pufferliste offen
    var bufListItem: Int?
    var editLister: Int?      // Pfadfeld in Bearbeitung
    var editText = ""
    var helpMode = false      // Hilfe-Modus („?“ / Project → Help!)
    var searchQuery = ""
    var huntPattern = ""
    var lastAppleScript = ""
    var loopProcess: Process?
    var searchOpts = [true, false, false]
    var editFresh = false     // erste Eingabe ersetzt den ganzen Pfad
    var drives: [(label: String, url: URL)] = []

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        listers = [Lister(url: home), Lister(url: URL(fileURLWithPath: "/"))]
        buildDrives()
        if let d = UserDefaults.standard.array(forKey: "dopus.drives") as? [[String]], !d.isEmpty {
            drives = d.compactMap { $0.count == 2 ? ($0[0], URL(fileURLWithPath: $0[1])) : nil }
        }
    }

    func saveDrives() { UserDefaults.standard.set(drives.map { [$0.label, $0.url.path] }, forKey: "dopus.drives") }

    func buildDrives() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        drives = [("HOME:", home),
                  ("DESK:", home.appendingPathComponent("Desktop")),
                  ("DOCS:", home.appendingPathComponent("Documents")),
                  ("DOWN:", home.appendingPathComponent("Downloads")),
                  ("APPS:", URL(fileURLWithPath: "/Applications")),
                  ("ROOT:", URL(fileURLWithPath: "/"))]
        let vols = (try? FileManager.default.contentsOfDirectory(
            at: URL(fileURLWithPath: "/Volumes"), includingPropertiesForKeys: nil)) ?? []
        for v in vols {
            drives.append((String(v.lastPathComponent.prefix(8)).uppercased() + ":", v))
        }
    }

    var src: Lister { listers[active] }
    var dst: Lister { listers[1 - active] }

    func updateStatus() {
        let l = src
        let dirs = l.entries.filter { $0.isDir }.count, selDirs = l.selected.filter { $0 < l.entries.count && l.entries[$0].isDir }.count
        status = String(format: "Verz.: %03d/%03d Dateien: %03d/%03d Bytes: %07ld/%07ld",
                        selDirs, dirs, l.selectedCount - selDirs, l.entries.count - dirs, l.selectedBytes, l.totalBytes)
    }

    // MARK: Befehle (interne Opus-Befehle, soweit für den Prototyp umgesetzt)

    func run(_ name: String) {
        let l = src
        if let en = AppState.eventOfButton[name], let f = names2().first, let ev = FileTypes.event(for: f, en) { runEvent(ev); return }
        switch name {
        case "ClearBuffers": l.clearBuffers(); status = "Puffer gelöscht"
        case "Rescan": l.read(); updateStatus()
        case "Reselect": l.reselect(); updateStatus()
        case "Select": selectPattern()
        case "All": l.selected = Set(l.entries.indices); updateStatus()
        case "None": l.selected.removeAll(); updateStatus()
        case "Toggle": l.selected = Set(l.entries.indices).subtracting(l.selected); updateStatus()
        case "Parent": l.parent(); updateStatus()
        case "NewCLI":
            // „AmigaDOS-Shell“: am Mac ein Terminal im Verzeichnis des aktiven Listers (Programm: Einstellung System > AmigaDOS > Shell-Befehl)
            let app = Sys.s["shell"].flatMap { $0.isEmpty ? nil : $0 } ?? "Terminal"
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            p.arguments = ["-a", app, l.url.path]
            do { try p.run(); status = "Shell: \(app) in \(l.url.lastPathComponent)" } catch { status = error.localizedDescription }
        case "Check Fit": checkFit()
        case "Assign": assignDrive()
        case "Hunt": hunt()
        case "Root": l.enter(URL(fileURLWithPath: "/")); updateStatus()
        case "Copy": l.lastSel = Set(names()); transfer(move: false)
        case "Move": l.lastSel = Set(names()); transfer(move: true)
        case "Copy As": copyAs(move: false)
        case "Move As": copyAs(move: true)
        case "Clone": copyAs(move: false, clone: true)
        case "Loop Play": loopPlay()
        case "Add Icon": status = "Add Icon: am Mac gibt es keine .info-Piktogramme – ohne Wirkung"
        case "Makedir": makeDir()
        case "DELETE": l.lastSel = Set(names()); trash()
        case "Rename": rename()
        case "Comment": comment()
        case "Protect": protect()
        case "Arc Ext", "Extract": arcExt()
        case "Encrypt": encrypt()
        case "Icon Info": iconInfo()
        case "Datestamp": datestamp()
        case "Read", "Hex Read", "ANSI Read":
            if let i = l.selected.sorted().first(where: { !l.entries[$0].isDir }) {
                ViewerWin.current = ViewerWin(url: l.url.appendingPathComponent(l.entries[i].name), hex: name == "Hex Read", ansi: name == "ANSI Read")
            }
        case "Search":
            guard let (q, opts) = Dialogs.search(searchQuery, searchOpts), !q.isEmpty else { break }
            searchQuery = q; searchOpts = opts
            // Markierte Einträge (ohne Markierung alle); Verzeichnisse werden rekursiv durchsucht
            let tops = l.selected.isEmpty ? Array(l.entries.indices) : l.selected.sorted()
            let vol = l.volumeName
            var found = false, stop = false
            func relPath(_ u: URL) -> String { vol + ":" + String(u.path.dropFirst(l.url.path.count)).drop(while: { $0 == "/" }) }
            func files(of e: Entry) -> [URL] {
                let u = l.url.appendingPathComponent(e.name)
                guard e.isDir else { return [u] }
                var out: [URL] = []
                if let en = FileManager.default.enumerator(at: u, includingPropertiesForKeys: [.isRegularFileKey]) {
                    for case let f as URL in en where (try? f.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true { out.append(f) }
                }
                return out
            }
            for (k, ti) in tops.enumerated() where !stop {
                let list = files(of: l.entries[ti])
                for (m, u) in list.enumerated() where !stop {
                    if !Dialogs.searchProgress(k, tops.count, Double(m) / Double(max(list.count, 1))) { stop = true; break }
                    status = relPath(u)
                    guard let h = try? FileHandle(forReadingFrom: u) else { continue }
                    let d = h.readData(ofLength: 32 << 20); try? h.close()
                    let s = String(d.map { Character(UnicodeScalar($0)) })
                    guard ViewerWin.matches(s, q, opts[0], opts[1], opts[2]) else { continue }
                    found = true
                    if requester != nil { requester = nil }
                    guard let st = Dialogs.state else { continue }
                    let r = Dialogs.run(st, Requester(lines: ["Zeichenkette gefunden in Datei", "\"" + relPath(u) + "\"", "Datei anzeigen?"], buttons: ["Weiter", "überspr.", "Abbrechen"])).result
                    if r == 0 {
                        // Datei anzeigen, bis sie geschlossen wird; danach „Suche fortsetzen?“ (Screenshot des Nutzers)
                        ViewerWin.current = ViewerWin(url: u, hex: false)
                        Dialogs.view?.needsDisplay = true
                        while ViewerWin.current != nil, let ev = NSApp.nextEvent(matching: .any, until: .distantFuture, inMode: .default, dequeue: true) {
                            NSApp.sendEvent(ev); Dialogs.view?.needsDisplay = true
                        }
                        if Dialogs.run(st, Requester(lines: ["Suche fortsetzen?"], buttons: ["Weiter", "Abbrechen"])).result != 0 { stop = true }
                    }
                    else if r != 1 { stop = true }
                }
            }
            if requester != nil { requester = nil }
            if !found, let st = Dialogs.state { _ = Dialogs.run(st, Requester(lines: ["Zeichenkette konnte leider nicht gefunden werden!"], buttons: ["Weiter"])) }
            updateStatus()
        case "Run":
            let files = l.selected.sorted().map { l.entries[$0] }.filter { !$0.isDir || $0.name.hasSuffix(".app") }
            if files.isEmpty {   // nichts markiert: Befehlszeile eingeben
                if let cmd = Dialogs.ask("", "Befehl eingeben:", ""), !cmd.isEmpty { shellWindow(cmd, cwd: l.url) }
                break
            }
            for e in files {
                guard let params = Dialogs.ask("", "Parameter für \"\(e.name)\" eingeben:", "") else { break }
                let u = l.url.appendingPathComponent(e.name)
                let args = params.split(separator: " ").map(String.init)
                if e.name.hasSuffix(".app") {
                    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                    p.arguments = [u.path] + (args.isEmpty ? [] : ["--args"] + args)
                    try? p.run()
                } else if FileManager.default.isExecutableFile(atPath: u.path) {
                    shellWindow("\"" + u.path + "\" " + params, cwd: l.url)
                } else {
                    NSWorkspace.shared.open(u)
                }
            }
        case "GetSizes", "ClearSizes":
            let clear = name == "ClearSizes"
            let idx = l.selected.filter { l.entries[$0].isDir }.sorted()
            let targets = idx.isEmpty ? l.entries.indices.filter { l.entries[$0].isDir } : idx
            if clear { for i in targets { l.entries[i].sized = false } ; break }
            let base = l.url, names = targets.map { l.entries[$0].name }
            status = "GetSizes: ermittle …"
            DispatchQueue.global().async {
                var res: [String: Int] = [:]
                for n in names {
                    var tot = 0
                    if let en = FileManager.default.enumerator(at: base.appendingPathComponent(n), includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) {
                        for case let u as URL in en { if let v = try? u.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), v.isRegularFile == true { tot += v.fileSize ?? 0 } }
                    }
                    res[n] = tot
                }
                DispatchQueue.main.async {
                    guard l.url == base else { return }
                    for (n, s) in res { if let i = l.entries.firstIndex(where: { $0.name == n && $0.isDir }) { l.entries[i].size = s; l.entries[i].sized = true } }
                    self.updateStatus(); Dialogs.view?.needsDisplay = true
                }
            }
        case "Show":
            let urls = l.selected.sorted().filter { !l.entries[$0].isDir }.map { l.url.appendingPathComponent(l.entries[$0].name) }
            let imgs = urls.filter { NSImage(contentsOf: $0) != nil }
            if imgs.isEmpty { urls.forEach { NSWorkspace.shared.open($0) } } else { ShowWin.start(imgs) }
        case "New File":
            // Rechtsklick auf Edit (Handbuch „New File“): nach einem Dateinamen fragen, leere Datei anlegen und im Texteditor öffnen
            guard let n0 = Dialogs.ask("", "Dateinamen für die neue Datei eingeben:", "") else { break }
            let n = n0.trimmingCharacters(in: .whitespaces)
            guard !n.isEmpty, !n.contains("/") else { if !n.isEmpty { opusError("Ungültiger Dateiname: \(n)") }; break }
            let u = l.url.appendingPathComponent(n)
            if FileManager.default.fileExists(atPath: u.path) { opusError("\"\(n)\" existiert bereits"); break }
            guard FileManager.default.createFile(atPath: u.path, contents: Data()) else { opusError("Datei konnte nicht angelegt werden: \(n)"); break }
            l.read(); status = "Datei angelegt: \(n)"
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/open"); p.arguments = ["-t", u.path]; try? p.run()
        case "Edit", "Play", "Print":
            for i in l.selected.sorted() where !l.entries[i].isDir {
                NSWorkspace.shared.open(l.url.appendingPathComponent(l.entries[i].name))
            }
        case "": break
        default:
            if Self.internalOnly.contains(name) { status = "\(name): noch nicht umgesetzt" } else { shell(name) }
        }
    }

    func names2() -> [String] { names() }
    private func names() -> [String] {
        var ns = src.selected.sorted().map { src.entries[$0].name }
        // Piktogramme (.info) wie bei Amiga-Dateien mitnehmen: „Alle Operationen auch auf Piktogramme“
        if Sys.on("icoAll") {
            for n in ns where !n.hasSuffix(".info") && !ns.contains(n + ".info")
                && FileManager.default.fileExists(atPath: src.url.appendingPathComponent(n + ".info").path) { ns.append(n + ".info") }
        }
        return ns
    }

    func transfer(move: Bool) {
        let fm = FileManager.default
        let ns = names()
        var done = 0, replaceAll = false, skipAll = false
        let verb = move ? "Move..." : "Copy..."
        loop: for (i, n) in ns.enumerated() {
            if showProgress(ns.count), !Dialogs.progress(verb, n, i, ns.count, 0) { status = "Abgebrochen..."; break }
            let from = src.url.appendingPathComponent(n)
            let to = dst.url.appendingPathComponent(n)
            if fm.fileExists(atPath: to.path) {
                if skipAll { continue loop }
                let rule = Sys.v["copyRule"] ?? 3
                if !replaceAll, rule == 1 { continue loop }
                if !replaceAll, rule == 2 {
                    let sd = (try? from.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                    let dd = (try? to.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                    if sd <= dd { continue loop }
                }
                if !replaceAll, rule == 3 {
                    status = "AmigaDOS-Fehler 203 - Objekt existiert bereits"
                    switch Dialogs.choose(["Datei \"\(n)\" existiert bereits! Ersetzen?"], ["Ersetzen", "Alle", "überspr.", "alle überspr.", "Abbrechen"], wide: true) {
                    case 0: break
                    case 1: replaceAll = true
                    case 2: continue loop
                    case 3: skipAll = true; continue loop
                    default: status = "Abgebrochen..."; break loop
                    }
                }
                _ = try? fm.trashItem(at: to, resultingItemURL: nil)   // vorhandenes Ziel in den Papierkorb
            }
            if !move, Sys.on("copySpace") {
                let need = Lister.sizeOf(from)
                let free = (try? dst.url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? Int64.max
                if Int64(need) > free { status = "AmigaDOS-Fehler 221 - Disk voll"; Dialogs.info("Kopieren", "Nicht genug Platz auf dem Ziellaufwerk für \(n)"); break loop }
            }
            do {
                if move { try fm.moveItem(at: from, to: to) } else {
                    try fm.copyItem(at: from, to: to)
                    var attrs: [FileAttributeKey: Any] = [:]
                    if !Sys.on("copyDate") { attrs[.modificationDate] = Date() }
                    if !Sys.on("copyProt") { attrs[.posixPermissions] = ((try? to.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false) ? 0o755 : 0o644 }
                    if !attrs.isEmpty { try? fm.setAttributes(attrs, ofItemAtPath: to.path) }
                }
                done += 1
                if showProgress(ns.count), !Dialogs.progress(verb, n, i, ns.count, 1) { status = "Abgebrochen..."; break }
            } catch { osError(error) }
        }
        requester = nil
        src.read(); dst.read()
        if done > 0 { status = "\(done) Objekte \(move ? "verschoben" : "kopiert")" }
    }

    func makeDir() {
        guard let name = Dialogs.ask("Verzeichnis anlegen", "Verzeichnisname eingeben", "") , !name.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at: src.url.appendingPathComponent(name),
                                                    withIntermediateDirectories: false)
            src.read(); status = "Verzeichnis \(name) angelegt"
        } catch { osError(error) }
    }

    func rename() {
        let ns = names()
        guard !ns.isEmpty else { opusError("Nichts ausgewählt"); return }
        for n in ns {
            let (r, skip) = Dialogs.rename(n)
            if skip { continue }
            guard let new = r, !new.isEmpty, new != n else { break }
            do {
                try FileManager.default.moveItem(at: src.url.appendingPathComponent(n),
                                                 to: src.url.appendingPathComponent(new))
                status = "\(n) umbenannt in \(new)"
            } catch { osError(error); break }
        }
        src.read()
    }

    /// COMMENT: Finder-Kommentar (Spotlight-Kommentar) der markierten Objekte setzen
    func comment() {
        let ns = names()
        guard !ns.isEmpty else { opusError("Nichts ausgewählt"); return }
        var all: String?
        for n in ns {
            let u = src.url.appendingPathComponent(n)
            var text = all
            if text == nil {
                let (t, forAll, cancel) = Dialogs.comment(FileComment.get(u))
                if cancel { break }
                text = t; if forAll { all = t }
            }
            if !FileComment.set(u, text ?? "") { opusError("Kommentar für \(n) nicht gesetzt") }
        }
        src.read()
    }

    /// DELETE: legt in den Papierkorb (statt endgültig zu löschen).
    func trash() {
        let ns = names()
        guard !ns.isEmpty else { opusError("Nichts ausgewählt"); return }
        if Sys.on("delStart"), !Dialogs.confirm("\(ns.count) Objekt(e) in den Papierkorb legen?") { return }
        let fm = FileManager.default
        var done = 0, protected = 0
        loop: for n in ns {
            let u = src.url.appendingPathComponent(n)
            var isDir: ObjCBool = false
            fm.fileExists(atPath: u.path, isDirectory: &isDir)
            let nonEmpty = isDir.boolValue && !((try? fm.contentsOfDirectory(atPath: u.path)) ?? []).isEmpty
            if !Sys.on("delProt"), !fm.isWritableFile(atPath: u.path) { protected += 1; continue }   // Schutzbit gegen Löschen
            if (!isDir.boolValue && Sys.on("delFile")) || (nonEmpty && Sys.on("delDir")) {
                switch Dialogs.choose(["\(nonEmpty ? "Verzeichnis" : "Datei") \"\(n)\" in den Papierkorb legen?"], ["Ja", "überspr.", "Abbruch"], wide: true) {
                case 0: break
                case 1: continue loop
                default: break loop
                }
            }
            if (try? fm.trashItem(at: u, resultingItemURL: nil)) != nil { done += 1 }
        }
        src.read()
        status = "\(done) Objekte in den Papierkorb gelegt" + (protected > 0 ? ", \(protected) geschützt" : "")
    }
}

extension AppState {
    func beginEdit(_ i: Int) { active = i; editLister = i; editText = listers[i].url.path; editFresh = true }
    func commitEdit() {
        guard let i = editLister else { return }
        editLister = nil
        var p = (editText as NSString).expandingTildeInPath
        if p.isEmpty { return }
        if p.hasSuffix(":") { p.removeLast() }
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: p, isDirectory: &isDir), isDir.boolValue {
            var u = URL(fileURLWithPath: p)
            if Sys.on("fullpath") { u = u.resolvingSymlinksInPath() }     // „Pfade ausschreiben“ (Expand pathnames): Verknüpfungen auflösen
            listers[i].enter(u); updateStatus()
        } else { status = "Verzeichnis nicht gefunden: \(editText)" }
    }
}

extension AppState {
    /// S = Select: Auswahl nach Namensmuster (Wildcards * ? wie in Opus)
}

extension Lister {
    /// Gesamtgröße einer Datei oder eines Ordners in Bytes
    static func sizeOf(_ u: URL) -> Int {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: u.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue { return (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0 }
        var sum = 0
        if let en = fm.enumerator(at: u, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let f as URL in en { sum += (try? f.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0 }
        }
        return sum
    }
}

extension AppState {
    /// Standardnamen der Opus-Befehle, die es hier (noch) nicht gibt – alles andere wird als Shell-Befehl ausgeführt.
    static let internalOnly: Set<String> = Set(DefaultBank.lmb + DefaultBank.rmb).subtracting([""])

    /// Eigener Knopfbefehl: wird mit /bin/zsh -c im Quellverzeichnis ausgeführt.
    /// Platzhalter: {f} Dateinamen, {p} volle Pfade der Auswahl, {d} Quell-, {D} Zielverzeichnis (jeweils in Anführungszeichen).
    /// Platzhalter {f} {p} {d} {D} ersetzen (quoted = in Anführungszeichen für die Shell)
    func expandCmd(_ cmd: String, quoted: Bool = true) -> String {
        func q(_ s: String) -> String { quoted ? "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" : s }
        let l = src
        let sel = l.selected.sorted().map { l.entries[$0].name }
        var c = cmd
        c = c.replacingOccurrences(of: "{f}", with: sel.map(q).joined(separator: " "))
        c = c.replacingOccurrences(of: "{p}", with: sel.map { q(l.url.appendingPathComponent($0).path) }.joined(separator: " "))
        c = c.replacingOccurrences(of: "{d}", with: q(l.url.path))
        c = c.replacingOccurrences(of: "{D}", with: q(dst.url.path))
        return c
    }
    func shell(_ cmd: String, quoted: Bool = true) {
        let l = src
        let c = expandCmd(cmd, quoted: quoted)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-c", c]
        p.currentDirectoryURL = l.url
        p.terminationHandler = { [weak self] pr in
            DispatchQueue.main.async { self?.src.read(); self?.dst.read(); self?.status = pr.terminationStatus == 0 ? "Fertig: \(cmd)" : "Fehler \(pr.terminationStatus): \(cmd)" }
        }
        do { try p.run(); status = "Gestartet: \(cmd)" } catch { status = error.localizedDescription }
    }
}

extension AppState {
    /// Fehler des Systems (AmigaDOS-Dialogfenster) – Einstellung Funktion/Dialogfenster
    func osError(_ e: Error) {
        status = e.localizedDescription
        if Sys.on("dlgDos") { Dialogs.info("AmigaDOS-Fehler", e.localizedDescription) }
    }
    /// Fehler von Directory Opus selbst (DirOpus Fehler-Dialogfenster)
    func opusError(_ msg: String) {
        status = msg
        if Sys.on("dlgOpus") { Dialogs.info("Directory Opus", msg) }
    }
}

extension AppState {
    /// „Funktion/Refresh“: Fortschrittsdialog bei mehreren Dateien (Prozentanzeige einschalten) bzw. auch für jede einzelne Datei
    func showProgress(_ count: Int) -> Bool {
        Sys.on("refPct") && (count > 1 || Sys.on("refEach"))
    }
}
