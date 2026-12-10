import AppKit
import UniformTypeIdentifiers

// MARK: - Auswählen nach Kriterien

struct EnSelectRule {
    var pattern = ""                    // * und ?, mehrere mit „;“ getrennt; ohne Platzhalter = Teilwort
    var type = 0                        // Index in `types`
    var minMB: Double?, maxMB: Double?, newerDays: Int?, olderDays: Int?
    static let types = ["Alles", "Nur Dateien", "Nur Ordner", "Bilder", "Audio", "Video", "Dokumente", "Archive"]

    func matches(name: String, isDir: Bool, size: Int, date: Date, now: Date = Date()) -> Bool {
        let parts = pattern.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if !parts.isEmpty && !parts.contains(where: { p in
            NSPredicate(format: "SELF LIKE[cd] %@", p.contains("*") || p.contains("?") ? p : "*\(p)*").evaluate(with: name) }) { return false }
        let ut = UTType(filenameExtension: (name as NSString).pathExtension)
        func isa(_ t: [UTType]) -> Bool { !isDir && t.contains { ut?.conforms(to: $0) == true } }
        switch type {
        case 1: if isDir { return false }
        case 2: if !isDir { return false }
        case 3: if !isa([.image]) { return false }
        case 4: if !isa([.audio]) { return false }
        case 5: if !isa([.movie, .video]) { return false }
        case 6: if !isa([.text, .pdf, .compositeContent, .spreadsheet, .presentation]) { return false }
        case 7: if isDir || !EnArchive.isArchive(URL(fileURLWithPath: name)) { return false }
        default: break
        }
        // Ordner haben hier keine Größe
        if (minMB != nil || maxMB != nil) && isDir { return false }
        if let m = minMB, Double(size) < m * 1_000_000 { return false }
        if let m = maxMB, Double(size) > m * 1_000_000 { return false }
        let age = now.timeIntervalSince(date) / 86400
        if let d = newerDays, age > Double(d) { return false }
        if let d = olderDays, age < Double(d) { return false }
        return true
    }
}

final class EnSelectWindow: EnToolWindow, NSTextFieldDelegate {
    private let pane: EnPane
    private let pattern = NSTextField(), minMB = NSTextField(), maxMB = NSTextField(), newer = NSTextField(), older = NSTextField()
    private let type = NSPopUpButton(), how = NSPopUpButton()
    private var found: [EnItem] = [], go: NSButton!

    init(_ c: EnController, pane: EnPane) {
        self.pane = pane
        super.init(c, title: "Auswählen nach …", columns: [("name", "Name", 480), ("size", "Größe", 110), ("date", "Geändert", 160)])
        for (f, ph, w) in [(pattern, "Name, z. B. *.jpg;urlaub*", 260.0), (minMB, "ab MB", 80), (maxMB, "bis MB", 80), (newer, "neuer als Tage", 110), (older, "älter als Tage", 110)] as [(NSTextField, String, Double)] {
            f.placeholderString = ph; f.setAccessibilityLabel(ph); f.delegate = self; f.widthAnchor.constraint(equalToConstant: w).isActive = true
        }
        type.addItems(withTitles: EnSelectRule.types); type.target = self; type.action = #selector(refresh)
        how.addItems(withTitles: ["Auswahl ersetzen", "Zur Auswahl hinzufügen", "Aus der Auswahl entfernen"])
        controls.addArrangedSubview(NSStackView(views: [pattern, type]))
        controls.addArrangedSubview(NSStackView(views: [minMB, maxMB, newer, older]))
        go = button("Markieren", #selector(run)); go.keyEquivalent = "\r"
        footer.addArrangedSubview(how); footer.addArrangedSubview(go)
        refresh()
    }
    func controlTextDidChange(_ n: Notification) { refresh() }
    private var rule: EnSelectRule {
        func d(_ f: NSTextField) -> Double? { Double(f.stringValue.replacingOccurrences(of: ",", with: ".")) }
        return EnSelectRule(pattern: pattern.stringValue, type: type.indexOfSelectedItem, minMB: d(minMB), maxMB: d(maxMB), newerDays: Int(newer.stringValue), olderDays: Int(older.stringValue))
    }
    @objc private func refresh() {
        let r = rule
        found = pane.items.filter { r.matches(name: $0.url.lastPathComponent, isDir: $0.isDir, size: Int($0.size), date: $0.date) }
        table.reloadData(); status.stringValue = "\(found.count) von \(pane.items.count) passen"; go.isEnabled = !found.isEmpty
    }
    @objc private func run() {
        refresh()
        pane.mark(Set(found.map { $0.url.path }), how: how.indexOfSelectedItem)
        window.close()
    }
    override func numberOfRows(in t: NSTableView) -> Int { found.count }
    override func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let i = found[row]
        switch col!.identifier.rawValue {
        case "name": return cell((i.isDir ? "📁 " : "") + i.url.lastPathComponent)
        case "size": return cell(i.isDir ? "—" : ByteCountFormatter.string(fromByteCount: Int64(i.size), countStyle: .file))
        default: return cell(EnPane.df.string(from: i.date), .secondaryLabelColor)
        }
    }
}

// MARK: - Speicherplatz

struct EnSizeEntry: Equatable { let url: URL; let isDir: Bool; let bytes: Int64 }

enum EnSizes {
    /// Belegter Platz aller direkten Einträge samt Inhalt, dazu die größten Einzeldateien. Verknüpfungen werden nicht verfolgt.
    static func scan(_ root: URL, largest: Int = 200, cancelled: () -> Bool = { false }) -> (entries: [EnSizeEntry], files: [EnSizeEntry], unreadable: Int) {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        var entries: [EnSizeEntry] = [], files: [EnSizeEntry] = [], unreadable = 0
        func size(_ v: URLResourceValues?) -> Int64 { Int64(v?.totalFileAllocatedSize ?? v?.fileSize ?? 0) }
        func keep(_ e: EnSizeEntry) {
            files.append(e)
            if files.count > largest * 4 { files.sort { $0.bytes > $1.bytes }; files.removeLast(files.count - largest) }
        }
        guard let children = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: Array(keys)) else { return ([], [], 1) }
        for child in children {
            if cancelled() { break }
            let v = try? child.resourceValues(forKeys: keys)
            if v?.isDirectory == true && v?.isSymbolicLink != true {
                var sum: Int64 = 0
                let e = FileManager.default.enumerator(at: child, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in unreadable += 1; return true })
                while let u = e?.nextObject() as? URL {
                    if cancelled() { break }
                    let f = try? u.resourceValues(forKeys: keys)
                    if f?.isDirectory == true || f?.isSymbolicLink == true { continue }
                    let n = size(f); sum += n; keep(EnSizeEntry(url: u, isDir: false, bytes: n))
                }
                entries.append(EnSizeEntry(url: child, isDir: true, bytes: sum))
            } else {
                let n = v?.isSymbolicLink == true ? 0 : size(v)
                entries.append(EnSizeEntry(url: child, isDir: false, bytes: n)); keep(EnSizeEntry(url: child, isDir: false, bytes: n))
            }
        }
        return (entries.sorted { $0.bytes > $1.bytes }, Array(files.sorted { $0.bytes > $1.bytes }.prefix(largest)), unreadable)
    }
}

final class EnSizeWindow: EnToolWindow {
    private var root: URL, entries: [EnSizeEntry] = [], files: [EnSizeEntry] = [], busy = false
    private let mode = NSSegmentedControl(labels: ["Inhalt nach Größe", "Größte Dateien"], trackingMode: .selectOne, target: nil, action: nil)
    private let where_ = NSTextField(labelWithString: "")

    init(_ c: EnController, root: URL) {
        self.root = root
        super.init(c, title: "Speicherplatz", columns: [("name", "Name", 380), ("size", "Belegt", 110), ("share", "Anteil", 250)])
        mode.selectedSegment = 0; mode.target = self; mode.action = #selector(switched)
        where_.lineBreakMode = .byTruncatingMiddle
        controls.addArrangedSubview(NSStackView(views: [button("Hoch", #selector(up)), mode, button("Neu messen", #selector(scan))]))
        controls.addArrangedSubview(where_)
        footer.addArrangedSubview(button("Im Lister zeigen", #selector(reveal))); footer.addArrangedSubview(button("In den Papierkorb", #selector(trash)))
        table.target = self; table.doubleAction = #selector(open)
        scan()
    }
    private var rows: [EnSizeEntry] { mode.selectedSegment == 0 ? entries : files }
    private func format(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
    @objc private func switched() { table.deselectAll(nil); table.reloadData() }
    @objc private func scan() {
        entries = []; files = []; busy = true; table.reloadData()
        where_.stringValue = root.path; status.stringValue = "Messe …"
        let r = root
        background({ stop in EnSizes.scan(r, cancelled: stop) }) { [weak self] (res: (entries: [EnSizeEntry], files: [EnSizeEntry], unreadable: Int)) in
            guard let self = self else { return }
            self.entries = res.entries; self.files = res.files; self.busy = false; self.table.reloadData()
            let total = res.entries.reduce(0) { $0 + $1.bytes }
            self.status.stringValue = "Zusammen \(self.format(total))" + (res.unreadable > 0 ? " · \(res.unreadable) Ordner nicht lesbar" : "")
        }
    }
    @objc private func up() { if root.path != "/" { root = root.deletingLastPathComponent(); scan() } }
    @objc private func open() {
        let r = table.clickedRow
        guard r >= 0, r < rows.count else { return }
        if rows[r].isDir { root = rows[r].url; mode.selectedSegment = 0; scan() } else { show(rows[r]) }
    }
    private func show(_ e: EnSizeEntry) {
        let p = c.panes[c.source]
        p.go(e.url.deletingLastPathComponent()); p.select(e.url); c.window.makeKeyAndOrderFront(nil)
    }
    @objc private func reveal() { if let r = table.selectedRowIndexes.first, r < rows.count { show(rows[r]) } }
    @objc private func trash() {
        let list = table.selectedRowIndexes.filter { $0 < rows.count }.map { rows[$0] }
        guard !list.isEmpty, !busy else { return }
        guard !c.busy else { status.stringValue = "Erst die laufende Aktion abwarten"; return }
        guard !EnArchive.contains(root) else { status.stringValue = "Archive sind nur lesbar"; return }
        guard confirm("\(list.count == 1 ? "„\(list[0].url.lastPathComponent)“" : "\(list.count) Objekte") in den Papierkorb?", "Zusammen \(format(list.reduce(0) { $0 + $1.bytes }))", "In den Papierkorb") else { return }
        let r = EnOps.trash(list.map { $0.url })
        c.record(r.done, "\(r.done.count) Objekte in den Papierkorb gelegt"); c.refreshAll()
        scan()
        if !r.errors.isEmpty { status.stringValue = r.errors.joined(separator: " · ") }
    }
    override func numberOfRows(in t: NSTableView) -> Int { rows.count }
    override func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let e = rows[row]
        switch col!.identifier.rawValue {
        case "name": return cell((e.isDir ? "📁 " : "") + (mode.selectedSegment == 0 ? e.url.lastPathComponent : String(e.url.path.dropFirst(root.path.count + 1))))
        case "size": return cell(format(e.bytes))
        default:
            let total = max(1, entries.reduce(0) { $0 + $1.bytes }), share = Double(e.bytes) / Double(total)
            return cell(String(repeating: "▇", count: Int((share * 14).rounded())) + String(format: " %.0f %%", share * 100), .controlAccentColor)
        }
    }
}

// MARK: - Kurzbefehle

final class EnShortcutWindow: EnToolWindow {
    private var names: [String] = []

    static func list() -> [String] {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts"); p.arguments = ["list"]
        let o = Pipe(); p.standardOutput = o; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return [] }
        let text = String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self); p.waitUntilExit()
        return text.split(separator: "\n").map(String.init).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    init(_ c: EnController) {
        super.init(c, title: "Kurzbefehle", columns: [("name", "Kurzbefehl", 760)])
        controls.addArrangedSubview(label("Markierte Dateien im Quell-Lister werden an den Kurzbefehl übergeben."))
        footer.addArrangedSubview(button("Als Knopf in die Leiste", #selector(add))); footer.addArrangedSubview(button("Ausführen", #selector(run)))
        table.target = self; table.doubleAction = #selector(run)
        status.stringValue = "Lese Kurzbefehle …"
        background({ _ in EnShortcutWindow.list() }) { [weak self] r in
            self?.names = r; self?.table.reloadData(); self?.status.stringValue = r.isEmpty ? "Keine Kurzbefehle gefunden" : "\(r.count) Kurzbefehle"
        }
    }
    private var chosen: String? { let r = table.selectedRow; return r >= 0 && r < names.count ? names[r] : nil }
    private func command(_ n: String) -> String? { n.contains("\"") ? nil : "Shortcut NAME=\"\(n)\"" }
    @objc private func run() {
        guard let n = chosen else { return }
        guard let cmd = command(n) else { status.stringValue = "Name mit Anführungszeichen bitte umbenennen"; return }
        c.run(cmd); status.stringValue = "Gestartet: \(n)"
    }
    @objc private func add() {
        guard let n = chosen, let cmd = command(n) else { return }
        c.settings.buttons.append(EnButton(n, cmd, "wand.and.stars")); c.save(); c.apply()
        status.stringValue = "Knopf „\(n)“ hinzugefügt"
    }
    override func numberOfRows(in t: NSTableView) -> Int { names.count }
    override func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? { cell(names[row]) }
}
