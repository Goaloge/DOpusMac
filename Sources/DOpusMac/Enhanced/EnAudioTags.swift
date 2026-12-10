import AppKit

// Musiksammlung pflegen: Titelnummern zählen, Tags aus dem Dateinamen lesen, nach Tags umbenennen.

enum EnAudioNames {
    static let extensions: Set<String> = ["mp3", "flac", "wav", "aif", "aiff", "aifc", "m4a", "m4b"]
    static let placeholders = ["track", "artist", "title", "album", "year"]
    static func handles(_ u: URL) -> Bool { extensions.contains(u.pathExtension.lowercased()) }

    /// „{track} - {title}“ in Textstücke und Platzhalter zerlegen.
    private static func parts(_ pattern: String) -> [(text: String, key: String?)] {
        var out: [(String, String?)] = [], rest = Substring(pattern)
        while !rest.isEmpty {
            if rest.first == "{", let end = rest.firstIndex(of: "}") {
                let key = String(rest[rest.index(after: rest.startIndex)..<end])
                if placeholders.contains(key) || key == "x" { out.append(("", key)); rest = rest[rest.index(after: end)...]; continue }
            }
            if let last = out.last, last.1 == nil { out[out.count - 1].0.append(rest.removeFirst()) } else { out.append((String(rest.removeFirst()), nil)) }
        }
        return out
    }
    /// Angaben aus einem Dateinamen (ohne Endung); nil, wenn er nicht zum Muster passt. {x} steht für „egal“.
    static func parse(_ name: String, _ pattern: String) -> [String: String]? {
        var regex = "^", keys: [String] = []
        for p in parts(pattern) {
            if let k = p.key { regex += k == "track" || k == "year" ? "(\\d+)" : "(.+?)"; keys.append(k) }
            else { regex += NSRegularExpression.escapedPattern(for: p.text) }
        }
        guard keys.contains(where: { $0 != "x" }), let re = try? NSRegularExpression(pattern: regex + "$"),
              let m = re.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) else { return nil }
        var out: [String: String] = [:]
        for (i, k) in keys.enumerated() where k != "x" {
            guard let r = Range(m.range(at: i + 1), in: name) else { return nil }
            var v = name[r].trimmingCharacters(in: .whitespaces)
            if k == "track", let n = Int(v) { v = String(n) }
            if !v.isEmpty { out[k] = v }
        }
        return out.isEmpty ? nil : out
    }
    /// Neuer Name (ohne Endung) aus den Tags; `missing` nennt, was in der Datei fehlt.
    static func name(_ tags: [String: String], _ pattern: String) -> (name: String, missing: [String]) {
        var out = "", missing: [String] = []
        for p in parts(pattern) {
            guard let k = p.key, k != "x" else { out += p.text; continue }
            var v = (tags[k] ?? "").trimmingCharacters(in: .whitespaces)
            if k == "track", let n = Int(v.prefix { $0 != "/" }) { v = String(format: "%02d", n) }
            if k == "year" { v = String(v.prefix(4)) }
            if v.isEmpty { missing.append(["track": "Titelnummer", "artist": "Interpret", "title": "Titel", "album": "Album", "year": "Jahr"][k]!) }
            out += v.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        }
        // Auch Zeichen aus dem Muster selbst: sie dürfen keine Unterordner ergeben
        out = out.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").trimmingCharacters(in: .whitespaces)
        while out.hasPrefix(".") { out.removeFirst() }
        return (out, missing)
    }
    static func tags(_ u: URL) -> [String: String] {
        var out: [String: String] = [:]
        let keys = ["title": "title", "artist": "artist", "albumName": "album", "creationDate": "year", "track": "track"]
        for f in EnAudio.read(u) ?? [] { if let k = keys[f.key] { out[k] = f.value } }
        return out
    }
    static func edit(_ t: [String: String]) -> EnMetaEdit {
        var e = EnMetaEdit()
        e.title = t["title"] ?? ""; e.author = t["artist"] ?? ""; e.album = t["album"] ?? ""; e.date = t["year"] ?? ""; e.track = t["track"] ?? ""
        return e
    }
    /// Nummern in der Reihenfolge der Liste; auf Wunsch je Ordner neu und mit Gesamtzahl.
    static func numbers(_ files: [URL], start: Int, total: Bool, perFolder: Bool) -> [String] {
        let groups = files.map { perFolder ? $0.deletingLastPathComponent().path : "" }
        var seen: [String: Int] = [:]
        return groups.map { g in
            let n = start + seen[g, default: 0]; seen[g, default: 0] += 1
            return total ? "\(n)/\(start + groups.filter { $0 == g }.count - 1)" : "\(n)"
        }
    }
    /// Vorschau für das Umbenennen; zwei Dateien dürfen nicht denselben Namen bekommen.
    static func renames(_ files: [(URL, [String: String])], _ pattern: String) -> [EnRenameItem] {
        let fm = FileManager.default
        func path(_ u: URL, _ n: String) -> String { u.deletingLastPathComponent().appendingPathComponent(n).path.lowercased() }
        let made = files.map { u, t -> (URL, String, [String]) in
            let r = name(t, pattern)
            return (u, r.missing.isEmpty && !r.name.isEmpty ? r.name + "." + u.pathExtension : u.lastPathComponent, r.name.isEmpty && r.missing.isEmpty ? ["Muster"] : r.missing)
        }
        var count: [String: Int] = [:]
        for (u, n, _) in made { count[path(u, n), default: 0] += 1 }
        let moving = Set(made.filter { $0.1 != $0.0.lastPathComponent }.map { $0.0.path.lowercased() })
        return made.map { u, n, missing in
            var problem: String?
            if !missing.isEmpty { problem = "Fehlt: " + missing.joined(separator: ", ") }
            else if n != u.lastPathComponent {
                if count[path(u, n)]! > 1 { problem = "Name doppelt" }
                else if path(u, n) != u.path.lowercased() && !moving.contains(path(u, n)) && fm.fileExists(atPath: u.deletingLastPathComponent().appendingPathComponent(n).path) { problem = "Gibt es schon" }
            }
            return EnRenameItem(url: u, newName: n, problem: problem)
        }
    }
}

final class EnAudioTagWindow: EnToolWindow, NSTextFieldDelegate {
    private let roots: [URL]
    private var files: [URL] = [], tags: [[String: String]] = [], rows: [(name: String, now: String, new: String, ok: Bool)] = []
    private var results: [Int: String] = [:], loading = true
    private let mode = NSSegmentedControl(labels: ["Titelnummern zählen", "Tags aus Dateiname", "Nach Tags umbenennen"], trackingMode: .selectOne, target: nil, action: nil)
    private let start = NSTextField(string: "1"), pattern = NSTextField(string: "{track} - {title}")
    private let total = NSButton(checkboxWithTitle: "Mit Gesamtzahl (3/12)", target: nil, action: nil)
    private let perFolder = NSButton(checkboxWithTitle: "Je Ordner neu beginnen", target: nil, action: nil)
    private let asCopy = NSButton(checkboxWithTitle: "Als Kopie speichern (Original bleibt unverändert)", target: nil, action: nil)
    private let countBox = NSStackView(), patternBox = NSStackView()
    private var go: NSButton!

    init(_ c: EnController, files roots: [URL]) {
        self.roots = roots
        super.init(c, title: "Audio-Tags", columns: [("name", "Datei", 280), ("now", "Jetzt", 240), ("new", "Neu", 280)])
        mode.selectedSegment = 0; mode.target = self; mode.action = #selector(changed); controls.addArrangedSubview(mode)
        start.widthAnchor.constraint(equalToConstant: 60).isActive = true; start.delegate = self; start.setAccessibilityLabel("Erste Nummer")
        for b in [total, perFolder, asCopy] { b.target = self; b.action = #selector(changed) }
        perFolder.state = .on
        countBox.setViews([label("Beginnen bei"), start, total, perFolder], in: .leading); controls.addArrangedSubview(countBox)
        pattern.widthAnchor.constraint(equalToConstant: 300).isActive = true; pattern.delegate = self; pattern.setAccessibilityLabel("Muster")
        patternBox.setViews([label("Muster"), pattern, label("{track} {artist} {title} {album} {year}, {x} = überlesen")], in: .leading)
        controls.addArrangedSubview(patternBox); controls.addArrangedSubview(asCopy)
        go = button("Anwenden", #selector(run)); footer.addArrangedSubview(go)
        load()
    }
    private func load() {
        loading = true; go.isEnabled = false; status.stringValue = "Lese Tags …"
        background({ [roots] stop -> ([URL], [[String: String]]) in
            let list = EnMetadata.expand(roots, cancelled: stop).filter { EnAudioNames.handles($0) }
                .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
            var t: [[String: String]] = []
            for f in list { if stop() { break }; t.append(EnAudioNames.tags(f)) }
            return (list, t)
        }) { [weak self] r in
            guard let self = self, r.0.count == r.1.count else { return }
            self.files = r.0; self.tags = r.1; self.loading = false; self.changed()
        }
    }
    func controlTextDidChange(_ n: Notification) { changed() }
    private var numbers: [String] {
        EnAudioNames.numbers(files, start: max(0, Int(start.stringValue) ?? 1), total: total.state == .on, perFolder: perFolder.state == .on)
    }
    private static let order = ["track", "artist", "title", "album", "year"]
    private func show(_ t: [String: String]) -> String { EnAudioTagWindow.order.compactMap { t[$0] }.joined(separator: " · ") }
    @objc private func changed() {
        let m = mode.selectedSegment
        countBox.isHidden = m != 0; patternBox.isHidden = m == 0; asCopy.isHidden = m == 2
        for (col, h) in zip(table.tableColumns, [["Datei", "Titelnummer jetzt", "Titelnummer neu"], ["Datei", "Tags jetzt", "Aus dem Namen"], ["Bisher", "Tags", "Neuer Name"]][m]) { col.title = h }
        table.headerView?.needsDisplay = true
        guard !loading else { return }
        switch m {
        case 0:
            rows = zip(files, numbers).enumerated().map { i, p in (p.0.lastPathComponent, tags[i]["track"] ?? "", p.1, true) }
        case 1:
            rows = files.enumerated().map { i, u in
                guard let t = EnAudioNames.parse(u.deletingPathExtension().lastPathComponent, pattern.stringValue) else { return (u.lastPathComponent, show(tags[i]), "passt nicht zum Muster", false) }
                return (u.lastPathComponent, show(tags[i]), show(t), true)
            }
        default:
            let items = EnAudioNames.renames(Array(zip(files, tags)), pattern.stringValue)
            rows = items.enumerated().map { i, it in (it.url.lastPathComponent, show(tags[i]), it.problem ?? it.newName, it.problem == nil && it.changed) }
        }
        for (i, r) in results where i < rows.count { rows[i].new = r }
        table.reloadData()
        let n = rows.filter { $0.ok }.count
        status.stringValue = "\(files.count) Audiodateien, \(n) werden geändert"; go.isEnabled = n > 0
    }
    @objc private func run() {
        guard !c.busy, !loading else { status.stringValue = "Erst die laufende Aktion abwarten"; return }
        if files.contains(where: { EnArchive.contains($0) }) { status.stringValue = "Archive sind nur lesbar"; return }
        results = [:]
        if mode.selectedSegment == 2 {
            let items = EnAudioNames.renames(Array(zip(files, tags)), pattern.stringValue).filter { $0.problem == nil && $0.changed }
            guard !items.isEmpty, confirm("\(items.count) Dateien umbenennen?", "Das lässt sich mit „Rückgängig“ zurücknehmen.", "Umbenennen") else { return }
            let r = EnRename.apply(items)
            if !r.errors.isEmpty { status.stringValue = r.errors.joined(separator: " "); return }
            c.record(r.done, "\(items.count) umbenannt")
            window.close(); return
        }
        let copy = asCopy.state == .on, tagMode = mode.selectedSegment == 1, nums = numbers, p = pattern.stringValue
        let jobs: [(Int, URL, EnMetaEdit)] = files.enumerated().compactMap { i, u in
            if tagMode { return EnAudioNames.parse(u.deletingPathExtension().lastPathComponent, p).map { (i, u, EnAudioNames.edit($0)) } }
            return (i, u, EnAudioNames.edit(["track": nums[i]]))
        }
        guard !jobs.isEmpty, confirm("\(jobs.count) Dateien ändern?", copy ? "Es entstehen Kopien mit „bearbeitet“ im Namen, die Originale bleiben." : "Die Originale landen im Papierkorb.", "Ändern") else { return }
        go.isEnabled = false; c.begin()
        DispatchQueue.global(qos: .userInitiated).async {
            var ok = 0, errors: [Int: String] = [:]
            for (n, job) in jobs.enumerated() {
                if self.c.cancelFlag { break }
                autoreleasepool {
                    do { _ = try EnMetadata.write(job.2, to: job.1, copy: copy); ok += 1 } catch { errors[job.0] = error.localizedDescription }
                }
                DispatchQueue.main.async { self.status.stringValue = "\(n + 1) von \(jobs.count) …" }
            }
            DispatchQueue.main.async {
                self.c.end()
                EnController.all.forEach { $0.refresh() }; if !EnController.all.contains(where: { $0 === self.c }) { self.c.refresh() }
                self.results = errors
                let text = "\(ok) von \(jobs.count) geändert" + (errors.isEmpty ? "" : ", \(errors.count) nicht")
                // Neu lesen, damit die Spalte „Jetzt“ den Stand der Dateien zeigt; Fehler bleiben in der Liste stehen
                self.loading = true
                self.background({ _ in self.files.map { EnAudioNames.tags($0) } }) { t in
                    self.tags = t; self.loading = false; self.changed(); self.status.stringValue = text; self.go.isEnabled = false
                }
            }
        }
    }
    override func numberOfRows(in t: NSTableView) -> Int { rows.count }
    override func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let r = rows[row]
        switch col!.identifier.rawValue {
        case "name": return cell(r.name)
        case "now": return cell(r.now, .secondaryLabelColor)
        default: return cell(r.new, results[row] != nil ? .systemRed : r.ok ? .labelColor : .secondaryLabelColor)
        }
    }
}
