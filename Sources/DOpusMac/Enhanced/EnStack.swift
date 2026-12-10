import AppKit

/// Die Ablage: gesammelte Dateien aus beliebigen Orten. Gemerkt werden nur die Pfade, die Dateien bleiben wo sie sind.
enum EnStack {
    static var file: URL { EnStore.dir.appendingPathComponent("ablage.json") }
    private(set) static var items: [URL] = load()

    private static func load() -> [URL] {
        guard let d = try? Data(contentsOf: file), let p = try? JSONDecoder().decode([String].self, from: d) else { return [] }
        return p.map { URL(fileURLWithPath: $0) }
    }
    private static func save() {
        try? FileManager.default.createDirectory(at: EnStore.dir, withIntermediateDirectories: true)
        try? JSONEncoder().encode(items.map { $0.path }).write(to: file, options: .atomic)
    }
    /// Gibt zurück, wie viele neu dazugekommen sind. Dateien in entpackten Archiven bleiben draußen, die gibt es später nicht mehr.
    @discardableResult static func add(_ urls: [URL]) -> Int {
        var n = 0
        for u in urls where u.isFileURL && !EnArchive.contains(u) {
            let s = URL(fileURLWithPath: u.standardizedFileURL.path)
            if !items.contains(where: { $0.path == s.path }) && FileManager.default.fileExists(atPath: s.path) { items.append(s); n += 1 }
        }
        if n > 0 { save() }
        return n
    }
    static func remove(_ urls: [URL]) { let gone = Set(urls.map { $0.path }); items.removeAll { gone.contains($0.path) }; save() }
    static func clear() { items = []; save() }
    /// Verschwundenes entfernen – aber nur, wenn der Ordner noch da ist (ein ausgehängtes Laufwerk leert die Ablage nicht).
    static func prune() {
        let fm = FileManager.default, before = items.count
        items.removeAll { u in
            if (try? fm.attributesOfItem(atPath: u.path)) != nil { return false }
            return fm.fileExists(atPath: u.deletingLastPathComponent().path)
        }
        if items.count != before { save() }
    }
    /// Was in einem gesammelten Ordner liegt, nicht noch einmal einzeln anfassen.
    static func topLevel(_ urls: [URL]) -> [URL] { urls.filter { u in !urls.contains { u.path.hasPrefix($0.path + "/") } } }
    static func reload() { prune(); EnController.all.forEach { $0.stack.update() } }
}

/// Griff, an dem man den ganzen Stapel (oder die Markierten) herauszieht.
final class EnStackHandle: NSTextField, NSDraggingSource {
    var urls: () -> [URL] = { [] }
    override func mouseDown(with e: NSEvent) {}
    override func mouseDragged(with e: NSEvent) {
        let list = urls()
        guard !list.isEmpty else { return }
        let p = convert(e.locationInWindow, from: nil)
        let drag = list.enumerated().map { i, u -> NSDraggingItem in
            let d = NSDraggingItem(pasteboardWriter: u as NSURL), icon = NSWorkspace.shared.icon(forFile: u.path)
            d.setDraggingFrame(NSRect(x: p.x + CGFloat(min(i, 6)) * 4, y: p.y - 16 - CGFloat(min(i, 6)) * 4, width: 32, height: 32), contents: icon)
            return d
        }
        beginDraggingSession(with: drag, event: e, source: self)
    }
    func draggingSession(_ s: NSDraggingSession, sourceOperationMaskFor c: NSDraggingContext) -> NSDragOperation { [.move, .copy] }
    func draggingSession(_ s: NSDraggingSession, endedAt p: NSPoint, operation: NSDragOperation) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { EnStack.reload() }
    }
}

/// Das Ablage-Feld im Fenster: Ziel für Drag and Drop, darunter die gesammelten Dateien.
final class EnStackView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    unowned var owner: EnController!
    private let table = NSTableView(), title = NSTextField(labelWithString: ""), empty = NSTextField(labelWithString: "Dateien und Ordner hierher ziehen")
    private let handle = EnStackHandle(labelWithString: "⠿ Stapel ziehen")
    private var buttons: [NSButton] = []

    func setUp(_ c: EnController) {
        owner = c; wantsLayer = true
        for (id, name, w) in [("name", "Name", 260.0), ("dir", "Liegt in", 600)] {
            let col = NSTableColumn(identifier: .init(id)); col.title = name; col.width = w; table.addTableColumn(col)
        }
        table.dataSource = self; table.delegate = self; table.allowsMultipleSelection = true; table.rowHeight = 18
        table.registerForDraggedTypes([.fileURL]); table.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
        table.setDraggingSourceOperationMask([.copy, .move], forLocal: false)
        let sc = NSScrollView(); sc.documentView = table; sc.hasVerticalScroller = true; sc.borderType = .bezelBorder
        func b(_ t: String, _ a: Selector) -> NSButton { let b = NSButton(title: t, target: self, action: a); b.controlSize = .small; b.bezelStyle = .rounded; buttons.append(b); return b }
        handle.urls = { [weak self] in self?.chosen ?? [] }
        handle.toolTip = "Auf einen Ordner ziehen verschiebt, mit Wahltaste kopiert"
        let head = NSStackView(views: [title, handle, NSView(), b("Verschieben nach …", #selector(moveTo)), b("Kopieren nach …", #selector(copyTo)),
                                       b("Ins Ziel verschieben", #selector(moveDest)), b("Herausnehmen", #selector(removeSelected)), b("Leeren", #selector(clear))])
        title.font = .boldSystemFont(ofSize: 12); empty.textColor = .secondaryLabelColor
        for v in [head, sc, empty] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        NSLayoutConstraint.activate([
            head.topAnchor.constraint(equalTo: topAnchor, constant: 4), head.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8), head.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            sc.topAnchor.constraint(equalTo: head.bottomAnchor, constant: 4), sc.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            sc.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8), sc.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            empty.centerXAnchor.constraint(equalTo: sc.centerXAnchor), empty.centerYAnchor.constraint(equalTo: sc.centerYAnchor, constant: 8),
            heightAnchor.constraint(equalToConstant: 130)])
        update()
    }
    func update() {
        table.reloadData()
        let n = EnStack.items.count
        title.stringValue = n == 0 ? "Ablage" : "Ablage: \(n) \(n == 1 ? "Objekt" : "Objekte")"
        empty.isHidden = n > 0; handle.isHidden = n == 0; buttons.forEach { $0.isEnabled = n > 0 }
    }
    /// Die Markierten, ohne Markierung alles.
    private var chosen: [URL] {
        let sel = table.selectedRowIndexes.filter { $0 < EnStack.items.count }.map { EnStack.items[$0] }
        return sel.isEmpty ? EnStack.items : sel
    }
    private func send(to dir: URL, move: Bool) {
        EnStack.prune()
        // Was schon dort liegt, bleibt liegen
        let list = EnStack.topLevel(chosen).filter { $0.deletingLastPathComponent().standardizedFileURL.path != dir.standardizedFileURL.path
            && FileManager.default.fileExists(atPath: $0.path) }
        guard !list.isEmpty else { owner.message("Nichts zu übertragen: alles liegt schon dort oder ist nicht erreichbar"); return }
        owner.transfer(list, to: dir, move: move)
    }
    private func pick(_ prompt: String) -> URL? {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true; p.prompt = prompt
        p.directoryURL = owner.panes[owner.source].url
        return p.runModal() == .OK ? p.url : nil
    }
    @objc private func moveTo() { if let d = pick("Hierher verschieben") { send(to: d, move: true) } }
    @objc private func copyTo() { if let d = pick("Hierher kopieren") { send(to: d, move: false) } }
    @objc private func moveDest() { send(to: owner.dest.url, move: true) }
    @objc private func removeSelected() { EnStack.remove(chosen); EnStack.reload() }
    @objc private func clear() { EnStack.clear(); EnStack.reload() }

    func numberOfRows(in t: NSTableView) -> Int { EnStack.items.count }
    func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let u = EnStack.items[row], isName = col!.identifier.rawValue == "name"
        let l = NSTextField(labelWithString: isName ? u.lastPathComponent : (u.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
        l.lineBreakMode = .byTruncatingMiddle; l.toolTip = u.path
        if !FileManager.default.fileExists(atPath: u.path) { l.textColor = .systemRed } else if !isName { l.textColor = .secondaryLabelColor }
        return l
    }
    func tableView(_ t: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? { EnStack.items[row] as NSURL }
    func tableView(_ t: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation op: NSTableView.DropOperation) -> NSDragOperation {
        if info.draggingSource as? NSTableView === t || info.draggingSource is EnStackHandle { return [] }
        t.setDropRow(-1, dropOperation: .on)
        return info.draggingSourceOperationMask.contains(.copy) ? .copy : .generic
    }
    func tableView(_ t: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation op: NSTableView.DropOperation) -> Bool {
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        let n = EnStack.add(urls); EnStack.reload()
        return n > 0
    }
    func tableView(_ t: NSTableView, draggingSession s: NSDraggingSession, endedAt p: NSPoint, operation: NSDragOperation) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { EnStack.reload() }
    }
}
