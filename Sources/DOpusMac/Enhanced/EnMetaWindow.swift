import AppKit
import CoreLocation

/// Metadaten-Werkzeug: anzeigen, Tags erzeugen, bearbeiten, entfernen.
final class EnMetaWindow: EnToolWindow {
    private let roots: [URL]
    private var files: [URL] = [], fields: [URL: [EnField]] = [:], rows: [[String]] = [], results: [URL: String] = [:]
    private let mode = NSSegmentedControl(labels: ["Anzeigen", "Tags erzeugen", "Bearbeiten", "Entfernen"], trackingMode: .selectOne, target: nil, action: nil)
    private let tagBox = NSStackView(), editBox = NSStackView(), removeBox = NSStackView()
    private var checks: [NSButton] = []
    private let titleF = NSTextField(), authorF = NSTextField(), wordsF = NSTextField(), copyrightF = NSTextField(), dateF = NSTextField(), albumF = NSTextField(), genreF = NSTextField(), trackF = NSTextField(), commentF = NSTextField(), filter = NSSearchField()
    private let what = NSPopUpButton()
    private let asCopy = NSButton(checkboxWithTitle: "Als Kopie speichern (Original bleibt unverändert)", target: nil, action: nil)
    private var go: NSButton!, export: NSButton!, places: [String: [String]] = [:], loading = true

    init(_ c: EnController, files roots: [URL]) {
        self.roots = roots
        super.init(c, title: "Metadaten", columns: [("a", "Datei", 220), ("b", "Feld", 220), ("c", "Wert", 340)])
        mode.selectedSegment = 0; mode.target = self; mode.action = #selector(changed)
        controls.addArrangedSubview(mode)
        filter.placeholderString = "Filtern (Datei, Feld oder Wert)"; filter.target = self; filter.action = #selector(changed); filter.sendsSearchStringImmediately = true
        filter.widthAnchor.constraint(equalToConstant: 260).isActive = true; controls.addArrangedSubview(filter)
        let titles = ["Jahr", "Monat", "Kamera", "Objektiv", "Mit Ort (GPS)", "Ortsname (sendet Koordinaten an Apple)", "Autor / Interpret", "Album / Genre", "Stichwörter"]
        let d = EnTagRules()
        for (t, on) in zip(titles, [d.year, d.month, d.camera, d.lens, d.location, d.place, d.creator, d.album, d.keywords]) {
            let b = NSButton(checkboxWithTitle: t, target: self, action: #selector(changed)); b.state = on ? .on : .off; checks.append(b)
        }
        tagBox.orientation = .vertical; tagBox.alignment = .leading
        tagBox.addArrangedSubview(NSStackView(views: Array(checks[0..<5]))); tagBox.addArrangedSubview(NSStackView(views: Array(checks[5...])))
        controls.addArrangedSubview(tagBox)
        for (f, ph, w) in [(titleF, "Titel", 200.0), (authorF, "Autor / Interpret", 160), (wordsF, "Stichwörter, mit Komma", 220), (copyrightF, "Copyright", 160), (dateF, "Datum JJJJ-MM-TT HH:MM", 200), (albumF, "Album", 200), (genreF, "Genre", 140), (trackF, "Titelnr.", 70), (commentF, "Kommentar", 220)] as [(NSTextField, String, Double)] {
            f.placeholderString = ph; f.setAccessibilityLabel(ph); f.widthAnchor.constraint(equalToConstant: w).isActive = true
        }
        editBox.orientation = .vertical; editBox.alignment = .leading
        editBox.addArrangedSubview(NSStackView(views: [titleF, authorF, wordsF])); editBox.addArrangedSubview(NSStackView(views: [copyrightF, dateF]))
        editBox.addArrangedSubview(NSStackView(views: [label("Musik/Video:"), albumF, genreF, trackF, commentF]))
        editBox.addArrangedSubview(label("Leere Felder bleiben unverändert. Schreiben geht bei JPEG, PNG, TIFF, PSD, PDF, MP3, FLAC, WAV, AIFF, M4A, MP4 und MOV."))
        controls.addArrangedSubview(editBox)
        what.addItems(withTitles: ["Nur den Aufnahmeort (GPS)", "Alle Metadaten"])
        removeBox.addArrangedSubview(label("Entfernen:")); removeBox.addArrangedSubview(what); controls.addArrangedSubview(removeBox)
        controls.addArrangedSubview(asCopy)
        export = button("Als CSV sichern …", #selector(exportCSV)); go = button("Ausführen", #selector(run))
        footer.addArrangedSubview(export); footer.addArrangedSubview(go)
        changed()
        status.stringValue = "Lese Metadaten …"
        background({ [roots] stop in
            let files = EnMetadata.expand(roots, cancelled: stop)
            var all: [URL: [EnField]] = [:]
            for f in files { if stop() { break }; all[f] = EnMetadata.read(f) }
            return (files, all)
        }) { [weak self] (r: ([URL], [URL: [EnField]])) in
            guard let self = self else { return }
            self.files = r.0; self.fields = r.1; self.loading = false; self.changed()
        }
    }
    private var rules: EnTagRules {
        let v = checks.map { $0.state == .on }
        return EnTagRules(year: v[0], month: v[1], camera: v[2], lens: v[3], location: v[4], place: v[5], creator: v[6], album: v[7], keywords: v[8])
    }
    private func newTags(_ u: URL) -> [String] {
        var t = EnMetadata.tags(fields[u] ?? [], rules)
        if rules.place { t += places[u.path] ?? [] }
        let have = Set(EnMeta.tags(u).map { $0.lowercased() })
        return t.filter { !have.contains($0.lowercased()) }
    }
    @objc private func changed() {
        let m = mode.selectedSegment
        filter.isHidden = m != 0; tagBox.isHidden = m != 1; editBox.isHidden = m != 2; removeBox.isHidden = m != 3; asCopy.isHidden = m < 2
        export.isHidden = m != 0; go.isHidden = m == 0
        go.title = ["", "Tags hinzufügen", "In die Dateien schreiben", "Entfernen"][m]
        let heads = [["Datei", "Feld", "Wert"], ["Datei", "Neue Tags", "Vorhandene Tags"], ["Datei", "Titel / Autor jetzt", "Ergebnis"], ["Datei", "Vorhanden", "Ergebnis"]][m]
        for (col, h) in zip(table.tableColumns, heads) { col.title = h }
        table.headerView?.needsDisplay = true
        let q = filter.stringValue
        switch m {
        case 0:
            rows = files.flatMap { u in (fields[u] ?? []).map { [u.lastPathComponent, "\($0.group) · \($0.key)", $0.value] } }
            if !q.isEmpty { rows = rows.filter { $0.contains { $0.localizedCaseInsensitiveContains(q) } } }
        case 1: rows = files.map { [$0.lastPathComponent, newTags($0).joined(separator: ", "), EnMeta.tags($0).joined(separator: ", ")] }
        default:
            rows = files.map { u in
                let f = fields[u] ?? []
                let info = m == 2 ? f.filter { ["ObjectName", "Title", "Artist", "Author"].contains($0.key) }.map { $0.value }.joined(separator: " · ")
                    : [f.contains { $0.group == "GPS" } ? "Ort" : nil, f.isEmpty ? nil : "\(f.count) \(f.count == 1 ? "Feld" : "Felder")"].compactMap { $0 }.joined(separator: ", ")
                return [u.lastPathComponent, info, results[u] ?? (EnMetadata.canWrite(u) ? "" : "wird nur gelesen")]
            }
        }
        table.reloadData()
        if !loading { status.stringValue = "\(files.count) Dateien" + (files.count >= 2000 ? " (erste 2000)" : "") + (m == 0 ? " · \(rows.count) Felder" : "") }
        go.isEnabled = !loading && !files.isEmpty
    }

    @objc private func run() {
        guard !c.busy, !loading else { status.stringValue = "Erst die laufende Aktion abwarten"; return }
        switch mode.selectedSegment {
        case 1: addTags()
        case 2:
            let e = EnMetaEdit(title: titleF.stringValue, author: authorF.stringValue, keywords: wordsF.stringValue, copyright: copyrightF.stringValue, date: dateF.stringValue,
                               album: albumF.stringValue, genre: genreF.stringValue, track: trackF.stringValue, comment: commentF.stringValue)
            guard !e.isEmpty else { status.stringValue = "Kein Feld ausgefüllt"; return }
            write { try EnMetadata.write(e, to: $0, copy: $1) }
        case 3:
            let r = EnRemoval(rawValue: what.indexOfSelectedItem)!
            write { try EnMetadata.remove(r, from: $0, copy: $1) }
        default: break
        }
    }
    private func addTags() {
        if files.contains(where: { EnArchive.contains($0) }) { status.stringValue = "Archive sind nur lesbar"; return }
        let list = files, r = rules
        go.isEnabled = false; status.stringValue = "Setze Tags …"
        background({ stop -> [String: [String]] in
            guard r.place else { return [:] }
            var out: [String: [String]] = [:], cache: [String: [String]] = [:]
            for u in list {
                if stop() { break }
                guard let l = EnMetadata.coordinate(u) else { continue }
                let key = String(format: "%.2f %.2f", l.coordinate.latitude, l.coordinate.longitude)
                if cache[key] == nil { cache[key] = EnMetadata.placeNames(l) }
                out[u.path] = cache[key]
            }
            return out
        }) { [weak self] found in
            guard let self = self else { return }
            self.places = found
            var n = 0, errors = 0
            for u in list {
                let add = self.newTags(u)
                if add.isEmpty { continue }
                do { try EnMeta.setTags(EnMeta.tags(u) + add, u); n += 1 } catch { errors += 1 }
            }
            self.changed(); self.c.refreshAll()
            self.status.stringValue = "Tags bei \(n) Dateien ergänzt" + (errors > 0 ? ", \(errors) nicht änderbar" : "")
        }
    }
    private func write(_ job: @escaping (URL, Bool) throws -> URL) {
        let copy = asCopy.state == .on, list = files.filter { EnMetadata.canWrite($0) }
        guard !list.isEmpty else { status.stringValue = "Keine beschreibbare Datei dabei"; return }
        guard confirm(list.count == 1 ? "1 Datei ändern?" : "\(list.count) Dateien ändern?", copy ? "Es entstehen Kopien mit „bearbeitet“ im Namen, die Originale bleiben." : "Die Originale landen im Papierkorb. Signaturen in PDFs werden dabei ungültig.", "Ändern") else { return }
        go.isEnabled = false; results = [:]; status.stringValue = "Schreibe …"
        background({ stop -> [URL: String] in
            var out: [URL: String] = [:]
            for u in list {
                if stop() { break }
                do { let new = try job(u, copy); out[u] = copy ? "✓ \(new.lastPathComponent)" : "✓ geändert" } catch { out[u] = error.localizedDescription }
            }
            return out
        }) { [weak self] r in
            guard let self = self else { return }
            self.results = r
            if !copy { for u in r.keys { self.fields[u] = EnMetadata.read(u) } }
            self.changed(); self.c.refreshAll()
            let ok = r.values.filter { $0.hasPrefix("✓") }.count
            self.status.stringValue = "\(ok) von \(list.count) geändert"
        }
    }
    @objc private func exportCSV() {
        let p = NSSavePanel(); p.nameFieldStringValue = "Metadaten.csv"
        guard p.runModal() == .OK, let u = p.url else { return }
        do { try EnMetadata.csv(files.map { ($0, fields[$0] ?? []) }).write(to: u, atomically: true, encoding: .utf8); status.stringValue = "Gesichert: \(u.lastPathComponent)" }
        catch { status.stringValue = error.localizedDescription }
    }
    override func numberOfRows(in t: NSTableView) -> Int { rows.count }
    override func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let i = ["a": 0, "b": 1, "c": 2][col!.identifier.rawValue]!
        return cell(rows[row][i], i == 2 && mode.selectedSegment >= 2 && !rows[row][i].hasPrefix("✓") ? .secondaryLabelColor : .labelColor)
    }
}
