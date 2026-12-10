import AppKit

/// Der Datei-Stack: gesammelte Dateien aus beliebigen Orten. Gemerkt werden nur die Pfade, die Dateien bleiben wo sie sind.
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

/// Zeichen wie auf dem Sammelpunkt-Schild: vier Pfeile zur Mitte, dort ein Dateistapel.
enum EnStackIcon {
    static func image(_ size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { r in
            let s = r.width / 100
            NSColor(calibratedRed: 0.0, green: 0.55, blue: 0.27, alpha: 1).setFill()
            NSBezierPath(roundedRect: r, xRadius: 14 * s, yRadius: 14 * s).fill()
            NSColor.white.setFill()
            for (sx, sy) in [(1.0, 1.0), (-1, 1), (-1, -1), (1, -1)] as [(CGFloat, CGFloat)] {
                // Pfeil von der Ecke zur Mitte, für die vier Ecken gespiegelt
                let p = NSBezierPath()
                // Spitze zur Mitte (unten links gezeichnet, für die anderen Ecken gespiegelt)
                let points: [(CGFloat, CGFloat)] = [(36, 36), (36, 15), (29, 22), (16, 9), (9, 16), (22, 29), (15, 36)]
                for (i, q) in points.enumerated() {
                    let pt = NSPoint(x: (50 + sx * (q.0 - 50)) * s, y: (50 + sy * (q.1 - 50)) * s)
                    if i == 0 { p.move(to: pt) } else { p.line(to: pt) }
                }
                p.close(); p.fill()
            }
            for k in [2, 1, 0] as [CGFloat] {
                let page = NSBezierPath(roundedRect: NSRect(x: (39 + k * 3) * s, y: (36 + k * 3) * s, width: 16 * s, height: 22 * s), xRadius: 2 * s, yRadius: 2 * s)
                NSColor.white.setFill(); page.fill()
                NSColor(calibratedRed: 0.0, green: 0.55, blue: 0.27, alpha: 1).setStroke(); page.lineWidth = 2 * s; page.stroke()
            }
            return true
        }
    }
}

/// Gestrichelter Rahmen der leeren Ablagefläche.
private final class EnStackDropArea: NSStackView {
    override func draw(_ dirty: NSRect) {
        let p = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 12, yRadius: 12)
        p.lineWidth = 2; p.setLineDash([8, 5], count: 2, phase: 0)
        NSColor.tertiaryLabelColor.setStroke(); p.stroke()
    }
}

/// Der Datei-Stack: großes Feld rechts im Fenster, Ziel für Drag and Drop.
final class EnStackView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    unowned var owner: EnController!
    private let table = NSTableView(), count = NSTextField(labelWithString: "")
    private let empty = EnStackDropArea()
    private let handle = EnStackHandle(labelWithString: "⠿  Ganzen Stapel ziehen")
    private var buttons: [NSButton] = []
    private(set) var width: NSLayoutConstraint!

    func setUp(_ c: EnController) {
        owner = c; wantsLayer = true
        let col = NSTableColumn(identifier: .init("name")); col.width = 290; table.addTableColumn(col); table.headerView = nil
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.dataSource = self; table.delegate = self; table.allowsMultipleSelection = true; table.rowHeight = 40
        table.setDraggingSourceOperationMask([.copy, .move], forLocal: true); table.setDraggingSourceOperationMask([.copy, .move], forLocal: false)
        // Das ganze Feld nimmt an, nicht nur die Liste
        table.registerForDraggedTypes([.fileURL]); registerForDraggedTypes([.fileURL])
        let sc = NSScrollView(); sc.documentView = table; sc.hasVerticalScroller = true; sc.autohidesScrollers = true; sc.borderType = .bezelBorder

        let icon = NSImageView(image: EnStackIcon.image(44))
        let title = NSTextField(labelWithString: "Datei-Stack"); title.font = .boldSystemFont(ofSize: 18)
        count.font = .systemFont(ofSize: 11); count.textColor = .secondaryLabelColor
        let names = NSStackView(views: [title, count]); names.orientation = .vertical; names.alignment = .leading; names.spacing = 0
        let head = NSStackView(views: [icon, names, NSView()]); head.spacing = 10

        let big = NSImageView(image: EnStackIcon.image(128))
        let hint = NSTextField(wrappingLabelWithString: "Dateien und Ordner\nhierher ziehen"); hint.alignment = .center
        hint.font = .systemFont(ofSize: 15); hint.textColor = .secondaryLabelColor
        // Bildfelder sind selbst Ziehziele und würden das Ablegen abfangen
        icon.unregisterDraggedTypes(); big.unregisterDraggedTypes()
        empty.orientation = .vertical; empty.alignment = .centerX; empty.spacing = 16; empty.setViews([big, hint], in: .center)

        handle.urls = { [weak self] in self?.chosen ?? [] }
        handle.toolTip = "Auf einen Ordner ziehen verschiebt, mit Wahltaste kopiert"
        handle.font = .boldSystemFont(ofSize: 13); handle.alignment = .center
        func b(_ t: String, _ a: Selector) -> NSButton { let b = NSButton(title: t, target: self, action: a); b.bezelStyle = .rounded; buttons.append(b); return b }
        let actions = NSStackView(views: [b("Verschieben nach …", #selector(moveTo)), b("Kopieren nach …", #selector(copyTo)),
                                          b("Ins Ziel verschieben", #selector(moveDest)), b("Herausnehmen", #selector(removeSelected)), b("Leeren", #selector(clear))])
        actions.orientation = .vertical; actions.spacing = 4

        for v in [head, sc, empty, handle, actions] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        width = widthAnchor.constraint(equalToConstant: 320)
        var rules: [NSLayoutConstraint] = [width,
            head.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            sc.topAnchor.constraint(equalTo: head.bottomAnchor, constant: 10), sc.bottomAnchor.constraint(equalTo: handle.topAnchor, constant: -10),
            empty.topAnchor.constraint(equalTo: sc.topAnchor), empty.bottomAnchor.constraint(equalTo: sc.bottomAnchor),
            empty.leadingAnchor.constraint(equalTo: sc.leadingAnchor), empty.trailingAnchor.constraint(equalTo: sc.trailingAnchor),
            handle.bottomAnchor.constraint(equalTo: actions.topAnchor, constant: -10), actions.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)]
        for v in [head, sc, handle, actions] as [NSView] {
            rules += [v.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10), v.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10)]
        }
        rules += buttons.map { $0.widthAnchor.constraint(equalTo: actions.widthAnchor) }
        NSLayoutConstraint.activate(rules)
        update()
    }
    func update() {
        table.reloadData()
        let n = EnStack.items.count
        count.stringValue = n == 0 ? "Sammelpunkt für deine Dateien" : "\(n) \(n == 1 ? "Objekt" : "Objekte") gesammelt"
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
        let u = EnStack.items[row], there = FileManager.default.fileExists(atPath: u.path)
        let icon = NSImageView(image: NSWorkspace.shared.icon(forFile: u.path))
        icon.unregisterDraggedTypes()
        icon.widthAnchor.constraint(equalToConstant: 30).isActive = true; icon.heightAnchor.constraint(equalToConstant: 30).isActive = true
        let name = NSTextField(labelWithString: u.lastPathComponent), dir = NSTextField(labelWithString: (u.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
        dir.font = .systemFont(ofSize: 10); dir.textColor = .secondaryLabelColor
        if !there { name.textColor = .systemRed }
        for l in [name, dir] { l.lineBreakMode = .byTruncatingMiddle; l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal) }
        let text = NSStackView(views: [name, dir]); text.orientation = .vertical; text.alignment = .leading; text.spacing = 0
        let row = NSStackView(views: [icon, text]); row.spacing = 8; row.toolTip = u.path
        return row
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

    // Ablegen auf Kopf, leere Fläche oder Rand
    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        if info.draggingSource as? NSTableView === table || info.draggingSource is EnStackHandle { return [] }
        return info.draggingSourceOperationMask.contains(.copy) ? .copy : .generic
    }
    override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation { draggingEntered(info) }
    override func performDragOperation(_ info: NSDraggingInfo) -> Bool { tableView(table, acceptDrop: info, row: -1, dropOperation: .on) }
}
