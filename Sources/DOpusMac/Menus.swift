import AppKit

/// Menüs im Stil von Directory Opus 4: erscheinen in der Bildschirmleiste (Titel: Project, Function, Disks).
/// Aufbau nach der mitgelieferten CFG; `~` am Namen = Trennlinie darunter. Befehle sind auf den Mac abgebildet.
struct MenuItemDef { let name: String; let sep: Bool; let cmd: String }
struct MenuDef { let title: String; let items: [MenuItemDef] }

enum Menus {
    static func item(_ n: String, _ cmd: String) -> MenuItemDef {
        n.hasSuffix("~") ? MenuItemDef(name: String(n.dropLast()), sep: true, cmd: cmd)
                         : MenuItemDef(name: n, sep: false, cmd: cmd)
    }

    static var all: [MenuDef] = [
        MenuDef(title: "Project", items: [
            item("Current dir~", "CurrentDir"), item("Help!", "Help"), item("Error help~", "ErrorHelp"),
            item("Configure~", "Configure"), item("About", "About"), item("Version~", "Version"),
            item("Iconify", "Iconify"), item("Button Iconify", "ButtonIconify"), item("Quit", "Quit")]),
        MenuDef(title: "Function", items: [
            item("Disk copy", "DiskCopy"), item("Format", "Format"), item("Install~", "Install"),
            item("Relabel", "Relabel"), item("Print dir", "PrintDir"), item("Disk info~", "DiskInfo"),
            item("ZIP packen", "ZipAdd"), item("Keka packen~", "KekaAdd"),
            item("New Shell", "NewCLI")]),
    ]

    /// About-Anfrage nach Screenshot des Nutzers (Directory Opus 4.16); letzte Zeile: Credits des Mac-Nachbaus
    static let credits = "macOS-Nachbau: Michael Braun"
    static let aboutLines = [
        "Directory Opus 4.16", "Basierend auf GPL Release Version 4.12", "modified by Jacek Rzeuski",
        "Copyright 1993-2000 Jonathan Potter", "",
        "Dieses Programm ist freie Software; Es darf gemäß den Bestimmungen der",
        "GNU General Public License Version 2 (oder einer beliebigen späteren",
        "Version) vertrieben oder geändert werden.", "",
        "Die GNU General Public License wird von der Free Softare Foundation",
        "veröffentlicht (http://www.gnu.org).", "",
        "Dieses Programm wird in der Hoffnung veröffentlicht, daß es für den",
        "Anwender nützlich sein könnte, aber OHNE IRGENDEINE GEWÄHRLEISTUNG,",
        "WEDER AUSDRüCKLICH NOCH IMPLIZIT, einschließlich - aber nicht begrenzt",
        "auf - MARKTREIFE oder VERWENDBARKEIT FüR EINEN BESTIMMTEN ZWECK.",
        "Ausführlichere Informationen sind in der GNU General Public License",
        "zu finden.", "",
        "Alle Benutzer von Directory Opus 4 (inclusive der Versionen, die",
        "unter der GPL vertrieben werden) sind berechtigt, zu reduzierten",
        "Preisen ein Upgrade auf die neueste Version von Directory Opus 5",
        "zu erwerben:", credits]

    /// Versions-Anfrage nach Screenshot des Nutzers: Beschriftung links, Wert rechtsbündig (37 Zeichen breit)
    /// Disk-Info-Anfrage nach Screenshot des Nutzers (Spalte „Name : Wert“)
    static func diskInfoLines(_ l: Lister) -> [String] {
        let vals = try? l.url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeIsReadOnlyKey, .volumeURLKey])
        let total = Int64(vals?.volumeTotalCapacity ?? 0), free = Int64(vals?.volumeAvailableCapacity ?? 0), used = total - free
        let bs: Int64 = 4096
        func human(_ b: Int64) -> String { let f = ByteCountFormatter(); f.countStyle = .file; return f.string(fromByteCount: b) }
        func line(_ b: Int64) -> String { "\(b) Bytes; \(b / bs) Blocks; \(human(b))" }
        let pct = total > 0 ? Double(used) * 100 / Double(total) : 0
        let df = DateFormatter(); df.locale = Locale(identifier: "de_DE"); df.dateFormat = "H:mm:ss"
        let fs = (try? l.url.resourceValues(forKeys: [.volumeLocalizedFormatDescriptionKey]))?.volumeLocalizedFormatDescription ?? "????"
        let mount = vals?.volume?.path ?? l.url.path
        func row(_ k: String, _ v: String) -> String { k.padding(toLength: 11, withPad: " ", startingAt: 0) + ": " + v }
        return [row("Laufwerk", mount), row("Name", l.volumeName), row("Kapazität", line(total)), row("Belegt", line(used)),
                row("Frei", line(free)), row("Prozentual", String(format: "%.1f%% belegt; %.1f%% frei", pct, 100 - pct)),
                row("Blockgröße", "\(bs) Bytes/Block"), row("Fehler", "0"),
                row("Status", (vals?.volumeIsReadOnly ?? false) ? "Nur Lesen" : "Lesen/Schreiben"),
                row("Datum", "Heute  " + Fmt.timeText(Date(), seconds: true)), row("Filesystem", fs)]
    }

    static func versionLines() -> [String] {
        func sysctl(_ n: String) -> String {
            var size = 0; sysctlbyname(n, nil, &size, nil, 0)
            var buf = [CChar](repeating: 0, count: max(size, 1)); sysctlbyname(n, &buf, &size, nil, 0)
            return String(cString: buf)
        }
        let exe = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
        let built = (try? exe.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
        let tf = DateFormatter(); tf.locale = Locale(identifier: "en_US_POSIX"); tf.dateFormat = "HH:mm:ss"
        let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.dateFormat = "MMM d yyyy"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let cpu = sysctl("machdep.cpu.brand_string")
        func row(_ k: String, _ v: String) -> String {
            let pad = max(1, 35 - k.count - v.count)
            return "  " + k + String(repeating: " ", count: pad) + v
        }
        return ["Versions-Informationen...", "",
                row("Directory Opus", "v4.16"), row("DOpus Library", "v22.18"),
                row("Erstellt um", tf.string(from: built)), row("Erstellt am", df.string(from: built)),
                row("Port/Screen-Name", "DOPUS.1"), "",
                row("Kickstart", "macOS \(os.majorVersion).\(os.minorVersion)"), row("Workbench", "DOpusMac"),
                row("Prozessor", String(cpu.prefix(18))), row("Math.Co-Prozessor", "Integriert"),
                row("Chipsatz", sysctl("hw.machine") == "arm64" ? "Apple Silicon" : sysctl("hw.machine")), row("Video-System", "Original")]
    }

    static func parse(_ s: String) -> MenuItemDef {
        let parts = s.components(separatedBy: " | ")
        let n = parts[0], cmd = parts.dropFirst().joined(separator: " | ")
        return item(n, cmd)
    }
    static func text(_ it: MenuItemDef) -> String { it.name + (it.sep ? "~" : "") + " | " + it.cmd }
    static func save() {
        UserDefaults.standard.set(all.map { ["t": $0.title, "i": $0.items.map { text($0) }] as [String: Any] }, forKey: "dopus.menus")
    }
    static func load() {
        guard let d = UserDefaults.standard.array(forKey: "dopus.menus") as? [[String: Any]], !d.isEmpty else { return }
        all = d.compactMap { m in
            guard let t = m["t"] as? String, let i = m["i"] as? [String] else { return nil }
            return MenuDef(title: t, items: i.map(parse))
        }
    }

    // Geometrie (logische Pixel, gemessen an Screenshot 0005)
    static let sepH = 6, itemH = 8, firstY = 11
    static func titleX(_ i: Int) -> Int {
        var x = 3
        for k in 0..<i { x += all[k].title.count * L.font + 16 }
        return x
    }
    static func titleW(_ i: Int) -> Int { all[i].title.count * L.font + 8 }
    static func titleAt(_ x: Int) -> Int? {
        for i in all.indices where x >= titleX(i) && x < titleX(i) + titleW(i) + 8 { return i }
        return nil
    }
    static func width(_ m: Int) -> Int { (all[m].items.map { $0.name.count }.max() ?? 0) * L.font + 12 }
    /// (Eintrag, y, Höhe) je Menüeintrag
    static func rows(_ m: Int) -> [(idx: Int, y: Int, h: Int)] {
        var y = firstY
        var out: [(Int, Int, Int)] = []
        for (i, it) in all[m].items.enumerated() {
            out.append((i, y, itemH)); y += itemH + (it.sep ? sepH : 0)
        }
        return out
    }
    static func height(_ m: Int) -> Int {
        guard let l = rows(m).last else { return 0 }
        return l.y + l.h + 2 - firstY + 1
    }
    static func itemAt(_ m: Int, _ x: Int, _ y: Int) -> Int? {
        let x0 = titleX(m)
        guard x >= x0, x < x0 + width(m) else { return nil }
        return rows(m).first { y >= $0.y && y < $0.y + $0.h }?.idx
    }
}

extension Renderer {
    /// Menüleiste (ersetzt den Bildschirmtitel, solange ein Menü offen ist) und Aufklappmenü.
    func drawMenus(_ s: AppState) {
        guard let m = s.menuOpen else { return }
        fill(0, 0, L.width, 10, Pen.white)
        fill(0, 10, L.width, 1, Pen.black)
        fill(0, 11, L.width, 1, Pen.white)
        for (i, d) in Menus.all.enumerated() {
            let x = Menus.titleX(i), w = Menus.titleW(i)
            if i == m {
                fill(x, 0, w, 10, Pen.black)
                text(d.title, x + 4, 1, fg: Pen.white)
            } else {
                text(d.title, x + 4, 1, fg: Pen.black)
            }
        }
        let x0 = Menus.titleX(m), w = Menus.width(m), h = Menus.height(m)
        // Aufklappmenü beginnt in Zeile 9 mit schwarzer Oberkante (überdeckt die Linie in Zeile 10)
        fill(x0, 9, w, h + 1, Pen.white)
        fill(x0, 9, 2, h + 1, Pen.black)              // links 2 px
        fill(x0 + w - 2, 9, 2, h + 1, Pen.black)      // rechts 2 px
        fill(x0, 9, w, 1, Pen.black)                  // oben
        fill(x0, 10 + h - 1, w, 1, Pen.black)         // unten
        for r in Menus.rows(m) {
            let it = Menus.all[m].items[r.idx]
            if s.menuItem == r.idx {
                fill(x0 + 2, r.y, w - 4, r.h, Pen.black)
                text(it.name, x0 + 5, r.y, fg: Pen.white)
            } else {
                text(it.name, x0 + 5, r.y, fg: Pen.black)
            }
            if it.sep {                                   // Wellenlinie, 2 Zeilen
                let y = r.y + r.h + 2
                var x = x0 + 4
                while x < x0 + w - 4 {
                    fill(x, y, 3, 1, Pen.black); fill(x + 2, y + 1, 3, 1, Pen.black)
                    x += 4
                }
            }
        }
    }
}

extension AppState {
    /// Führt einen Menübefehl aus. `Iconify`/`Quit` werden von der View behandelt.
    func runMenu(_ cmd: String) {
        let l = src
        switch cmd {
        case "CurrentDir": currentDirAsk()
        case "Help": toggleHelp()
        case "ErrorHelp": errorHelp()
        case "Configure": config = ConfigState()
        case "About":
            guard let s = Dialogs.state else { break }
            _ = Dialogs.run(s, Requester(lines: Menus.aboutLines, buttons: ["Continue"]))
        case "Version":
            guard let s = Dialogs.state else { break }
            var q = Requester(lines: Menus.versionLines(), buttons: ["Weiter"]); q.leftAlign = true
            _ = Dialogs.run(s, q)
        case "PrintDir": printDir()
        case "CopyName", "CopyPath":
            guard let i = l.selected.sorted().first else { status = "Nichts ausgewählt"; return }
            let u = l.url.appendingPathComponent(l.entries[i].name)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(cmd == "CopyName" ? l.entries[i].name : u.path, forType: .string)
            status = "In die Zwischenablage kopiert"
        case "KekaAdd":
            // Keka (falls installiert) packt die markierten Einträge; sonst das macOS-Archivprogramm per ZIP
            let us = l.selected.sorted().map { l.url.appendingPathComponent(l.entries[$0].name) }
            guard !us.isEmpty else { status = "Nichts ausgewählt"; return }
            guard FileManager.default.fileExists(atPath: "/Applications/Keka.app") else { status = "Keka nicht gefunden – ZIP statt dessen"; runMenu("ZipAdd"); return }
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/open"); p.arguments = ["-a", "Keka"] + us.map { $0.path }
            do { try p.run(); status = "Keka packt \(us.count) Eintrag/Einträge" } catch { status = error.localizedDescription }
        case "TarAdd":
            let ns = l.selected.sorted().map { l.entries[$0].name }
            guard !ns.isEmpty else { status = "Nichts ausgewählt"; return }
            guard let n = Dialogs.ask("Zoo add", "Name des Archivs:", "Archiv.tar.gz"), !n.isEmpty else { return }
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/tar"); p.currentDirectoryURL = l.url
            p.arguments = ["-czf", n] + ns; p.standardError = Pipe()
            do { try p.run(); p.waitUntilExit(); status = p.terminationStatus == 0 ? "\(n) angelegt" : "tar fehlgeschlagen" } catch { status = error.localizedDescription }
            l.read()
        case "ZipAdd":
            let ns = l.selected.sorted().map { l.entries[$0].name }
            guard !ns.isEmpty else { status = "Nichts ausgewählt"; return }
            guard let n = Dialogs.ask("Zip add", "Name des Archivs:", "Archiv.zip"), !n.isEmpty else { return }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            p.currentDirectoryURL = l.url
            p.arguments = ["-r", "-q", n] + ns
            do { try p.run(); p.waitUntilExit(); status = p.terminationStatus == 0 ? "\(n) angelegt" : "zip fehlgeschlagen" }
            catch { status = error.localizedDescription }
            l.read()
        case "DiskInfo":
            guard let s = Dialogs.state else { break }
            var q = Requester(lines: Menus.diskInfoLines(l), buttons: ["Weiter"]); q.leftAlign = true; q.title = "DiskInfo"
            _ = Dialogs.run(s, q)
        case "Relabel":
            // Datenträger umbenennen (diskutil rename); nur für Volumes außer dem Systemvolume möglich
            guard let vol = (try? l.url.resourceValues(forKeys: [.volumeURLKey]))?.volume else { status = "Relabel: kein Datenträger"; return }
            guard vol.path != "/", vol.path.hasPrefix("/Volumes/") else { Dialogs.info("Relabel", "Das Systemvolume kann hier nicht umbenannt werden."); return }
            guard let n = Dialogs.ask("Relabel", "Neuer Name für \"\(l.volumeName)\":", l.volumeName), !n.isEmpty, n != l.volumeName else { return }
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil"); p.arguments = ["rename", vol.path, n]
            p.standardOutput = Pipe(); p.standardError = Pipe()
            do { try p.run(); p.waitUntilExit(); status = p.terminationStatus == 0 ? "Datenträger heißt jetzt \"\(n)\"" : "Relabel fehlgeschlagen (Schreibschutz oder Format?)" }
            catch { status = error.localizedDescription }
            l.read()
        case "DiskCopy":
            // Abbild (.dmg) vom Datenträger oder vom markierten Ordner im anderen Lister anlegen
            let dir = l.selected.sorted().map { l.entries[$0] }.first(where: { $0.isDir })
            let srcURL = dir.map { l.url.appendingPathComponent($0.name) } ?? ((try? l.url.resourceValues(forKeys: [.volumeURLKey]))?.volume ?? l.url)
            if srcURL.path == "/" { Dialogs.info("Disk copy", "Das Systemvolume wird nicht als Abbild kopiert. Markiere einen Ordner."); return }
            let name = dir?.name ?? l.volumeName
            let target = dst.url
            let out = target.appendingPathComponent(name + ".dmg")
            func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
            shellWindow("hdiutil create -srcfolder \(q(srcURL.path)) -volname \(q(name)) -format UDZO \(q(out.path)) && echo Abbild angelegt: \(q(out.path))", cwd: l.url)
        case "Format":
            guard Dialogs.confirm("Initialisieren löscht ALLE Daten auf dem gewählten Datenträger. Das Festplattendienstprogramm wird geöffnet.") else { return }
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Disk Utility.app"))
        case "Install":
            // Programme installieren: .app nach /Applications kopieren, .pkg/.mpkg im Installer öffnen, .dmg einbinden
            let items = l.selected.sorted().map { l.entries[$0] }
            guard !items.isEmpty else { status = "Install: nichts ausgewählt"; return }
            var done: [String] = []
            for e in items {
                let u = l.url.appendingPathComponent(e.name), ext = u.pathExtension.lowercased()
                switch ext {
                case "app":
                    guard Dialogs.confirm("\"\(e.name)\" nach /Applications installieren?") else { continue }
                    let dest = URL(fileURLWithPath: "/Applications").appendingPathComponent(e.name)
                    if FileManager.default.fileExists(atPath: dest.path), !Dialogs.confirm("\"\(e.name)\" ist schon installiert. Ersetzen?") { continue }
                    do {
                        if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.trashItem(at: dest, resultingItemURL: nil) }
                        try FileManager.default.copyItem(at: u, to: dest); done.append(e.name)
                    } catch { Dialogs.info("Install", "\"\(e.name)\" konnte nicht installiert werden:\n" + error.localizedDescription) }
                case "pkg", "mpkg": NSWorkspace.shared.open(u); done.append(e.name)
                case "dmg":
                    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil"); p.arguments = ["attach", u.path]
                    p.standardOutput = Pipe(); p.standardError = Pipe()
                    do { try p.run(); p.waitUntilExit(); if p.terminationStatus == 0 { done.append(e.name) } } catch {}
                default: status = "Install: \"\(e.name)\" ist kein Programmpaket"
                }
            }
            if !done.isEmpty { status = "Install: " + done.joined(separator: ", ") }
        case "NewCLI": run("NewCLI")
        default: break
        }
    }
}
