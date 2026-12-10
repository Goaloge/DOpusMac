import AppKit

/// Anpassen: Knöpfe (Befehl, eigenes Icon, Farbe), Farbthema, Ansicht, Export/Import. Änderungen wirken sofort.
final class EnCustomize: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    unowned let c: EnController
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 660, height: 500), styleMask: [.titled, .closable], backing: .buffered, defer: false)
    private let tabs = NSTabView()
    private let list = NSTableView()
    private let title = NSTextField(), command = NSTextField(), iconField = NSTextField()
    private let commands = NSPopUpButton()
    private let colored = NSButton(checkboxWithTitle: "Farbfläche", target: nil, action: nil)
    private let well = NSColorWell()
    private let preview = NSImageView()
    private var wells: [String: NSColorWell] = [:]

    init(_ c: EnController) {
        self.c = c
        super.init()
        window.title = "Enhanced anpassen"; window.isReleasedWhenClosed = false
        tabs.addTabViewItem(page("Knöpfe", buttonsPage()))
        tabs.addTabViewItem(page("Farben", colorsPage()))
        tabs.addTabViewItem(page("Ansicht", viewPage()))
        tabs.addTabViewItem(page("Sichern", filePage()))
        window.contentView = tabs
        window.center()
    }
    func show() { window.makeKeyAndOrderFront(nil); sync() }

    private func page(_ name: String, _ v: NSView) -> NSTabViewItem {
        let i = NSTabViewItem(identifier: name); i.label = name
        let host = NSView(); v.translatesAutoresizingMaskIntoConstraints = false; host.addSubview(v)
        NSLayoutConstraint.activate([v.topAnchor.constraint(equalTo: host.topAnchor, constant: 12), v.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 12),
            v.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -12), v.bottomAnchor.constraint(lessThanOrEqualTo: host.bottomAnchor, constant: -12)])
        i.view = host
        return i
    }
    private func column(_ views: [NSView]) -> NSStackView { let s = NSStackView(views: views); s.orientation = .vertical; s.alignment = .leading; return s }
    private func row(_ views: [NSView]) -> NSStackView { NSStackView(views: views) }
    private func button(_ t: String, _ a: Selector) -> NSButton { NSButton(title: t, target: self, action: a) }

    // MARK: Knöpfe
    private func buttonsPage() -> NSView {
        let col = NSTableColumn(identifier: .init("b")); col.width = 190; list.addTableColumn(col); list.headerView = nil; list.dataSource = self; list.delegate = self
        let sc = NSScrollView(); sc.documentView = list; sc.hasVerticalScroller = true; sc.borderType = .bezelBorder
        sc.widthAnchor.constraint(equalToConstant: 210).isActive = true; sc.heightAnchor.constraint(equalToConstant: 360).isActive = true
        for f in [title, command, iconField] { f.delegate = self; f.widthAnchor.constraint(equalToConstant: 380).isActive = true }
        commands.addItems(withTitles: ["Befehl einsetzen …"] + EnCommand.all); commands.target = self; commands.action = #selector(pickCommand)
        colored.target = self; colored.action = #selector(colorChanged); well.target = self; well.action = #selector(wellChanged)
        well.widthAnchor.constraint(equalToConstant: 44).isActive = true
        preview.widthAnchor.constraint(equalToConstant: 32).isActive = true; preview.heightAnchor.constraint(equalToConstant: 32).isActive = true
        let help = NSTextField(wrappingLabelWithString: "Beispiele: Copy TO=\"/Volumes/NAS/{date}\" ONLY=newer VERIFY · Go PATH=~/Projekte · Run CMD=\"open -a Preview {files}\"\nSymbol: Name eines Apple-Symbols (z. B. star, externaldrive) oder eigenes Bild.")
        help.textColor = .secondaryLabelColor; help.font = .systemFont(ofSize: 11); help.widthAnchor.constraint(equalToConstant: 380).isActive = true
        let form = column([NSTextField(labelWithString: "Beschriftung"), title, NSTextField(labelWithString: "Befehl"), command, commands,
                           NSTextField(labelWithString: "Symbol"), iconField, row([preview, button("Eigenes Bild …", #selector(pickImage))]), row([colored, well]), help])
        let bar = row([button("Neu", #selector(add)), button("Trennstrich", #selector(addSeparator)), button("Entfernen", #selector(remove)), button("↑", #selector(moveUp)), button("↓", #selector(moveDown))])
        return column([row([sc, form]), bar])
    }
    func numberOfRows(in t: NSTableView) -> Int { c.settings.buttons.count }
    func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let b = c.settings.buttons[row]
        return NSTextField(labelWithString: b.icon == "-" ? "──────" : (b.title.isEmpty ? "(ohne Namen)" : b.title))
    }
    func tableViewSelectionDidChange(_ n: Notification) { fill() }
    private var current: Int? { let r = list.selectedRow; return r >= 0 && r < c.settings.buttons.count ? r : nil }
    private func fill() {
        let b = current.map { c.settings.buttons[$0] }
        let on = b != nil && b!.icon != "-"
        for f in [title, command, iconField] { f.isEnabled = on }
        commands.isEnabled = on; colored.isEnabled = on
        title.stringValue = on ? b!.title : ""; command.stringValue = on ? b!.command : ""; iconField.stringValue = on ? b!.icon : ""
        colored.state = on && !b!.color.isEmpty ? .on : .off
        well.isEnabled = colored.state == .on; if colored.state == .on { well.color = NSColor(hex: b!.color) }
        preview.image = on ? EnController.icon(b!, size: 28) : nil
    }
    private func commit() { c.save(); c.apply() }
    private func edit(_ change: (inout EnButton) -> Void) {
        guard let r = current else { return }
        change(&c.settings.buttons[r]); commit()
        list.reloadData(forRowIndexes: [r], columnIndexes: [0]); preview.image = EnController.icon(c.settings.buttons[r], size: 28)
    }
    func controlTextDidChange(_ n: Notification) {
        edit { b in b.title = title.stringValue; b.command = command.stringValue; b.icon = iconField.stringValue == "-" ? "" : iconField.stringValue }
    }
    @objc private func pickCommand() {
        guard commands.indexOfSelectedItem > 0, let t = commands.titleOfSelectedItem else { return }
        command.stringValue = t; edit { $0.command = t }; commands.selectItem(at: 0)
    }
    @objc private func pickImage() {
        guard current != nil else { return }
        let p = NSOpenPanel(); p.allowedContentTypes = [.image]
        guard p.runModal() == .OK, let u = p.url else { return }
        do { let path = try EnStore.importIcon(u); edit { $0.icon = path }; fill() } catch { NSAlert(error: error).runModal() }
    }
    @objc private func colorChanged() { edit { $0.color = colored.state == .on ? well.color.hexString : "" }; well.isEnabled = colored.state == .on }
    @objc private func wellChanged() { edit { $0.color = well.color.hexString } }
    private func insert(_ b: EnButton) {
        let i = (current ?? c.settings.buttons.count - 1) + 1
        c.settings.buttons.insert(b, at: i); commit(); list.reloadData(); list.selectRowIndexes([i], byExtendingSelection: false); list.scrollRowToVisible(i); fill()
    }
    @objc private func add() { insert(EnButton("Neu", "Reload", "star")) }
    @objc private func addSeparator() { insert(.separator) }
    @objc private func remove() { if let r = current { c.settings.buttons.remove(at: r); commit(); list.reloadData(); fill() } }
    @objc private func moveUp() { shift(-1) }
    @objc private func moveDown() { shift(1) }
    private func shift(_ d: Int) {
        guard let r = current, c.settings.buttons.indices.contains(r + d) else { return }
        c.settings.buttons.swapAt(r, r + d); commit(); list.reloadData(); list.selectRowIndexes([r + d], byExtendingSelection: false)
    }

    // MARK: Farben
    private func colorsPage() -> NSView {
        let themes = row(EnSettings.themes.enumerated().map { i, t in let b = button(t.0, #selector(theme(_:))); b.tag = i; return b })
        var rows: [NSView] = [NSTextField(labelWithString: "Farbthema"), themes]
        for (key, name) in EnSettings.colorKeys {
            let w = NSColorWell(); w.identifier = .init(key); w.target = self; w.action = #selector(themeColor(_:))
            w.widthAnchor.constraint(equalToConstant: 44).isActive = true; wells[key] = w
            let l = NSTextField(labelWithString: name); l.widthAnchor.constraint(equalToConstant: 160).isActive = true
            rows.append(row([l, w]))
        }
        return column(rows)
    }
    @objc private func theme(_ b: NSButton) { c.settings.colors = EnSettings.themes[b.tag].1; commit(); sync() }
    @objc private func themeColor(_ w: NSColorWell) { c.settings.colors[w.identifier!.rawValue] = w.color.hexString; commit() }

    // MARK: Ansicht
    private static let switches: [(String, WritableKeyPath<EnSettings, Bool>)] = [("Werkzeugleiste", \.showToolbar), ("Beschriftungen unter Symbolen", \.showLabels),
        ("Ordnerbaum", \.showTree), ("Vorschaubereich", \.showPreview), ("Zwei Lister", \.dual), ("Je Lister ein Baum", \.dualTree), ("Metadatenbereich", \.showMeta), ("Werkzeugbereich unten", \.showUtility),
        ("Fensterleiste (Umschalter)", \.showViewBar), ("Knöpfe in der Pfadleiste", \.showPathButtons), ("Lister übereinander", \.vertical), ("Versteckte Dateien zeigen", \.showHidden)]
    private var checks: [NSButton] = [], columnChecks: [NSButton] = []
    private let favorites = NSTextView()
    private let fontSlider = NSSlider(value: 13, minValue: 9, maxValue: 24, target: nil, action: nil)
    private let iconSlider = NSSlider(value: 20, minValue: 14, maxValue: 48, target: nil, action: nil)
    private func viewPage() -> NSView {
        checks = EnCustomize.switches.enumerated().map { i, s in let b = NSButton(checkboxWithTitle: s.0, target: self, action: #selector(flag(_:))); b.tag = i; return b }
        columnChecks = [("size", "Spalte Größe"), ("date", "Spalte Geändert"), ("kind", "Spalte Art")].map { id, t in
            let b = NSButton(checkboxWithTitle: t, target: self, action: #selector(columnFlag(_:))); b.identifier = .init(id); return b }
        for s in [fontSlider, iconSlider] { s.target = self; s.action = #selector(size); s.isContinuous = false; s.widthAnchor.constraint(equalToConstant: 200).isActive = true }
        favorites.isRichText = false; favorites.font = .userFixedPitchFont(ofSize: 11)
        let sc = NSScrollView(); sc.documentView = favorites; sc.hasVerticalScroller = true; sc.borderType = .bezelBorder
        favorites.frame = NSRect(x: 0, y: 0, width: 270, height: 150); favorites.autoresizingMask = .width
        sc.widthAnchor.constraint(equalToConstant: 270).isActive = true; sc.heightAnchor.constraint(equalToConstant: 150).isActive = true
        let left = column(checks + columnChecks)
        let right = column([NSTextField(labelWithString: "Schriftgröße"), fontSlider, NSTextField(labelWithString: "Symbolgröße"), iconSlider,
                            NSTextField(labelWithString: "Favoriten (ein Pfad je Zeile)"), sc, button("Favoriten übernehmen", #selector(saveFavorites))])
        let h = row([left, right]); h.alignment = .top; h.spacing = 40
        return h
    }
    @objc private func flag(_ b: NSButton) { c.settings[keyPath: EnCustomize.switches[b.tag].1] = b.state == .on; commit() }
    @objc private func columnFlag(_ b: NSButton) {
        let id = b.identifier!.rawValue
        c.settings.columns.removeAll { $0 == id }; if b.state == .on { c.settings.columns.append(id) }
        commit()
    }
    @objc private func size() { c.settings.fontSize = fontSlider.doubleValue.rounded(); c.settings.iconSize = iconSlider.doubleValue.rounded(); commit() }
    @objc private func saveFavorites() { c.settings.favorites = favorites.string.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }; commit() }

    // MARK: Sichern
    private func filePage() -> NSView {
        let l = NSTextField(wrappingLabelWithString: "Alle Enhanced-Einstellungen liegen in einer lesbaren JSON-Datei:\n\(EnStore.file.path)"); l.widthAnchor.constraint(equalToConstant: 600).isActive = true
        return column([l, row([button("Exportieren …", #selector(export)), button("Importieren …", #selector(importFile))]),
                       button("Datei im Finder zeigen", #selector(reveal)), button("Auf Standard zurücksetzen", #selector(reset))])
    }
    @objc private func export() {
        let p = NSSavePanel(); p.nameFieldStringValue = "dopusmac-enhanced.json"
        guard p.runModal() == .OK, let u = p.url else { return }
        do { try EnStore.save(c.settings, to: u) } catch { NSAlert(error: error).runModal() }
    }
    @objc private func importFile() {
        let p = NSOpenPanel(); p.allowedContentTypes = [.json]
        guard p.runModal() == .OK, let u = p.url else { return }
        guard let s = EnStore.load(u) else { let a = NSAlert(); a.messageText = "Keine gültige Einstellungsdatei"; a.runModal(); return }
        // Fremde Dateien können Shell-Befehle mitbringen: vorher zeigen
        let runs = s.buttons.filter { EnCommand($0.command)?.name == "Run" }
        if !runs.isEmpty {
            let a = NSAlert(); a.messageText = "Die Datei enthält Knöpfe, die Shell-Befehle ausführen"
            a.informativeText = runs.map { "\($0.title): \($0.command)" }.joined(separator: "\n")
            a.addButton(withTitle: "Abbrechen"); a.addButton(withTitle: "Trotzdem importieren")
            if a.runModal() != .alertSecondButtonReturn { return }
        }
        c.settings = s; commit(); sync()
    }
    @objc private func reveal() { c.save(); NSWorkspace.shared.activateFileViewerSelecting([EnStore.file]) }
    @objc private func reset() {
        let a = NSAlert(); a.messageText = "Alle Enhanced-Einstellungen zurücksetzen?"; a.addButton(withTitle: "Abbrechen"); a.addButton(withTitle: "Zurücksetzen")
        if a.runModal() == .alertSecondButtonReturn { c.settings = EnSettings(); commit(); sync() }
    }

    private func sync() {
        list.reloadData(); fill()
        for (k, w) in wells { w.color = c.settings.color(k) }
        for (i, b) in checks.enumerated() { b.state = c.settings[keyPath: EnCustomize.switches[i].1] ? .on : .off }
        for b in columnChecks { b.state = c.settings.columns.contains(b.identifier!.rawValue) ? .on : .off }
        fontSlider.doubleValue = c.settings.fontSize; iconSlider.doubleValue = c.settings.iconSize
        favorites.string = c.settings.favorites.joined(separator: "\n")
    }
}
