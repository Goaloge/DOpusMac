import AppKit

/// Gemeinsames Gerüst der Werkzeugfenster: Bedienzeile, Tabelle, Statuszeile.
class EnToolWindow: NSObject, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate {
    unowned let c: EnController
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 520), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    let table = NSTableView(), controls = NSStackView(), status = NSTextField(labelWithString: ""), footer = NSStackView()
    private var generation = 0
    private let lock = NSLock()

    init(_ c: EnController, title: String, columns: [(String, String, CGFloat)]) {
        self.c = c
        super.init()
        window.title = title; window.isReleasedWhenClosed = false; window.delegate = self; window.contentMinSize = NSSize(width: 640, height: 320)
        for (id, name, w) in columns { let col = NSTableColumn(identifier: .init(id)); col.title = name; col.width = w; table.addTableColumn(col) }
        table.dataSource = self; table.delegate = self; table.allowsMultipleSelection = true; table.usesAlternatingRowBackgroundColors = true
        let sc = NSScrollView(); sc.documentView = table; sc.hasVerticalScroller = true; sc.hasHorizontalScroller = true; sc.borderType = .bezelBorder
        controls.orientation = .vertical; controls.alignment = .leading
        status.lineBreakMode = .byTruncatingTail
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        footer.addArrangedSubview(status); footer.addArrangedSubview(NSView())
        let v = NSStackView(views: [controls, sc, footer]); v.orientation = .vertical; v.alignment = .leading; v.distribution = .fill
        v.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10); v.translatesAutoresizingMaskIntoConstraints = false
        sc.setContentHuggingPriority(.init(1), for: .vertical)
        let content = NSView(); content.addSubview(v); window.contentView = content
        NSLayoutConstraint.activate([v.topAnchor.constraint(equalTo: content.topAnchor), v.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: content.leadingAnchor), v.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            sc.widthAnchor.constraint(equalTo: v.widthAnchor, constant: -20), footer.widthAnchor.constraint(equalTo: v.widthAnchor, constant: -20)])
        window.center()
    }
    func show() { window.makeKeyAndOrderFront(nil) }
    func windowWillClose(_ n: Notification) { _ = next() }       // laufende Suche abbrechen

    func button(_ t: String, _ a: Selector) -> NSButton { NSButton(title: t, target: self, action: a) }
    func label(_ t: String) -> NSTextField { NSTextField(labelWithString: t) }
    func current() -> Int { lock.lock(); defer { lock.unlock() }; return generation }
    func next() -> Int { lock.lock(); defer { lock.unlock() }; generation += 1; return generation }
    /// Arbeit im Hintergrund; das Ergebnis kommt nur an, wenn nichts Neueres gestartet wurde.
    func background<T>(_ work: @escaping (@escaping () -> Bool) -> T, _ done: @escaping (T) -> Void) {
        let g = next()
        DispatchQueue.global(qos: .userInitiated).async {
            let r = work { self.current() != g }
            DispatchQueue.main.async { if self.current() == g { done(r) } }
        }
    }
    func confirm(_ text: String, _ info: String, _ ok: String) -> Bool {
        let a = NSAlert(); a.messageText = text; a.informativeText = info; a.addCancel(); a.addButton(withTitle: ok)
        return a.runModal() == .alertSecondButtonReturn
    }
    func cell(_ text: String, _ color: NSColor = .labelColor) -> NSView {
        let l = NSTextField(labelWithString: text); l.textColor = color; l.lineBreakMode = .byTruncatingMiddle; l.toolTip = text; return l
    }
    func numberOfRows(in t: NSTableView) -> Int { 0 }
    func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? { nil }
}

final class EnRenameWindow: EnToolWindow, NSTextFieldDelegate {
    private let files: [URL]
    private var items: [EnRenameItem] = []
    private let find = NSTextField(), repl = NSTextField(), template = NSTextField(string: "{name}"), start = NSTextField(string: "1"), digits = NSTextField(string: "2")
    private let regex = NSButton(checkboxWithTitle: "Regulärer Ausdruck", target: nil, action: nil)
    private let letters = NSPopUpButton()
    private var apply: NSButton!
    private var shots: [URL: EnShot] = [:]      // jede Datei nur einmal lesen, die Vorschau läuft bei jedem Tastendruck

    init(_ c: EnController, files: [URL]) {
        self.files = files.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        super.init(c, title: "Mehrfach-Umbenennen", columns: [("old", "Bisher", 300), ("new", "Neu", 300), ("note", "Hinweis", 140)])
        for f in [find, repl, template] { f.delegate = self; f.widthAnchor.constraint(equalToConstant: 200).isActive = true }
        for f in [start, digits] { f.delegate = self; f.widthAnchor.constraint(equalToConstant: 50).isActive = true }
        regex.target = self; regex.action = #selector(refresh)
        letters.addItems(withTitles: ["Schreibweise unverändert", "klein", "GROSS"]); letters.target = self; letters.action = #selector(refresh)
        controls.addArrangedSubview(NSStackView(views: [label("Suchen"), find, label("Ersetzen"), repl, regex]))
        controls.addArrangedSubview(NSStackView(views: [label("Muster"), template, label("Zähler ab"), start, label("Stellen"), digits, letters]))
        controls.addArrangedSubview(label("Platzhalter: {name} bisheriger Name, {n} Zähler, {date} Änderungsdatum. Die Endung bleibt erhalten."))
        controls.addArrangedSubview(label("Aus Fotos und Videos: {taken} Aufnahmedatum, {time} Uhrzeit, {camera} Kamera."))
        apply = button("Umbenennen", #selector(run)); footer.addArrangedSubview(apply)
        refresh()
    }
    func controlTextDidChange(_ n: Notification) { refresh() }
    @objc private func refresh() {
        let rule = EnRenameRule(find: find.stringValue, replace: repl.stringValue, regex: regex.state == .on, template: template.stringValue,
                                start: Int(start.stringValue) ?? 1, digits: Int(digits.stringValue) ?? 2, letterCase: letters.indexOfSelectedItem)
        items = EnRename.preview(files, rule) { u in
            if let s = self.shots[u] { return s }
            let s = EnShot.read(u); self.shots[u] = s; return s
        }
        table.reloadData()
        let bad = items.filter { $0.problem != nil }.count, n = items.filter { $0.changed }.count
        status.stringValue = bad > 0 ? "\(bad) Probleme – erst beheben (siehe Hinweis)" : "\(n) von \(items.count) werden umbenannt"
        apply.isEnabled = bad == 0 && n > 0
    }
    override func numberOfRows(in t: NSTableView) -> Int { items.count }
    override func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let i = items[row]
        switch col!.identifier.rawValue {
        case "old": return cell(i.url.lastPathComponent)
        case "new": return cell(i.newName, i.problem != nil ? .systemRed : (i.changed ? .labelColor : .secondaryLabelColor))
        default: return cell(i.problem ?? "", .systemRed)
        }
    }
    @objc private func run() {
        guard !c.busy else { status.stringValue = "Erst die laufende Aktion abwarten"; return }
        refresh()                      // Stand auf der Platte kann sich geändert haben
        guard apply.isEnabled else { return }
        let r = EnRename.apply(items)
        c.record(r.done, "\(r.done.count / 2) Objekte umbenannt")
        if r.errors.isEmpty { window.close() } else { status.stringValue = r.errors.joined(separator: " · ") }
    }
}

final class EnSyncWindow: EnToolWindow {
    private let source: URL, dest: URL
    private var items: [EnSyncItem] = [], mode = EnSyncMode.update
    private let modes = NSPopUpButton()
    private let content = NSButton(checkboxWithTitle: "Inhalt vergleichen (langsamer)", target: nil, action: nil)
    private var go: NSButton!, stop: NSButton!
    private var compares: [EnCompareWindow] = []

    init(_ c: EnController, source: URL, dest: URL) {
        self.source = source; self.dest = dest
        super.init(c, title: "Ordner synchronisieren", columns: [("path", "Datei", 440), ("action", "Aktion", 190), ("why", "Grund", 160)])
        modes.addItems(withTitles: ["Neue und neuere ins Ziel kopieren", "Beide Richtungen (neuere gewinnt)", "Ziel spiegeln (Überzähliges in den Papierkorb)"])
        controls.addArrangedSubview(label("Quelle: \(source.path)")); controls.addArrangedSubview(label("Ziel:     \(dest.path)"))
        controls.addArrangedSubview(NSStackView(views: [modes, content, button("Vergleichen", #selector(compare))]))
        modes.target = self; modes.action = #selector(compare); content.target = self; content.action = #selector(compare)
        stop = button("Abbrechen", #selector(cancel)); go = button("Ausführen", #selector(run))
        footer.addArrangedSubview(button("Markierte auslassen", #selector(skip))); footer.addArrangedSubview(stop); footer.addArrangedSubview(go)
        stop.isEnabled = false
        table.target = self; table.doubleAction = #selector(sideBySide)
        controls.addArrangedSubview(label("Doppelklick auf einen Eintrag stellt beide Fassungen gegenüber."))
        compare()
    }
    @objc private func compare() {
        guard !c.busy else { return }
        items = []; table.reloadData(); go.isEnabled = false; status.stringValue = "Vergleiche …"
        let m = EnSyncMode(rawValue: modes.indexOfSelectedItem)!, deep = content.state == .on, hidden = c.settings.showHidden, a = source, b = dest
        background({ stop in EnSync.compare(a, b, mode: m, content: deep, hidden: hidden, cancelled: stop) }) { [self] r in
            guard let r = r else { status.stringValue = "Nicht vergleichbar: Ordner liegen ineinander oder sind nicht vollständig lesbar"; return }
            items = r; mode = m; table.reloadData(); summary()
        }
    }
    private func summary() {
        let n = items.filter { $0.action != .conflict }.count
        status.stringValue = items.isEmpty ? "Nichts zu tun" : "\(n) Aktionen, \(items.count - n) Konflikte"
        go.isEnabled = n > 0
    }
    @objc private func sideBySide() {
        let row = table.clickedRow >= 0 ? table.clickedRow : table.selectedRow
        guard row >= 0 && row < items.count else { return }
        let path = items[row].path
        let w = EnCompareWindow(source: source.appendingPathComponent(path), dest: dest.appendingPathComponent(path), name: path)
        compares.removeAll { !$0.window.isVisible }; compares.append(w); w.window.makeKeyAndOrderFront(nil)
    }
    @objc private func skip() {
        for i in table.selectedRowIndexes.reversed() where i < items.count { items.remove(at: i) }
        table.reloadData(); summary()
    }
    @objc private func cancel() { _ = next(); c.cancelFlag = true }
    @objc private func run() {
        guard !c.busy, go.isEnabled else { return }
        let trash = items.filter { $0.action == .trash }.count, copy = items.filter { $0.action == .toDest || $0.action == .toSource }.count
        guard confirm("Synchronisieren ausführen?", "\(copy) kopieren, \(trash) in den Papierkorb. Ersetzte Dateien landen im Papierkorb.", "Ausführen") else { return }
        let list = items, a = source, b = dest, g = next()
        go.isEnabled = false; stop.isEnabled = true; c.begin()
        EnOps.queue.async { [self] in
            let r = EnSync.run(list, a, b, progress: { i, p in DispatchQueue.main.async { self.status.stringValue = "\(i + 1)/\(list.count)  \(p)" } },
                               cancelled: { self.current() != g || self.c.cancelFlag })
            DispatchQueue.main.async { [self] in
                c.end(); stop.isEnabled = false
                c.record([], "Synchronisiert: \(r.done.count) Aktionen" + (r.errors.isEmpty ? "" : ", \(r.errors.count) Fehler"))
                items = []; table.reloadData()
                status.stringValue = r.errors.isEmpty ? "Fertig: \(r.done.count) Aktionen" : "Fehler: " + r.errors.prefix(3).joined(separator: " · ")
            }
        }
    }
    override func numberOfRows(in t: NSTableView) -> Int { items.count }
    override func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let i = items[row]
        switch col!.identifier.rawValue {
        case "path": return cell(i.path)
        case "action": return cell(i.action.rawValue, i.action == .trash || i.action == .conflict ? .systemRed : .labelColor)
        default: return cell(i.reason, .secondaryLabelColor)
        }
    }
}

final class EnDuplicateWindow: EnToolWindow {
    private let roots: [URL]
    private var groups: [[URL]] = [], rows: [(group: Int, url: URL)] = [], marked = Set<URL>()
    private var trashButton: NSButton!

    init(_ c: EnController, roots: [URL]) {
        self.roots = roots
        super.init(c, title: "Duplikate finden", columns: [("mark", "Löschen", 56), ("group", "Gruppe", 56), ("name", "Name", 200), ("dir", "Ordner", 320), ("size", "Größe", 80)])
        for r in roots { controls.addArrangedSubview(label("Suche in: \(r.path)")) }
        controls.addArrangedSubview(NSStackView(views: [button("Neu suchen", #selector(search)), button("Je Gruppe alle außer der ersten markieren", #selector(markExtras)), button("Nichts markieren", #selector(markNone))]))
        trashButton = button("Markierte in den Papierkorb", #selector(trash)); footer.addArrangedSubview(trashButton)
        search()
    }
    @objc private func search() {
        show([]); status.stringValue = "Suche Duplikate …"; trashButton.isEnabled = false
        let r = roots, hidden = c.settings.showHidden
        background({ stop in EnDuplicates.find(r, hidden: hidden, cancelled: stop) }) { [self] g in
            show(g)
            status.stringValue = g.isEmpty ? "Keine Duplikate gefunden" : "\(g.count) Gruppen, \(rows.count) Dateien"
        }
    }
    private func show(_ g: [[URL]]) {
        groups = g; marked = []; rows = g.enumerated().flatMap { i, files in files.map { (i, $0) } }
        trashButton.isEnabled = false; table.reloadData()
    }
    private func changed() { trashButton.isEnabled = !marked.isEmpty; status.stringValue = "\(marked.count) markiert"; table.reloadData() }
    @objc private func markExtras() { marked = Set(groups.flatMap { $0.dropFirst() }); changed() }
    @objc private func markNone() { marked = []; changed() }
    @objc private func toggle(_ b: NSButton) {
        guard b.tag < rows.count else { return }
        let u = rows[b.tag].url
        if b.state == .on { marked.insert(u) } else { marked.remove(u) }
        changed()
    }
    @objc private func trash() {
        guard !c.busy else { status.stringValue = "Erst die laufende Aktion abwarten"; return }
        guard let doomed = EnDuplicates.safeToTrash(groups, marked: marked) else {
            status.stringValue = "Abgebrochen: aus jeder Gruppe muss eine unveränderte Datei übrig bleiben"; return
        }
        guard confirm("\(doomed.count) Dateien in den Papierkorb legen?", "Aus jeder Gruppe bleibt mindestens eine erhalten.", "In den Papierkorb") else { return }
        let r = EnOps.trash(doomed)
        c.record(r.done, "\(r.done.count) Duplikate in den Papierkorb gelegt")
        let gone = Set(r.done.map { $0.from })
        show(groups.map { $0.filter { !gone.contains($0) } }.filter { $0.count > 1 })
        status.stringValue = r.errors.isEmpty ? "\(r.done.count) in den Papierkorb gelegt" : r.errors.joined(separator: " · ")
    }
    override func numberOfRows(in t: NSTableView) -> Int { rows.count }
    override func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let (g, u) = rows[row]
        switch col!.identifier.rawValue {
        case "mark":
            let b = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggle(_:))); b.tag = row; b.state = marked.contains(u) ? .on : .off
            b.setAccessibilityLabel("Löschen: \(u.lastPathComponent)"); return b
        case "group": return cell("\(g + 1)", .secondaryLabelColor)
        case "name": return cell(u.lastPathComponent)
        case "dir": return cell(u.deletingLastPathComponent().path)
        default: return cell(ByteCountFormatter.string(fromByteCount: Int64((try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0), countStyle: .file))
        }
    }
}
