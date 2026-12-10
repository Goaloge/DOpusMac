import AppKit
import Quartz

/// Baumknoten der Seitenleiste; Unterordner werden erst beim Aufklappen gelesen.
final class EnNode {
    let title: String
    let url: URL?
    private var kids: [EnNode]?
    init(_ title: String, _ url: URL?, _ kids: [EnNode]? = nil) { self.title = title; self.url = url; self.kids = kids }
    var children: [EnNode] {
        if let k = kids { return k }
        guard let u = url else { return [] }
        let list = (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles])) ?? []
        let k = list.filter { let v = try? $0.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]); return v?.isDirectory == true && v?.isPackage != true }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { EnNode($0.lastPathComponent, $0) }
        kids = k
        return k
    }
}

final class EnController: NSObject, NSWindowDelegate, NSOutlineViewDataSource, NSOutlineViewDelegate, NSMenuItemValidation {
    static var all: [EnController] = []
    static var active: EnController? { all.first { $0.window.isKeyWindow } }
    var settings: EnSettings
    let window: NSWindow
    private(set) var panes: [EnPane] = []
    private(set) var source = 0
    private let toolbar = NSStackView(), listers = NSSplitView(), body = NSSplitView()
    private var toolbarHeight: NSLayoutConstraint?
    private let trees = [NSOutlineView(), NSOutlineView()], treeScrolls = [NSScrollView(), NSScrollView()]
    private let viewBar = NSStackView(), metaBox = NSStackView(), metaText = NSTextField(wrappingLabelWithString: ""), tagField = NSTextField()
    private var utility: EnUtility!
    private var metaURL: URL?
    private var tools: [EnToolWindow] = []
    private let extraMenu = NSPopUpButton(frame: .zero, pullsDown: true)
    var busy: Bool { running > 0 }
    var cancelFlag: Bool { get { cancel } set { cancel = newValue } }
    func begin() { if running == 0 { cancel = false }; running += 1 }
    func end() { running -= 1 }
    /// Ergebnis eines Werkzeugs: merken (für Rückgängig), melden, neu einlesen.
    func record(_ done: [(from: URL, to: URL)], _ text: String) {
        if !done.isEmpty { history.append(done) }
        message(text); EnController.all.forEach { $0.refresh() }; if !EnController.all.contains(where: { $0 === self }) { refresh() }
    }
    func setFolderView(_ v: EnFolderView?, _ path: String) { settings.folderViews[path] = v; save() }
    func toggleColumn(_ id: String, _ p: EnPane) {
        func flip(_ c: inout [String]) { if c.contains(id) { c.removeAll { $0 == id } } else { c.append(id) } }
        if var v = p.folderView { flip(&v.columns); setFolderView(v, p.url.path) } else { flip(&settings.columns); save() }
        panes.forEach { $0.apply(); $0.read() }
    }
    private func openTool(_ t: EnToolWindow) {
        tools.removeAll { !$0.window.isVisible }; tools.append(t); t.show()
    }
    private func buildExtraMenu() {
        extraMenu.removeAllItems(); extraMenu.addItem(withTitle: "Extras")
        for (title, cmd) in [("Mehrfach-Umbenennen …", "BatchRename"), ("Ordner synchronisieren …", "Sync"), ("Duplikate finden …", "Duplicates"), ("Server (SFTP/FTP) …", "Server"), ("Metadaten (EXIF) …", "Metadata"), ("Bilder bearbeiten …", "Images"), ("Audio-Tags …", "AudioTags"), ("Ordner-Überwachung …", "Watch"), ("Fenster zusammensetzen …", "Compose"), ("Neue Datei …", "NewFile"), ("Entpacken", "Extract"), ("In ZIP-Archiv legen …", "AddToZip"), ("Alias anlegen", "MakeAlias"), ("Symlink anlegen", "MakeLink"), ("Prüfsummen …", "Checksum"), ("Teilen …", "Share"), ("Per AirDrop senden", "AirDrop"), ("Ordnergrößen an/aus", "FolderSizes"), ("Spaltenansicht an/aus", "ToggleColumns"), ("Als Administrator ins Ziel kopieren", "Admin DO=copy"), ("Als Administrator ins Ziel verschieben", "Admin DO=move"), ("Als Administrator in den Papierkorb", "Admin DO=trash"), ("Auswählen nach …", "SelectBy"), ("Speicherplatz …", "SizeBrowser"), ("Terminal hier öffnen", "Terminal"), ("Zu Favoriten hinzufügen", "AddFavorite"), ("In den Datei-Stack legen", "AddToStack"), ("Kurzbefehle …", "Shortcuts"), ("Flache Ansicht", "Flat"), ("Miniaturen an/aus", "Thumbnails"), ("Miniaturen klein", "Thumbnails SIZE=64"), ("Miniaturen groß", "Thumbnails SIZE=160"), ("Ansicht für diesen Ordner merken", "RememberView"), ("Gemerkte Ansicht vergessen", "ForgetView")] {
            let i = NSMenuItem(title: title, action: #selector(layoutPicked(_:)), keyEquivalent: ""); i.target = self; i.representedObject = cmd; extraMenu.menu!.addItem(i)
        }
    }
    var undoDescriptions: [String] {
        history.reversed().map { h in "\(h.count) × \(h[0].from.lastPathComponent)  →  \(h[0].to.deletingLastPathComponent().path)" }
    }
    private let side = NSStackView(), info = NSTextField(wrappingLabelWithString: ""), jobLabel = NSTextField(wrappingLabelWithString: ""), jobBar = NSProgressIndicator(), stop = NSButton()
    let stack = EnStackView()
    private let middle = NSStackView()
    private var composer: EnComposeWindow?
    let modules = EnModuleColumn()
    private let preview = QLPreviewView(frame: NSRect(x: 0, y: 0, width: 240, height: 200), style: .normal)!
    private let code = EnCodeView()
    private var roots: [EnNode] = []
    private static var history: [[(from: URL, to: URL)]] = []      // gilt für alle Fenster
    private static var running = 0
    private var cancel = false
    private var history: [[(from: URL, to: URL)]] { get { EnController.history } set { EnController.history = newValue } }
    private var running: Int { get { EnController.running } set { EnController.running = newValue } }
    private let layoutMenu = NSPopUpButton(frame: .zero, pullsDown: true)
    var customize: EnCustomize?

    /// Öffnet (oder holt nach vorn) das Enhanced-Fenster.
    static func show() {
        if let c = all.last { c.window.makeKeyAndOrderFront(nil); return }
        open(EnController())
    }
    static func open(_ c: EnController, frame: [Double] = []) {
        all.append(c)
        if frame.count == 4 { c.window.setFrame(NSRect(x: frame[0], y: frame[1], width: frame[2], height: frame[3]), display: false) }
        c.window.makeKeyAndOrderFront(nil)
        c.layoutParts(); c.markSource()      // Teilerpositionen erst mit sichtbarem Fenster gültig
    }
    func windowWillClose(_ n: Notification) {
        customize?.window.close()
        tools.forEach { $0.window.close() }
        DispatchQueue.main.async { EnController.all.removeAll { $0 === self } }
    }

    private var frameList: [Double] { let f = window.frame; return [f.minX, f.minY, f.width, f.height].map(Double.init) }
    private func loadLayout(_ name: String) {
        guard let l = settings.layouts[name] else { message("Layout nicht gefunden: \(name)"); return }
        settings.layout = l
        if l.frame.count == 4 {
            let r = NSRect(x: l.frame[0], y: l.frame[1], width: l.frame[2], height: l.frame[3])
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(r) }) { window.setFrame(r, display: true) }   // nicht außerhalb aller Bildschirme
        }
        if !settings.dual { source = 0 }
        panes.forEach { $0.loadTabs() }
        window.title = "DOpusMac Enhanced — \(name)"
        save(); apply()
    }
    private func buildLayoutMenu() {
        layoutMenu.removeAllItems()
        layoutMenu.addItem(withTitle: "Layouts")
        func add(_ title: String, _ cmd: String, to menu: NSMenu) {
            let i = NSMenuItem(title: title, action: #selector(layoutPicked(_:)), keyEquivalent: ""); i.target = self; i.representedObject = cmd; menu.addItem(i)
        }
        let m = layoutMenu.menu!, names = settings.layouts.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        for n in names { add(n, "LoadLayout NAME=\"\(n)\"", to: m) }
        if !names.isEmpty { m.addItem(.separator()) }
        add("Fenster zusammensetzen …", "Compose", to: m)
        add("Layout speichern …", "SaveLayout", to: m)
        if !names.isEmpty {
            let sub = NSMenu(), parent = NSMenuItem(title: "Layout löschen", action: nil, keyEquivalent: "")
            for n in names { add(n, "DeleteLayout NAME=\"\(n)\"", to: sub) }
            parent.submenu = sub; m.addItem(parent)
        }
    }
    @objc private func layoutPicked(_ i: NSMenuItem) { if let c = i.representedObject as? String { run(c) } }
    @objc private func newWindowClicked() { run("NewWindow") }

    init(settings: EnSettings? = nil) {
        self.settings = settings ?? EnStore.load() ?? EnSettings()
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 780), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        super.init()
        window.title = "DOpusMac Enhanced"; window.isReleasedWhenClosed = false; window.delegate = self
        window.contentMinSize = NSSize(width: 800, height: 420)
        panes = [EnPane(owner: self, side: 0), EnPane(owner: self, side: 1)]

        toolbar.spacing = 4; toolbar.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 4, right: 8); toolbar.wantsLayer = true
        toolbar.setClippingResistancePriority(.defaultLow, for: .horizontal)
        toolbar.setClippingResistancePriority(.required, for: .vertical); toolbar.setHuggingPriority(.required, for: .vertical)

        for (tree, scroll) in zip(trees, treeScrolls) {
            let col = NSTableColumn(identifier: .init("t")); tree.addTableColumn(col); tree.outlineTableColumn = col; tree.headerView = nil
            tree.dataSource = self; tree.delegate = self; tree.target = self; tree.action = #selector(treeClicked(_:))
            scroll.documentView = tree; scroll.hasVerticalScroller = true
            scroll.widthAnchor.constraint(greaterThanOrEqualToConstant: 130).isActive = true
        }
        utility = EnUtility(self)
        EnJobs.changed = { EnController.all.forEach { $0.jobsChanged() } }
        utility.heightAnchor.constraint(equalToConstant: 190).isActive = true
        viewBar.spacing = 4; viewBar.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 4, right: 8); viewBar.wantsLayer = true
        viewBar.heightAnchor.constraint(equalToConstant: 28).isActive = true
        tagField.placeholderString = "Tags, durch Komma getrennt (Return speichert)"; tagField.target = self; tagField.action = #selector(saveTags)
        metaBox.orientation = .vertical; metaBox.alignment = .leading
        for v in [metaText, tagField] as [NSView] { metaBox.addArrangedSubview(v); v.widthAnchor.constraint(equalTo: metaBox.widthAnchor).isActive = true }
        listers.dividerStyle = .thin; body.dividerStyle = .thin; body.isVertical = true
        preview.heightAnchor.constraint(equalToConstant: 220).isActive = true
        code.heightAnchor.constraint(equalToConstant: 220).isActive = true; code.isHidden = true
        side.widthAnchor.constraint(greaterThanOrEqualToConstant: 230).isActive = true
        jobBar.isIndeterminate = false; stop.title = "Abbrechen"; stop.bezelStyle = .rounded; stop.target = self; stop.action = #selector(cancelJobs)
        side.orientation = .vertical; side.alignment = .leading; side.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8); side.wantsLayer = true
        for v in [preview, code, info, metaBox, jobLabel, jobBar, stop, NSView()] as [NSView] { side.addArrangedSubview(v) }
        for v in [preview, code, info, metaBox, jobLabel, jobBar] as [NSView] { v.widthAnchor.constraint(equalTo: side.widthAnchor, constant: -16).isActive = true }
        jobBar.isHidden = true; stop.isHidden = true

        stack.setUp(self)
        middle.setViews([body, stack], in: .leading); middle.orientation = .horizontal; middle.spacing = 0; middle.distribution = .fill; middle.alignment = .top
        body.setContentHuggingPriority(.init(1), for: .horizontal)
        let v = NSStackView(views: [toolbar, viewBar, middle, utility]); v.orientation = .vertical; v.spacing = 0; v.alignment = .leading
        v.distribution = .fill      // der Mittelteil nimmt allen Platz, Leisten und Werkzeugbereich behalten ihre Höhe
        body.setContentHuggingPriority(.init(1), for: .vertical); body.setContentCompressionResistancePriority(.init(1), for: .vertical)
        middle.setContentHuggingPriority(.init(1), for: .vertical); middle.setContentCompressionResistancePriority(.init(1), for: .vertical)
        v.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView(); content.addSubview(v); window.contentView = content
        NSLayoutConstraint.activate([v.topAnchor.constraint(equalTo: content.topAnchor), v.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: content.leadingAnchor), v.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            toolbar.widthAnchor.constraint(equalTo: v.widthAnchor), middle.widthAnchor.constraint(equalTo: v.widthAnchor), body.heightAnchor.constraint(equalTo: middle.heightAnchor), stack.heightAnchor.constraint(equalTo: middle.heightAnchor),
            viewBar.widthAnchor.constraint(equalTo: v.widthAnchor), utility.widthAnchor.constraint(equalTo: v.widthAnchor)])
        apply()
        window.center()
    }

    // MARK: Aufbau aus den Einstellungen
    func apply() {
        buildToolbar(); buildTree(); buildViewBar(); utility.apply()
        viewBar.isHidden = !settings.showViewBar; utility.isHidden = !settings.showUtility; stack.isHidden = !settings.showStack; stack.update()
        // Datei-Stack links oder rechts vom Rest
        stack.width.constant = settings.arrange.stackWidth
        let order: [NSView] = settings.arrange.stackLeft ? [stack, body] : [body, stack]
        if middle.arrangedSubviews != order { middle.setViews(order, in: .leading) }
        viewBar.layer?.backgroundColor = settings.color("panel").cgColor; metaText.textColor = settings.color("panelText")
        preview.isHidden = !settings.showPreview; if !settings.showPreview { code.isHidden = true }; info.isHidden = settings.showMeta; metaBox.isHidden = !settings.showMeta
        side.layer?.backgroundColor = settings.color("panel").cgColor
        toolbar.layer?.backgroundColor = settings.color("panel").cgColor
        info.textColor = settings.color("panelText"); jobLabel.textColor = settings.color("panelText")
        for (t, s) in zip(trees, treeScrolls) { t.backgroundColor = settings.color("panel"); s.backgroundColor = settings.color("panel") }
        window.appearance = NSAppearance(named: brightness(settings.color("panel")) < 0.5 ? .darkAqua : .aqua)
        layoutParts()
        panes.forEach { $0.apply(); $0.read() }
        markSource()
        selectionChanged(panes[source])
    }

    private static let viewToggles: [(String, String, WritableKeyPath<EnSettings, Bool>, String)] = [
        ("sidebar.left", "Baum", \.showTree, "ToggleTree"), ("list.bullet.indent", "Zwei Bäume", \.dualTree, "ToggleDualTree"),
        ("rectangle.split.2x1", "Zwei Lister", \.dual, "ToggleDual"), ("rectangle.split.1x2", "Übereinander", \.vertical, "ToggleVertical"),
        ("eye", "Vorschau", \.showPreview, "TogglePreview"), ("info.circle", "Metadaten", \.showMeta, "ToggleMeta"),
        ("rectangle.bottomthird.inset.filled", "Werkzeuge", \.showUtility, "ToggleUtility")]
    private func buildViewBar() {
        for v in viewBar.arrangedSubviews { v.removeFromSuperview() }
        for (symbol, title, key, cmd) in EnController.viewToggles {
            let b = NSButton(title: title, target: self, action: #selector(viewToggled(_:)))
            b.identifier = .init(cmd); b.bezelStyle = .recessed; b.setButtonType(.pushOnPushOff); b.state = settings[keyPath: key] ? .on : .off
            b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title); b.imagePosition = .imageLeading
            viewBar.addArrangedSubview(b)
        }
        let flatButton = NSButton(title: "Flach", target: self, action: #selector(viewToggled(_:)))
        flatButton.identifier = .init("Flat"); flatButton.bezelStyle = .recessed; flatButton.setButtonType(.pushOnPushOff)
        flatButton.state = panes.count == 2 && panes[source].flat ? .on : .off
        flatButton.image = NSImage(systemSymbolName: "square.stack.3d.down.right", accessibilityDescription: "Flach"); flatButton.imagePosition = .imageLeading
        viewBar.addArrangedSubview(flatButton)
        viewBar.addArrangedSubview(NSView())
        viewBar.addArrangedSubview(pauseButton)
        buildExtraMenu(); viewBar.addArrangedSubview(extraMenu)
        buildLayoutMenu(); viewBar.addArrangedSubview(layoutMenu)
        let n = NSButton(title: "Neues Fenster", target: self, action: #selector(newWindowClicked)); n.bezelStyle = .recessed
        n.image = NSImage(systemSymbolName: "macwindow.badge.plus", accessibilityDescription: nil); n.imagePosition = .imageLeading
        viewBar.addArrangedSubview(n)
    }
    @objc private func viewToggled(_ b: NSButton) { run(b.identifier!.rawValue) }
    @objc private func saveTags() {
        guard let u = metaURL else { return }
        let t = tagField.stringValue.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        do { try EnMeta.setTags(t, u); message("Tags gespeichert: \(u.lastPathComponent)") } catch { alert(error.localizedDescription) }
    }

    private func brightness(_ c: NSColor) -> CGFloat { c.redComponent * 0.3 + c.greenComponent * 0.59 + c.blueComponent * 0.11 }

    func layoutParts() {
        for s in [body, listers] { for v in s.arrangedSubviews { s.removeArrangedSubview(v); v.removeFromSuperview() } }
        for p in panes { p.removeFromSuperview() }
        for s in treeScrolls { s.removeFromSuperview() }
        if !settings.dual { source = 0 }
        let own = settings.showTree && settings.dualTree && settings.dual      // je Lister ein Baum
        var pairs: [NSSplitView] = []
        listers.isVertical = !settings.vertical
        for i in 0..<(settings.dual ? 2 : 1) {
            if own {
                let s = NSSplitView(); s.isVertical = true; s.dividerStyle = .thin
                s.addArrangedSubview(treeScrolls[i]); s.addArrangedSubview(panes[i]); listers.addArrangedSubview(s); pairs.append(s)
            } else { listers.addArrangedSubview(panes[i]) }
        }
        let shared = settings.showTree && !own, right = settings.showPreview || settings.showMeta
        let a = settings.arrange
        modules.removeFromSuperview(); modules.show(a.moduleList, self)
        var left: [(NSView, Double)] = [], rightSide: [(NSView, Double)] = []
        if shared && !a.treeRight { left.append((treeScrolls[0], a.treeWidth)) }
        if right { if a.sideLeft { left.insert((side, a.sideWidth), at: 0) } else { rightSide.append((side, a.sideWidth)) } }
        if shared && a.treeRight { rightSide.insert((treeScrolls[0], a.treeWidth), at: 0) }
        if !a.moduleList.isEmpty {
            let w = a.modWidth ?? 280
            if a.modLeft == true { left.insert((modules, w), at: 0) } else { rightSide.append((modules, w)) }
        }
        for (v, _) in left { body.addArrangedSubview(v) }
        body.addArrangedSubview(listers)
        for (v, _) in rightSide { body.addArrangedSubview(v) }
        window.contentView?.layoutSubtreeIfNeeded()
        // Trennlinien von links nach rechts setzen; die Lister bekommen, was übrig bleibt
        let d = Double(body.dividerThickness), taken = (left + rightSide).reduce(0) { $0 + $1.1 + d }
        let widths = left.map { $0.1 } + [max(200, Double(body.bounds.width) - taken)] + rightSide.map { $0.1 }
        var x = 0.0
        for (n, part) in widths.dropLast().enumerated() { x += part; body.setPosition(CGFloat(x), ofDividerAt: n); x += d }
        body.layoutSubtreeIfNeeded()
        modules.divide()
        if settings.dual { listers.setPosition(((settings.vertical ? listers.bounds.height : listers.bounds.width) - listers.dividerThickness) / 2, ofDividerAt: 0) }
        listers.layoutSubtreeIfNeeded()
        pairs.forEach { $0.setPosition(150, ofDividerAt: 0) }
    }

    static func icon(_ b: EnButton, size: CGFloat) -> NSImage? {
        let img: NSImage?
        if b.icon.hasPrefix("/") || b.icon.hasPrefix("~") { img = NSImage(contentsOfFile: (b.icon as NSString).expandingTildeInPath)?.copy() as? NSImage }
        else { img = NSImage(systemSymbolName: b.icon, accessibilityDescription: b.title)?.withSymbolConfiguration(.init(pointSize: size * 0.8, weight: .regular)) }
        if let i = img, !i.isTemplate, i.size.width > 0, i.size.height > 0 {
            let f = size / max(i.size.width, i.size.height); i.size = NSSize(width: i.size.width * f, height: i.size.height * f)
        }
        return img
    }

    private func buildToolbar() {
        for v in toolbar.arrangedSubviews { v.removeFromSuperview() }
        toolbar.isHidden = !settings.showToolbar
        for (n, b) in settings.buttons.enumerated() {
            if b.icon == "-" { let s = NSBox(); s.boxType = .separator; s.heightAnchor.constraint(equalToConstant: 28).isActive = true; s.widthAnchor.constraint(equalToConstant: 1).isActive = true; toolbar.addArrangedSubview(s); continue }
            let btn = NSButton(title: b.title, target: self, action: #selector(toolClicked(_:)))
            btn.tag = n; btn.isBordered = false; btn.toolTip = b.command; btn.wantsLayer = true; btn.layer?.cornerRadius = 6
            let fg = b.color.isEmpty ? settings.color("panelText") : (brightness(NSColor(hex: b.color)) < 0.65 ? .white : .black)
            if !b.color.isEmpty { btn.layer?.backgroundColor = NSColor(hex: b.color).cgColor }
            btn.image = EnController.icon(b, size: CGFloat(settings.iconSize))
            btn.imagePosition = btn.image == nil ? .noImage : (settings.showLabels ? .imageAbove : .imageOnly)
            btn.contentTintColor = fg
            btn.attributedTitle = NSAttributedString(string: b.title, attributes: [.foregroundColor: fg, .font: NSFont.systemFont(ofSize: 11)])
            btn.widthAnchor.constraint(greaterThanOrEqualToConstant: settings.showLabels ? 64 : 34).isActive = true
            btn.heightAnchor.constraint(equalToConstant: CGFloat(settings.iconSize) + (settings.showLabels ? 22 : 12)).isActive = true
            toolbar.addArrangedSubview(btn)
        }
        toolbar.addArrangedSubview(NSView())
        toolbarHeight?.isActive = false
        toolbarHeight = toolbar.heightAnchor.constraint(equalToConstant: CGFloat(settings.iconSize) + (settings.showLabels ? 34 : 22))
        toolbarHeight?.isActive = true
    }

    private func buildTree() {
        let fav = settings.favorites.map { ($0 as NSString).expandingTildeInPath }.map { EnNode(FileManager.default.displayName(atPath: $0), URL(fileURLWithPath: $0), []) }
        let vols = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeNameKey], options: [.skipHiddenVolumes]) ?? [])
            .map { EnNode((try? $0.resourceValues(forKeys: [.volumeNameKey]))?.volumeName ?? $0.lastPathComponent, $0) }
        roots = [EnNode("Favoriten", nil, fav), EnNode("Ordner", nil, [EnNode("Benutzerordner", FileManager.default.homeDirectoryForCurrentUser)]), EnNode("Laufwerke", nil, vols)]
        for t in trees { t.reloadData(); roots.forEach { t.expandItem($0) } }
    }

    func outlineView(_ o: NSOutlineView, numberOfChildrenOfItem i: Any?) -> Int { (i as? EnNode)?.children.count ?? roots.count }
    func outlineView(_ o: NSOutlineView, child n: Int, ofItem i: Any?) -> Any { (i as? EnNode)?.children[n] ?? roots[n] }
    func outlineView(_ o: NSOutlineView, isItemExpandable i: Any) -> Bool { let n = i as! EnNode; return n.url == nil || !n.children.isEmpty }
    func outlineView(_ o: NSOutlineView, viewFor c: NSTableColumn?, item: Any) -> NSView? {
        let n = item as! EnNode
        let l = NSTextField(labelWithString: n.url == nil ? n.title.uppercased() : "📁 " + n.title)
        l.textColor = settings.color("panelText"); l.lineBreakMode = .byTruncatingTail
        l.font = n.url == nil ? .boldSystemFont(ofSize: 11) : .systemFont(ofSize: settings.fontSize)
        return l
    }
    @objc private func treeClicked(_ t: NSOutlineView) {
        guard let n = t.item(atRow: t.clickedRow) as? EnNode, let u = n.url else { return }
        // Bei zwei Bäumen gehört jeder Baum zu seinem Lister
        if settings.dualTree && settings.dual { activate(panes[t === trees[1] ? 1 : 0]) }
        panes[source].go(u)
    }

    // MARK: Lister
    var dest: EnPane { settings.dual ? panes[1 - source] : panes[0] }
    func activate(_ p: EnPane) { guard panes.count == 2 else { return }; source = p.side; markSource(); selectionChanged(p) }
    private func markSource() { panes.forEach { $0.setSource($0.side == source) } }
    func otherPane() { guard settings.dual else { return }; let p = panes[1 - source]; window.makeFirstResponder(p.icons ? p.grid : p.table); activate(p) }
    func paneMoved(_ p: EnPane) {
        settings.tabs[p.side] = p.tabs.map { (EnArchive.persistable($0).path as NSString).abbreviatingWithTildeInPath }
        save()
        updateModules()
    }
    /// Auch nach dem Neueinlesen, sonst bleibt nach Umbenennen oder Löschen der alte Eintrag stehen. Die Meldung darunter bleibt.
    func updateMeta(_ p: EnPane) {
        guard panes.count == 2, p.side == source, settings.showMeta else { return }
        let sel = p.selection
        metaURL = sel.count == 1 ? sel[0].url : nil
        metaText.stringValue = metaURL.map { EnMeta.rows($0).map { "\($0.0): \($0.1)" }.joined(separator: "\n") } ?? (sel.isEmpty ? "Nichts markiert" : "\(sel.count) Objekte")
        if tagField.currentEditor() == nil { tagField.isHidden = metaURL == nil; tagField.stringValue = metaURL.map { EnMeta.tags($0).joined(separator: ", ") } ?? "" }
    }
    func updateModules() {
        guard panes.count == 2, !settings.arrange.moduleList.isEmpty else { return }
        let p = panes[source]
        modules.update(folder: p.url, selection: p.selection.map { $0.url })
    }
    func selectionChanged(_ p: EnPane) {
        if panes.count == 2 && p.side == source { updateModules() }
        guard panes.count == 2, p.side == source, settings.showPreview || settings.showMeta else { return }
        let sel = p.selection
        updateMeta(p)
        if settings.showPreview {
            let file = sel.count == 1 && !sel[0].isDir ? sel[0].url : nil
            let asCode = file.map { EnCodeView.handles($0) && code.show($0) } ?? false
            code.isHidden = !asCode; preview.isHidden = asCode
            preview.previewItem = asCode ? nil : file.map { $0 as NSURL }
        }
        if sel.count == 1 {
            let i = sel[0]
            info.stringValue = "\(i.name)\n\(i.kind)\n\(i.isDir ? "" : ByteCountFormatter.string(fromByteCount: Int64(i.size), countStyle: .file) + "\n")\(EnPane.df.string(from: i.date))"
        } else { info.stringValue = sel.isEmpty ? "" : "\(sel.count) Objekte" }
    }
    func save() {
        EnController.refreshMenu(settings)
        do { try EnStore.save(settings) } catch { message("Einstellungen nicht gespeichert: \(error.localizedDescription)") }
        // Gemeinsames (Knöpfe, Farben, Layouts …) in die anderen Fenster übernehmen, deren Aufbau bleibt
        for c in EnController.all where c !== self && c.settings.shared != settings.shared {
            let own = c.settings.layout
            c.settings = settings; c.settings.layout = own; c.apply()
        }
    }
    /// Meldungen landen im Protokoll; ohne sichtbaren Bereich dafür als Fenster.
    func message(_ text: String) {
        jobLabel.stringValue = text; utility?.add(text)
        if !settings.showPreview && !settings.showMeta && !settings.showUtility && window.isVisible { alert(text) }
    }
    private func alert(_ text: String) { let a = NSAlert(); a.messageText = text; a.runModal() }
    private func ask(_ title: String, _ value: String) -> String? {
        let a = NSAlert(); a.messageText = title
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24)); f.stringValue = value; a.accessoryView = f
        a.addButton(withTitle: "OK"); a.addCancel(); a.window.initialFirstResponder = f
        return a.runModal() == .alertFirstButtonReturn ? f.stringValue : nil
    }
    private func validName(_ n: String?) -> String? {
        guard let n = n?.trimmingCharacters(in: .whitespaces), !n.isEmpty else { return nil }
        if n.contains("/") || n == "." || n == ".." { alert("Ungültiger Name: \(n)"); return nil }
        return n
    }
    func refresh() { panes.forEach { $0.read() }; EnStack.prune(); stack.update(); updateModules() }
    func refreshAll() { EnController.all.forEach { $0.refresh() }; if !EnController.all.contains(where: { $0 === self }) { refresh() } }

    // MARK: Befehle
    @objc private func toolClicked(_ b: NSButton) { if b.tag < settings.buttons.count { run(settings.buttons[b.tag].command) } }
    @objc private func cancelJobs() { cancel = true; EnJobs.cancelCurrent() }
    private lazy var pauseButton: NSButton = {
        let b = NSButton(title: "Pause", target: self, action: #selector(pauseClicked)); b.bezelStyle = .recessed; b.imagePosition = .imageLeading; b.isHidden = true; return b
    }()
    @objc private func pauseClicked() { run("PauseJobs") }

    func run(_ text: String) {
        guard let c = EnCommand(text) else { alert("Unbekannter Befehl: \(text)"); return }
        let p = panes[source], sel = p.selection.map { $0.url }
        func need() -> Bool { if sel.isEmpty { message("Nichts markiert") }; return !sel.isEmpty }
        func toggle(_ k: WritableKeyPath<EnSettings, Bool>) { settings[keyPath: k].toggle(); save(); apply() }
        // Archive sind nur lesbar: nichts darin ändern
        if ["MakeDir", "Rename", "Delete", "BatchRename", "Label", "Images", "AudioTags", "NewFile"].contains(c.name) && EnArchive.contains(p.url)
            || c.name == "Sync" && EnArchive.contains(dest.url) {
            message("Archive sind nur lesbar. Kopiere die Dateien heraus, um sie zu ändern."); return
        }
        switch c.name {
        case "Server": openTool(EnServerWindow(self))
        case "SelectBy": openTool(EnSelectWindow(self, pane: p))
        case "SizeBrowser": openTool(EnSizeWindow(self, root: p.url))
        case "Images":
            let pictures = sel.filter { EnImageJob.handles($0) }
            guard !pictures.isEmpty else { message("Erst Bilder markieren"); return }
            openTool(EnImageWindow(self, files: pictures))
        case "AudioTags":
            guard need() else { return }
            openTool(EnAudioTagWindow(self, files: sel))
        case "Admin":
            guard EnSwitch.admin.on else { message("Administratorrechte sind ausgeschaltet (Anpassen → Ansicht)"); return }
            guard need(), let action = EnAdmin.Action(rawValue: c.args["DO"] ?? "") else { return }
            do {
                let cmd = try EnAdmin.command(action, sel, to: action == .trash ? nil : dest.url)
                let a = NSAlert(); a.alertStyle = .critical
                a.messageText = "\(sel.count) \(sel.count == 1 ? "Objekt" : "Objekte") als Administrator \(["copy": "kopieren", "move": "verschieben", "trash": "in den Papierkorb legen"][action.rawValue]!)?"
                a.informativeText = sel.prefix(8).map { $0.path }.joined(separator: "\n") + (sel.count > 8 ? "\n…" : "") + (action == .trash ? "" : "\n\nZiel: \(dest.url.path)")
                a.addCancel(); a.addButton(withTitle: "Weiter")
                guard a.runModal() == .alertSecondButtonReturn else { return }
                EnAdmin.run(cmd) { [weak self] error in
                    EnController.all.forEach { $0.refresh() }
                    self?.message(error ?? "Als Administrator erledigt")
                }
            } catch { message(error.localizedDescription) }
        case "FolderSizes": settings.folderSizes.toggle(); save(); panes.forEach { $0.apply(); $0.read() }; note("Ordnergrößen " + (settings.folderSizes ? "an" : "aus"))
        case "ToggleColumns":
            settings.columnView[source].toggle(); if settings.columnView[source] { settings.iconView[source] = false }
            save(); p.flat = false; p.apply(); p.read()
        case "NewFile":
            guard let n = validName(c.args["NAME"] ?? ask("Name der neuen Datei", "Neue Datei.txt")) else { return }
            do { let u = try EnFiles.newFile(n, in: p.url); refresh(); p.select(u) } catch { alert(error.localizedDescription) }
        case "MakeLink", "MakeAlias":
            guard need() else { return }
            let to = settings.dual ? dest.url : p.url
            if EnArchive.contains(to) || sel.contains(where: { EnArchive.contains($0) }) { message("Nicht mit Dateien in Archiven"); return }
            do { for u in sel { if c.name == "MakeLink" { try EnFiles.symlink(u, in: to) } else { try EnFiles.alias(u, in: to) } } } catch { alert(error.localizedDescription) }
            refresh(); note("Angelegt in \(to.lastPathComponent)")
        case "Extract":
            let archives = sel.filter { EnArchive.isArchive($0) }
            guard !archives.isEmpty else { message("Erst ein Archiv markieren"); return }
            let to = settings.dual ? dest.url : p.url
            if EnArchive.contains(to) { message("In ein Archiv kann nicht entpackt werden"); return }
            note("Entpacke …")
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                var errors: [String] = []
                for a in archives { do { _ = try EnFiles.unpack(a, to: to) } catch { errors.append(error.localizedDescription) } }
                DispatchQueue.main.async {
                    guard let s = self else { return }
                    if !errors.isEmpty { s.alert(errors.joined(separator: "\n")) }
                    s.note("\(archives.count - errors.count) Archive entpackt nach \(to.lastPathComponent)"); s.refresh()
                }
            }
        case "AddToZip":
            guard need() else { return }
            // Ziel: das im anderen Lister markierte ZIP, sonst eines auswählen
            var zip = settings.dual ? dest.selection.map { $0.url }.first { $0.pathExtension.lowercased() == "zip" } : nil
            if zip == nil {
                let o = NSOpenPanel(); o.directoryURL = dest.url; o.allowedContentTypes = [.zip]; o.message = "In welches ZIP-Archiv legen?"
                guard o.runModal() == .OK else { return }
                zip = o.url
            }
            guard let z = zip, !EnArchive.contains(z) else { return }
            note("Ergänze \(z.lastPathComponent) …")
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let r = Result { try EnFiles.add(sel, toZip: z) }
                DispatchQueue.main.async {
                    guard let s = self else { return }
                    if case .failure(let e) = r { s.alert(e.localizedDescription) } else { s.note("In \(z.lastPathComponent) gelegt") }
                    s.refresh()
                }
            }
        case "Checksum":
            let files = sel.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
            guard !files.isEmpty else { message("Erst Dateien markieren"); return }
            openTool(EnChecksumWindow(self, files: files))
        case "Share":
            guard need() else { return }
            NSSharingServicePicker(items: sel).show(relativeTo: NSRect(x: p.bounds.midX, y: p.bounds.midY, width: 1, height: 1), of: p, preferredEdge: .minY)
        case "AirDrop":
            guard need() else { return }
            guard let air = NSSharingService(named: .sendViaAirDrop), air.canPerform(withItems: sel) else { message("AirDrop ist hier nicht verfügbar"); return }
            air.perform(withItems: sel)
        case "Module":
            guard let id = c.args["NAME"]?.lowercased(), enModuleNames.contains(where: { $0.0 == id }) else { alert("Module braucht NAME=\"\(enModuleNames.map { $0.0 }.joined(separator: "|"))\""); return }
            var list = settings.arrange.moduleList
            if let i = list.firstIndex(of: id) { list.remove(at: i) } else { list.append(id) }
            settings.arrange.modules = list; save(); apply()
        case "Compose": if composer == nil { composer = EnComposeWindow(self) }; composer?.show()
        case "Watch": openTool(EnWatchWindow(self))
        case "Shortcuts": openTool(EnShortcutWindow(self))
        case "Shortcut":
            guard let name = c.args["NAME"], !name.isEmpty, !name.hasPrefix("-") else { openTool(EnShortcutWindow(self)); return }
            process("/usr/bin/shortcuts", ["run", name] + sel.flatMap { ["-i", $0.path] }, in: p.url, label: "Kurzbefehl \(name)")
        case "Terminal":
            if EnArchive.contains(p.url) { message("In einem Archiv gibt es keinen Ordner für das Terminal"); return }
            guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { return }
            NSWorkspace.shared.open([p.url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        case "AddFavorite", "RemoveFavorite":
            let folder = sel.count == 1 && (try? sel[0].resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true ? sel[0] : p.url
            if EnArchive.contains(folder) { message("Ordner in Archiven können keine Favoriten sein"); return }
            let known = settings.favorites.contains { ($0 as NSString).expandingTildeInPath == folder.path }
            if c.name == "RemoveFavorite" { settings.favorites.removeAll { ($0 as NSString).expandingTildeInPath == folder.path } }
            else if !known { settings.favorites.append((folder.path as NSString).abbreviatingWithTildeInPath) }
            save(); buildTree(); note((c.name == "RemoveFavorite" ? "Aus Favoriten entfernt: " : "Favorit: ") + folder.lastPathComponent)
        case "Metadata": if need() { openTool(EnMetaWindow(self, files: sel)) }
        case "Back": p.goBack()
        case "Forward": p.goForward()
        case "Up": p.goUp()
        case "Go": if let t = c.args["PATH"] ?? ask("Gehe zu Ordner", p.url.path) { p.go(URL(fileURLWithPath: (t as NSString).expandingTildeInPath)) }
        case "Reload": refresh()
        case "Copy", "Move":
            guard need() else { return }
            var to = dest.url
            if var t = c.args["TO"] {
                let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
                t = (t.replacingOccurrences(of: "{date}", with: f.string(from: Date())) as NSString).expandingTildeInPath
                guard t.hasPrefix("/") else { alert("TO braucht einen vollständigen Pfad"); return }
                to = URL(fileURLWithPath: t)
                // Nur unterhalb vorhandener Ordner anlegen: ein fehlendes Laufwerk wird nicht nachgebaut
                if !FileManager.default.fileExists(atPath: to.path) {
                    do { try FileManager.default.createDirectory(at: to, withIntermediateDirectories: false) } catch { alert("Ziel nicht vorhanden: \(t)"); return }
                }
            } else if !settings.dual { message("Kein Ziel: zweiten Lister einschalten oder TO= angeben"); return }
            transfer(sel, to: to, move: c.name == "Move", onlyNewer: c.args["ONLY"] == "newer", verify: c.flags.contains("VERIFY"))
        case "MakeDir":
            guard let n = validName(c.args["NAME"] ?? ask("Name des neuen Ordners", "Neuer Ordner")) else { return }
            do { try FileManager.default.createDirectory(at: p.url.appendingPathComponent(n), withIntermediateDirectories: false) } catch { alert(error.localizedDescription) }
            refresh()
        case "Rename":
            guard need() else { return }
            var done: [(from: URL, to: URL)] = []
            for u in sel {
                guard let n = validName(ask("Neuer Name für \(u.lastPathComponent)", u.lastPathComponent)) else { break }
                let t = u.deletingLastPathComponent().appendingPathComponent(n)
                if n == u.lastPathComponent { continue }
                do { try FileManager.default.moveItem(at: u, to: t); done.append((u, t)) } catch { alert(error.localizedDescription) }
            }
            if !done.isEmpty { history.append(done) }
            refresh()
        case "Delete":
            guard need() else { return }
            let a = NSAlert(); a.messageText = sel.count == 1 ? "„\(sel[0].lastPathComponent)“ in den Papierkorb legen?" : "\(sel.count) Objekte in den Papierkorb legen?"
            a.addButton(withTitle: "In den Papierkorb"); a.addCancel()
            if a.runModal() == .alertFirstButtonReturn { finish(EnOps.trash(sel)) }
        case "Undo":
            guard running == 0, let last = history.popLast() else { message(running > 0 ? "Erst die laufende Aktion abwarten" : "Nichts rückgängig zu machen"); return }
            let r = EnOps.undo(last); if !r.errors.isEmpty { alert(r.errors.joined(separator: "\n")) }
            message("\(r.done.count) zurückgenommen"); refresh()
        case "Zip":
            guard need() else { return }
            let out = EnOps.freeName(p.url.appendingPathComponent((sel.count == 1 ? sel[0].lastPathComponent : "Archiv") + ".zip"))
            process("/usr/bin/zip", ["-r", "-q", "-y", out.path, "--"] + sel.map { $0.lastPathComponent }, in: p.url, label: "Packe \(out.lastPathComponent)")
        case "Open": sel.forEach { NSWorkspace.shared.open($0) }
        case "Reveal": if need() { NSWorkspace.shared.activateFileViewerSelecting(sel) }
        case "CopyPath":
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString((sel.isEmpty ? [p.url] : sel).map { $0.path }.joined(separator: "\n"), forType: .string)
        case "NewTab": p.newTab()
        case "CloseTab": if p.tabs.count > 1 { p.closeTab() } else { window.performClose(nil) }
        case "ToggleTree": toggle(\.showTree)
        case "TogglePreview": toggle(\.showPreview)
        case "ToggleDual": toggle(\.dual)
        case "ToggleVertical": toggle(\.vertical)
        case "ToggleHidden": toggle(\.showHidden)
        case "ToggleView":
            if var v = p.folderView { v.icons.toggle(); setFolderView(v, p.url.path) } else { settings.iconView[source].toggle(); save() }
            p.apply(); p.read()
        case "Flat": p.flat.toggle(); p.read(); buildViewBar()
        case "RememberView": setFolderView(p.currentView, p.url.path); note("Ansicht für „\(p.url.lastPathComponent)“ gemerkt")
        case "ForgetView": setFolderView(nil, p.url.path); panes.forEach { $0.apply(); $0.read() }
        case "Thumbnails":
            // SIZE=n setzt die Größe, sonst an/aus
            if let n = c.args["SIZE"].flatMap({ Double($0) }) { settings.thumbSize = min(256, max(32, n)); settings.thumbnails = true } else { settings.thumbnails.toggle() }
            save(); panes.forEach { $0.apply(); $0.read() }
        case "Label":
            guard need() else { return }
            guard let n = EnLabel.number(c.args["COLOR"] ?? "") else { alert("Label braucht COLOR=Rot, Orange, Gelb, Grün, Blau, Lila, Grau oder keine"); return }
            var failed: [String] = []
            for u in sel { do { try EnLabel.set(n, u) } catch { failed.append(u.lastPathComponent) } }
            EnController.all.forEach { $0.refresh() }
            if !failed.isEmpty { message("Farbmarke nicht gesetzt: " + failed.joined(separator: ", ")) }
        case "ToggleDualTree": if !settings.showTree { settings.showTree = true; settings.dualTree = false }; toggle(\.dualTree)
        case "ToggleMeta": toggle(\.showMeta)
        case "PauseJobs": if EnJobs.list.isEmpty { message("Keine Aufträge") } else { EnJobs.setPaused(!EnJobs.paused) }
        case "CancelJob": cancel = true; EnJobs.cancelCurrent()
        case "CancelAllJobs": cancel = true; EnJobs.cancelAll()
        case "Queue":
            if !settings.showUtility { toggle(\.showUtility) }
            utility.show(3)
        case "ToggleUtility": toggle(\.showUtility)
        case "AddToStack":
            guard need() else { return }
            // Wer etwas hineinlegt, will den Stack auch sehen
            if !settings.showStack { toggle(\.showStack) }
            let n = EnStack.add(sel); EnStack.reload()
            if n == 0 { message("Nichts Neues für den Datei-Stack (Dateien aus Archiven erst herauskopieren)") }
        case "Search":
            if !settings.showUtility { toggle(\.showUtility) }
            utility.focusSearch()
        case "Duplicate":
            if !settings.dual { toggle(\.dual) }
            panes[1 - source].go(panes[source].url)
        case "Swap":
            guard settings.dual else { return }
            let a = panes[0].url, b = panes[1].url
            panes[0].go(b); panes[1].go(a)
        case "BatchRename":
            guard need() else { return }
            openTool(EnRenameWindow(self, files: sel))
        case "Sync":
            guard settings.dual else { message("Zum Abgleichen beide Lister einschalten"); return }
            openTool(EnSyncWindow(self, source: p.url, dest: dest.url))
        case "Duplicates":
            // Markierte Ordner, sonst der Quellordner
            let dirs = p.selection.filter { $0.isDir }.map { $0.url }
            openTool(EnDuplicateWindow(self, roots: dirs.isEmpty ? [p.url] : dirs))
        case "NewWindow":
            let n = EnController(settings: settings)
            var f = frameList; f[0] += 30; f[1] -= 30
            EnController.open(n, frame: f)
        case "SaveLayout":
            guard let name = (c.args["NAME"] ?? ask("Name des Layouts", "Mein Layout"))?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return }
            if name.contains("\"") { alert("Der Name darf keine Anführungszeichen enthalten"); return }
            var l = settings.layout; l.frame = frameList
            settings.layouts[name] = l; save(); buildViewBar()
            window.title = "DOpusMac Enhanced — \(name)"; message("Layout gespeichert: \(name)")
        case "LoadLayout": if let n = c.args["NAME"] { loadLayout(n) } else { alert("LoadLayout braucht NAME=\"…\"") }
        case "DeleteLayout": if let n = c.args["NAME"] { settings.layouts[n] = nil; save(); buildViewBar(); message("Layout gelöscht: \(n)") }
        case "Customize": if customize == nil { customize = EnCustomize(self) }; customize?.show()
        case "Retro": (NSApp.delegate as? AppDelegate)?.window.makeKeyAndOrderFront(nil)
        case "Run":
            guard let cmd = c.args["CMD"] else { alert("Run braucht CMD=\"…\""); return }
            if cmd.contains("{files}") && !need() { return }
            process("/bin/sh", ["-c", EnCommand.expand(cmd, files: sel.map { $0.path }, source: p.url.path, dest: dest.url.path)], in: p.url, label: cmd)
        case "Script":
            guard let n = c.args["NAME"], let body = settings.scripts[n] else { alert("Skript nicht gefunden: \(c.args["NAME"] ?? "NAME fehlt")"); return }
            process("/bin/zsh", ["-c", EnController.scriptText(body, source: p.url.path, dest: dest.url.path), n] + sel.map { $0.path }, in: p.url, label: "Skript \(n)")
        default: break
        }
    }

    /// Meldung nur in Statuszeile und Protokoll, ohne Fenster.
    private func note(_ text: String) { jobLabel.stringValue = text; utility?.add(text) }
    /// Programm starten; seine Ausgabe landet im Protokoll. Nur Fehler melden sich mit einem Fenster.
    private func process(_ exe: String, _ args: [String], in dir: URL, label: String) {
        let pr = Process(); pr.executableURL = URL(fileURLWithPath: exe); pr.arguments = args; pr.currentDirectoryURL = dir
        let pipe = Pipe(); pr.standardOutput = pipe; pr.standardError = pipe
        do { try pr.run() } catch { alert(error.localizedDescription); return }
        note("Läuft: \(label)")
        DispatchQueue.global(qos: .utility).async { [weak self] in
            // laufend lesen, sonst bleibt das Programm bei viel Ausgabe stehen; behalten werden die letzten 20 KB
            var data = Data()
            while true {
                let chunk = pipe.fileHandleForReading.availableData
                if chunk.isEmpty { break }
                data.append(chunk); if data.count > 20_000 { data = Data(data.suffix(20_000)) }
            }
            pr.waitUntilExit()
            let lines = String(decoding: data, as: UTF8.self).split(separator: "\n").suffix(200).map(String.init)
            DispatchQueue.main.async {
                guard let self = self else { return }
                for l in lines { self.utility?.add("  " + l) }
                let code = pr.terminationStatus
                self.note(code == 0 ? "Fertig: \(label)" : "Fehler \(code): \(label)")
                if code != 0 { self.alert("Fehler \(code): \(label)\n" + lines.suffix(8).joined(separator: "\n")) }
                self.refresh()
            }
        }
    }

    private func finish(_ r: EnResult) {
        if !r.done.isEmpty { history.append(r.done) }
        if !r.errors.isEmpty { alert(r.errors.prefix(10).joined(separator: "\n")) }
        note("\(r.done.count) Objekte in den Papierkorb gelegt"); refresh()
    }

    /// Kopieren/Verschieben im Hintergrund mit Fortschritt; Rückfrage bei vorhandenem Ziel.
    func transfer(_ files: [URL], to dir: URL, move: Bool, onlyNewer: Bool = false, verify: Bool = false) {
        guard !files.isEmpty else { return }
        if EnArchive.contains(dir) { message("In ein Archiv kann nicht geschrieben werden"); return }
        let move = move && !files.contains { EnArchive.contains($0) }        // aus Archiven wird nur kopiert
        let verb = move ? "Verschiebe" : "Kopiere"
        let what = files.count == 1 ? files[0].lastPathComponent : "\(files.count) Objekte"
        let job = EnJob("\(move ? "Verschieben" : "Kopieren"): \(what) → \(dir.path)")
        if running == 0 { cancel = false }
        running += 1
        EnJobs.add(job)
        EnOps.queue.async { [self] in
            var forAll: EnConflictDialog.Choice?, current = "", index = 0
            func status(_ text: String) {
                DispatchQueue.main.async {
                    job.detail = "\(index + 1) von \(files.count)"
                    self.jobBar.isHidden = false; self.stop.isHidden = false; self.jobBar.maxValue = Double(files.count); self.jobBar.doubleValue = Double(index)
                    self.jobLabel.stringValue = "\(verb) \(text) (\(job.detail))"; EnJobs.changed()
                }
            }
            DispatchQueue.main.async { job.running = true; EnJobs.changed() }
            var r = EnResult()
            if !job.checkpoint() {
                r = EnOps.transfer(files, to: dir, move: move, onlyNewer: onlyNewer, verify: verify, conflict: { source, target in
                    var choice = forAll
                    if choice == nil {
                        DispatchQueue.main.sync {
                            let a = EnConflictDialog.run(source, target)
                            choice = a.0; if a.forAll { forAll = a.0 }
                        }
                    }
                    switch choice! {
                    case .replace: return .replace
                    case .skip: return .skip
                    case .keepBoth: return .keepBoth
                    case .cancel: return .cancel
                    case .newer: return EnConflictDialog.isNewer(source, than: target) ? .replace : .skip
                    }
                }, progress: { i, name in index = i; current = name; status(name) },
                   cancelled: { job.checkpoint() },
                   copy: { from, to in
                    try EnCopy.copy(from, to, check: { job.checkpoint() }, report: { file, bytes in
                        status("\(current)\(file == current ? "" : " / " + file) · \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))")
                    })
                })
            }
            DispatchQueue.main.async {
                self.running -= 1
                EnJobs.remove(job)
                if self.running == 0 { self.jobBar.isHidden = true; self.stop.isHidden = true }
                // Kopien werden beim Rückgängig nicht gelöscht, nur Verschiebungen zurückgenommen
                if move && !r.done.isEmpty { self.history.append(r.done) }
                if !r.errors.isEmpty { self.alert(r.errors.prefix(10).joined(separator: "\n")) }
                self.note("\(r.done.count) Objekte \(move ? "verschoben" : "kopiert")" + (job.cancelled ? " (abgebrochen)" : ""))
                self.refresh()
            }
        }
    }

    /// Anzeige der Warteschlange in allen Fenstern nachführen.
    func jobsChanged() {
        let n = EnJobs.list.count
        pauseButton.isHidden = n == 0
        pauseButton.title = (EnJobs.paused ? "Fortsetzen" : "Pause") + (n > 1 ? " (\(n))" : "")
        pauseButton.image = NSImage(systemSymbolName: EnJobs.paused ? "play.fill" : "pause.fill", accessibilityDescription: nil)
        utility?.reload()
    }

    // MARK: Menü
    static let menuEntries: [(String, String, String, NSEvent.ModifierFlags)] = [
        ("Kopieren", "Copy", "\u{F708}", []), ("Verschieben", "Move", "\u{F709}", []), ("Neuer Ordner", "MakeDir", "n", [.command, .shift]),
        ("Umbenennen", "Rename", "\u{F705}", []), ("In den Papierkorb", "Delete", "\u{8}", .command), ("Rückgängig (Dateien)", "Undo", "z", [.command, .option]),
        ("Neuer Tab", "NewTab", "t", .command), ("Tab schließen", "CloseTab", "w", .command), ("Zurück", "Back", "[", .command), ("Vor", "Forward", "]", .command),
        ("Eine Ebene höher", "Up", "\u{F700}", .command), ("Gehe zu …", "Go", "g", [.command, .shift]), ("Neu einlesen", "Reload", "r", .command),
        ("Baum", "ToggleTree", "1", [.command, .option]), ("Zwei Bäume", "ToggleDualTree", "2", [.command, .option]), ("Vorschau", "TogglePreview", "\u{F70A}", []),
        ("Metadaten", "ToggleMeta", "\u{F70C}", []), ("Werkzeugbereich", "ToggleUtility", "u", [.command, .option]), ("Suchen …", "Search", "f", .command), ("Zwei Lister", "ToggleDual", "d", [.command, .option]),
        ("Lister übereinander", "ToggleVertical", "v", [.command, .option]), ("Symbole/Details", "ToggleView", "i", [.command, .option]),
        ("Versteckte Dateien", "ToggleHidden", ".", [.command, .shift]), ("Flache Ansicht", "Flat", "f", [.command, .shift]),
        ("Ansicht für diesen Ordner merken", "RememberView", "m", [.command, .shift]), ("Lister tauschen", "Swap", "s", [.command, .option]), ("Im anderen Lister zeigen", "Duplicate", "o", [.command, .option]),
        ("Mehrfach-Umbenennen …", "BatchRename", "r", [.command, .shift]), ("Ordner synchronisieren …", "Sync", "a", [.command, .shift]),
        ("Duplikate finden …", "Duplicates", "d", [.command, .shift]), ("Server (SFTP/FTP) …", "Server", "k", .command), ("Metadaten (EXIF) …", "Metadata", "m", [.command, .control]), ("Auswählen nach …", "SelectBy", "a", [.command, .control]),
        ("Speicherplatz …", "SizeBrowser", "g", [.command, .control]), ("Terminal hier öffnen", "Terminal", "t", [.command, .control]), ("Kurzbefehle …", "Shortcuts", "k", [.command, .control]), ("In den Datei-Stack legen", "AddToStack", "b", [.command, .control]), ("Bilder bearbeiten …", "Images", "e", [.command, .control]), ("Audio-Tags …", "AudioTags", "y", [.command, .control]), ("Ordner-Überwachung …", "Watch", "o", [.command, .control]), ("Fenster zusammensetzen …", "Compose", "j", [.command, .control]), ("Neue Datei …", "NewFile", "n", [.command, .control]), ("Entpacken", "Extract", "x", [.command, .control]), ("Prüfsummen …", "Checksum", "p", [.command, .control]), ("Spaltenansicht", "ToggleColumns", "l", [.command, .control]), ("Per AirDrop senden", "AirDrop", "r", [.command, .control]), ("Neues Fenster", "NewWindow", "n", .command), ("Layout speichern …", "SaveLayout", "s", [.command, .shift]),
        ("Aufträge anzeigen", "Queue", "j", .command), ("Pause / Fortsetzen", "PauseJobs", "p", [.command, .option]), ("Auftrag abbrechen", "CancelJob", ".", .command),
        ("Anpassen …", "Customize", ",", .command)]
    @objc func menuCommand(_ m: NSMenuItem) { if let c = m.representedObject as? String { run(c) } }
    func validateMenuItem(_ m: NSMenuItem) -> Bool { window.isKeyWindow }
    private static var menu: NSMenu?
    static func menuItem() -> NSMenuItem {
        let root = NSMenuItem(), m = NSMenu(title: "Enhanced")
        menu = m; fill(m, EnStore.load() ?? EnSettings())
        root.submenu = m
        return root
    }
    static func refreshMenu(_ s: EnSettings) { if let m = menu { fill(m, s) } }
}

extension AppDelegate: NSMenuItemValidation {
    @objc func openEnhanced() { EnController.show() }
    @objc func enhancedCommand(_ m: NSMenuItem) { EnController.active?.menuCommand(m) }
    func validateMenuItem(_ m: NSMenuItem) -> Bool {
        // Befehle gelten nur im Enhanced-Fenster, damit sie dem Retro-Fenster keine Tasten wegnehmen
        m.action == #selector(enhancedCommand(_:)) ? EnController.active != nil : true
    }
}
