import AppKit

struct EnItem {
    let url: URL
    let name: String
    let isDir: Bool
    var size: Int
    let date: Date
    let kind: String
    var label = 0
}

/// Tabelle und Symbolansicht melden Tasten und Klicks an ihren Lister.
final class EnTable: NSTableView {
    var onKey: ((NSEvent) -> Bool)?
    var onFocus: (() -> Void)?
    override func keyDown(with e: NSEvent) { if onKey?(e) != true { super.keyDown(with: e) } }
    override func becomeFirstResponder() -> Bool { onFocus?(); return super.becomeFirstResponder() }
}
final class EnGrid: NSCollectionView {
    var onKey: ((NSEvent) -> Bool)?
    var onFocus: (() -> Void)?
    var onDouble: (() -> Void)?
    override func keyDown(with e: NSEvent) { if onKey?(e) != true { super.keyDown(with: e) } }
    override func becomeFirstResponder() -> Bool { onFocus?(); return super.becomeFirstResponder() }
    override func mouseDown(with e: NSEvent) { window?.makeFirstResponder(self); super.mouseDown(with: e); if e.clickCount == 2 { onDouble?() } }
}
final class EnCell: NSCollectionViewItem {
    var thumbKey = ""
    private var side: [NSLayoutConstraint] = []
    var imageSize: CGFloat = 48 { didSet { side.forEach { $0.constant = imageSize } } }
    override func loadView() {
        let v = NSView(); v.wantsLayer = true; v.layer?.cornerRadius = 6
        let i = NSImageView(); let t = NSTextField(labelWithString: "")
        i.imageScaling = .scaleProportionallyUpOrDown; t.alignment = .center; t.lineBreakMode = .byTruncatingMiddle
        for s in [i, t] as [NSView] { s.translatesAutoresizingMaskIntoConstraints = false; v.addSubview(s) }
        side = [i.widthAnchor.constraint(equalToConstant: imageSize), i.heightAnchor.constraint(equalToConstant: imageSize)]
        NSLayoutConstraint.activate(side + [i.topAnchor.constraint(equalTo: v.topAnchor, constant: 4), i.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            t.topAnchor.constraint(equalTo: i.bottomAnchor, constant: 3), t.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 2),
            t.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -2)])
        view = v; imageView = i; textField = t
    }
    var selColor = NSColor.selectedContentBackgroundColor
    override var isSelected: Bool { didSet { view.layer?.backgroundColor = isSelected ? selColor.cgColor : nil } }
}

final class EnPane: NSView, NSMenuDelegate, NSTableViewDataSource, NSTableViewDelegate, NSCollectionViewDataSource, NSCollectionViewDelegate, NSSearchFieldDelegate {
    weak var owner: EnController?
    let side: Int
    var tabs: [URL]
    var tab = 0
    var back: [URL] = [], forward: [URL] = []
    var all: [EnItem] = [], items: [EnItem] = []
    let table = EnTable(), grid = EnGrid()
    private let scroll = NSScrollView(), tabBar = NSStackView(), crumbs = NSStackView(), filter = NSSearchField(), status = NSTextField(labelWithString: ""), badge = NSTextField(labelWithString: "")
    var url: URL { tabs[tab] }
    private var s: EnSettings { owner!.settings }
    var flat = false
    private(set) lazy var columnsView: EnColumnView = {
        let b = EnColumnView(frame: .zero)
        b.picked = { [weak self] folder, names in self?.pickedInColumns(folder, names) }
        b.opened = { [weak self] in self?.openSelection() }
        b.menu = table.menu
        return b
    }()
    private weak var stackView: NSStackView?
    private var fromColumns = false
    var columnMode: Bool { owner != nil && s.columnView[side] && !flat }
    private var sizes: [String: Int] = [:]
    private var flatCut = false, scan = 0, applying = false
    private var plainSort: [NSSortDescriptor] = []     // Sortierung für Ordner ohne eigene Ansicht
    var folderView: EnFolderView? { owner?.settings.folderViews[url.path] }
    var icons: Bool { owner != nil && (folderView?.icons ?? s.iconView[side]) }
    var columns: [String] { folderView?.columns ?? s.columns }
    static let df: DateFormatter = { let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short; f.doesRelativeDateFormatting = true; return f }()

    init(owner: EnController, side: Int) {
        self.owner = owner; self.side = side
        tabs = owner.settings.tabs[side].map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        super.init(frame: NSRect(x: 0, y: 0, width: 500, height: 600))
        wantsLayer = true
        filter.placeholderString = "Filtern…"; filter.delegate = self
        let fw = filter.widthAnchor.constraint(equalToConstant: 130); fw.priority = .defaultLow; fw.isActive = true
        filter.widthAnchor.constraint(greaterThanOrEqualToConstant: 60).isActive = true
        crumbs.spacing = 2; crumbs.setClippingResistancePriority(.defaultLow, for: .horizontal)
        crumbs.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        badge.font = .boldSystemFont(ofSize: 10)
        for (sym, tip, cmd) in [("chevron.left", "Zurück", "Back"), ("chevron.right", "Vor", "Forward"), ("arrow.up", "Hoch", "Up"), ("arrow.clockwise", "Neu einlesen", "Reload")] {
            nav.addArrangedSubview(small(sym, tip, cmd))
        }
        for (sym, tip, cmd) in [("plus.square.on.square", "Im anderen Lister zeigen", "Duplicate"), ("arrow.left.arrow.right", "Lister tauschen", "Swap"), ("xmark", "Tab schließen", "CloseTab")] {
            extra.addArrangedSubview(small(sym, tip, cmd))
        }
        nav.spacing = 0; extra.spacing = 0
        let path = NSStackView(views: [badge, nav, NSView(), filter, extra]); path.spacing = 4
        let crumbRow = NSStackView(views: [crumbs, NSView()]); crumbRow.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 0, right: 8); path.edgeInsets = NSEdgeInsets(top: 2, left: 8, bottom: 2, right: 8)
        tabBar.spacing = 2; tabBar.edgeInsets = NSEdgeInsets(top: 4, left: 4, bottom: 0, right: 4)
        table.dataSource = self; table.delegate = self; table.allowsMultipleSelection = true; table.target = self; table.doubleAction = #selector(openClicked)
        let rowMenu = NSMenu(); rowMenu.delegate = self; table.menu = rowMenu
        let headMenu = NSMenu(); headMenu.delegate = self; table.headerView?.menu = headMenu
        table.registerForDraggedTypes([.fileURL]); table.setDraggingSourceOperationMask([.copy, .move], forLocal: false)
        table.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
        table.onKey = { [weak self] e in self?.key(e) ?? false }; table.onFocus = { [weak self] in self.map { $0.owner?.activate($0) } }
        let layout = NSCollectionViewFlowLayout(); layout.itemSize = NSSize(width: 100, height: 82); layout.sectionInset = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        grid.collectionViewLayout = layout; grid.isSelectable = true; grid.allowsMultipleSelection = true; grid.dataSource = self; grid.delegate = self
        grid.register(EnCell.self, forItemWithIdentifier: .init("c"))
        grid.onKey = table.onKey; grid.onFocus = table.onFocus; grid.onDouble = { [weak self] in self?.openSelection() }
        grid.registerForDraggedTypes([.fileURL]); grid.setDraggingSourceOperationMask([.copy, .move], forLocal: false)
        grid.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
        scroll.hasVerticalScroller = true; scroll.hasHorizontalScroller = true; scroll.autohidesScrollers = true
        status.font = .systemFont(ofSize: 11); status.lineBreakMode = .byTruncatingTail
        let st = NSStackView(views: [status]); st.edgeInsets = NSEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)
        let v = NSStackView(views: [tabBar, path, crumbRow, scroll, st]); v.orientation = .vertical; v.spacing = 3; v.alignment = .leading
        v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v)
        stackView = v
        NSLayoutConstraint.activate([v.topAnchor.constraint(equalTo: topAnchor, constant: 2), v.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            v.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2), v.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2)]
            + [tabBar, path, crumbRow, scroll, st].map { $0.widthAnchor.constraint(equalTo: v.widthAnchor) })
        apply(); read()
    }
    required init?(coder: NSCoder) { fatalError() }

    private let nav = NSStackView(), extra = NSStackView()
    private func small(_ symbol: String, _ tip: String, _ cmd: String) -> NSButton {
        let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: tip)!, target: self, action: #selector(navClicked(_:)))
        b.isBordered = false; b.toolTip = tip; b.setAccessibilityLabel(tip); b.identifier = .init(cmd)
        b.widthAnchor.constraint(equalToConstant: 20).isActive = true
        return b
    }
    @objc private func navClicked(_ b: NSButton) { owner?.activate(self); owner?.run(b.identifier!.rawValue) }
    func select(_ u: URL) {
        guard let i = items.firstIndex(where: { flat ? $0.url.path == u.path : $0.url.lastPathComponent == u.lastPathComponent }) else { return }
        table.selectRowIndexes([i], byExtendingSelection: false); table.scrollRowToVisible(i)
        grid.selectionIndexPaths = [IndexPath(item: i, section: 0)]; updateStatus(); owner?.selectionChanged(self)
    }

    /// how: 0 ersetzen, 1 hinzufügen, 2 entfernen.
    func mark(_ paths: Set<String>, how: Int) {
        let hit = IndexSet(items.indices.filter { paths.contains(items[$0].url.path) })
        var sel = how == 0 ? hit : selectedIndexes
        if how == 1 { sel.formUnion(hit) } else if how == 2 { sel.subtract(hit) }
        table.selectRowIndexes(sel, byExtendingSelection: false)
        grid.selectionIndexPaths = Set(sel.map { IndexPath(item: $0, section: 0) })
        updateStatus(); owner?.selectionChanged(self)
    }

    /// Farben, Schrift, Spalten und Ansicht aus den Einstellungen übernehmen.
    func apply() {
        nav.isHidden = !s.showPathButtons; extra.isHidden = !s.showPathButtons
        for case let b as NSButton in nav.arrangedSubviews + extra.arrangedSubviews { b.contentTintColor = s.color("panelText") }
        let bg = s.color("bg"), marked = table.selectedRowIndexes
        layer?.backgroundColor = s.color("panel").cgColor
        applying = true; defer { applying = false }
        for c in table.tableColumns { table.removeTableColumn(c) }
        for (id, title, w) in [("name", "Name", 180.0), ("size", "Größe", 78), ("date", "Geändert", 112), ("kind", "Art", 80)] where id == "name" || columns.contains(id) {
            let c = NSTableColumn(identifier: .init(id)); c.title = title; c.width = w; c.minWidth = 40
            c.sortDescriptorPrototype = NSSortDescriptor(key: id, ascending: true)
            c.resizingMask = id == "name" ? [.autoresizingMask, .userResizingMask] : .userResizingMask
            table.addTableColumn(c)
        }
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.backgroundColor = bg; grid.backgroundColors = [bg]
        table.rowHeight = CGFloat(max(s.fontSize + 6, s.iconSize))
        scroll.backgroundColor = bg
        scroll.documentView = icons ? grid : table
        let t = CGFloat(s.thumbSize)
        (grid.collectionViewLayout as? NSCollectionViewFlowLayout)?.itemSize = NSSize(width: max(100, t + 24), height: t + 34)
        table.sortDescriptors = folderView.map { [NSSortDescriptor(key: $0.sortKey, ascending: $0.ascending)] } ?? plainSort
        status.textColor = s.color("panelText")
        fittedWidth = 0; needsLayout = true
        buildBars(); table.reloadData(); grid.reloadData()
        table.selectRowIndexes(marked, byExtendingSelection: false)      // Spaltenumbau darf die Markierung nicht verlieren
        showColumns()
    }

    /// Zwischen Liste/Symbolen und Spaltenansicht umschalten.
    func showColumns() {
        guard let v = stackView else { return }
        let on = columnMode
        if on && columnsView.superview == nil {
            v.insertArrangedSubview(columnsView, at: 3)
            columnsView.widthAnchor.constraint(equalTo: v.widthAnchor).isActive = true
            columnsView.setContentHuggingPriority(.init(1), for: .vertical)
        }
        scroll.isHidden = on; filter.isHidden = on
        if columnsView.superview != nil { columnsView.isHidden = !on }
        if on { columnsView.showHidden = s.showHidden; if !fromColumns { columnsView.sync(url) } }
    }
    private func pickedInColumns(_ folder: URL, _ names: [String]) {
        owner?.activate(self)
        fromColumns = true; defer { fromColumns = false }
        if folder.path != url.path { back.append(url); forward = []; tabs[tab] = folder; buildBars(); read(); owner?.paneMoved(self) }
        let want = Set(names)
        table.selectRowIndexes(IndexSet(items.indices.filter { want.contains(items[$0].name) }), byExtendingSelection: false)
        updateStatus(); owner?.selectionChanged(self)
    }

    /// Ordnergrößen im Hintergrund nachtragen; ein neues Einlesen bricht ab.
    private func measure() {
        guard s.folderSizes, !flat else { return }
        let g = scan, dirs = all.filter { $0.isDir }.map { $0.url }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            for d in dirs {
                guard let n = EnFiles.folderSize(d, cancelled: { self?.scan != g }) else { return }
                DispatchQueue.main.async {
                    guard let self = self, self.scan == g, let i = self.all.firstIndex(where: { $0.url.path == d.path }) else { return }
                    self.sizes[d.path] = n; self.all[i].size = n; self.show(keep: Set(self.selection.map { $0.url.path }))
                }
            }
        }
    }

    /// Tabs aus den Einstellungen neu laden (Layoutwechsel).
    func loadTabs() {
        sizes = [:]
        tabs = s.tabs[side].map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        tab = 0; back = []; forward = []; filter.stringValue = ""; flat = false
    }

    private var fittedWidth: CGFloat = 0
    /// Namensspalte füllt den Rest; nur bei geänderter Breite, damit eigene Spaltenbreiten sonst bleiben.
    override func layout() {
        super.layout()
        let w = scroll.contentSize.width
        guard w > 0, w != fittedWidth, let name = table.tableColumns.first else { return }
        fittedWidth = w
        let rest = table.tableColumns.dropFirst().reduce(CGFloat(0)) { $0 + $1.width + table.intercellSpacing.width }
        name.width = max(110, w - rest - 24)
    }

    private func buildBars() {
        for v in tabBar.arrangedSubviews { v.removeFromSuperview() }
        for (i, u) in tabs.enumerated() {
            let b = NSButton(title: u.path == "/" ? "/" : u.lastPathComponent, target: self, action: #selector(tabClicked(_:)))
            b.tag = i; b.bezelStyle = .recessed; b.setButtonType(.pushOnPushOff); b.state = i == tab ? .on : .off
            tabBar.addArrangedSubview(b)
        }
        let plus = NSButton(title: "+", target: self, action: #selector(newTab)); plus.bezelStyle = .recessed; tabBar.addArrangedSubview(plus)
        if tabs.count > 1 { let x = NSButton(title: "×", target: self, action: #selector(closeTab)); x.bezelStyle = .recessed; x.toolTip = "Tab schließen"; tabBar.addArrangedSubview(x) }
        tabBar.addArrangedSubview(NSView())
        for v in crumbs.arrangedSubviews { v.removeFromSuperview() }
        var parts: [URL] = [url]
        let inArchive = EnArchive.containing(url)
        let top = inArchive?.dir.path ?? "/"        // im Archiv beginnt der Pfad beim Archivnamen
        while parts[0].path != top && parts[0].path != "/" { parts.insert(parts[0].deletingLastPathComponent(), at: 0) }
        for (i, p) in parts.enumerated().suffix(4) {
            if i > 0 { let sep = NSTextField(labelWithString: "›"); sep.textColor = s.color("panelText"); crumbs.addArrangedSubview(sep) }
            let b = NSButton(title: "", target: self, action: #selector(crumbClicked(_:))); b.isBordered = false; b.identifier = .init(p.path)
            b.attributedTitle = NSAttributedString(string: p.path == "/" ? "Computer" : p.lastPathComponent, attributes: [.foregroundColor: s.color("panelText"), .font: NSFont.systemFont(ofSize: 12)])
            crumbs.addArrangedSubview(b)
        }
    }

    func setSource(_ on: Bool) {
        layer?.borderWidth = on ? 2 : 0; layer?.borderColor = s.color("accent").cgColor
        badge.stringValue = on ? "QUELLE" : "ZIEL"; badge.textColor = on ? s.color("accent") : s.color("panelText")
    }

    func go(_ u: URL, record: Bool = true) {
        var dir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: u.path, isDirectory: &dir), dir.boolValue else { owner?.message("Ordner nicht gefunden: \(u.path)"); return }
        if record && u.path != url.path { back.append(url); forward = [] }
        if u.path != url.path { flat = false }
        tabs[tab] = u; filter.stringValue = ""; apply(); read(); owner?.paneMoved(self)
    }
    func goBack() { if let u = back.popLast() { forward.append(url); go(u, record: false) } }
    func goForward() { if let u = forward.popLast() { back.append(url); go(u, record: false) } }
    func goUp() {
        // aus der Wurzel eines Archivs zurück zum Ordner, in dem es liegt
        if let a = EnArchive.containing(url), a.dir.path == url.path { go(a.archive.deletingLastPathComponent()); select(a.archive) }
        else if url.path != "/" { go(url.deletingLastPathComponent()) }
    }

    func read() {
        let keep = Set(selection.map { $0.url.path })
        scan += 1; flatCut = false
        if flat {                      // große Bäume im Hintergrund lesen
            all = []; show(keep: []); status.stringValue = "Lese Unterordner …"
            let g = scan, root = url, hidden = s.showHidden
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let r = EnFlat.scan(root, hidden: hidden)
                let found = r.paths.map { EnPane.item(root.appendingPathComponent($0), name: $0) }
                DispatchQueue.main.async {
                    guard let self = self, self.scan == g else { return }
                    self.all = found; self.flatCut = r.cut; self.show(keep: keep)
                }
            }
            return
        }
        do {
            // Pfad aus dem Lister-Pfad bilden, damit Verknüpfungen im Weg erhalten bleiben
            all = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: s.showHidden ? [] : [.skipsHiddenFiles])
                .map { EnPane.item(url.appendingPathComponent($0.lastPathComponent), name: $0.lastPathComponent) }
        } catch { all = []; owner?.message(error.localizedDescription) }
        if s.folderSizes { for i in all.indices where all[i].isDir { all[i].size = sizes[all[i].url.path] ?? -1 } }
        show(keep: keep)
        measure()
        if columnMode && !fromColumns { columnsView.sync(url) }
    }
    static func item(_ u: URL, name: String) -> EnItem {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey, .localizedTypeDescriptionKey, .isPackageKey, .labelNumberKey]
        var fresh = u; fresh.removeAllCachedResourceValues()
        let v = try? fresh.resourceValues(forKeys: keys)
        return EnItem(url: u, name: name, isDir: (v?.isDirectory ?? false) && !(v?.isPackage ?? false), size: v?.fileSize ?? 0,
                      date: v?.contentModificationDate ?? .distantPast, kind: v?.localizedTypeDescription ?? "", label: v?.labelNumber ?? 0)
    }

    private func show(keep: Set<String>) {
        let f = filter.stringValue
        items = all.filter { f.isEmpty || $0.name.localizedCaseInsensitiveContains(f) }
        let d = table.sortDescriptors.first, key = d?.key ?? "name", asc = d?.ascending ?? true
        items.sort { a, b in
            if a.isDir != b.isDir { return a.isDir }
            let r: Bool
            switch key {
            case "size": r = a.size < b.size
            case "date": r = a.date < b.date
            case "kind": r = a.kind.localizedStandardCompare(b.kind) == .orderedAscending
            default: r = a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
            return asc ? r : !r
        }
        table.reloadData(); grid.reloadData()
        let idx = IndexSet(items.indices.filter { keep.contains(items[$0].url.path) })
        table.selectRowIndexes(idx, byExtendingSelection: false)
        grid.selectionIndexPaths = Set(idx.map { IndexPath(item: $0, section: 0) })
        updateStatus()
        owner?.updateMeta(self)
    }

    var selectedIndexes: IndexSet {
        icons ? IndexSet(grid.selectionIndexPaths.map { $0.item }) : table.selectedRowIndexes
    }
    var selection: [EnItem] { selectedIndexes.filter { $0 < items.count }.map { items[$0] } }

    func updateStatus() {
        let sel = selection, bytes = sel.reduce(0) { $0 + max(0, $1.size) }
        let free = (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? 0
        let f = ByteCountFormatter()
        status.stringValue = (sel.isEmpty ? "\(items.count) Objekte" : "\(sel.count) von \(items.count) markiert · \(f.string(fromByteCount: Int64(bytes)))") + " · \(f.string(fromByteCount: free)) frei" + (EnArchive.contains(url) ? " · Archiv (nur lesen)" : "") + (flat ? " · flache Ansicht" + (flatCut ? " (nur die ersten \(EnFlat.limit))" : "") : "")
    }

    @objc private func tabClicked(_ b: NSButton) { tab = b.tag; back = []; forward = []; flat = false; apply(); read(); owner?.activate(self); owner?.paneMoved(self) }
    @objc func newTab() { tabs.append(url); tab = tabs.count - 1; buildBars(); owner?.paneMoved(self) }
    @objc func closeTab() { guard tabs.count > 1 else { return }; tabs.remove(at: tab); tab = min(tab, tabs.count - 1); back = []; forward = []; flat = false; apply(); read(); owner?.paneMoved(self) }
    @objc private func crumbClicked(_ b: NSButton) { owner?.activate(self); go(URL(fileURLWithPath: b.identifier!.rawValue)) }
    @objc private func openClicked() { let r = table.clickedRow; if r >= 0 && r < items.count { open(items[r]) } }
    func openSelection() { if let i = selection.first { open(i) } }
    private func open(_ i: EnItem) {
        if i.isDir { go(i.url) } else if EnArchive.isArchive(i.url) { openArchive(i.url) } else { NSWorkspace.shared.open(i.url) }
    }
    /// Archiv entpacken (im Hintergrund) und wie einen Ordner zeigen.
    private func openArchive(_ a: URL) {
        status.stringValue = "Entpacke \(a.lastPathComponent) …"
        let from = url.path
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try EnArchive.extract(a) }
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(let dir): EnArchive.register(dir, a); if self.url.path == from { self.go(dir) }
                case .failure(let e): self.updateStatus(); self.owner?.message(e.localizedDescription)
                }
            }
        }
    }

    private func key(_ e: NSEvent) -> Bool {
        switch e.keyCode {
        case 36, 76: openSelection()
        case 51 where !e.modifierFlags.contains(.command): goUp()
        case 48: owner?.otherPane()
        default: return false
        }
        return true
    }

    func controlTextDidChange(_ n: Notification) { show(keep: Set(selection.map { $0.url.path })) }

    // MARK: Tabelle
    func numberOfRows(in t: NSTableView) -> Int { items.count }
    func tableView(_ t: NSTableView, viewFor c: NSTableColumn?, row: Int) -> NSView? {
        guard row < items.count else { return nil }
        let i = items[row], id = c!.identifier.rawValue
        let cell = NSTableCellView()
        let text: String
        switch id {
        case "size": text = i.isDir && !s.folderSizes ? "—" : i.size < 0 ? "…" : ByteCountFormatter.string(fromByteCount: Int64(i.size), countStyle: .file)
        case "date": text = EnPane.df.string(from: i.date)
        case "kind": text = i.kind
        default: text = i.name
        }
        let l = NSTextField(labelWithString: text); l.font = .systemFont(ofSize: s.fontSize); l.lineBreakMode = .byTruncatingMiddle
        l.textColor = t.selectedRowIndexes.contains(row) ? s.color("selText") : s.color(i.isDir ? "folder" : "text")
        l.alignment = id == "size" ? .right : .left
        cell.addSubview(l); cell.textField = l; l.translatesAutoresizingMaskIntoConstraints = false
        var trail = cell.trailingAnchor
        if id == "name", let c = EnLabel.color(i.label) {
            let dot = NSImageView(image: NSImage(systemSymbolName: "circle.fill", accessibilityDescription: "Farbmarke")!); dot.contentTintColor = c
            dot.translatesAutoresizingMaskIntoConstraints = false; cell.addSubview(dot)
            NSLayoutConstraint.activate([dot.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4), dot.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                dot.widthAnchor.constraint(equalToConstant: 10), dot.heightAnchor.constraint(equalToConstant: 10)])
            trail = dot.leadingAnchor
        }
        var lead = cell.leadingAnchor
        if id == "name" {
            let img = NSImageView(image: NSWorkspace.shared.icon(forFile: i.url.path)); img.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(img)
            let z = CGFloat(s.iconSize - 4)
            NSLayoutConstraint.activate([img.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2), img.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                img.widthAnchor.constraint(equalToConstant: z), img.heightAnchor.constraint(equalToConstant: z)])
            lead = img.trailingAnchor
        }
        NSLayoutConstraint.activate([l.leadingAnchor.constraint(equalTo: lead, constant: 4), l.trailingAnchor.constraint(equalTo: trail, constant: -2), l.centerYAnchor.constraint(equalTo: cell.centerYAnchor)])
        return cell
    }
    func tableView(_ t: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let r = EnRow(); r.fill = s.color(row % 2 == 0 ? "bg" : "row"); r.sel = s.color("sel"); return r
    }
    func tableViewSelectionDidChange(_ n: Notification) {
        table.enumerateAvailableRowViews { rv, row in
            guard row < items.count else { return }
            for c in 0..<rv.numberOfColumns { (rv.view(atColumn: c) as? NSTableCellView)?.textField?.textColor = table.selectedRowIndexes.contains(row) ? s.color("selText") : s.color(items[row].isDir ? "folder" : "text") }
        }
        updateStatus(); owner?.selectionChanged(self)
    }
    func tableView(_ t: NSTableView, sortDescriptorsDidChange old: [NSSortDescriptor]) {
        if !applying {                 // vom Nutzer geklickt: in der gemerkten Ordneransicht oder allgemein behalten
            if var v = folderView, let d = t.sortDescriptors.first { v.sortKey = d.key ?? "name"; v.ascending = d.ascending; owner?.setFolderView(v, url.path) }
            else { plainSort = t.sortDescriptors }
        }
        show(keep: Set(selection.map { $0.url.path }))
    }

    // MARK: Kontextmenüs (Zeilen: Farbmarke, Spaltenkopf: Spalten)
    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        func add(_ title: String, _ cmd: String, on: Bool = false) {
            let i = NSMenuItem(title: title, action: #selector(menuPicked(_:)), keyEquivalent: ""); i.target = self; i.representedObject = cmd; i.state = on ? .on : .off; m.addItem(i)
        }
        if m === table.menu {
            let r = table.clickedRow
            if r >= 0 && !table.selectedRowIndexes.contains(r) { table.selectRowIndexes([r], byExtendingSelection: false) }
            add("Öffnen", "Open"); add("Im Finder zeigen", "Reveal"); add("Pfad kopieren", "CopyPath"); add("Umbenennen …", "Rename"); add("In den Papierkorb", "Delete")
            m.addItem(.separator())
            for l in EnLabel.all { add("Farbmarke \(l.name)", "Label COLOR=\(l.name)") }
            add("Farbmarke entfernen", "Label COLOR=keine")
            m.addItem(.separator())
            if selection.contains(where: { EnArchive.isArchive($0.url) && !$0.isDir }) { add("Entpacken", "Extract") }
            if !selection.isEmpty { add("In ZIP-Archiv legen …", "AddToZip"); add("Alias anlegen", "MakeAlias"); add("Symlink anlegen", "MakeLink"); add("Prüfsummen …", "Checksum"); add("Teilen …", "Share"); add("Per AirDrop senden", "AirDrop") }
            add("Neue Datei …", "NewFile"); m.addItem(.separator())
            if selection.contains(where: { EnImageJob.handles($0.url) }) { add("Bilder bearbeiten …", "Images") }
        if selection.contains(where: { EnAudioNames.handles($0.url) || $0.isDir }) { add("Audio-Tags …", "AudioTags") }
        if EnSwitch.admin.on {
            add("Als Administrator ins Ziel kopieren", "Admin DO=copy"); add("Als Administrator ins Ziel verschieben", "Admin DO=move")
            add("Als Administrator in den Papierkorb", "Admin DO=trash"); m.addItem(.separator())
        }
        add("In den Datei-Stack legen", "AddToStack"); add("Terminal hier öffnen", "Terminal"); add("Zu Favoriten hinzufügen", "AddFavorite")
            let here = r >= 0 && r < items.count && items[r].isDir ? items[r].url : url
            if s.favorites.contains(where: { ($0 as NSString).expandingTildeInPath == here.path }) { add("Aus Favoriten entfernen", "RemoveFavorite") }
            if !s.contextMenu.isEmpty { m.addItem(.separator()) }
            for e in s.contextMenu { if e.icon == "-" { m.addItem(.separator()) } else { add(e.title, e.command) } }
            if !s.scripts.isEmpty { m.addItem(.separator()) }
            for n in s.scripts.keys.sorted() { add("Skript: \(n)", EnController.scriptCommand(n)) }
            m.addItem(.separator())
        } else {
            for (id, title) in [("size", "Größe"), ("date", "Geändert"), ("kind", "Art")] { add(title, "column:" + id, on: columns.contains(id)) }
            m.addItem(.separator())
        }
        add("Ansicht für diesen Ordner merken", "RememberView", on: folderView != nil)
        if folderView != nil { add("Gemerkte Ansicht vergessen", "ForgetView") }
    }
    @objc private func menuPicked(_ i: NSMenuItem) {
        guard let cmd = i.representedObject as? String else { return }
        owner?.activate(self)
        if cmd.hasPrefix("column:") { owner?.toggleColumn(String(cmd.dropFirst(7)), self) } else { owner?.run(cmd) }
    }
    /// Aktuelle Ansicht dieses Listers.
    var currentView: EnFolderView {
        let d = table.sortDescriptors.first
        return EnFolderView(columns: columns, sortKey: d?.key ?? "name", ascending: d?.ascending ?? true, icons: icons)
    }

    // MARK: Ziehen und Ablegen (auch von und zum Finder)
    func tableView(_ t: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? { items[row].url as NSURL }
    func tableView(_ t: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation op: NSTableView.DropOperation) -> NSDragOperation {
        if !(op == .on && row >= 0 && row < items.count && items[row].isDir) {
            if info.draggingSource as? NSTableView === t { return [] }
            t.setDropRow(-1, dropOperation: .on)
        }
        return info.draggingSourceOperationMask.contains(.copy) && NSEvent.modifierFlags.contains(.option) ? .copy : (EnPane.ownDrag(info) ? .move : .copy)
    }
    func tableView(_ t: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation op: NSTableView.DropOperation) -> Bool {
        drop(info, into: row >= 0 && row < items.count && items[row].isDir ? items[row].url : url, move: EnPane.ownDrag(info) && !NSEvent.modifierFlags.contains(.option))
    }
    /// Aus dem Programm selbst gezogen (Lister, Ablage): verschieben, sonst kopieren.
    static func ownDrag(_ info: NSDraggingInfo) -> Bool { info.draggingSource is NSTableView || info.draggingSource is NSCollectionView || info.draggingSource is EnStackHandle }
    private func drop(_ info: NSDraggingInfo, into dir: URL, move: Bool) -> Bool {
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty else { return false }
        // Was schon in diesem Ordner liegt, nicht noch einmal verschieben oder verdoppeln
        let list = urls.filter { $0.deletingLastPathComponent().standardizedFileURL.path != dir.standardizedFileURL.path }
        guard !list.isEmpty else { return false }
        DispatchQueue.main.async { self.owner?.transfer(list, to: dir, move: move) }
        return true
    }

    // MARK: Symbolansicht
    func collectionView(_ c: NSCollectionView, numberOfItemsInSection s: Int) -> Int { items.count }
    func collectionView(_ c: NSCollectionView, itemForRepresentedObjectAt p: IndexPath) -> NSCollectionViewItem {
        let cell = c.makeItem(withIdentifier: .init("c"), for: p) as! EnCell
        let i = items[p.item]
        cell.selColor = s.color("sel"); _ = cell.view
        let size = CGFloat(s.thumbSize)
        cell.imageSize = size
        if s.thumbnails { EnThumbs.load(i, size: size, into: cell) } else { cell.thumbKey = ""; cell.imageView?.image = NSWorkspace.shared.icon(forFile: i.url.path) }
        cell.textField?.stringValue = (EnLabel.color(i.label) != nil ? "● " : "") + i.name; cell.textField?.textColor = EnLabel.color(i.label) ?? s.color(i.isDir ? "folder" : "text"); cell.textField?.font = .systemFont(ofSize: s.fontSize - 1)
        cell.isSelected = c.selectionIndexPaths.contains(p)
        return cell
    }
    func collectionView(_ c: NSCollectionView, didSelectItemsAt p: Set<IndexPath>) { updateStatus(); owner?.selectionChanged(self) }
    func collectionView(_ c: NSCollectionView, didDeselectItemsAt p: Set<IndexPath>) { updateStatus(); owner?.selectionChanged(self) }
    func collectionView(_ c: NSCollectionView, pasteboardWriterForItemAt p: IndexPath) -> NSPasteboardWriting? { items[p.item].url as NSURL }
    func collectionView(_ c: NSCollectionView, validateDrop info: NSDraggingInfo, proposedIndexPath p: AutoreleasingUnsafeMutablePointer<NSIndexPath>, dropOperation op: UnsafeMutablePointer<NSCollectionView.DropOperation>) -> NSDragOperation {
        info.draggingSource as? NSCollectionView === c ? [] : (EnPane.ownDrag(info) ? .move : .copy)
    }
    func collectionView(_ c: NSCollectionView, acceptDrop info: NSDraggingInfo, indexPath: IndexPath, dropOperation: NSCollectionView.DropOperation) -> Bool {
        drop(info, into: url, move: EnPane.ownDrag(info) && !NSEvent.modifierFlags.contains(.option))
    }
}

final class EnRow: NSTableRowView {
    var fill = NSColor.white, sel = NSColor.blue
    override func drawBackground(in r: NSRect) { fill.setFill(); bounds.fill() }
    override func drawSelection(in r: NSRect) { sel.setFill(); bounds.fill() }
}
