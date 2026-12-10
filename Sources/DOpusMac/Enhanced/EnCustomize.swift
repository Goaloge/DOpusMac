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
        tabs.addTabViewItem(page("Knöpfe & Menüs", buttonsPage()))
        tabs.addTabViewItem(page("Tasten", keysPage()))
        tabs.addTabViewItem(page("Skripte", scriptsPage()))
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

    // MARK: Knöpfe und Menüs
    private let target = NSSegmentedControl(labels: ["Werkzeugleiste", "Rechtsklick-Menü", "Eigenes Menü"], trackingMode: .selectOne, target: nil, action: nil)
    private var entries: [EnButton] {
        get { [c.settings.buttons, c.settings.contextMenu, c.settings.userMenu][max(0, target.selectedSegment)] }
        set {
            switch target.selectedSegment {
            case 1: c.settings.contextMenu = newValue
            case 2: c.settings.userMenu = newValue
            default: c.settings.buttons = newValue
            }
        }
    }
    @objc private func switchTarget() { list.deselectAll(nil); list.reloadData(); fill() }
    private func buttonsPage() -> NSView {
        let col = NSTableColumn(identifier: .init("b")); col.width = 190; list.addTableColumn(col); list.headerView = nil; list.dataSource = self; list.delegate = self
        let sc = NSScrollView(); sc.documentView = list; sc.hasVerticalScroller = true; sc.borderType = .bezelBorder
        sc.widthAnchor.constraint(equalToConstant: 210).isActive = true; sc.heightAnchor.constraint(equalToConstant: 330).isActive = true
        target.selectedSegment = 0; target.target = self; target.action = #selector(switchTarget)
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
        return column([target, row([sc, form]), bar])
    }
    func numberOfRows(in t: NSTableView) -> Int { t === keyTable ? shortcuts.count : t === scriptTable ? scriptNames.count : entries.count }
    func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        if t === scriptTable { return NSTextField(labelWithString: scriptNames[row]) }
        if t === keyTable { return keyCell(col!.identifier.rawValue, row) }
        let b = entries[row]
        return NSTextField(labelWithString: b.icon == "-" ? "──────" : (b.title.isEmpty ? "(ohne Namen)" : b.title))
    }
    func tableViewSelectionDidChange(_ n: Notification) {
        if n.object as? NSTableView === scriptTable { fillScript() } else if n.object as? NSTableView === list { fill() }
    }
    private var current: Int? { let r = list.selectedRow; return r >= 0 && r < entries.count ? r : nil }
    private func fill() {
        let b = current.map { entries[$0] }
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
        change(&entries[r]); commit()
        list.reloadData(forRowIndexes: [r], columnIndexes: [0]); preview.image = EnController.icon(entries[r], size: 28)
    }
    func controlTextDidChange(_ n: Notification) {
        if n.object as? NSTextField === scriptName { return }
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
        let i = (current ?? entries.count - 1) + 1
        entries.insert(b, at: i); commit(); list.reloadData(); list.selectRowIndexes([i], byExtendingSelection: false); list.scrollRowToVisible(i); fill()
    }
    @objc private func add() { insert(EnButton("Neu", "Reload", "star")) }
    @objc private func addSeparator() { insert(.separator) }
    @objc private func remove() { if let r = current { entries.remove(at: r); commit(); list.reloadData(); fill() } }
    @objc private func moveUp() { shift(-1) }
    @objc private func moveDown() { shift(1) }
    private func shift(_ d: Int) {
        guard let r = current, entries.indices.contains(r + d) else { return }
        entries.swapAt(r, r + d); commit(); list.reloadData(); list.selectRowIndexes([r + d], byExtendingSelection: false)
    }

    // MARK: Tasten
    private let keyTable = NSTableView()
    private let keyNote = NSTextField(wrappingLabelWithString: "")
    private var shortcuts: [EnShortcut] { EnController.shortcuts(c.settings) }
    private func keysPage() -> NSView {
        for (id, name, w) in [("title", "Aktion", 300.0), ("key", "Taste", 220.0)] { let col = NSTableColumn(identifier: .init(id)); col.title = name; col.width = w; keyTable.addTableColumn(col) }
        keyTable.dataSource = self; keyTable.delegate = self; keyTable.rowHeight = 22; keyTable.usesAlternatingRowBackgroundColors = true
        let sc = NSScrollView(); sc.documentView = keyTable; sc.hasVerticalScroller = true; sc.borderType = .bezelBorder
        sc.widthAnchor.constraint(equalToConstant: 580).isActive = true; sc.heightAnchor.constraint(equalToConstant: 330).isActive = true
        keyNote.font = .systemFont(ofSize: 11); keyNote.widthAnchor.constraint(equalToConstant: 580).isActive = true
        return column([sc, keyNote, button("Alle Tasten auf Standard", #selector(resetKeys))])
    }
    private func keyCell(_ column: String, _ row: Int) -> NSView {
        let e = shortcuts[row]
        if column == "title" { return NSTextField(labelWithString: e.title) }
        let f = NSTextField(string: EnController.key(for: e, c.settings)); f.identifier = .init(e.command); f.target = self; f.action = #selector(keyEdited(_:))
        (f.cell as? NSTextFieldCell)?.sendsActionOnEndEditing = true
        f.setAccessibilityLabel("Taste für \(e.title)"); return f
    }
    @objc private func keyEdited(_ f: NSTextField) {
        guard let e = shortcuts.first(where: { $0.command == f.identifier?.rawValue }) else { return }
        let text = f.stringValue.trimmingCharacters(in: .whitespaces)
        if text == EnController.key(for: e, c.settings) { return }
        var value = ""
        if !text.isEmpty {
            guard let p = EnKeys.parse(text) else {
                keyNote.stringValue = "„\(text)“ geht nicht. Beispiele: cmd+shift+k, ctrl+alt+1, f6. Ohne cmd oder ctrl nur F-Tasten."
                f.stringValue = EnController.key(for: e, c.settings); return
            }
            value = EnKeys.text(p.key, p.mods)
        }
        let other = shortcuts.filter { $0.command != e.command && !value.isEmpty && EnController.key(for: $0, c.settings) == value }
        other.forEach { c.settings.keys[$0.command] = "" }
        c.settings.keys[e.command] = value == e.standard ? nil : value
        keyNote.stringValue = other.isEmpty ? "" : "\(value) war bei „\(other.map { $0.title }.joined(separator: ", "))“ und wurde dort entfernt."
        commit(); keyTable.reloadData()
    }
    @objc private func resetKeys() { c.settings.keys = [:]; keyNote.stringValue = ""; commit(); keyTable.reloadData() }

    // MARK: Skripte
    private let scriptTable = NSTableView(), scriptName = NSTextField(), scriptBody = NSTextView()
    private var scriptNames: [String] { c.settings.scripts.keys.sorted() }
    private var script: String? { let r = scriptTable.selectedRow; return r >= 0 && r < scriptNames.count ? scriptNames[r] : nil }
    private func scriptsPage() -> NSView {
        let col = NSTableColumn(identifier: .init("s")); col.width = 160; scriptTable.addTableColumn(col); scriptTable.headerView = nil; scriptTable.dataSource = self; scriptTable.delegate = self
        let sc = NSScrollView(); sc.documentView = scriptTable; sc.hasVerticalScroller = true; sc.borderType = .bezelBorder
        sc.widthAnchor.constraint(equalToConstant: 180).isActive = true; sc.heightAnchor.constraint(equalToConstant: 330).isActive = true
        scriptName.placeholderString = "Name"; scriptName.widthAnchor.constraint(equalToConstant: 400).isActive = true
        scriptBody.isRichText = false; scriptBody.font = .userFixedPitchFont(ofSize: 11); scriptBody.isAutomaticQuoteSubstitutionEnabled = false
        scriptBody.isAutomaticDashSubstitutionEnabled = false; scriptBody.isAutomaticTextReplacementEnabled = false
        let body = NSScrollView(); body.documentView = scriptBody; body.hasVerticalScroller = true; body.borderType = .bezelBorder
        scriptBody.frame = NSRect(x: 0, y: 0, width: 400, height: 240); scriptBody.autoresizingMask = .width
        body.widthAnchor.constraint(equalToConstant: 400).isActive = true; body.heightAnchor.constraint(equalToConstant: 240).isActive = true
        let help = NSTextField(wrappingLabelWithString: "zsh. \"$@\" sind die markierten Dateien, $SOURCE und $DEST die Ordner der beiden Lister. Die Ausgabe steht im Protokoll.")
        help.font = .systemFont(ofSize: 11); help.textColor = .secondaryLabelColor; help.widthAnchor.constraint(equalToConstant: 400).isActive = true
        return column([row([sc, column([scriptName, body, help, button("Skript speichern", #selector(saveScript))])]),
                       row([button("Neu", #selector(addScript)), button("Entfernen", #selector(removeScript))])])
    }
    private func fillScript() {
        scriptName.stringValue = script ?? ""; scriptBody.string = script.flatMap { c.settings.scripts[$0] } ?? ""
        scriptName.isEnabled = script != nil; scriptBody.isEditable = script != nil
    }
    private func selectScript(_ name: String) {
        scriptTable.reloadData(); if let i = scriptNames.firstIndex(of: name) { scriptTable.selectRowIndexes([i], byExtendingSelection: false) }
        fillScript()
    }
    @objc private func addScript() {
        var n = "Neues Skript", i = 2
        while c.settings.scripts[n] != nil { n = "Neues Skript \(i)"; i += 1 }
        c.settings.scripts[n] = "for f in \"$@\"; do\n  echo \"$f\"\ndone\n"; commit(); selectScript(n)
    }
    @objc private func saveScript() {
        guard let old = script else { return }
        let n = scriptName.stringValue.replacingOccurrences(of: "\"", with: "").trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, n == old || c.settings.scripts[n] == nil else { NSSound.beep(); return }
        if n != old {                       // Verweise auf den alten Namen mitnehmen
            let from = EnController.scriptCommand(old), to = EnController.scriptCommand(n)
            func move(_ l: inout [EnButton]) { for i in l.indices where l[i].command == from { l[i].command = to } }
            move(&c.settings.buttons); move(&c.settings.contextMenu); move(&c.settings.userMenu)
            if let k = c.settings.keys.removeValue(forKey: from) { c.settings.keys[to] = k }
            c.settings.scripts[old] = nil
        }
        c.settings.scripts[n] = scriptBody.string; commit(); selectScript(n)
    }
    @objc private func removeScript() {
        guard let n = script else { return }
        c.settings.scripts[n] = nil; c.settings.keys[EnController.scriptCommand(n)] = nil; commit(); scriptTable.reloadData(); fillScript()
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
        ("Ordnerbaum", \.showTree), ("Vorschaubereich", \.showPreview), ("Zwei Lister", \.dual), ("Je Lister ein Baum", \.dualTree), ("Metadatenbereich", \.showMeta), ("Werkzeugbereich unten", \.showUtility), ("Datei-Stack", \.showStack),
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
        let switches = EnSwitch.allCases.map { s -> NSButton in
            let b = NSButton(checkboxWithTitle: s.title, target: self, action: #selector(guarded(_:))); b.identifier = .init(s.rawValue); b.state = s.on ? .on : .off; return b }
        let left = column(checks + columnChecks)
        let right = column([NSTextField(labelWithString: "Schriftgröße"), fontSlider, NSTextField(labelWithString: "Symbolgröße"), iconSlider,
                            NSTextField(labelWithString: "Favoriten (ein Pfad je Zeile)"), sc, button("Favoriten übernehmen", #selector(saveFavorites)),
                            NSTextField(labelWithString: "Nur nach Sicherheitsabfrage:")] + switches)
        let h = row([left, right]); h.alignment = .top; h.spacing = 40
        return h
    }
    @objc private func guarded(_ b: NSButton) {
        let s = EnSwitch(rawValue: b.identifier!.rawValue)!
        b.state = s.ask(b.state == .on) ? .on : .off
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
        let runs = EnController.shellEntries(s)
        if !runs.isEmpty {
            let a = NSAlert(); a.messageText = "Die Datei enthält Einträge, die Shell-Befehle ausführen"
            a.informativeText = runs.joined(separator: "\n")
            a.addCancel(); a.addButton(withTitle: "Trotzdem importieren")
            if a.runModal() != .alertSecondButtonReturn { return }
        }
        c.settings = s; commit(); sync()
    }
    @objc private func reveal() { c.save(); NSWorkspace.shared.activateFileViewerSelecting([EnStore.file]) }
    @objc private func reset() {
        let a = NSAlert(); a.messageText = "Alle Enhanced-Einstellungen zurücksetzen?"; a.addCancel(); a.addButton(withTitle: "Zurücksetzen")
        if a.runModal() == .alertSecondButtonReturn { c.settings = EnSettings(); commit(); sync() }
    }

    private func sync() {
        list.reloadData(); fill(); keyTable.reloadData(); scriptTable.reloadData(); fillScript()
        for (k, w) in wells { w.color = c.settings.color(k) }
        for (i, b) in checks.enumerated() { b.state = c.settings[keyPath: EnCustomize.switches[i].1] ? .on : .off }
        for b in columnChecks { b.state = c.settings.columns.contains(b.identifier!.rawValue) ? .on : .off }
        fontSlider.doubleValue = c.settings.fontSize; iconSlider.doubleValue = c.settings.iconSize
        favorites.string = c.settings.favorites.joined(separator: "\n")
    }
}
