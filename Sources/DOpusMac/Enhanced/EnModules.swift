import AppKit

// Module neben den Listern: Attribute und Rechte, Git, Papierkorb, Programme, Befehlszeile.
// Welche sichtbar sind, steht in settings.arrange.modules.

let enModuleNames: [(String, String)] = [("attr", "Attribute und Rechte"), ("git", "Git"), ("trash", "Papierkorb"), ("apps", "Programme"), ("shell", "Befehlszeile")]

// MARK: - Logik ohne Oberfläche

enum EnAttr {
    struct Info: Equatable { var comment = "", locked = false, hidden = false, mode = 0, owner = "", group = "" }
    static func read(_ u: URL) -> Info {
        let v = try? URL(fileURLWithPath: u.path).resourceValues(forKeys: [.isUserImmutableKey, .isHiddenKey])
        let a = (try? FileManager.default.attributesOfItem(atPath: u.path)) ?? [:]
        return Info(comment: FileComment.get(u), locked: v?.isUserImmutable ?? false, hidden: v?.isHidden ?? false,
                    mode: a[.posixPermissions] as? Int ?? 0, owner: a[.ownerAccountName] as? String ?? "", group: a[.groupOwnerAccountName] as? String ?? "")
    }
    static func write(_ i: Info, _ u: URL) throws {
        func fail(_ s: String) -> NSError { NSError(domain: "DOpusMac", code: 1, userInfo: [NSLocalizedDescriptionKey: s]) }
        // Ein Verweis würde sein Ziel ändern, das hier niemand sieht
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: u.path)) != nil { throw fail("Bei Verweisen (Symlinks) wird nichts geändert") }
        var f = URL(fileURLWithPath: u.path)
        let old = read(u)
        func flags(locked: Bool, hidden: Bool? = nil) throws { var v = URLResourceValues(); v.isUserImmutable = locked; if let h = hidden { v.isHidden = h }; try f.setResourceValues(v) }
        if old.locked { try flags(locked: false) }                 // sonst lässt sich nichts ändern
        do {
            if i.comment != old.comment && !FileComment.set(u, i.comment) { throw fail("Kommentar konnte nicht gespeichert werden") }
            // Sonderbits (setuid, sticky …) bleiben erhalten
            if i.mode & 0o777 != old.mode & 0o777 { try FileManager.default.setAttributes([.posixPermissions: (old.mode & ~0o777) | (i.mode & 0o777)], ofItemAtPath: u.path) }
            try flags(locked: i.locked, hidden: i.hidden)
        } catch { if old.locked { try? flags(locked: true) }; throw error }
    }
}

enum EnGit {
    private static func git(_ dir: URL, _ args: [String]) -> (Int32, String) {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/git"); p.arguments = ["-C", dir.path] + args
        p.standardOutput = out; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return (-1, "") }
        let d = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return (p.terminationStatus, String(decoding: d, as: UTF8.self))
    }
    /// Nur lesen. Ein fremder Ordner darf dabei nichts ausführen: fsmonitor, Hooks und seine eigenen Filter sind abgeschaltet.
    static func status(_ dir: URL) -> String? {
        var safe = ["--no-optional-locks", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null"]
        for line in git(dir, ["config", "--show-scope", "--name-only", "--get-regexp", "^filter\\."]).1.split(separator: "\n") {
            let part = line.split(separator: "\t").map(String.init)
            guard part.count == 2, part[0] != "global", part[0] != "system" else { continue }
            safe += ["-c", part[1].hasSuffix(".required") ? "\(part[1])=false" : "\(part[1])="]
        }
        let (code, text) = git(dir, safe + ["status", "--porcelain=v1", "--branch", "--ignore-submodules=all"])
        return code == 0 ? describe(text) : nil
    }
    static func describe(_ porcelain: String) -> String {
        var branch = "?", lines: [String] = []
        let names: [Character: String] = ["M": "geändert", "A": "neu", "D": "gelöscht", "R": "umbenannt", "C": "kopiert", "U": "Konflikt", "T": "Art geändert"]
        for l in porcelain.split(separator: "\n").map(String.init) {
            if l.hasPrefix("## ") { branch = String(l.dropFirst(3)).replacingOccurrences(of: "No commits yet on ", with: ""); continue }
            guard l.count > 3 else { continue }
            let x = l.first!, y = l.dropFirst().first!
            let what = x == "?" ? "unbekannt" : names[y == " " ? x : y] ?? "geändert"
            lines.append("\(what): \(l.dropFirst(3))")
        }
        let head = "Zweig: \(branch)\n"
        return head + (lines.isEmpty ? "Alles sauber" : "\(lines.count) Änderungen\n\n" + lines.prefix(200).joined(separator: "\n"))
    }
}

enum EnTrashBin {
    static var dir: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash") }
    private static var file: URL { EnStore.dir.appendingPathComponent("papierkorb-herkunft.json") }
    /// Pfad im Papierkorb → Herkunft. macOS gibt die Herkunft nicht preis, also merkt sich DOpusMac die eigenen.
    static var origins: [String: String] { (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))) ?? [:] }
    static func remember(_ done: [(from: URL, to: URL)]) {
        guard !done.isEmpty else { return }
        var o = origins.filter { FileManager.default.fileExists(atPath: $0.key) }
        for d in done { o[d.to.path] = d.from.path }
        try? FileManager.default.createDirectory(at: EnStore.dir, withIntermediateDirectories: true)
        try? JSONEncoder().encode(o).write(to: file)
    }
    /// Zurück an die Herkunft; ist keine bekannt, in `fallback`. Nichts wird überschrieben.
    static func restore(_ item: URL, fallback: URL) throws -> URL {
        let to = origins[item.path].map { URL(fileURLWithPath: $0) } ?? fallback.appendingPathComponent(item.lastPathComponent)
        let free = EnOps.freeName(to)
        try FileManager.default.moveItem(at: item, to: free)
        return free
    }
}

// MARK: - Oberfläche

class EnModule: NSView {
    unowned let c: EnController
    let body = NSStackView()
    init(_ c: EnController, title: String) {
        self.c = c
        super.init(frame: .zero)
        let head = NSTextField(labelWithString: title); head.font = .boldSystemFont(ofSize: 12)
        body.orientation = .vertical; body.alignment = .leading; body.spacing = 6
        for v in [head, body] as [NSView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        let bottom = body.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        NSLayoutConstraint.activate([head.topAnchor.constraint(equalTo: topAnchor, constant: 6), head.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            body.topAnchor.constraint(equalTo: head.bottomAnchor, constant: 6), body.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            body.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8), bottom])
        clipsToBounds = true
    }
    required init?(coder: NSCoder) { fatalError() }
    func update(folder: URL, selection: [URL]) {}
    func wide(_ v: NSView) { body.addArrangedSubview(v); v.widthAnchor.constraint(equalTo: body.widthAnchor).isActive = true }
    func row(_ views: [NSView]) { let s = NSStackView(views: views); s.spacing = 6; body.addArrangedSubview(s) }
    func button(_ t: String, _ a: Selector) -> NSButton { let b = NSButton(title: t, target: self, action: a); b.controlSize = .small; b.bezelStyle = .rounded; return b }
    func textArea() -> (NSScrollView, NSTextView) {
        let s = NSTextView.scrollableTextView(), t = s.documentView as! NSTextView
        t.isEditable = false; t.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        s.heightAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true
        return (s, t)
    }
    func ask(_ title: String, _ info: String, _ ok: String) -> Bool {
        let a = NSAlert(); a.alertStyle = .critical; a.messageText = title; a.informativeText = info
        a.addCancel(); a.addButton(withTitle: ok)
        return a.runModal() == .alertSecondButtonReturn
    }
    func fail(_ e: Error) { let a = NSAlert(); a.messageText = e.localizedDescription; a.runModal() }
}

final class EnAttrModule: EnModule {
    private let name = NSTextField(labelWithString: ""), comment = NSTextField(), locked = NSButton(checkboxWithTitle: "Gesperrt", target: nil, action: nil),
                hide = NSButton(checkboxWithTitle: "Versteckt", target: nil, action: nil), owner = NSTextField(labelWithString: "")
    private var bits: [NSButton] = []
    private var apply: NSButton!
    private var url: URL?
    init(_ c: EnController) {
        super.init(c, title: "Attribute und Rechte")
        name.lineBreakMode = .byTruncatingMiddle; wide(name)
        comment.placeholderString = "Finder-Kommentar"; wide(comment)
        row([locked, hide])
        var grid: [[NSView]] = [[NSTextField(labelWithString: ""), NSTextField(labelWithString: "Lesen"), NSTextField(labelWithString: "Schreiben"), NSTextField(labelWithString: "Ausführen")]]
        for who in ["Besitzer", "Gruppe", "Andere"] {
            let three = (0..<3).map { _ in NSButton(checkboxWithTitle: "", target: nil, action: nil) }
            bits += three; grid.append([NSTextField(labelWithString: who)] + three)
        }
        let g = NSGridView(views: grid); g.rowSpacing = 4; g.columnSpacing = 8; g.setContentHuggingPriority(.required, for: .horizontal); body.addArrangedSubview(g)
        wide(owner)
        apply = button("Übernehmen", #selector(save)); body.addArrangedSubview(apply)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func update(folder: URL, selection: [URL]) {
        let new = selection.count == 1 && selection[0].isFileURL ? selection[0] : nil
        if new == url && comment.currentEditor() != nil { return }          // beim Tippen nicht überschreiben
        url = new
        let i = new.map(EnAttr.read) ?? EnAttr.Info()
        name.stringValue = new?.lastPathComponent ?? "Genau ein Objekt markieren"
        comment.stringValue = i.comment; locked.state = i.locked ? .on : .off; hide.state = i.hidden ? .on : .off
        for (n, b) in bits.enumerated() { b.state = i.mode & (0o400 >> n) != 0 ? .on : .off }
        owner.stringValue = new == nil ? "" : "Besitzer: \(i.owner) · Gruppe: \(i.group)"
        for v in [comment, locked, hide, apply!] + bits as [NSControl] { v.isEnabled = new != nil }
    }
    @objc private func save() {
        guard let u = url else { return }
        var i = EnAttr.read(u)
        i.comment = comment.stringValue; i.locked = locked.state == .on; i.hidden = hide.state == .on
        i.mode = (i.mode & ~0o777) | bits.enumerated().reduce(0) { $0 | ($1.element.state == .on ? 0o400 >> $1.offset : 0) }
        var saved = false
        do { try EnAttr.write(i, u); saved = true } catch { fail(error) }
        window?.makeFirstResponder(nil); c.refresh()
        if saved { owner.stringValue += " · gespeichert" }
    }
}

final class EnGitModule: EnModule {
    private var text: NSTextView!
    private var folder: URL?
    private var run = 0
    init(_ c: EnController) {
        super.init(c, title: "Git")
        let (s, t) = textArea(); text = t; wide(s)
        body.addArrangedSubview(button("Neu prüfen", #selector(reload)))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func update(folder f: URL, selection: [URL]) { if f != folder { folder = f; reload() } }
    @objc private func reload() {
        guard let f = folder, f.isFileURL else { text.string = "Kein lokaler Ordner"; return }
        run += 1; let mine = run
        text.string = "…"
        DispatchQueue.global(qos: .userInitiated).async {
            let s = EnGit.status(f) ?? "Kein Git-Ordner"
            DispatchQueue.main.async { if mine == self.run { self.text.string = s } }
        }
    }
}

final class EnTrashModule: EnModule, NSTableViewDataSource, NSTableViewDelegate {
    private let table = NSTableView(), note = NSTextField(wrappingLabelWithString: "")
    private var items: [URL] = []
    private var folder: URL?
    init(_ c: EnController) {
        super.init(c, title: "Papierkorb")
        let col = NSTableColumn(identifier: .init("n")); table.addTableColumn(col); table.headerView = nil
        table.dataSource = self; table.delegate = self; table.allowsMultipleSelection = true
        let s = NSScrollView(); s.documentView = table; s.hasVerticalScroller = true
        s.heightAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true; wide(s)
        wide(note)
        row([button("Zurücklegen", #selector(restore)), button("Neu laden", #selector(reload)), button("Leeren …", #selector(empty))])
    }
    required init?(coder: NSCoder) { fatalError() }
    override func update(folder f: URL, selection: [URL]) { let first = folder == nil; folder = f; if first { reload() } }
    @objc func reload() {
        do {
            items = try FileManager.default.contentsOfDirectory(at: EnTrashBin.dir, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent != ".DS_Store" }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            note.stringValue = "\(items.count) Objekte. Ohne bekannte Herkunft wird in den Quellordner zurückgelegt."
        } catch {
            items = []
            note.stringValue = "macOS gibt den Papierkorb nicht frei. Erlaube DOpusMac unter Systemeinstellungen → Datenschutz & Sicherheit → Festplattenvollzugriff."
        }
        table.reloadData()
    }
    func numberOfRows(in tableView: NSTableView) -> Int { items.count }
    func tableView(_ t: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let l = NSTextField(labelWithString: items[row].lastPathComponent); l.lineBreakMode = .byTruncatingMiddle
        l.toolTip = EnTrashBin.origins[items[row].path] ?? "Herkunft unbekannt"
        return l
    }
    @objc private func restore() {
        guard let f = folder, f.isFileURL else { return }
        var n = 0
        for i in table.selectedRowIndexes where i < items.count {
            do { _ = try EnTrashBin.restore(items[i], fallback: f); n += 1 } catch { fail(error); break }
        }
        c.refresh(); reload(); note.stringValue = "\(n) Objekte zurückgelegt. " + note.stringValue
    }
    @objc private func empty() {
        reload()
        guard !items.isEmpty, ask("Papierkorb leeren?", "\(items.count) Objekte werden endgültig gelöscht. Das lässt sich nicht rückgängig machen.", "Endgültig löschen") else { return }
        var failed = 0
        for u in items { if (try? FileManager.default.removeItem(at: u)) == nil { failed += 1 } }
        reload(); note.stringValue = (failed == 0 ? "Papierkorb geleert. " : "\(failed) Objekte ließen sich nicht löschen. ") + note.stringValue
    }
}

final class EnAppsModule: EnModule, NSTableViewDataSource, NSTableViewDelegate {
    private let table = NSTableView()
    private var apps: [NSRunningApplication] = []
    private var watch: [NSObjectProtocol] = []
    init(_ c: EnController) {
        super.init(c, title: "Programme")
        table.addTableColumn(NSTableColumn(identifier: .init("n"))); table.headerView = nil
        table.dataSource = self; table.delegate = self; table.target = self; table.doubleAction = #selector(activate)
        let s = NSScrollView(); s.documentView = table; s.hasVerticalScroller = true
        s.heightAnchor.constraint(greaterThanOrEqualToConstant: 40).isActive = true; wide(s)
        row([button("Zeigen", #selector(activate)), button("Beenden …", #selector(quit)), button("Starten …", #selector(launch))])
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            watch.append(NSWorkspace.shared.notificationCenter.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.reload() })
        }
        reload()
    }
    required init?(coder: NSCoder) { fatalError() }
    deinit { watch.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) } }
    private func reload() {
        apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
        table.reloadData()
    }
    func numberOfRows(in tableView: NSTableView) -> Int { apps.count }
    func tableView(_ t: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let icon = NSImageView(image: apps[row].icon ?? NSImage()); icon.widthAnchor.constraint(equalToConstant: 16).isActive = true; icon.heightAnchor.constraint(equalToConstant: 16).isActive = true
        return NSStackView(views: [icon, NSTextField(labelWithString: apps[row].localizedName ?? "?")])
    }
    private var chosen: NSRunningApplication? { table.selectedRow >= 0 && table.selectedRow < apps.count ? apps[table.selectedRow] : nil }
    @objc private func activate() { chosen?.activate() }
    @objc private func quit() {
        guard let a = chosen, a != NSRunningApplication.current else { return }
        // Höflich beenden: das Programm darf noch nach ungesicherten Änderungen fragen
        if ask("„\(a.localizedName ?? "?")“ beenden?", "Das Programm wird wie mit ⌘Q beendet.", "Beenden") { a.terminate() }
    }
    @objc private func launch() {
        let p = NSOpenPanel(); p.directoryURL = URL(fileURLWithPath: "/Applications"); p.allowedContentTypes = [.application]
        if p.runModal() == .OK, let u = p.url { NSWorkspace.shared.openApplication(at: u, configuration: .init()) }
    }
}

/// Einfache Befehlszeile, kein vollwertiges Terminal: keine Eingabe während ein Befehl läuft.
final class EnShellModule: EnModule {
    private let field = NSTextField(), place = NSTextField(labelWithString: "")
    private var text: NSTextView!
    private var stop: NSButton!
    private var folder: URL?
    private var task: Process?
    init(_ c: EnController) {
        super.init(c, title: "Befehlszeile")
        place.lineBreakMode = .byTruncatingHead; place.textColor = .secondaryLabelColor; wide(place)
        let (s, t) = textArea(); text = t; wide(s)
        field.placeholderString = "Befehl, Return führt aus"; field.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        field.target = self; field.action = #selector(enter); (field.cell as? NSTextFieldCell)?.sendsActionOnEndEditing = false; wide(field)
        stop = button("Abbrechen", #selector(cancel)); stop.isEnabled = false
        row([stop, button("Leeren", #selector(clear))])
    }
    required init?(coder: NSCoder) { fatalError() }
    override func update(folder f: URL, selection: [URL]) { folder = f; place.stringValue = f.path }
    @objc private func clear() { text.string = "" }
    @objc private func cancel() { task?.terminate() }
    private func add(_ s: String) {
        text.textStorage?.append(NSAttributedString(string: s, attributes: [.font: text.font!, .foregroundColor: NSColor.textColor]))
        if let t = text.textStorage, t.length > 100_000 { t.deleteCharacters(in: NSRange(location: 0, length: t.length - 100_000)) }
        text.scrollToEndOfDocument(nil)
    }
    @objc private func enter() {
        let cmd = field.stringValue.trimmingCharacters(in: .whitespaces)
        guard !cmd.isEmpty, let f = folder, f.isFileURL else { return }
        if task != nil { add("Es läuft noch ein Befehl.\n"); return }
        field.stringValue = ""; add("$ \(cmd)\n")
        // „cd“ wechselt den Ordner im Lister
        if cmd == "cd" || (cmd.hasPrefix("cd ") && !cmd.contains(";") && !cmd.contains("&") && !cmd.contains("|")) {
            if let to = EnShellModule.target(cmd, from: f) { c.panes[c.source].go(to) } else { add("Ordner nicht gefunden\n") }
            return
        }
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh"); p.arguments = ["-c", cmd]; p.currentDirectoryURL = f
        p.standardOutput = out; p.standardError = out; p.standardInput = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.add(String(decoding: d, as: UTF8.self)) }
        }
        p.terminationHandler = { [weak self] p in
            DispatchQueue.main.async {
                guard let s = self else { return }
                if p.terminationStatus != 0 { s.add("(beendet mit \(p.terminationStatus))\n") }
                s.task = nil; s.stop.isEnabled = false; s.c.refresh()
            }
        }
        do { try p.run(); task = p; stop.isEnabled = true } catch { add(error.localizedDescription + "\n") }
    }
    static func target(_ cmd: String, from: URL) -> URL? {
        var a = String(cmd.dropFirst(2)).trimmingCharacters(in: .whitespaces)
        if a.count > 1, let q = a.first, q == "\"" || q == "'", a.last == q { a = String(a.dropFirst().dropLast()) }
        else { a = a.replacingOccurrences(of: "\\ ", with: " ") }
        if a.isEmpty { a = "~" }
        a = (a as NSString).expandingTildeInPath
        let u = (a.hasPrefix("/") ? URL(fileURLWithPath: a) : from.appendingPathComponent(a)).standardizedFileURL
        var dir: ObjCBool = false
        return FileManager.default.fileExists(atPath: u.path, isDirectory: &dir) && dir.boolValue ? u : nil
    }
}

/// Die Spalte mit den gewählten Modulen; die Höhen lassen sich an den Trennlinien ziehen.
final class EnModuleColumn: NSSplitView {
    private var made: [String: EnModule] = [:]
    private var shown: [String] = []
    func show(_ ids: [String], _ c: EnController) {
        let want = enModuleNames.map { $0.0 }.filter { ids.contains($0) }
        isVertical = false; dividerStyle = .thin
        if want == shown { return }
        for v in arrangedSubviews { removeArrangedSubview(v); v.removeFromSuperview() }
        for id in want {
            let m = made[id] ?? { switch id {
                case "attr": return EnAttrModule(c)
                case "git": return EnGitModule(c)
                case "trash": return EnTrashModule(c)
                case "apps": return EnAppsModule(c)
                default: return EnShellModule(c) } }()
            made[id] = m; addArrangedSubview(m)
        }
        shown = want
    }
    func divide() {
        guard arrangedSubviews.count > 1 else { return }
        let h = (bounds.height + dividerThickness) / CGFloat(arrangedSubviews.count)
        for n in 0..<arrangedSubviews.count - 1 { setPosition(h * CGFloat(n + 1) - dividerThickness, ofDividerAt: n) }
    }
    func update(folder: URL, selection: [URL]) { for case let m as EnModule in arrangedSubviews { m.update(folder: folder, selection: selection) } }
}
