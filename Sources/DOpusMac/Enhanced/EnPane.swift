import AppKit

struct EnItem {
    let url: URL
    let name: String
    let isDir: Bool
    let size: Int
    let date: Date
    let kind: String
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
    override func loadView() {
        let v = NSView(); v.wantsLayer = true; v.layer?.cornerRadius = 6
        let i = NSImageView(); let t = NSTextField(labelWithString: "")
        i.imageScaling = .scaleProportionallyUpOrDown; t.alignment = .center; t.lineBreakMode = .byTruncatingMiddle
        for s in [i, t] as [NSView] { s.translatesAutoresizingMaskIntoConstraints = false; v.addSubview(s) }
        NSLayoutConstraint.activate([i.topAnchor.constraint(equalTo: v.topAnchor, constant: 4), i.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            i.widthAnchor.constraint(equalToConstant: 48), i.heightAnchor.constraint(equalToConstant: 48),
            t.topAnchor.constraint(equalTo: i.bottomAnchor, constant: 3), t.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 2),
            t.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -2)])
        view = v; imageView = i; textField = t
    }
    var selColor = NSColor.selectedContentBackgroundColor
    override var isSelected: Bool { didSet { view.layer?.backgroundColor = isSelected ? selColor.cgColor : nil } }
}

final class EnPane: NSView, NSTableViewDataSource, NSTableViewDelegate, NSCollectionViewDataSource, NSCollectionViewDelegate, NSSearchFieldDelegate {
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
        guard let i = items.firstIndex(where: { $0.url.lastPathComponent == u.lastPathComponent }) else { return }
        table.selectRowIndexes([i], byExtendingSelection: false); table.scrollRowToVisible(i)
        grid.selectionIndexPaths = [IndexPath(item: i, section: 0)]; updateStatus(); owner?.selectionChanged(self)
    }

    /// Farben, Schrift, Spalten und Ansicht aus den Einstellungen übernehmen.
    func apply() {
        nav.isHidden = !s.showPathButtons; extra.isHidden = !s.showPathButtons
        for case let b as NSButton in nav.arrangedSubviews + extra.arrangedSubviews { b.contentTintColor = s.color("panelText") }
        let bg = s.color("bg"), marked = table.selectedRowIndexes
        layer?.backgroundColor = s.color("panel").cgColor
        for c in table.tableColumns { table.removeTableColumn(c) }
        for (id, title, w) in [("name", "Name", 180.0), ("size", "Größe", 62), ("date", "Geändert", 112), ("kind", "Art", 80)] where id == "name" || s.columns.contains(id) {
            let c = NSTableColumn(identifier: .init(id)); c.title = title; c.width = w; c.minWidth = 40
            c.sortDescriptorPrototype = NSSortDescriptor(key: id, ascending: true)
            c.resizingMask = id == "name" ? [.autoresizingMask, .userResizingMask] : .userResizingMask
            table.addTableColumn(c)
        }
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.backgroundColor = bg; grid.backgroundColors = [bg]
        table.rowHeight = CGFloat(max(s.fontSize + 6, s.iconSize))
        scroll.backgroundColor = bg
        scroll.documentView = s.iconView[side] ? grid : table
        status.textColor = s.color("panelText")
        fittedWidth = 0; needsLayout = true
        buildBars(); table.reloadData(); grid.reloadData()
        table.selectRowIndexes(marked, byExtendingSelection: false)      // Spaltenumbau darf die Markierung nicht verlieren
    }

    /// Tabs aus den Einstellungen neu laden (Layoutwechsel).
    func loadTabs() {
        tabs = s.tabs[side].map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        tab = 0; back = []; forward = []; filter.stringValue = ""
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
        while parts[0].path != "/" { parts.insert(parts[0].deletingLastPathComponent(), at: 0) }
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
        tabs[tab] = u; filter.stringValue = ""; read(); buildBars(); owner?.paneMoved(self)
    }
    func goBack() { if let u = back.popLast() { forward.append(url); go(u, record: false) } }
    func goForward() { if let u = forward.popLast() { back.append(url); go(u, record: false) } }
    func goUp() { if url.path != "/" { go(url.deletingLastPathComponent()) } }

    func read() {
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey, .localizedTypeDescriptionKey, .isPackageKey]
        let keep = Set(selection.map { $0.url.path })
        do {
            all = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: s.showHidden ? [] : [.skipsHiddenFiles]).map { u in
                let v = try? u.resourceValues(forKeys: Set(keys))
                // Pfad aus dem Lister-Pfad bilden, damit Verknüpfungen im Weg erhalten bleiben
                return EnItem(url: url.appendingPathComponent(u.lastPathComponent), name: u.lastPathComponent, isDir: (v?.isDirectory ?? false) && !(v?.isPackage ?? false),
                              size: v?.fileSize ?? 0, date: v?.contentModificationDate ?? .distantPast, kind: v?.localizedTypeDescription ?? "")
            }
        } catch { all = []; owner?.message(error.localizedDescription) }
        show(keep: keep)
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
    }

    var selectedIndexes: IndexSet {
        owner != nil && s.iconView[side] ? IndexSet(grid.selectionIndexPaths.map { $0.item }) : table.selectedRowIndexes
    }
    var selection: [EnItem] { selectedIndexes.filter { $0 < items.count }.map { items[$0] } }

    func updateStatus() {
        let sel = selection, bytes = sel.reduce(0) { $0 + $1.size }
        let free = (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? 0
        let f = ByteCountFormatter()
        status.stringValue = (sel.isEmpty ? "\(items.count) Objekte" : "\(sel.count) von \(items.count) markiert · \(f.string(fromByteCount: Int64(bytes)))") + " · \(f.string(fromByteCount: free)) frei"
    }

    @objc private func tabClicked(_ b: NSButton) { tab = b.tag; back = []; forward = []; read(); buildBars(); owner?.activate(self); owner?.paneMoved(self) }
    @objc func newTab() { tabs.append(url); tab = tabs.count - 1; buildBars(); owner?.paneMoved(self) }
    @objc func closeTab() { guard tabs.count > 1 else { return }; tabs.remove(at: tab); tab = min(tab, tabs.count - 1); back = []; forward = []; read(); buildBars(); owner?.paneMoved(self) }
    @objc private func crumbClicked(_ b: NSButton) { owner?.activate(self); go(URL(fileURLWithPath: b.identifier!.rawValue)) }
    @objc private func openClicked() { let r = table.clickedRow; if r >= 0 && r < items.count { open(items[r]) } }
    func openSelection() { if let i = selection.first { open(i) } }
    private func open(_ i: EnItem) { if i.isDir { go(i.url) } else { NSWorkspace.shared.open(i.url) } }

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
        let i = items[row], id = c!.identifier.rawValue
        let cell = NSTableCellView()
        let text: String
        switch id {
        case "size": text = i.isDir ? "—" : ByteCountFormatter.string(fromByteCount: Int64(i.size), countStyle: .file)
        case "date": text = EnPane.df.string(from: i.date)
        case "kind": text = i.kind
        default: text = i.name
        }
        let l = NSTextField(labelWithString: text); l.font = .systemFont(ofSize: s.fontSize); l.lineBreakMode = .byTruncatingMiddle
        l.textColor = t.selectedRowIndexes.contains(row) ? s.color("selText") : s.color(i.isDir ? "folder" : "text")
        l.alignment = id == "size" ? .right : .left
        cell.addSubview(l); cell.textField = l; l.translatesAutoresizingMaskIntoConstraints = false
        var lead = cell.leadingAnchor
        if id == "name" {
            let img = NSImageView(image: NSWorkspace.shared.icon(forFile: i.url.path)); img.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(img)
            let z = CGFloat(s.iconSize - 4)
            NSLayoutConstraint.activate([img.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2), img.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                img.widthAnchor.constraint(equalToConstant: z), img.heightAnchor.constraint(equalToConstant: z)])
            lead = img.trailingAnchor
        }
        NSLayoutConstraint.activate([l.leadingAnchor.constraint(equalTo: lead, constant: 4), l.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2), l.centerYAnchor.constraint(equalTo: cell.centerYAnchor)])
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
    func tableView(_ t: NSTableView, sortDescriptorsDidChange old: [NSSortDescriptor]) { show(keep: Set(selection.map { $0.url.path })) }

    // MARK: Ziehen und Ablegen (auch von und zum Finder)
    func tableView(_ t: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? { items[row].url as NSURL }
    func tableView(_ t: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation op: NSTableView.DropOperation) -> NSDragOperation {
        if !(op == .on && row >= 0 && row < items.count && items[row].isDir) {
            if info.draggingSource as? NSTableView === t { return [] }
            t.setDropRow(-1, dropOperation: .on)
        }
        return info.draggingSourceOperationMask.contains(.copy) && NSEvent.modifierFlags.contains(.option) ? .copy : (info.draggingSource is NSTableView ? .move : .copy)
    }
    func tableView(_ t: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation op: NSTableView.DropOperation) -> Bool {
        drop(info, into: row >= 0 && row < items.count && items[row].isDir ? items[row].url : url, move: info.draggingSource is NSTableView && !NSEvent.modifierFlags.contains(.option))
    }
    private func drop(_ info: NSDraggingInfo, into dir: URL, move: Bool) -> Bool {
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty else { return false }
        DispatchQueue.main.async { self.owner?.transfer(urls, to: dir, move: move) }
        return true
    }

    // MARK: Symbolansicht
    func collectionView(_ c: NSCollectionView, numberOfItemsInSection s: Int) -> Int { items.count }
    func collectionView(_ c: NSCollectionView, itemForRepresentedObjectAt p: IndexPath) -> NSCollectionViewItem {
        let cell = c.makeItem(withIdentifier: .init("c"), for: p) as! EnCell
        let i = items[p.item]
        cell.selColor = s.color("sel"); _ = cell.view
        cell.imageView?.image = NSWorkspace.shared.icon(forFile: i.url.path)
        cell.textField?.stringValue = i.name; cell.textField?.textColor = s.color(i.isDir ? "folder" : "text"); cell.textField?.font = .systemFont(ofSize: s.fontSize - 1)
        cell.isSelected = c.selectionIndexPaths.contains(p)
        return cell
    }
    func collectionView(_ c: NSCollectionView, didSelectItemsAt p: Set<IndexPath>) { updateStatus(); owner?.selectionChanged(self) }
    func collectionView(_ c: NSCollectionView, didDeselectItemsAt p: Set<IndexPath>) { updateStatus(); owner?.selectionChanged(self) }
    func collectionView(_ c: NSCollectionView, pasteboardWriterForItemAt p: IndexPath) -> NSPasteboardWriting? { items[p.item].url as NSURL }
    func collectionView(_ c: NSCollectionView, validateDrop info: NSDraggingInfo, proposedIndexPath p: AutoreleasingUnsafeMutablePointer<NSIndexPath>, dropOperation op: UnsafeMutablePointer<NSCollectionView.DropOperation>) -> NSDragOperation {
        info.draggingSource as? NSCollectionView === c ? [] : (info.draggingSource is NSCollectionView || info.draggingSource is NSTableView ? .move : .copy)
    }
    func collectionView(_ c: NSCollectionView, acceptDrop info: NSDraggingInfo, indexPath: IndexPath, dropOperation: NSCollectionView.DropOperation) -> Bool {
        drop(info, into: url, move: (info.draggingSource is NSCollectionView || info.draggingSource is NSTableView) && !NSEvent.modifierFlags.contains(.option))
    }
}

final class EnRow: NSTableRowView {
    var fill = NSColor.white, sel = NSColor.blue
    override func drawBackground(in r: NSRect) { fill.setFill(); bounds.fill() }
    override func drawSelection(in r: NSRect) { sel.setFill(); bounds.fill() }
}
